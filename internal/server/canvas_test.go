package server_test

import (
	"bytes"
	"fmt"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/asmipulgam/ForkCast/internal/canvas"
	"github.com/asmipulgam/ForkCast/internal/server"
)

const feedLink = "https://canvas.asu.edu/feeds/calendars/user_AbC123.ics"

// fakeCanvas serves whatever feed the test sets.
type fakeCanvas struct {
	status int
	events string
}

func (f *fakeCanvas) RoundTrip(r *http.Request) (*http.Response, error) {
	body := "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + f.events + "END:VCALENDAR\r\n"
	return &http.Response{StatusCode: f.status, Header: http.Header{}, Body: io.NopCloser(strings.NewReader(body)), Request: r}, nil
}

func event(id int, title string, due time.Time) string {
	return fmt.Sprintf("BEGIN:VEVENT\r\nUID:event-assignment-%d\r\nDTSTART:%s\r\nSUMMARY:%s [CSE 340]\r\nEND:VEVENT\r\n",
		id, due.UTC().Format("20060102T150405Z"), title)
}

func newCanvasAPI(t *testing.T) (api, *canvas.Syncer, *fakeCanvas) {
	t.Helper()
	box, err := canvas.NewBox(bytes.Repeat([]byte("k"), 32))
	if err != nil {
		t.Fatal(err)
	}
	// Other tests' students must not be synced by this one.
	exec(t, `UPDATE users SET canvas_feed = NULL`)
	fake, client := &fakeCanvas{status: 200}, canvas.NewClient()
	client.Transport = fake
	s := &canvas.Syncer{DB: db, Box: box, Client: client}
	return newAPI(t, func(o *server.Options) { o.Canvas = s }), s, fake
}

func exec(t *testing.T, sql string, args ...any) {
	t.Helper()
	if _, err := db.Exec(t.Context(), sql, args...); err != nil {
		t.Fatal(err)
	}
}

func (a api) connect(s session, want int) {
	a.t.Helper()
	a.call("PUT", "/me/canvas-feed", s.Access, `{"feed_url":"`+feedLink+`"}`, want, nil)
}

func (a api) connected(s session, want bool) {
	a.t.Helper()
	var me struct {
		CanvasConnected bool `json:"canvas_connected"`
	}
	a.call("GET", "/me", s.Access, "", 200, &me)
	if me.CanvasConnected != want {
		a.t.Errorf("connected = %v, want %v", me.CanvasConnected, want)
	}
}

type deadlineJSON struct {
	ID, Title  string
	CourseName string    `json:"course_name"`
	DueAt      time.Time `json:"due_at"`
	Done       bool
}

// deadlines checks the titles in order, with a tick on finished ones.
func (a api) deadlines(s session, want string) (out []deadlineJSON) {
	a.t.Helper()
	a.call("GET", "/deadlines?days=7", s.Access, "", 200, &out)
	var got []string
	for _, d := range out {
		if d.Done {
			d.Title += "✓"
		}
		got = append(got, d.Title)
	}
	if out == nil || strings.Join(got, ",") != want {
		a.t.Errorf("got %v, want %q", got, want)
	}
	return out
}

func TestCanvasFeed(t *testing.T) {
	a, sync, fake := newCanvasAPI(t)
	mine, theirs := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	saved := func() (b []byte) {
		t.Helper()
		if err := db.QueryRow(t.Context(), `SELECT canvas_feed FROM users WHERE id = $1`, mine.User.ID).Scan(&b); err != nil {
			t.Fatal(err)
		}
		return b
	}
	a.call("PUT", "/me/canvas-feed", "", `{"feed_url":"`+feedLink+`"}`, 401, nil)
	a.call("PUT", "/me/canvas-feed", mine.Access, `{"feed_url":"https://evil.example/feeds/calendars/user_A.ics"}`, 400, nil)
	fake.status = 404
	a.connect(mine, 400)
	a.connected(mine, false)

	fake.status = 200
	a.connect(mine, 200)
	a.connected(mine, true)
	a.connected(theirs, false)
	if bytes.Contains(saved(), []byte("user_AbC123")) {
		t.Error("the link is readable in the database")
	}
	if got, err := sync.Box.Open(mine.User.ID, saved()); err != nil || got != feedLink {
		t.Errorf("saved %q, err %v", got, err)
	}
	// Changing other settings keeps the link, and signing in again does too.
	a.call("PATCH", "/me/settings", mine.Access, `{"has_bike":true}`, 200, nil)
	a.connected(a.signIn(t.Name()+"-a"), true)

	a.call("DELETE", "/me/canvas-feed", mine.Access, "", 200, nil)
	a.connected(mine, false)
	if saved() != nil {
		t.Error("the link is still saved after removing it")
	}
}

