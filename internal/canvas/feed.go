package canvas

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	ics "github.com/arran4/golang-ical"
)

// ErrRefused means Canvas answered, but the link doesn't work any more.
var ErrRefused = errors.New("canvas refused the link")

const maxFeed = 5 << 20 // 5 MB

// Arizona stays on UTC-7 all year.
var arizona = time.FixedZone("Arizona", -7*60*60)

type assignment struct {
	uid, course, title string
	due                time.Time
}

// NewClient returns a client that only follows redirects to other Canvas feeds.
func NewClient() *http.Client {
	return &http.Client{
		Timeout: 15 * time.Second,
		CheckRedirect: func(r *http.Request, via []*http.Request) error {
			if _, ok := CleanFeed(r.URL.String()); !ok || len(via) > 3 {
				return errors.New("canvas redirected somewhere unexpected")
			}
			return nil
		},
	}
}

// download reads every assignment in a feed.
func download(ctx context.Context, c *http.Client, link string) ([]assignment, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, link, nil)
	if err != nil {
		return nil, errors.New("bad feed link")
	}
	res, err := c.Do(req)
	if err != nil {
		// url.Error prints the whole link, which must stay out of the logs.
		if e, ok := errors.AsType[*url.Error](err); ok {
			err = e.Err
		}
		return nil, err
	}
	defer res.Body.Close()
	switch res.StatusCode {
	case http.StatusOK:
	case http.StatusUnauthorized, http.StatusNotFound, http.StatusGone:
		return nil, ErrRefused
	default:
		return nil, fmt.Errorf("canvas answered %d", res.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(res.Body, maxFeed+1))
	if err != nil {
		return nil, err
	}
	if len(body) > maxFeed {
		return nil, errors.New("the feed is too big")
	}
	return parse(body)
}

func parse(body []byte) ([]assignment, error) {
	// Half a feed would make the missing half look deleted.
	body = bytes.TrimSpace(body)
	if !bytes.HasPrefix(body, []byte("BEGIN:VCALENDAR")) || !bytes.HasSuffix(body, []byte("END:VCALENDAR")) {
		return nil, errors.New("canvas didn't send a whole calendar")
	}
	// Postgres can't store broken text or zero bytes.
	body = bytes.ReplaceAll(bytes.ToValidUTF8(body, nil), []byte{0}, nil)
	cal, err := ics.ParseCalendar(bytes.NewReader(body))
	if err != nil {
		return nil, errors.New("couldn't read the calendar")
	}
	var out []assignment
	seen := map[string]bool{}
	for _, e := range cal.Events() {
		uid := e.Id()
		// Feeds also hold class meetings and other events, which aren't due.
		if !strings.HasPrefix(uid, "event-assignment-") || seen[uid] {
			continue
		}
		due, ok := dueAt(e)
		summary := e.GetProperty(ics.ComponentPropertySummary)
		if !ok || summary == nil {
			continue
		}
		seen[uid] = true
		title, course := splitSummary(summary.Value)
		out = append(out, assignment{uid, course, title, due})
	}
	return out, nil
}

// dueAt reads the due time. Canvas sends only a date for work due at 11:59 PM.
func dueAt(e *ics.VEvent) (time.Time, bool) {
	p := e.GetProperty(ics.ComponentPropertyDtStart)
	if p == nil {
		return time.Time{}, false
	}
	if day, err := time.ParseInLocation("20060102", p.Value, arizona); err == nil {
		return day.Add(23*time.Hour + 59*time.Minute), true
	}
	t, err := e.GetStartAt()
	return t, err == nil
}

// splitSummary turns "Essay 2 [ENG 101]" into "Essay 2" and "ENG 101".
func splitSummary(s string) (title, course string) {
	s = strings.TrimSpace(s)
	if i := strings.LastIndex(s, " ["); i > 0 && strings.HasSuffix(s, "]") {
		return strings.TrimSpace(s[:i]), s[i+2 : len(s)-1]
	}
	return s, ""
}
