package main

import (
	"encoding/json"
	"math"
	"sort"
	"strings"
	"sync"
	"time"
)

type Client struct {
	hub      *Hub
	ws       *wsConn
	out      chan []byte
	acc      *Account
	game     *Game
	queue    *queueEntry
	seen     time.Time
	watching *Game
}

type queueEntry struct {
	c        *Client
	base     int
	inc      int
	rating   float64
	enqueued time.Time
}

type Game struct {
	id        string
	white     *Account
	black     *Account
	wc, bc    *Client
	pos       *Position
	moves     []string
	keys      map[string]int
	base, inc int
	cat       string
	clock     [2]int64 // remaining ms: [0]=white [1]=black
	lastTick  time.Time
	timer     *time.Timer
	offer     int8 // colour that offered a draw, 0 none
	ended     bool
	abandon   [2]*time.Timer
	hub       *Hub
	spec      map[*Client]bool
}

type Hub struct {
	mu      sync.Mutex
	store   *Store
	online  map[*Account]*Client
	games   map[string]*Game
	byAcc   map[*Account]*Game
	queue   []*queueEntry
	started time.Time
	played  int
}

func NewHub(s *Store) *Hub {
	h := &Hub{store: s, online: map[*Account]*Client{}, games: map[string]*Game{}, byAcc: map[*Account]*Game{}, started: time.Now()}
	go func() {
		for range time.Tick(time.Second) {
			h.mu.Lock()
			h.matchmake()
			h.mu.Unlock()
		}
	}()
	return h
}

func category(base, inc int) string {
	est := base + 40*inc
	switch {
	case est < 180:
		return "bullet"
	case est < 600:
		return "blitz"
	}
	return "rapid"
}

func validTC(base, inc int) bool {
	return base >= 30 && base <= 3*3600 && inc >= 0 && inc <= 60
}

func (c *Client) send(v map[string]any) {
	b, _ := json.Marshal(v)
	select {
	case c.out <- b:
	default:
		c.ws.Close() // too slow, drop
	}
}

func (g *Game) sideOf(a *Account) int8 {
	if a == g.white {
		return 1
	}
	return -1
}

func (g *Game) cli(c int8) *Client {
	if c > 0 {
		return g.wc
	}
	return g.bc
}

func idx(c int8) int {
	if c > 0 {
		return 0
	}
	return 1
}

func (g *Game) snapshot(color int8) map[string]any {
	return map[string]any{
		"t": "game", "id": g.id, "color": color, "base": g.base, "inc": g.inc, "cat": g.cat,
		"white": g.white.Name, "black": g.black.Name,
		"wr": int(g.white.rating(g.cat).R + 0.5), "br": int(g.black.rating(g.cat).R + 0.5),
		"wav": g.white.Avatar, "bav": g.black.Avatar, "wcc": g.white.Country, "bcc": g.black.Country, "wph": g.white.Photo, "bph": g.black.Photo,
		"wprov": g.white.rating(g.cat).Provisional(), "bprov": g.black.rating(g.cat).Provisional(),
		"moves": g.moves, "wms": g.clock[0], "bms": g.clock[1], "turn": g.pos.Turn,
	}
}

func (g *Game) both(v map[string]any) {
	for _, c := range []*Client{g.wc, g.bc} {
		if c != nil {
			c.send(v)
		}
	}
	for c := range g.spec {
		c.send(v)
	}
}

func (h *Hub) liveGames() []map[string]any {
	rows := []map[string]any{}
	for _, g := range h.games {
		if g.ended || len(g.moves) < 1 {
			continue
		}
		rows = append(rows, map[string]any{"id": g.id, "white": g.white.Name, "black": g.black.Name,
			"wr": int(g.white.rating(g.cat).R + 0.5), "br": int(g.black.rating(g.cat).R + 0.5),
			"cat": g.cat, "base": g.base, "inc": g.inc, "n": len(g.moves)})
	}
	sort.Slice(rows, func(i, j int) bool {
		return rows[i]["wr"].(int)+rows[i]["br"].(int) > rows[j]["wr"].(int)+rows[j]["br"].(int)
	})
	if len(rows) > 30 {
		rows = rows[:30]
	}
	return rows
}

func (h *Hub) unwatch(c *Client) {
	if c.watching != nil {
		delete(c.watching.spec, c)
	}
	c.watching = nil
}

func (h *Hub) watch(c *Client, id string) {
	g := h.games[id]
	if g == nil || g.ended {
		c.send(map[string]any{"t": "error", "msg": "game not found"})
		return
	}
	if c.game == g {
		return
	}
	h.unwatch(c)
	if len(g.spec) >= 200 {
		return
	}
	g.spec[c] = true
	c.watching = g
	snap := g.snapshot(0)
	if g.clockRunning() {
		key := "bms"
		if g.pos.Turn > 0 {
			key = "wms"
		}
		snap[key] = snap[key].(int64) - time.Since(g.lastTick).Milliseconds()
	}
	snap["spectators"] = len(g.spec)
	c.send(snap)
}

