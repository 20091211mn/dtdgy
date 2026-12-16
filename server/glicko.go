package main

import "math"

// Glicko-2 (Glickman). Ratings are stored on the familiar scale, new players start at 1200.
type Rating struct {
	R     float64 `json:"r"`
	RD    float64 `json:"rd"`
	Vol   float64 `json:"vol"`
	Games int     `json:"games"`
}

func NewRating() *Rating { return &Rating{R: 1200, RD: 350, Vol: 0.06} }

// Like chess.com: the first 5 games move the rating a lot; afterwards RD is capped
// so a win between equal players is worth about +11.
const provisionalGames = 5
const settledRD = 65

func (r *Rating) Provisional() bool { return r.Games < provisionalGames }

const (
	gScale = 173.7178
	gTau   = 0.5
)

func gf(phi float64) float64 { return 1 / math.Sqrt(1+3*phi*phi/(math.Pi*math.Pi)) }

// Update returns the new rating after one game vs opp; score 1, 0.5 or 0.
func (r *Rating) Update(opp *Rating, score float64) *Rating {
	mu := (r.R - 1500) / gScale
	phi := r.RD / gScale
	muJ := (opp.R - 1500) / gScale
	phiJ := opp.RD / gScale
	g := gf(phiJ)
	e := 1 / (1 + math.Exp(-g*(mu-muJ)))
	v := 1 / (g * g * e * (1 - e))
	delta := v * g * (score - e)

	a := math.Log(r.Vol * r.Vol)
	f := func(x float64) float64 {
		ex := math.Exp(x)
		return ex*(delta*delta-phi*phi-v-ex)/(2*math.Pow(phi*phi+v+ex, 2)) - (x-a)/(gTau*gTau)
	}
	A := a
	var Bv float64
	if delta*delta > phi*phi+v {
		Bv = math.Log(delta*delta - phi*phi - v)
	} else {
		k := 1.0
		for f(a-k*gTau) < 0 {
			k++
		}
		Bv = a - k*gTau
	}
	fA, fB := f(A), f(Bv)
	for i := 0; math.Abs(Bv-A) > 1e-6 && i < 100; i++ {
		C := A + (A-Bv)*fA/(fB-fA)
		fC := f(C)
		if fC*fB <= 0 {
			A, fA = Bv, fB
		} else {
			fA /= 2
		}
		Bv, fB = C, fC
	}
	sigma := math.Exp(A / 2)
	phiStar := math.Sqrt(phi*phi + sigma*sigma)
	phiN := 1 / math.Sqrt(1/(phiStar*phiStar)+1/v)
	muN := mu + phiN*phiN*g*(score-e)
	rd := phiN * gScale
	if rd < 45 {
		rd = 45
	}
	if rd > 350 {
		rd = 350
	}
	games := r.Games + 1
	if games >= provisionalGames && rd > settledRD {
		rd = settledRD
	}
	return &Rating{R: muN*gScale + 1500, RD: rd, Vol: sigma, Games: games}
}
