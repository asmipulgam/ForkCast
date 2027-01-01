package server_test

import (
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/asmipulgam/ForkCast/internal/dining"
)

var arizona = time.FixedZone("Arizona", -7*60*60)

type hallJSON struct {
	ID, Name    string
	OpensAt     *time.Time `json:"opens_at"`
	ClosesAt    *time.Time `json:"closes_at"`
	UsualCloses *time.Time `json:"usual_closes_at"`
	IsClosed    bool       `json:"is_closed"`
	IsStale     bool       `json:"is_stale"`
	WalkMinutes *int       `json:"walk_minutes"`
}

func (a api) hall(s session, name string) hallJSON {
	a.t.Helper()
	var all []hallJSON
	a.call("GET", "/dining/halls", s.Access, "", 200, &all)
	for _, h := range all {
		if h.Name == name {
			return h
		}
	}
	a.t.Fatalf("no hall called %s", name)
	return hallJSON{}
}

// noHours clears the seeded hours, so tests don't depend on today's date.
func noHours(t *testing.T) {
	t.Helper()
	exec(t, `DELETE FROM dining_schedules`)
	exec(t, `DELETE FROM dining_corrections`)
}

func schedule(t *testing.T, hallID string, days int, opens, closes any) {
	t.Helper()
	exec(t, `INSERT INTO dining_schedules (hall_id, starts_on, ends_on, opens, closes, source_url)
		SELECT $1, d - $2::int, d + $2::int, $3, $4, 'test' FROM (SELECT (now() AT TIME ZONE 'America/Phoenix')::date AS d) t`,
		hallID, days, opens, closes)
}

func wall(t *time.Time) string {
	if t == nil {
		return "none"
	}
	return t.In(arizona).Format("15:04")
}

func TestDiningHours(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	noHours(t)

	h := a.hall(s, "Barrett")
	if !h.IsStale || h.IsClosed || h.OpensAt != nil {
		t.Errorf("a hall without hours should be unconfirmed: %+v", h)
	}
	schedule(t, h.ID, 60, "07:00", "21:00")
	if h = a.hall(s, "Barrett"); h.IsStale || wall(h.OpensAt) != "07:00" || wall(h.ClosesAt) != "21:00" || wall(h.UsualCloses) != "21:00" {
		t.Errorf("semester hours: %+v", h)
	}
	// A short schedule replaces today's hours but not the usual ones.
	schedule(t, h.ID, 3, "10:00", "01:00")
	if h = a.hall(s, "Barrett"); wall(h.ClosesAt) != "01:00" || !h.ClosesAt.After(*h.OpensAt) || wall(h.UsualCloses) != "21:00" {
		t.Errorf("short schedule: %+v", h)
	}
	schedule(t, h.ID, 1, nil, nil)
	if h = a.hall(s, "Barrett"); !h.IsClosed || h.IsStale || h.OpensAt != nil {
		t.Errorf("closed: %+v", h)
	}
	if other := a.hall(s, "Manzanita"); !other.IsStale {
		t.Errorf("another hall changed: %+v", other)
	}
	a.call("GET", "/dining/halls", "", "", 401, nil)
}

