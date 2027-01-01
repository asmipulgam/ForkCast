// Package profile serves the signed-in student's own settings and interests.
package profile

import (
	"errors"
	"net/http"
	"regexp"
	"slices"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/canvas"
	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/store"
)

type Handler struct {
	DB     *pgxpool.Pool
	Canvas *canvas.Syncer
}
type nudges struct {
	Briefing  bool `json:"briefing"`
	Deadlines bool `json:"deadlines"`
	Travel    bool `json:"travel"`
	Dining    bool `json:"dining"`
	Events    bool `json:"events"`
}

type me struct {
	ID              string `json:"id"`
	Name            string `json:"name"`
	Role            string `json:"role"`
	LocationOptIn   bool   `json:"location_opt_in"`
	HasBike         bool   `json:"has_bike"`
	QuietStart      string `json:"quiet_start"`
	QuietEnd        string `json:"quiet_end"`
	CanvasConnected bool   `json:"canvas_connected"`
	SetupComplete   bool   `json:"setup_complete"`
	Nudges          nudges `json:"nudges"`
}

// respond sends the /me shape. No row means the account was deleted while an
// access token was still valid.
func respond(w http.ResponseWriter, r *http.Request, u store.User, err error) {
	if errors.Is(err, pgx.ErrNoRows) {
		httpx.Unauthorized(w)
		return
	}
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, me{
		ID: u.ID, Name: u.Name, Role: u.Role,
		LocationOptIn: u.LocationOptIn, HasBike: u.HasBike,
		QuietStart: u.QuietStart, QuietEnd: u.QuietEnd,
		CanvasConnected: u.CanvasFeed != nil,
		SetupComplete:   u.SetupComplete,
		Nudges:          nudges{u.NudgeBriefing, u.NudgeDeadlines, u.NudgeTravel, u.NudgeDining, u.NudgeEvents},
	})
}

// Get is GET /me.
func (h Handler) Get(w http.ResponseWriter, r *http.Request) {
	u, err := store.New(h.DB).GetUser(r.Context(), auth.UserID(r))
	respond(w, r, u, err)
}

var wallTime = regexp.MustCompile(`^([01][0-9]|2[0-3]):[0-5][0-9]$`)

// Update is PATCH /me/settings. Pointers tell "not sent" apart from "false".
func (h Handler) Update(w http.ResponseWriter, r *http.Request) {
	var in struct {
		LocationOptIn *bool   `json:"location_opt_in"`
		HasBike       *bool   `json:"has_bike"`
		SetupComplete *bool   `json:"setup_complete"`
		QuietStart    *string `json:"quiet_start"`
		QuietEnd      *string `json:"quiet_end"`
		Nudges        struct {
			Briefing  *bool `json:"briefing"`
			Deadlines *bool `json:"deadlines"`
			Travel    *bool `json:"travel"`
			Dining    *bool `json:"dining"`
			Events    *bool `json:"events"`
		} `json:"nudges"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	for _, t := range []*string{in.QuietStart, in.QuietEnd} {
		if t != nil && !wallTime.MatchString(*t) {
			httpx.Error(w, http.StatusBadRequest, "bad_time", "Quiet hours need a time like 22:00.")
			return
		}
	}
	u, err := store.New(h.DB).UpdateSettings(r.Context(), store.UpdateSettingsParams{
		ID:            auth.UserID(r),
		LocationOptIn: in.LocationOptIn, HasBike: in.HasBike, SetupComplete: in.SetupComplete,
		QuietStart: in.QuietStart, QuietEnd: in.QuietEnd,
		NudgeBriefing: in.Nudges.Briefing, NudgeDeadlines: in.Nudges.Deadlines,
		NudgeTravel: in.Nudges.Travel, NudgeDining: in.Nudges.Dining, NudgeEvents: in.Nudges.Events,
	})
	respond(w, r, u, err)
}

// Delete is DELETE /me. The database cascades to every personal row.
func (h Handler) Delete(w http.ResponseWriter, r *http.Request) {
	if _, err := store.New(h.DB).DeleteUser(r.Context(), auth.UserID(r)); err != nil {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, struct{}{})
}

// GetInterests is GET /me/interests.
func (h Handler) GetInterests(w http.ResponseWriter, r *http.Request) {
	names, err := store.New(h.DB).ListUserInterests(r.Context(), auth.UserID(r))
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, names)
}

// PutInterests is PUT /me/interests. It replaces the whole list.
func (h Handler) PutInterests(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Interests []string `json:"interests"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	slices.Sort(in.Interests)
	names := slices.Compact(in.Interests)
	if names == nil {
		names = []string{} // A nil slice would reach SQL as NULL.
	}
	ctx, id := r.Context(), auth.UserID(r)
	tx, err := h.DB.Begin(ctx)
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	defer tx.Rollback(ctx)
	q := store.New(tx)

	if _, err := q.GetUser(ctx, id); err != nil {
		respond(w, r, store.User{}, err)
		return
	}
	known, err := q.CountInterests(ctx, names)
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	if known != int64(len(names)) {
		httpx.Error(w, http.StatusBadRequest, "unknown_interest", "I don't know one of those interests.")
		return
	}
	// Keeping rows that stay selected also keeps their learned score.
	if err := q.RemoveOtherInterests(ctx, store.RemoveOtherInterestsParams{UserID: id, Names: names}); err != nil {
		httpx.Internal(w, r, err)
		return
	}
	if err := q.AddInterests(ctx, store.AddInterestsParams{UserID: id, Names: names}); err != nil {
		httpx.Internal(w, r, err)
		return
	}
	if err := tx.Commit(ctx); err != nil {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, names)
}
