// Package schedule serves buildings and the student's weekly classes.
package schedule

import (
	"errors"
	"net/http"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/store"
)

type Handler struct{ DB *pgxpool.Pool }

type building struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

type class struct {
	ID           string   `json:"id"`
	CourseName   string   `json:"course_name"`
	BuildingName string   `json:"building_name"`
	RRule        string   `json:"rrule"`
	StartTime    string   `json:"start_time"`
	EndTime      string   `json:"end_time"`
	SkippedDates []string `json:"skipped_dates"`
}

// Buildings is GET /buildings.
func (h Handler) Buildings(w http.ResponseWriter, r *http.Request) {
	rows, err := store.New(h.DB).ListBuildings(r.Context())
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	out := make([]building, len(rows))
	for i, b := range rows {
		out[i] = building{b.ID, b.Name}
	}
	httpx.JSON(w, http.StatusOK, out)
}

// List is GET /classes.
func (h Handler) List(w http.ResponseWriter, r *http.Request) {
	rows, err := store.New(h.DB).ListClasses(r.Context(), auth.UserID(r))
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	out := make([]class, len(rows))
	for i, c := range rows {
		out[i] = class{c.ID, c.CourseName, c.BuildingName, c.Rrule, c.StartTime, c.EndTime, c.SkippedDates}
	}
	httpx.JSON(w, http.StatusOK, out)
}

var (
	// The app only makes weekly rules, such as FREQ=WEEKLY;BYDAY=MO,WE,FR.
	weekly   = regexp.MustCompile(`^FREQ=WEEKLY;BYDAY=(MO|TU|WE|TH|FR|SA|SU)(,(MO|TU|WE|TH|FR|SA|SU)){0,6}$`)
	wallTime = regexp.MustCompile(`^([01][0-9]|2[0-3]):[0-5][0-9]$`)
)

// Create is POST /classes.
func (h Handler) Create(w http.ResponseWriter, r *http.Request) {
	var in struct {
		CourseName string `json:"course_name"`
		BuildingID string `json:"building_id"`
		RRule      string `json:"rrule"`
		StartTime  string `json:"start_time"`
		EndTime    string `json:"end_time"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	in.CourseName = strings.TrimSpace(in.CourseName)
	problem := ""
	switch {
	case in.CourseName == "":
		problem = "Add the course name."
	case utf8.RuneCountInString(in.CourseName) > 100:
		problem = "That course name is too long."
	case uuid.Validate(in.BuildingID) != nil:
		problem = "Pick a building."
	case !weekly.MatchString(in.RRule):
		problem = "Pick at least one day."
	case !wallTime.MatchString(in.StartTime) || !wallTime.MatchString(in.EndTime):
		problem = "Class times need to look like 09:00."
	case in.EndTime <= in.StartTime:
		problem = "The end needs to be after the start."
	}
	if problem != "" {
		httpx.Error(w, http.StatusBadRequest, "bad_class", problem)
		return
	}
	c, err := store.New(h.DB).CreateClass(r.Context(), store.CreateClassParams{
		UserID: auth.UserID(r), BuildingID: in.BuildingID, CourseName: in.CourseName,
		Rrule: in.RRule, StartTime: in.StartTime, EndTime: in.EndTime,
	})
	if errors.Is(err, pgx.ErrNoRows) {
		httpx.Error(w, http.StatusBadRequest, "bad_class", "I don't know that building.")
		return
	}
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusCreated, class{
		c.ID, in.CourseName, c.BuildingName, in.RRule, in.StartTime, in.EndTime, []string{},
	})
}

// Delete is DELETE /classes/{id}.
func (h Handler) Delete(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if uuid.Validate(id) != nil {
		notFound(w)
		return
	}
	n, err := store.New(h.DB).DeleteClass(r.Context(), store.DeleteClassParams{ID: id, UserID: auth.UserID(r)})
	finish(w, r, n, err)
}

// Skip is POST /classes/{id}/skip. It hides the class on one date.
func (h Handler) Skip(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Date string `json:"date"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	if _, err := time.Parse(time.DateOnly, in.Date); err != nil {
		httpx.Error(w, http.StatusBadRequest, "bad_date", "That date didn't look right.")
		return
	}
	id := chi.URLParam(r, "id")
	if uuid.Validate(id) != nil {
		notFound(w)
		return
	}
	n, err := store.New(h.DB).SkipClass(r.Context(), store.SkipClassParams{ID: id, UserID: auth.UserID(r), Day: in.Date})
	finish(w, r, n, err)
}

// finish answers a change to one class. No row changed means the class doesn't
// exist or belongs to someone else, and we don't say which.
func finish(w http.ResponseWriter, r *http.Request, changed int64, err error) {
	switch {
	case err != nil:
		httpx.Internal(w, r, err)
	case changed == 0:
		notFound(w)
	default:
		httpx.JSON(w, http.StatusOK, struct{}{})
	}
}

func notFound(w http.ResponseWriter) {
	httpx.Error(w, http.StatusNotFound, "not_found", "I couldn't find that class.")
}

// Activities is GET /activities. Activities come in version 2, but the app's
// Plan screen needs an answer before it shows any classes.
func (h Handler) Activities(w http.ResponseWriter, _ *http.Request) {
	httpx.JSON(w, http.StatusOK, []struct{}{})
}