func TestAdminCorrectsHours(t *testing.T) {
	a := newAPI(t, nil)
	student := a.signIn(t.Name() + "-student")
	boss := a.signIn(t.Name() + "-admin")
	exec(t, `UPDATE users SET role = 'admin' WHERE id = $1`, boss.User.ID)
	boss = a.refresh(boss.Refresh, 200)
	noHours(t)
	h := a.hall(student, "Barrett")
	schedule(t, h.ID, 60, "07:00", "21:00")

	day := time.Now().In(arizona).Format(time.DateOnly)
	path := "/admin/dining/" + h.ID + "/hours"
	body := func(day, opens, closes string) string {
		return fmt.Sprintf(`{"day":"%s","is_closed":false,"opens_at":"%s","closes_at":"%s"}`, day, opens, closes)
	}
	good := body(day, day+"T09:00:00-07:00", day+"T14:00:00-07:00")
	a.call("PUT", path, student.Access, good, 403, nil)
	a.call("PUT", path, boss.Access, good, 200, nil)
	if h = a.hall(student, "Barrett"); wall(h.OpensAt) != "09:00" || wall(h.ClosesAt) != "14:00" || wall(h.UsualCloses) != "21:00" {
		t.Errorf("corrected: %+v", h)
	}
	// The app sends UTC.
	a.call("PUT", path, boss.Access, body(day, day+"T15:00:00.000Z", day+"T20:00:00.000Z"), 200, nil)
	if h = a.hall(student, "Barrett"); wall(h.OpensAt) != "08:00" {
		t.Errorf("corrected in UTC: %+v", h)
	}
	a.call("PUT", path, boss.Access, `{"day":"`+day+`","is_closed":true,"opens_at":null,"closes_at":null}`, 200, nil)
	if h = a.hall(student, "Barrett"); !h.IsClosed {
		t.Errorf("closed by an admin: %+v", h)
	}

	for name, bad := range map[string]string{
		"no times":      `{"day":"` + day + `","is_closed":false}`,
		"bad day":       body("someday", day+"T09:00:00-07:00", day+"T14:00:00-07:00"),
		"backwards":     body(day, day+"T14:00:00-07:00", day+"T09:00:00-07:00"),
		"another day":   body(day, "2020-01-01T09:00:00-07:00", "2020-01-01T14:00:00-07:00"),
		"over 24 hours": body(day, day+"T09:00:00-07:00", "2099-01-01T14:00:00-07:00"),
	} {
		t.Run(name, func(t *testing.T) { api{t, a.h}.call("PUT", path, boss.Access, bad, 400, nil) })
	}
	a.call("PUT", "/admin/dining/00000000-0000-0000-0000-000000000000/hours", boss.Access, good, 404, nil)
	a.call("PUT", "/admin/dining/nope/hours", boss.Access, good, 404, nil)
}

func TestVisits(t *testing.T) {
	a := newAPI(t, nil)
	mine, theirs := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	noHours(t)
	barrett, manzanita := a.hall(mine, "Barrett"), a.hall(mine, "Manzanita")
	at := func(name string) string {
		var lat, lng float64
		if err := db.QueryRow(t.Context(), `SELECT latitude, longitude FROM dining_halls WHERE name = $1`, name).Scan(&lat, &lng); err != nil {
			t.Fatal(err)
		}
		return fmt.Sprintf(`{"lat":%f,"lng":%f,"accuracy_m":20}`, lat, lng)
	}
	open := func(id string) {
		exec(t, `INSERT INTO dining_corrections VALUES ($1, (now() AT TIME ZONE 'America/Phoenix')::date, now() - interval '1 hour', now() + interval '1 hour')
			ON CONFLICT (hall_id, day) DO UPDATE SET opens_at = excluded.opens_at, closes_at = excluded.closes_at`, id)
	}
	// ping starts a fresh minute for the rate limit.
	ping := func(body string, want int) {
		t.Helper()
		rdb.Del(t.Context(), "rate:ping:"+mine.User.ID)
		a.call("POST", "/location/ping", mine.Access, body, want, nil)
	}
	// wait pretends the current stay began that much earlier.
	wait := func(hallID string, d time.Duration) {
		t.Helper()
		v := fmt.Sprintf(`{"HallID":"%s","Since":"%s"}`, hallID, time.Now().Add(-d).Format(time.RFC3339Nano))
		if err := rdb.Set(t.Context(), "stay:"+mine.User.ID, v, time.Minute).Err(); err != nil {
			t.Fatal(err)
		}
	}
	favorite := func(s session, id string, visits int) {
		t.Helper()
		var f struct {
			HallID     *string `json:"hall_id"`
			VisitCount int     `json:"visit_count"`
		}
		a.call("GET", "/dining/favorite", s.Access, "", 200, &f)
		got := ""
		if f.HallID != nil {
			got = *f.HallID
		}
		if got != id || f.VisitCount != visits {
			t.Errorf("favorite %q with %d visits, want %q with %d", got, f.VisitCount, id, visits)
		}
	}
	stays := func() int64 { return rdb.Exists(t.Context(), "stay:"+mine.User.ID).Val() }

	// Off by default.
	open(barrett.ID)
	ping(at("Barrett"), 403)
	if n := rdb.Exists(t.Context(), "loc:"+mine.User.ID).Val(); n != 0 {
		t.Error("kept a location without permission")
	}
	a.call("PATCH", "/me/settings", mine.Access, `{"location_opt_in":true}`, 200, nil)
	favorite(mine, "", 0)

	// Vague and impossible locations don't count.
	ping(strings.Replace(at("Barrett"), `"accuracy_m":20`, `"accuracy_m":500`, 1), 200)
	if stays() != 0 {
		t.Error("a vague location started a stay")
	}
	ping(`{"lat":200,"lng":0,"accuracy_m":5}`, 400)
	ping(`{"lat":33}`, 400)

	// Walking past isn't a visit. Ten minutes is, once per meal.
	ping(at("Barrett"), 200)
	wait(barrett.ID, 9*time.Minute)
	ping(at("Barrett"), 200)
	favorite(mine, "", 0)
	wait(barrett.ID, 10*time.Minute)
	ping(at("Barrett"), 200)
	ping(at("Barrett"), 200)
	favorite(mine, barrett.ID, 1)
	favorite(theirs, "", 0)

	// Being near a closed hall, or somewhere else, ends the stay.
	ping(at("Manzanita"), 200)
	if stays() != 0 {
		t.Error("a hall that isn't open started a stay")
	}
	// The hall with the most visits wins.
	open(manzanita.ID)
	for range 2 {
		wait(manzanita.ID, 10*time.Minute)
		ping(at("Manzanita"), 200)
		rdb.Del(t.Context(), "visited:"+mine.User.ID+":"+manzanita.ID)
	}
	favorite(mine, manzanita.ID, 2)

	// Walking times show only while sharing is on.
	if h := a.hall(mine, "Manzanita"); h.WalkMinutes == nil || *h.WalkMinutes != 1 {
		t.Errorf("walk: %v", h.WalkMinutes)
	}
	a.call("PATCH", "/me/settings", mine.Access, `{"location_opt_in":false}`, 200, nil)
	if h := a.hall(mine, "Manzanita"); h.WalkMinutes != nil {
		t.Error("used the location after sharing was turned off")
	}
	// Every key that holds a location must expire by itself.
	for _, k := range []string{"loc:", "stay:"} {
		if ttl := rdb.TTL(t.Context(), k+mine.User.ID).Val(); ttl <= 0 || ttl > 30*time.Minute {
			t.Errorf("%s expires in %v", k, ttl)
		}
	}
	a.call("DELETE", "/me", mine.Access, "", 200, nil)
	var left int
	if err := db.QueryRow(t.Context(), `SELECT count(*) FROM dining_visits WHERE user_id = $1`, mine.User.ID).Scan(&left); err != nil || left != 0 {
		t.Errorf("%d visits left, err %v", left, err)
	}
}

