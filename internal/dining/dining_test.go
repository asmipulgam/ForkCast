package dining

import "testing"

func TestDistances(t *testing.T) {
	barrett, manzanita := point{33.4157, -111.9274}, point{33.4225, -111.9301}
	if d := meters(barrett, manzanita); d < 750 || d > 850 {
		t.Errorf("Barrett to Manzanita is %.0f m", d)
	}
	if m := walkMinutes(barrett, &manzanita); m == nil || *m < 11 || *m > 15 {
		t.Errorf("walk takes %v minutes", m)
	}
	if m := walkMinutes(barrett, &barrett); m == nil || *m != 1 {
		t.Errorf("standing there takes %v minutes", m)
	}
	if walkMinutes(point{33.45, -112.07}, &barrett) != nil || walkMinutes(barrett, nil) != nil {
		t.Error("gave a walking time from off campus, or to nowhere")
	}
}
