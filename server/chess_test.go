package main

import "testing"

func perft(p *Position, d int) int {
	if d == 0 {
		return 1
	}
	n := 0
	for _, m := range p.Legal() {
		n += perft(p.Apply(m), d-1)
	}
	return n
}

func TestPerft(t *testing.T) {
	cases := []struct {
		fen string
		d   int
		n   int
	}{
		{"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 4, 197281},
		{"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", 3, 97862},
		{"8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", 4, 43238},
		{"r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", 3, 9467},
	}
	for _, c := range cases {
		p, ok := ParseFEN(c.fen)
		if !ok {
			t.Fatal("fen")
		}
		if got := perft(p, c.d); got != c.n {
			t.Errorf("%s depth %d: got %d want %d", c.fen, c.d, got, c.n)
		}
	}
}

func TestInsufficient(t *testing.T) {
	p, _ := ParseFEN("8/8/8/4k3/8/8/3K4/6B1 w - - 0 1")
	if !p.InsufficientMaterial() {
		t.Error("KB v K should be insufficient")
	}
	p, _ = ParseFEN("8/8/8/4k3/8/8/3K4/6R1 w - - 0 1")
	if p.InsufficientMaterial() {
		t.Error("KR v K is sufficient")
	}
}
