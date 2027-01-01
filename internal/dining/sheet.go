package dining

import (
	"context"
	"errors"
	"fmt"
	"html"
	"io"
	"log/slog"
	"net/http"
	"net/url"
	"regexp"
	"slices"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/asmipulgam/ForkCast/internal/store"
)

// ASU's own page links to a PDF of the current hours. The PDF is made for
// people, and a program can match a time to the wrong hall, so a person copies
// the hours into seed/dining_hours.sql. This check says when that's needed.
//
// Don't switch to asu.mydininghub.com: its terms forbid republishing its hours.
const hoursPage = "https://sundevilhospitality.asu.edu/hours-locations/tempe"

var sheetLink = regexp.MustCompile(`(?i)href="([^"]*hours[^"]*\.pdf)"`)

// Checker looks once a night for an hours sheet we haven't copied yet.
type Checker struct {
	DB     *pgxpool.Pool
	Client *http.Client
}

// Run returns when ctx ends.
func (c Checker) Run(ctx context.Context) {
	tick := time.NewTicker(10 * time.Minute)
	defer tick.Stop()
	for {
		c.runDaily(ctx, time.Now())
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
	}
}

// runDaily checks once a day, after 3:00 in Arizona.
func (c Checker) runDaily(ctx context.Context, now time.Time) {
	now = now.In(arizona)
	if now.Hour() < 3 {
		return
	}
	n, err := store.New(c.DB).ClaimDailyJob(ctx, store.ClaimDailyJobParams{Name: "dining-hours", Day: now.Format(time.DateOnly)})
	if err != nil {
		slog.Error("dining hours check failed", "err", err)
		return
	}
	if n == 0 {
		return // Already done today.
	}
	fresh, err := c.NewSheets(ctx)
	switch {
	case err != nil:
		slog.Error("dining hours check failed", "err", err)
	case len(fresh) > 0:
		slog.Warn("ASU published new dining hours: copy them into seed/dining_hours.sql", "sheets", fresh)
	default:
		slog.Info("dining hours check done, nothing new")
	}
}

// NewSheets lists the linked hours sheets that no schedule came from.
func (c Checker) NewSheets(ctx context.Context) ([]string, error) {
	ctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, hoursPage, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "dining-hours-check/1.0 (once a night)")
	res, err := c.Client.Do(req)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("the hours page answered %d", res.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(res.Body, 2<<20))
	if err != nil {
		return nil, err
	}
	links := sheetLink.FindAllSubmatch(body, -1)
	if len(links) == 0 {
		return nil, errors.New("no hours sheet on the page, so its layout may have changed")
	}
	base, err := url.Parse(hoursPage)
	if err != nil {
		return nil, err
	}
	var fresh []string
	for _, l := range links {
		u, err := base.Parse(html.UnescapeString(string(l[1])))
		if err != nil {
			return nil, err
		}
		known, err := store.New(c.DB).HasHoursSource(ctx, u.String())
		if err != nil {
			return nil, err
		}
		if !known && !slices.Contains(fresh, u.String()) {
			fresh = append(fresh, u.String())
		}
	}
	return fresh, nil
}
