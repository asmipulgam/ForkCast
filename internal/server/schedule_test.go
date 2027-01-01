package server_test

import (
	"slices"
	"strings"
	"testing"
)

type classJSON struct {
	ID           string
	CourseName   string   `json:"course_name"`
	BuildingName string   `json:"building_name"`
	SkippedDates []string `json:"skipped_dates"`
}

func (a api) buildingID(access, name string) string {
	a.t.Helper()
	var all []struct{ ID, Name string }
	a.call("GET", "/buildings", access, "", 200, &all)
	if len(all) != 7 {
		a.t.Fatalf("got %d buildings, want 7", len(all))
	}
	for _, b := range all {
		if b.Name == name {
			return b.ID
		}
	}
	a.t.Fatalf("no building called %s", name)
	return ""
}

func (a api) classes(access string) (out []classJSON) {
	a.t.Helper()
	a.call("GET", "/classes", access, "", 200, &out)
	if out == nil {
		a.t.Fatal("classes should be a list, even when empty")
	}
	return out
}

const goodClass = `{"course_name":" CSE 340 ","building_id":"BUILDING","rrule":"FREQ=WEEKLY;BYDAY=MO,WE","start_time":"11:00","end_time":"12:15"}`

func TestClasses(t *testing.T) {
	a := newAPI(t, nil)
	mine, theirs := a.signIn(t.Name()+"-a").Access, a.signIn(t.Name()+"-b").Access
	body := strings.Replace(goodClass, "BUILDING", a.buildingID(mine, "Coor Hall"), 1)

	var c classJSON
	a.call("POST", "/classes", mine, body, 201, &c)
	got := a.classes(mine)
	if len(got) != 1 || got[0].ID != c.ID || got[0].CourseName != "CSE 340" || got[0].BuildingName != "Coor Hall" || got[0].SkippedDates == nil {
		t.Fatalf("class not saved as sent: %+v", got)
	}

	// Another student can't see, skip or remove it.
	if n := len(a.classes(theirs)); n != 0 {
		t.Errorf("another student sees %d classes", n)
	}
	a.call("POST", "/classes/"+c.ID+"/skip", theirs, `{"date":"2027-01-11"}`, 404, nil)
	a.call("DELETE", "/classes/"+c.ID, theirs, "", 404, nil)

	for _, day := range []string{"2027-01-13", "2027-01-11", "2027-01-11"} {
		a.call("POST", "/classes/"+c.ID+"/skip", mine, `{"date":"`+day+`"}`, 200, nil)
	}
	if got := a.classes(mine)[0].SkippedDates; !slices.Equal(got, []string{"2027-01-11", "2027-01-13"}) {
		t.Errorf("skipped %v", got)
	}
	a.call("POST", "/classes/"+c.ID+"/skip", mine, `{"date":"2027-02-30"}`, 400, nil)

	a.call("DELETE", "/classes/"+c.ID, mine, "", 200, nil)
	a.call("DELETE", "/classes/"+c.ID, mine, "", 404, nil)
	a.call("DELETE", "/classes/not-an-id", mine, "", 404, nil)
	if n := len(a.classes(mine)); n != 0 {
		t.Errorf("%d classes left", n)
	}
}

func TestBadClassesAreRefused(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name()).Access
	good := strings.Replace(goodClass, "BUILDING", a.buildingID(s, "Coor Hall"), 1)
	for name, change := range map[string][2]string{
		"no name":          {" CSE 340 ", "  "},
		"long name":        {" CSE 340 ", strings.Repeat("x", 101)},
		"no days":          {"BYDAY=MO,WE", "BYDAY="},
		"unknown day":      {"BYDAY=MO,WE", "BYDAY=XX"},
		"bad time":         {"11:00", "11am"},
		"end before start": {"12:15", "10:00"},
		"bad building":     {`"building_id":"`, `"building_id":"x`},
	} {
		t.Run(name, func(t *testing.T) {
			api{t, a.h}.call("POST", "/classes", s, strings.Replace(good, change[0], change[1], 1), 400, nil)
		})
	}
	unknown := strings.Replace(goodClass, "BUILDING", "00000000-0000-0000-0000-000000000000", 1)
	a.call("POST", "/classes", s, unknown, 400, nil)
	if n := len(a.classes(s)); n != 0 {
		t.Errorf("%d bad classes saved", n)
	}
}

func TestDeletingAccountRemovesClasses(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	var c classJSON
	a.call("POST", "/classes", s.Access, strings.Replace(goodClass, "BUILDING", a.buildingID(s.Access, "Coor Hall"), 1), 201, &c)
	a.call("POST", "/classes/"+c.ID+"/skip", s.Access, `{"date":"2027-01-11"}`, 200, nil)
	a.call("DELETE", "/me", s.Access, "", 200, nil)
	var left int
	err := db.QueryRow(t.Context(), `SELECT (SELECT count(*) FROM class_sessions WHERE id = $1)
		+ (SELECT count(*) FROM class_skips WHERE class_id = $1)`, c.ID).Scan(&left)
	if err != nil || left != 0 {
		t.Errorf("%d rows left, err %v", left, err)
	}
}
