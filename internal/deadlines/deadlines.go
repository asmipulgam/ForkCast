// Package deadlines serves the assignments that came from Canvas.
package deadlines

import (
	"net/http"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/store"
)

type Handler struct{ DB *pgxpool.Pool }

type deadline struct {
	ID         string     `json:"id"`
	CourseName string     `json:"course_name"`
	Title      string     `json:"title"`
	DueAt      time.Time  `json:"due_at"`
	Done       bool       `json:"done"`
	DoneAt     *time.Time `json:"done_at,omitempty"`
}

// List is GET /deadlines?days=7.
func (h Handler) List(w http.ResponseWriter, r *http.Request) {
	days := 7
	if s := r.URL.Query().Get("days"); s != "" {
		var err error
		if days, err = strconv.Atoi(s); err != nil || days < 1 || days > 60 {
			httpx.Error(w, http.StatusBadRequest, "bad_days", "Pick between 1 and 60 days.")
			return
		}
	}
	rows, err := store.New(h.DB).ListDeadlines(r.Context(), store.ListDeadlinesParams{UserID: auth.UserID(r), Days: int32(days)})
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	out := make([]deadline, len(rows))
	for i, d := range rows {
		out[i] = deadline{d.ID, d.CourseName, d.Title, d.DueAt.UTC(), d.DoneAt != nil, d.DoneAt}
	}
	httpx.JSON(w, http.StatusOK, out)
}

// Update is PATCH /deadlines/{id}. It marks one deadline done, or not done.
func (h Handler) Update(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Done *bool `json:"done"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	if in.Done == nil {
		httpx.Error(w, http.StatusBadRequest, "bad_request", "That request didn't look right.")
		return
	}
	id, changed := chi.URLParam(r, "id"), int64(0)
	if uuid.Validate(id) == nil {
		var err error
		changed, err = store.New(h.DB).SetDeadlineDone(r.Context(), store.SetDeadlineDoneParams{
			ID: id, UserID: auth.UserID(r), Done: *in.Done,
		})
		if err != nil {
			httpx.Internal(w, r, err)
			return
		}
	}
	if changed == 0 {
		httpx.Error(w, http.StatusNotFound, "not_found", "I couldn't find that deadline.")
		return
	}
	httpx.JSON(w, http.StatusOK, struct{}{})
}