func TestPingLimit(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	for range 4 {
		a.call("POST", "/location/ping", s.Access, `{"lat":33.4,"lng":-111.9,"accuracy_m":5}`, 403, nil)
	}
	a.call("POST", "/location/ping", s.Access, `{"lat":33.4,"lng":-111.9,"accuracy_m":5}`, 429, nil)
}

type page func() (int, string, error)

func (p page) RoundTrip(r *http.Request) (*http.Response, error) {
	status, body, err := p()
	if err != nil {
		return nil, err
	}
	return &http.Response{StatusCode: status, Header: http.Header{}, Body: io.NopCloser(strings.NewReader(body)), Request: r}, nil
}

func TestHoursSheetCheck(t *testing.T) {
	a := newAPI(t, nil)
	noHours(t)
	check := func(p page) (string, error) {
		fresh, err := dining.Checker{DB: db, Client: &http.Client{Transport: p}}.NewSheets(t.Context())
		return strings.Join(fresh, ","), err
	}
	const links = `<a href="/files/Campus-Map.pdf">Map</a> <a href="/files/Spring-Hours-Tempe%20%281%29.pdf">Hours</a>`
	const sheet = "https://sundevilhospitality.asu.edu/files/Spring-Hours-Tempe%20%281%29.pdf"
	ok := page(func() (int, string, error) { return 200, links + links, nil })

	if got, err := check(ok); err != nil || got != sheet {
		t.Errorf("got %q, err %v", got, err)
	}
	schedule(t, a.hall(a.signIn(t.Name()), "Barrett").ID, 1, nil, nil)
	exec(t, `UPDATE dining_schedules SET source_url = $1`, sheet)
	if got, err := check(ok); err != nil || got != "" {
		t.Errorf("a copied sheet is still new: %q, err %v", got, err)
	}
	for name, p := range map[string]page{
		"layout changed": func() (int, string, error) { return 200, "<p>Hello</p>", nil },
		"down":           func() (int, string, error) { return 503, "", nil },
		"no connection":  func() (int, string, error) { return 0, "", errors.New("no route") },
	} {
		if _, err := check(p); err == nil {
			t.Errorf("%s: no error", name)
		}
	}
}