func validPhoto(p string) bool {
	if len(p) > 24000 {
		return false
	}
	for _, r := range p {
		if !(r >= 'A' && r <= 'Z' || r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r == '+' || r == '/' || r == '=') {
			return false
		}
	}
	return true
}

// ---- matchmaking (hub.mu held)

func (h *Hub) enqueue(c *Client, base, inc int) {
	h.dequeue(c)
	cat := category(base, inc)
	e := &queueEntry{c: c, base: base, inc: inc, rating: c.acc.rating(cat).R, enqueued: time.Now()}
	c.queue = e
	h.queue = append(h.queue, e)
	c.send(map[string]any{"t": "queued", "base": base, "inc": inc})
	h.matchmake()
}

func (h *Hub) dequeue(c *Client) {
	if c.queue == nil {
		return
	}
	for i, e := range h.queue {
		if e == c.queue {
			h.queue = append(h.queue[:i], h.queue[i+1:]...)
			break
		}
	}
	c.queue = nil
}

func (h *Hub) matchmake() {
	now := time.Now()
	for i := 0; i < len(h.queue); i++ {
		a := h.queue[i]
		wa := now.Sub(a.enqueued).Seconds()
		for j := i + 1; j < len(h.queue); j++ {
			b := h.queue[j]
			if a.base != b.base || a.inc != b.inc || a.c.acc == b.c.acc {
				continue
			}
			wb := now.Sub(b.enqueued).Seconds()
			rng := 100 + 25*math.Max(wa, wb) // widens as people wait
			if math.Abs(a.rating-b.rating) <= rng {
				h.queue = append(h.queue[:j], h.queue[j+1:]...)
				h.queue = append(h.queue[:i], h.queue[i+1:]...)
				a.c.queue, b.c.queue = nil, nil
				h.startGame(a.c, b.c, a.base, a.inc)
				i--
				break
			}
		}
	}
}

func (h *Hub) startGame(x, y *Client, base, inc int) {
	if time.Now().UnixNano()&1 == 0 {
		x, y = y, x
	}
	g := &Game{id: newToken()[:10], white: x.acc, black: y.acc, wc: x, bc: y, pos: StartPosition(),
		moves: []string{}, keys: map[string]int{}, spec: map[*Client]bool{}, base: base, inc: inc, cat: category(base, inc), hub: h}
	g.clock = [2]int64{int64(base) * 1000, int64(base) * 1000}
	g.keys[g.pos.Key()] = 1
	h.games[g.id] = g
	h.byAcc[x.acc], h.byAcc[y.acc] = g, g
	x.game, y.game = g, g
	x.send(g.snapshot(1))
	y.send(g.snapshot(-1))
}

// ---- gameplay (hub.mu held)

func (g *Game) clockRunning() bool { return len(g.moves) >= 2 }

func (g *Game) armTimer() {
	if g.timer != nil {
		g.timer.Stop()
	}
	if !g.clockRunning() || g.ended {
		return
	}
	ms := g.clock[idx(g.pos.Turn)]
	ply := len(g.moves)
	g.timer = time.AfterFunc(time.Duration(ms)*time.Millisecond+30*time.Millisecond, func() {
		g.hub.mu.Lock()
		defer g.hub.mu.Unlock()
		if g.ended || len(g.moves) != ply {
			return
		}
		g.clock[idx(g.pos.Turn)] = 0
		loser := g.pos.Turn
		// opponent cannot mate => draw
		if !g.pos.hasMatingMaterial(-loser) {
			g.finish("1/2-1/2", "timeout vs insufficient material")
		} else if loser > 0 {
			g.finish("0-1", "timeout")
		} else {
			g.finish("1-0", "timeout")
		}
	})
}

