// Package dining serves dining hall hours and learns each student's usual hall.
package dining

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/redis/go-redis/v9"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/store"
)

// Arizona stays on UTC-7 all year.
var arizona = time.FixedZone("Arizona", -7*60*60)

type Handler struct {
	DB    *pgxpool.Pool
	Redis *redis.Client
}

type hall struct {
	ID            string     `json:"id"`
	Name          string     `json:"name"`
	Icon          string     `json:"icon"`
	OpensAt       *time.Time `json:"opens_at"`
	ClosesAt      *time.Time `json:"closes_at"`
	UsualOpensAt  *time.Time `json:"usual_opens_at"`
	UsualClosesAt *time.Time `json:"usual_closes_at"`
	IsClosed      bool       `json:"is_closed"`
	// True when we have no hours for today. The app then says "Unconfirmed".
	IsStale     bool `json:"is_stale"`
	WalkMinutes *int `json:"walk_minutes,omitempty"`

	at *point
}

func (h hall) openAt(t time.Time) bool {
	return h.OpensAt != nil && !t.Before(*h.OpensAt) && t.Before(*h.ClosesAt)
}

// load returns every hall with its hours for the Arizona day that holds now.
func load(ctx context.Context, q *store.Queries, now time.Time) ([]hall, error) {
	now = now.In(arizona)
	day := now.Format(time.DateOnly)
	rows, err := q.ListHalls(ctx)
	if err != nil {
		return nil, err
	}
	schedules, err := q.ListSchedules(ctx, day)
	if err != nil {
		return nil, err
	}
	corrections, err := q.ListCorrections(ctx, day)
	if err != nil {
		return nil, err
	}
	out := make([]hall, len(rows))
	for i, r := range rows {
		h := hall{ID: r.ID, Name: r.Name, Icon: r.Icon, IsStale: true}
		if r.Latitude != nil && r.Longitude != nil {
			h.at = &point{*r.Latitude, *r.Longitude}
		}
		for _, s := range schedules {
			if s.HallID != r.ID {
				continue
			}
			opens, closes := on(now, s.Opens), on(now, s.Closes)
			if opens != nil && !closes.After(*opens) {
				*closes = closes.AddDate(0, 0, 1) // Closes after midnight.
			}
			if h.IsStale { // The first, shortest schedule is today's.
				h.IsStale, h.IsClosed, h.OpensAt, h.ClosesAt = false, opens == nil, opens, closes
			}
			h.UsualOpensAt, h.UsualClosesAt = opens, closes // The last, longest one is usual.
		}
		for _, c := range corrections {
			if c.HallID == r.ID {
				h.IsStale, h.IsClosed, h.OpensAt, h.ClosesAt = false, c.OpensAt == nil, c.OpensAt, c.ClosesAt
			}
		}
		out[i] = h
	}
	return out, nil
}

// on puts a wall-clock time such as 07:00 on a day.
func on(day time.Time, wall *string) *time.Time {
	if wall == nil {
		return nil
	}
	t, err := time.Parse("15:04", *wall)
	if err != nil {
		return nil // The table's checks make this impossible.
	}
	at := time.Date(day.Year(), day.Month(), day.Day(), t.Hour(), t.Minute(), 0, 0, arizona)
	return &at
}

// Halls is GET /dining/halls.
func (h Handler) Halls(w http.ResponseWriter, r *http.Request) {
	q := store.New(h.DB)
	u, err := q.GetUser(r.Context(), auth.UserID(r))
	if errors.Is(err, pgx.ErrNoRows) {
		httpx.Unauthorized(w)
		return
	}
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	halls, err := load(r.Context(), q, time.Now())
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	if u.LocationOptIn {
		if me := h.lastLocation(r.Context(), u.ID); me != nil {
			for i := range halls {
				halls[i].WalkMinutes = walkMinutes(*me, halls[i].at)
			}
		}
	}
	httpx.JSON(w, http.StatusOK, halls)
}

// Favorite is GET /dining/favorite.
func (h Handler) Favorite(w http.ResponseWriter, r *http.Request) {
	var out struct {
		HallID     *string `json:"hall_id"`
		VisitCount int32   `json:"visit_count"`
	}
	f, err := store.New(h.DB).FavoriteHall(r.Context(), auth.UserID(r))
	if err == nil {
		out.HallID, out.VisitCount = &f.HallID, f.Visits
	} else if !errors.Is(err, pgx.ErrNoRows) {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, out)
}

// Correct is PUT /admin/dining/{id}/hours. Admins only.
func (h Handler) Correct(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Day      string     `json:"day"`
		IsClosed bool       `json:"is_closed"`
		OpensAt  *time.Time `json:"opens_at"`
		ClosesAt *time.Time `json:"closes_at"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	problem := ""
	switch _, err := time.Parse(time.DateOnly, in.Day); {
	case err != nil:
		problem = "That date didn't look right."
	case in.IsClosed:
		in.OpensAt, in.ClosesAt = nil, nil
	case in.OpensAt == nil || in.ClosesAt == nil:
		problem = "Add both an opening and a closing time."
	case in.OpensAt.In(arizona).Format(time.DateOnly) != in.Day:
		problem = "The opening time needs to be on that day."
	case !in.ClosesAt.After(*in.OpensAt) || in.ClosesAt.Sub(*in.OpensAt) > 24*time.Hour:
		problem = "The closing time needs to be after the opening time."
	}
	if problem != "" {
		httpx.Error(w, http.StatusBadRequest, "bad_hours", problem)
		return
	}
	id, changed := chi.URLParam(r, "id"), int64(0)
	if uuid.Validate(id) == nil {
		var err error
		changed, err = store.New(h.DB).CorrectHours(r.Context(), store.CorrectHoursParams{
			HallID: id, Day: in.Day, OpensAt: in.OpensAt, ClosesAt: in.ClosesAt,
		})
		if err != nil {
			httpx.Internal(w, r, err)
			return
		}
	}
	if changed == 0 {
		httpx.Error(w, http.StatusNotFound, "not_found", "I couldn't find that dining hall.")
		return
	}
	httpx.JSON(w, http.StatusOK, struct{}{})
}