func TestDeadlines(t *testing.T) {
	a, sync, fake := newCanvasAPI(t)
	mine, theirs := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	day := func(n int) time.Time { return time.Now().Add(time.Duration(n) * 24 * time.Hour).Truncate(time.Second) }
	hourPasses := func() {
		t.Helper()
		exec(t, `UPDATE users SET canvas_synced_at = now() - interval '61 minutes' WHERE canvas_feed IS NOT NULL`)
		sync.SyncDue(t.Context())
	}
	a.deadlines(mine, "")

	// Connecting shows deadlines at once: not old ones, and not far-off ones.
	fake.events = event(1, "Essay", day(2)) + event(2, "Lab", day(3)) + event(3, "Old", day(-2)) + event(4, "Later", day(20))
	a.connect(mine, 200)
	got := a.deadlines(mine, "Essay,Lab")
	if len(got) != 2 || got[0].CourseName != "CSE 340" || !got[0].DueAt.Equal(day(2)) {
		t.Fatalf("wrong details: %+v", got)
	}
	a.deadlines(theirs, "")

	// Only the owner can finish it. Doing it twice is fine.
	path := "/deadlines/" + got[0].ID
	a.call("PATCH", path, theirs.Access, `{"done":true}`, 404, nil)
	a.call("PATCH", path, mine.Access, `{}`, 400, nil)
	a.call("PATCH", "/deadlines/nope", mine.Access, `{"done":true}`, 404, nil)
	for range 2 {
		a.call("PATCH", path, mine.Access, `{"done":true}`, 200, nil)
	}

	// Nothing changes until an hour has passed.
	fake.events = event(1, "Essay v2", day(4)) + event(4, "Later", day(5))
	sync.SyncDue(t.Context())
	a.deadlines(mine, "Essay✓,Lab")
	// Then edits arrive, finished work stays finished, and deleted work goes.
	hourPasses()
	a.deadlines(mine, "Essay v2✓,Later")
	a.call("PATCH", path, mine.Access, `{"done":false}`, 200, nil)
	a.deadlines(mine, "Essay v2,Later")

	// Work that becomes late stays, even after Canvas drops it from the feed.
	exec(t, `UPDATE deadlines SET created_at = now() - interval '5 days', due_at = now() - interval '1 day' WHERE id = $1`, got[0].ID)
	fake.events = event(4, "Later", day(5))
	hourPasses()
	a.deadlines(mine, "Essay v2,Later")

	// Canvas having trouble changes nothing, however long it lasts.
	fake.status = 500
	for range 4 {
		hourPasses()
	}
	a.connected(mine, true)
	a.deadlines(mine, "Essay v2,Later")

	// A link refused three times in a row is dropped. The deadlines stay.
	fake.status = 404
	hourPasses()
	hourPasses()
	a.connected(mine, true)
	hourPasses()
	a.connected(mine, false)
	a.deadlines(mine, "Essay v2,Later")

	// Removing Canvas removes its deadlines.
	fake.status = 200
	a.connect(mine, 200)
	a.call("DELETE", "/me/canvas-feed", mine.Access, "", 200, nil)
	a.deadlines(mine, "")

	for _, days := range []string{"0", "61", "x"} {
		a.call("GET", "/deadlines?days="+days, mine.Access, "", 400, nil)
	}
}

func TestCanvasTroubleStillSavesTheLink(t *testing.T) {
	a, sync, fake := newCanvasAPI(t)
	s := a.signIn(t.Name())
	fake.status, fake.events = 500, event(1, "Essay", time.Now().Add(48*time.Hour))
	a.connect(s, 200)
	a.connected(s, true)
	a.deadlines(s, "")
	fake.status = 200
	sync.SyncDue(t.Context()) // No need to wait an hour for the first one.
	a.deadlines(s, "Essay")
}
