package main

import (
	"strings"
)

// Squares: a1=0 .. h8=63. Pieces: +1..+6 white P,N,B,R,Q,K ; negative = black.
const (
	P = 1
	N = 2
	B = 3
	R = 4
	Q = 5
	K = 6
)

const (
	cWK = 1
	cWQ = 2
	cBK = 4
	cBQ = 8
)

type Move struct {
	From, To, Promo int8 // Promo: 0 or N,B,R,Q (absolute piece type)
}

type Position struct {
	Sq     [64]int8
	Turn   int8 // 1 white, -1 black
	Castle uint8
	EP     int8 // en-passant target square or -1
	Half   int
	Full   int
}

func StartPosition() *Position {
	p, _ := ParseFEN("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
	return p
}

func ParseFEN(fen string) (*Position, bool) {
	f := strings.Fields(fen)
	if len(f) < 4 {
		return nil, false
	}
	p := &Position{EP: -1, Full: 1}
	rows := strings.Split(f[0], "/")
	if len(rows) != 8 {
		return nil, false
	}
	for i, row := range rows {
		rank := 7 - i
		file := 0
		for _, c := range row {
			if c >= '1' && c <= '8' {
				file += int(c - '0')
				continue
			}
			t := strings.IndexRune("pnbrqk", c|0x20)
			if t < 0 || file > 7 {
				return nil, false
			}
			v := int8(t + 1)
			if c < 'a' {
				p.Sq[rank*8+file] = v
			} else {
				p.Sq[rank*8+file] = -v
			}
			file++
		}
		if file != 8 {
			return nil, false
		}
	}
	if f[1] == "w" {
		p.Turn = 1
	} else {
		p.Turn = -1
	}
	for _, c := range f[2] {
		switch c {
		case 'K':
			p.Castle |= cWK
		case 'Q':
			p.Castle |= cWQ
		case 'k':
			p.Castle |= cBK
		case 'q':
			p.Castle |= cBQ
		}
	}
	if f[3] != "-" && len(f[3]) == 2 {
		p.EP = int8(int(f[3][1]-'1')*8 + int(f[3][0]-'a'))
	}
	return p, true
}

func abs8(x int8) int8 {
	if x < 0 {
		return -x
	}
	return x
}

var knightD = [8][2]int{{1, 2}, {2, 1}, {2, -1}, {1, -2}, {-1, -2}, {-2, -1}, {-2, 1}, {-1, 2}}
var kingD = [8][2]int{{1, 0}, {1, 1}, {0, 1}, {-1, 1}, {-1, 0}, {-1, -1}, {0, -1}, {1, -1}}
var bishD = [4][2]int{{1, 1}, {-1, 1}, {-1, -1}, {1, -1}}
var rookD = [4][2]int{{1, 0}, {0, 1}, {-1, 0}, {0, -1}}

func onBoard(f, r int) bool { return f >= 0 && f < 8 && r >= 0 && r < 8 }

// Attacked reports whether square s is attacked by pieces of color by (1/-1).
func (p *Position) Attacked(s int, by int8) bool {
	f, r := s&7, s>>3
	// pawns
	pr := r - int(by) // rank a pawn of color `by` would stand on to attack s
	for _, df := range []int{-1, 1} {
		if onBoard(f+df, pr) && p.Sq[pr*8+f+df] == by*P {
			return true
		}
	}
	for _, d := range knightD {
		if onBoard(f+d[0], r+d[1]) && p.Sq[(r+d[1])*8+f+d[0]] == by*N {
			return true
		}
	}
	for _, d := range kingD {
		if onBoard(f+d[0], r+d[1]) && p.Sq[(r+d[1])*8+f+d[0]] == by*K {
			return true
		}
	}
	for _, d := range bishD {
		for x, y := f+d[0], r+d[1]; onBoard(x, y); x, y = x+d[0], y+d[1] {
			v := p.Sq[y*8+x]
			if v != 0 {
				if v == by*B || v == by*Q {
					return true
				}
				break
			}
		}
	}
	for _, d := range rookD {
		for x, y := f+d[0], r+d[1]; onBoard(x, y); x, y = x+d[0], y+d[1] {
			v := p.Sq[y*8+x]
			if v != 0 {
				if v == by*R || v == by*Q {
					return true
				}
				break
			}
		}
	}
	return false
}

func (p *Position) kingSq(c int8) int {
	for i, v := range p.Sq {
		if v == c*K {
			return i
		}
	}
	return -1
}

func (p *Position) InCheck(c int8) bool {
	k := p.kingSq(c)
	return k >= 0 && p.Attacked(k, -c)
}

func (p *Position) pseudo() []Move {
	var ms []Move
	us := p.Turn
	add := func(f, t int, promo int8) { ms = append(ms, Move{int8(f), int8(t), promo}) }
	for s := 0; s < 64; s++ {
		v := p.Sq[s]
		if v == 0 || (v > 0) != (us > 0) {
			continue
		}
		f, r := s&7, s>>3
		switch abs8(v) {
		case P:
			dir := int(us)
			start, last := 1, 7
			if us < 0 {
				start, last = 6, 0
			}
			nr := r + dir
			if nr >= 0 && nr < 8 {
				if p.Sq[nr*8+f] == 0 {
					if nr == last {
						for _, pt := range []int8{Q, R, B, N} {
							add(s, nr*8+f, pt)
						}
					} else {
						add(s, nr*8+f, 0)
						if r == start && p.Sq[(r+2*dir)*8+f] == 0 {
							add(s, (r+2*dir)*8+f, 0)
						}
					}
				}
				for _, df := range []int{-1, 1} {
					if !onBoard(f+df, nr) {
						continue
					}
					t := nr*8 + f + df
					if (p.Sq[t] != 0 && (p.Sq[t] > 0) != (us > 0)) || int8(t) == p.EP {
						if nr == last {
							for _, pt := range []int8{Q, R, B, N} {
								add(s, t, pt)
							}
						} else {
							add(s, t, 0)
						}
					}
				}
			}
		case N, K:
			d := knightD[:]
			if abs8(v) == K {
				d = kingD[:]
			}
			for _, o := range d {
				x, y := f+o[0], r+o[1]
				if !onBoard(x, y) {
					continue
				}
				t := p.Sq[y*8+x]
				if t == 0 || (t > 0) != (us > 0) {
					add(s, y*8+x, 0)
				}
			}
			if abs8(v) == K {
				p.castles(s, &ms)
			}
		default:
			var dirs [][2]int
			if abs8(v) != R {
				dirs = append(dirs, bishD[:]...)
			}
			if abs8(v) != B {
				dirs = append(dirs, rookD[:]...)
			}
			for _, o := range dirs {
				for x, y := f+o[0], r+o[1]; onBoard(x, y); x, y = x+o[0], y+o[1] {
					t := p.Sq[y*8+x]
					if t == 0 {
						add(s, y*8+x, 0)
						continue
					}
					if (t > 0) != (us > 0) {
						add(s, y*8+x, 0)
					}
					break
				}
			}
		}
	}
	return ms
}

func (p *Position) castles(s int, ms *[]Move) {
	us := p.Turn
	home := 0
	ks, qs := uint8(cWK), uint8(cWQ)
	if us < 0 {
		home = 56
		ks, qs = cBK, cBQ
	}
	if s != home+4 || p.InCheck(us) {
		return
	}
	if p.Castle&ks != 0 && p.Sq[home+5] == 0 && p.Sq[home+6] == 0 && p.Sq[home+7] == us*R &&
		!p.Attacked(home+5, -us) && !p.Attacked(home+6, -us) {
		*ms = append(*ms, Move{int8(s), int8(home + 6), 0})
	}
	if p.Castle&qs != 0 && p.Sq[home+3] == 0 && p.Sq[home+2] == 0 && p.Sq[home+1] == 0 && p.Sq[home] == us*R &&
		!p.Attacked(home+3, -us) && !p.Attacked(home+2, -us) {
		*ms = append(*ms, Move{int8(s), int8(home + 2), 0})
	}
}

// Apply returns the position after m (assumes m is pseudo-legal).
func (p *Position) Apply(m Move) *Position {
	q := *p
	from, to := int(m.From), int(m.To)
	v := q.Sq[from]
	cap := q.Sq[to]
	q.Sq[from] = 0
	q.Sq[to] = v
	q.EP = -1
	if abs8(v) == P {
		if int8(to) == p.EP && cap == 0 && (from&7) != (to&7) {
			q.Sq[to-8*int(p.Turn)] = 0
		}
		if to-from == 16 || from-to == 16 {
			q.EP = int8((from + to) / 2)
		}
		if m.Promo != 0 {
			q.Sq[to] = m.Promo * p.Turn
		}
	}
	if abs8(v) == K {
		if to-from == 2 {
			q.Sq[to-1], q.Sq[to+1] = q.Sq[to+1], 0
		} else if from-to == 2 {
			q.Sq[to+1], q.Sq[to-2] = q.Sq[to-2], 0
		}
		if p.Turn > 0 {
			q.Castle &^= cWK | cWQ
		} else {
			q.Castle &^= cBK | cBQ
		}
	}
	for _, sq := range []int{from, to} {
		switch sq {
		case 0:
			q.Castle &^= cWQ
		case 7:
			q.Castle &^= cWK
		case 56:
			q.Castle &^= cBQ
		case 63:
			q.Castle &^= cBK
		}
	}
	if abs8(v) == P || cap != 0 {
		q.Half = 0
	} else {
		q.Half++
	}
	if p.Turn < 0 {
		q.Full++
	}
	q.Turn = -p.Turn
	return &q
}

func (p *Position) Legal() []Move {
	var out []Move
	for _, m := range p.pseudo() {
		q := p.Apply(m)
		if !q.InCheck(p.Turn) {
			out = append(out, m)
		}
	}
	return out
}

func sqName(s int8) string { return string([]byte{byte('a' + s&7), byte('1' + s>>3)}) }

func (m Move) UCI() string {
	s := sqName(m.From) + sqName(m.To)
	if m.Promo != 0 {
		s += string("  nbrq"[m.Promo])
	}
	return s
}

func (p *Position) ParseUCI(u string) (Move, bool) {
	for _, m := range p.Legal() {
		if m.UCI() == u {
			return m, true
		}
	}
	return Move{}, false
}

// Key identifies the position for repetition counting.
func (p *Position) Key() string {
	b := make([]byte, 0, 70)
	for _, v := range p.Sq {
		b = append(b, byte(v+8))
	}
	ep := int8(-1)
	if p.EP >= 0 {
		for _, m := range p.Legal() {
			if m.To == p.EP && abs8(p.Sq[m.From]) == P {
				ep = p.EP
				break
			}
		}
	}
	b = append(b, byte(p.Turn+2), p.Castle, byte(ep+1))
	return string(b)
}

func (p *Position) InsufficientMaterial() bool {
	minors := 0
	var bishopColors [2]int
	for s, v := range p.Sq {
		switch abs8(v) {
		case P, R, Q:
			return false
		case N:
			minors++
		case B:
			minors++
			bishopColors[(s/8+s%8)&1]++
		}
	}
	if minors <= 1 {
		return true
	}
	// only bishops, all on one colour
	n := 0
	for s, v := range p.Sq {
		if abs8(v) == N {
			n++
		}
		_ = s
	}
	return n == 0 && (bishopColors[0] == 0 || bishopColors[1] == 0)
}

// hasMatingMaterial: can colour c possibly checkmate (for flag-fall draws)?
func (p *Position) hasMatingMaterial(c int8) bool {
	minors := 0
	for _, v := range p.Sq {
		if v == 0 || (v > 0) != (c > 0) {
			continue
		}
		switch abs8(v) {
		case P, R, Q:
			return true
		case N, B:
			minors++
		}
	}
	return minors >= 2
}