func (h *Hub) handleMove(c *Client, uci string) {
	g := c.game
	if g == nil || g.ended {
		return
	}
	me := g.sideOf(c.acc)
	if g.pos.Turn != me {
		c.send(map[string]any{"t": "error", "msg": "not your turn"})
		return
	}
	m, ok := g.pos.ParseUCI(uci)
	if !ok {
		c.send(map[string]any{"t": "illegal", "uci": uci})
		c.send(g.snapshot(me))
		return
	}
	now := time.Now()
	if g.clockRunning() {
		el := now.Sub(g.lastTick).Milliseconds()
		i := idx(me)
		g.clock[i] -= el
		if g.clock[i] <= 0 {
			g.clock[i] = 0
			if me > 0 {
				g.finish("0-1", "timeout")
			} else {
				g.finish("1-0", "timeout")
			}
			return
		}
		g.clock[i] += int64(g.inc) * 1000
	}
	g.lastTick = now
	g.pos = g.pos.Apply(m)
	g.moves = append(g.moves, m.UCI())
	g.offer = 0
	k := g.pos.Key()
	g.keys[k]++
	g.both(map[string]any{"t": "move", "uci": m.UCI(), "wms": g.clock[0], "bms": g.clock[1], "ply": len(g.moves)})

	legal := g.pos.Legal()
	switch {
	case len(legal) == 0 && g.pos.InCheck(g.pos.Turn):
		if me > 0 {
			g.finish("1-0", "checkmate")
		} else {
			g.finish("0-1", "checkmate")
		}
	case len(legal) == 0:
		g.finish("1/2-1/2", "stalemate")
	case g.pos.InsufficientMaterial():
		g.finish("1/2-1/2", "insufficient material")
	case g.keys[k] >= 3:
		g.finish("1/2-1/2", "repetition")
	case g.pos.Half >= 100:
		g.finish("1/2-1/2", "fifty-move rule")
	default:
		g.armTimer()
	}
}

func (g *Game) finish(result, reason string) {
	if g.ended {
		return
	}
	g.ended = true
	h := g.hub
	if g.timer != nil {
		g.timer.Stop()
	}
	for _, t := range g.abandon {
		if t != nil {
			t.Stop()
		}
	}
	aborted := len(g.moves) < 2
	out := map[string]any{"t": "end", "result": result, "reason": reason, "aborted": aborted, "wms": g.clock[0], "bms": g.clock[1]}
	if aborted {
		out["result"] = "*"
		out["reason"] = "aborted"
	} else {
		sw := map[string]float64{"1-0": 1, "1/2-1/2": 0.5, "0-1": 0}[result]
		rw, rb := g.white.rating(g.cat), g.black.rating(g.cat)
		nw, nb := rw.Update(rb, sw), rb.Update(rw, 1-sw)
		out["wdelta"] = int(nw.R+0.5) - int(rw.R+0.5)
		out["bdelta"] = int(nb.R+0.5) - int(rb.R+0.5)
		out["wr"], out["br"] = int(nw.R+0.5), int(nb.R+0.5)
		g.white.Ratings[g.cat], g.black.Ratings[g.cat] = nw, nb
		rec := GameRec{ID: g.id, White: g.white.Name, Black: g.black.Name, Result: result, Reason: reason,
			Cat: g.cat, Moves: g.moves, Base: g.base, Inc: g.inc, At: time.Now().Unix()}
		for _, a := range []*Account{g.white, g.black} {
			a.Recent = append(a.Recent, rec)
			if len(a.Recent) > 30 {
				a.Recent = a.Recent[len(a.Recent)-30:]
			}
		}
		h.store.Touch()
		h.played++
	}
	g.both(out)
	for c := range g.spec {
		c.watching = nil
	}
	g.spec = map[*Client]bool{}
	for _, a := range []*Account{g.white, g.black} {
		delete(h.byAcc, a)
		if c := h.online[a]; c != nil && c.game == g {
			c.game = nil
		}
	}
	delete(h.games, g.id)
}

func (h *Hub) resign(c *Client) {
	g := c.game
	if g == nil || g.ended {
		return
	}
	if len(g.moves) < 2 {
		g.finish("*", "aborted")
		return
	}
	if g.sideOf(c.acc) > 0 {
		g.finish("0-1", "resignation")
	} else {
		g.finish("1-0", "resignation")
	}
}

func (h *Hub) draw(c *Client, kind string) {
	g := c.game
	if g == nil || g.ended || len(g.moves) < 2 {
		return
	}
	me := g.sideOf(c.acc)
	opp := g.cli(-me)
	switch kind {
	case "offer":
		if g.offer == 0 {
			g.offer = me
			if opp != nil {
				opp.send(map[string]any{"t": "draw_offer"})
			}
		}
	case "accept":
		if g.offer == -me {
			g.finish("1/2-1/2", "agreement")
		}
	case "decline":
		if g.offer == -me {
			g.offer = 0
			if opp != nil {
				opp.send(map[string]any{"t": "draw_declined"})
			}
		}
	}
}

// ---- connection lifecycle (hub.mu held)

func (h *Hub) attach(c *Client, a *Account) {
	if old := h.online[a]; old != nil && old != c {
		old.send(map[string]any{"t": "error", "msg": "logged in elsewhere"})
		old.ws.Close()
	}
	h.online[a] = c
	c.acc = a
	if g := h.byAcc[a]; g != nil && !g.ended {
		c.game = g
		col := g.sideOf(a)
		if col > 0 {
			g.wc = c
		} else {
			g.bc = c
		}
		if t := g.abandon[idx(col)]; t != nil {
			t.Stop()
			g.abandon[idx(col)] = nil
		}
		if g.clockRunning() {
			g.clock[idx(g.pos.Turn)] -= time.Since(g.lastTick).Milliseconds()
			g.lastTick = time.Now()
		}
		c.send(g.snapshot(col))
		if o := g.cli(-col); o != nil {
			o.send(map[string]any{"t": "opp_back"})
		}
	}
}

