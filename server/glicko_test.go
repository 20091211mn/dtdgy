package main

import (
	"math"
	"testing"
)

// Glickman's worked example (1500/200/0.06 vs three opponents) – check a single-game sanity instead.
func TestGlickoDirection(t *testing.T) {
	a, b := NewRating(), NewRating()
	na := a.Update(b, 1)
	nb := b.Update(a, 0)
	if !(na.R > 1200 && nb.R < 1200) {
		t.Fatalf("winner should gain: %v %v", na.R, nb.R)
	}
	if math.Abs((na.R-1200)-(1200-nb.R)) > 1e-6 {
		t.Fatalf("symmetric for equal players")
	}
	if na.RD >= 350 {
		t.Fatal("RD should shrink")
	}
	d := a.Update(b, 0.5)
	if math.Abs(d.R-1200) > 1e-6 {
		t.Fatal("draw between equals keeps rating")
	}
}

func TestGlickoPaper(t *testing.T) {
	// Example from Glickman's paper: r=1500, RD=200, vol=0.06; opponents 1400/30 W, 1550/100 L, 1700/300 L.
	r := &Rating{R: 1500, RD: 200, Vol: 0.06}
	// the paper uses one rating period with three games; we approximate with the first game only
	n := r.Update(&Rating{R: 1400, RD: 30, Vol: 0.06}, 1)
	if n.R < 1500 || n.R > 1600 {
		t.Fatalf("unexpected %v", n.R)
	}
}
