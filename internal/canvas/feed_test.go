package canvas

import (
	"context"
	"errors"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"
)

// answer stands in for Canvas.
type answer func(*http.Request) (*http.Response, error)

func (f answer) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

const sample = `BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:event-assignment-1
DTSTART:20270115T190000Z
SUMMARY:Essay 2\, final draft [ENG 101]
END:VEVENT
BEGIN:VEVENT
UID:event-assignment-2
DTSTART;VALUE=DATE:20270116
SUMMARY:Lab [part 1] [CSE 340]
END:VEVENT
BEGIN:VEVENT
UID:event-assignment-2
DTSTART;VALUE=DATE:20270116
SUMMARY:The same one again [CSE 340]
END:VEVENT
BEGIN:VEVENT
UID:event-assignment-3
SUMMARY:No due date [CSE 340]
END:VEVENT
BEGIN:VEVENT
UID:event-calendar-event-4
DTSTART:20270115T190000Z
SUMMARY:Office hours [CSE 340]
END:VEVENT
END:VCALENDAR
`

func TestParse(t *testing.T) {
	got, err := parse([]byte(strings.ReplaceAll(sample, "\n", "\r\n")))
	if err != nil || len(got) != 2 {
		t.Fatalf("got %+v, err %v", got, err)
	}
	if a := got[0]; a.title != "Essay 2, final draft" || a.course != "ENG 101" || !a.due.Equal(time.Date(2027, 1, 15, 19, 0, 0, 0, time.UTC)) {
		t.Errorf("timed assignment: %+v", a)
	}
	// 11:59 PM in Arizona is 06:59 UTC the next day.
	if a := got[1]; a.title != "Lab [part 1]" || a.course != "CSE 340" || !a.due.Equal(time.Date(2027, 1, 17, 6, 59, 0, 0, time.UTC)) {
		t.Errorf("date-only assignment: %+v", a)
	}
	for _, bad := range []string{"", "<html>Sign in</html>", sample[:len(sample)/2]} {
		if _, err := parse([]byte(bad)); err == nil {
			t.Errorf("accepted %.20q", bad)
		}
	}
}

func TestDownloadProblems(t *testing.T) {
	const link = "https://canvas.asu.edu/feeds/calendars/user_SECRET.ics"
	reply := func(status int, header http.Header, body string) answer {
		return func(r *http.Request) (*http.Response, error) {
			return &http.Response{StatusCode: status, Header: header, Body: io.NopCloser(strings.NewReader(body)), Request: r}, nil
		}
	}
	for name, tc := range map[string]struct {
		canvas  answer
		refused bool
	}{
		"gone":               {reply(404, nil, ""), true},
		"broken":             {reply(500, nil, ""), false},
		"too big":            {reply(200, nil, strings.Repeat("x", maxFeed+1)), false},
		"redirect elsewhere": {reply(302, http.Header{"Location": {"http://169.254.169.254/"}}, ""), false},
		"no connection":      {func(*http.Request) (*http.Response, error) { return nil, errors.New("no route") }, false},
	} {
		t.Run(name, func(t *testing.T) {
			calls := 0
			c := NewClient()
			c.Transport = answer(func(r *http.Request) (*http.Response, error) { calls++; return tc.canvas(r) })
			_, err := download(context.Background(), c, link)
			if err == nil || errors.Is(err, ErrRefused) != tc.refused || calls != 1 {
				t.Fatalf("err %v after %d calls", err, calls)
			}
			if strings.Contains(err.Error(), "SECRET") {
				t.Errorf("the error shows the link: %v", err)
			}
		})
	}
}