func (h *Hub) detach(c *Client) {
	h.dequeue(c)
	h.unwatch(c)
	if c.acc == nil {
		return
	}
	if h.online[c.acc] == c {
		delete(h.online, c.acc)
	}
	g := c.game
	if g == nil || g.ended {
		return
	}
	col := g.sideOf(c.acc)
	if col > 0 {
		g.wc = nil
	} else {
		g.bc = nil
	}
	if o := g.cli(-col); o != nil {
		o.send(map[string]any{"t": "opp_left", "grace": 45})
	}
	i := idx(col)
	g.abandon[i] = time.AfterFunc(45*time.Second, func() {
		h.mu.Lock()
		defer h.mu.Unlock()
		if g.ended || g.cli(col) != nil {
			return
		}
		if len(g.moves) < 2 {
			g.finish("*", "aborted")
		} else if col > 0 {
			g.finish("0-1", "abandoned")
		} else {
			g.finish("1-0", "abandoned")
		}
	})
}

type inMsg struct {
	T       string  `json:"t"`
	Token   string  `json:"token"`
	Name    string  `json:"name"`
	Base    int     `json:"base"`
	Inc     int     `json:"inc"`
	UCI     string  `json:"uci"`
	Cat     string  `json:"cat"`
	Kind    string  `json:"kind"`
	Avatar  int     `json:"avatar"`
	Country string  `json:"country"`
	Photo   *string `json:"photo"`
	ID      string  `json:"id"`
}

func (c *Client) profile() map[string]any {
	rs := map[string]any{}
	for _, cat := range []string{"bullet", "blitz", "rapid"} {
		r := c.acc.rating(cat)
		rs[cat] = map[string]any{"r": int(r.R + 0.5), "games": r.Games, "prov": r.Provisional()}
	}
	return map[string]any{"t": "welcome", "token": c.acc.Token, "name": c.acc.Name, "ratings": rs}
}

func (h *Hub) handle(c *Client, raw []byte) {
	var m inMsg
	if json.Unmarshal(raw, &m) != nil {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	c.seen = time.Now()
	if m.T == "hello" {
		if c.acc != nil {
			return
		}
		a := h.store.Login(m.Token, strings.TrimSpace(m.Name))
		h.attach(c, a)
		c.send(c.profile())
		return
	}
	if c.acc == nil {
		return
	}
	switch m.T {
	case "queue":
		if c.game != nil || !validTC(m.Base, m.Inc) {
			return
		}
		h.enqueue(c, m.Base, m.Inc)
	case "cancel":
		h.dequeue(c)
		c.send(map[string]any{"t": "unqueued"})
	case "move":
		h.handleMove(c, m.UCI)
	case "resign":
		h.resign(c)
	case "draw":
		h.draw(c, m.Kind)
	case "profile":
		av := m.Avatar
		if av < 1 {
			av = 1
		}
		if av > 12 {
			av = 12
		}
		cc := m.Country
		if len(cc) != 2 {
			cc = ""
		}
		h.store.mu.Lock()
		c.acc.Avatar, c.acc.Country = av, strings.ToLower(cc)
		if m.Photo != nil {
			if validPhoto(*m.Photo) {
				c.acc.Photo = *m.Photo
			} else {
				c.acc.Photo = ""
			}
		}
		h.store.dirty = true
		h.store.mu.Unlock()
	case "live":
		c.send(map[string]any{"t": "live", "games": h.liveGames()})
	case "watch":
		h.watch(c, m.ID)
	case "unwatch":
		h.unwatch(c)
	case "rename":
		ok := h.store.Rename(c.acc, m.Name)
		if ok {
			c.send(c.profile())
		} else {
			c.send(map[string]any{"t": "error", "msg": "name unavailable"})
		}
	case "leaderboard":
		cat := m.Cat
		if cat != "bullet" && cat != "blitz" && cat != "rapid" {
			cat = "blitz"
		}
		c.send(map[string]any{"t": "leaderboard", "cat": cat, "rows": h.store.Leaderboard(cat, 50)})
	case "history":
		c.send(map[string]any{"t": "history", "games": c.acc.Recent})
	case "ping":
		c.send(map[string]any{"t": "pong"})
	}
}

func (h *Hub) Stats() map[string]any {
	h.mu.Lock()
	defer h.mu.Unlock()
	return map[string]any{"online": len(h.online), "games": len(h.games), "queue": len(h.queue), "played": h.played,
		"uptime_s": int(time.Since(h.started).Seconds())}
}
