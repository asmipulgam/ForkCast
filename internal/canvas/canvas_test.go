package canvas

import (
	"bytes"
	"testing"
)

func TestCleanFeed(t *testing.T) {
	const good = "https://canvas.asu.edu/feeds/calendars/user_AbC123.ics"
	for raw, want := range map[string]string{
		good:               good,
		"  " + good + "\n": good,
		"https://CANVAS.asu.edu/feeds/calendars/user_AbC123.ics":      good,
		"https://asu.instructure.com/feeds/calendars/user_AbC123.ics": "https://asu.instructure.com/feeds/calendars/user_AbC123.ics",

		"": "",
		"http://canvas.asu.edu/feeds/calendars/user_AbC123.ics":              "",
		"https://localhost/feeds/calendars/user_AbC123.ics":                  "",
		"https://169.254.169.254/feeds/calendars/user_AbC123.ics":            "",
		"https://canvas.asu.edu.evil.example/feeds/calendars/user_A.ics":     "",
		"https://canvas.asu.edu@evil.example/feeds/calendars/user_A.ics":     "",
		"https://me:pw@canvas.asu.edu/feeds/calendars/user_A.ics":            "",
		"https://canvas.asu.edu:8443/feeds/calendars/user_A.ics":             "",
		"https://canvas.asu.edu/feeds/calendars/../../login.ics":             "",
		"https://canvas.asu.edu/feeds/calendars/%2e%2e%2flogin.ics":          "",
		"https://canvas.asu.edu/feeds/calendars/user_A.ics?next=http://evil": "",
		"https://canvas.asu.edu/courses/1":                                   "",
	} {
		if got, ok := CleanFeed(raw); got != want || ok != (want != "") {
			t.Errorf("CleanFeed(%q) = %q, %v", raw, got, ok)
		}
	}
}

func TestBox(t *testing.T) {
	box, err := NewBox(bytes.Repeat([]byte("k"), 32))
	if err != nil {
		t.Fatal(err)
	}
	other, err := NewBox(bytes.Repeat([]byte("x"), 32))
	if err != nil {
		t.Fatal(err)
	}
	sealed := box.Seal("me", "secret link")
	if got, err := box.Open("me", sealed); err != nil || got != "secret link" {
		t.Errorf("got %q, err %v", got, err)
	}
	if bytes.Contains(sealed, []byte("secret")) || bytes.Equal(sealed, box.Seal("me", "secret link")) {
		t.Error("the link is readable, or two seals look the same")
	}
	if _, err := box.Open("someone else", sealed); err == nil {
		t.Error("opened for another student")
	}
	if _, err := other.Open("me", sealed); err == nil {
		t.Error("opened with the wrong key")
	}
	sealed[len(sealed)-1] ^= 1
	if _, err := box.Open("me", sealed); err == nil {
		t.Error("opened after being changed")
	}
	if _, err := NewBox([]byte("short")); err == nil {
		t.Error("accepted a short key")
	}
}
