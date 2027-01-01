package dining

import (
	"context"
	"encoding/json"
	"errors"
	"math"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/redis/go-redis/v9"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/store"
)

const (
	maxAccuracy = 100.0 // Meters. Vaguer locations are ignored.
	hallRadius  = 100.0 // Meters from the hall that count as being there.
	minStay     = 10 * time.Minute
	// The app pings every 5 minutes, so one missed ping doesn't end a stay.
	stayExpires = 12 * time.Minute
	// One meal counts once.
	betweenVisits = 3 * time.Hour
	// The last location is only kept for walking times.
	keepLocation = 30 * time.Minute
)

type point struct{ Lat, Lng float64 }

// meters is the straight-line distance, exact enough for one campus.
func meters(a, b point) float64 {
	const perDegree = 111_195
	x := (b.Lng - a.Lng) * math.Cos(a.Lat*math.Pi/180)
	return perDegree * math.Hypot(x, b.Lat-a.Lat)
}

// walkMinutes allows for paths being longer than a straight line. It returns
// nil when the student isn't near campus.
func walkMinutes(from point, to *point) *int {
	if to == nil {
		return nil
	}
	d := meters(from, *to)
	if d > 3000 {
		return nil
	}
	m := max(1, int(math.Ceil(d*1.3/80)))
	return &m
}

type stay struct {
	HallID string
	Since  time.Time
}

func locationKey(userID string) string { return "loc:" + userID }
func stayKey(userID string) string     { return "stay:" + userID }

func (h Handler) lastLocation(ctx context.Context, userID string) *point {
	var p point
	b, err := h.Redis.Get(ctx, locationKey(userID)).Bytes()
	if err != nil || json.Unmarshal(b, &p) != nil {
		return nil // Walking times are optional.
	}
	return &p
}

// Ping is POST /location/ping. The location itself only lives in Redis, and
// expires in minutes.
func (h Handler) Ping(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Lat      *float64 `json:"lat"`
		Lng      *float64 `json:"lng"`
		Accuracy *float64 `json:"accuracy_m"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	if in.Lat == nil || in.Lng == nil || in.Accuracy == nil ||
		math.Abs(*in.Lat) > 90 || math.Abs(*in.Lng) > 180 || *in.Accuracy < 0 {
		httpx.Error(w, http.StatusBadRequest, "bad_location", "That location didn't look right.")
		return
	}
	u, err := store.New(h.DB).GetUser(r.Context(), auth.UserID(r))
	if errors.Is(err, pgx.ErrNoRows) {
		httpx.Unauthorized(w)
		return
	}
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	if !u.LocationOptIn {
		httpx.Error(w, http.StatusForbidden, "location_off", "Location sharing is off.")
		return
	}
	if *in.Accuracy <= maxAccuracy {
		if err := h.locate(r.Context(), u.ID, point{*in.Lat, *in.Lng}, time.Now()); err != nil {
			httpx.Internal(w, r, err)
			return
		}
	}
	httpx.JSON(w, http.StatusOK, struct{}{})
}

// locate counts a visit once a student has been at an open hall long enough.
func (h Handler) locate(ctx context.Context, userID string, me point, now time.Time) error {
	b, err := json.Marshal(me)
	if err != nil {
		return err
	}
	if err := h.Redis.Set(ctx, locationKey(userID), b, keepLocation).Err(); err != nil {
		return err
	}
	q := store.New(h.DB)
	halls, err := load(ctx, q, now)
	if err != nil {
		return err
	}
	var here *hall
	closest := hallRadius
	for i := range halls {
		if halls[i].at == nil {
			continue
		}
		if d := meters(me, *halls[i].at); d <= closest {
			here, closest = &halls[i], d
		}
	}
	// Some halls are in dorms, so being near a closed one means nothing.
	if here == nil || !here.openAt(now) {
		return h.Redis.Del(ctx, stayKey(userID)).Err()
	}

	s := stay{here.ID, now}
	b, err = h.Redis.Get(ctx, stayKey(userID)).Bytes()
	if err != nil && !errors.Is(err, redis.Nil) {
		return err
	}
	var before stay
	if err == nil && json.Unmarshal(b, &before) == nil && before.HallID == here.ID {
		s = before
	}
	if b, err = json.Marshal(s); err != nil {
		return err
	}
	if err := h.Redis.Set(ctx, stayKey(userID), b, stayExpires).Err(); err != nil {
		return err
	}
	if now.Sub(s.Since) < minStay {
		return nil
	}
	first, err := h.Redis.SetNX(ctx, "visited:"+userID+":"+here.ID, 1, betweenVisits).Result()
	if err != nil || !first {
		return err
	}
	return q.AddVisit(ctx, store.AddVisitParams{UserID: userID, HallID: here.ID})
}
