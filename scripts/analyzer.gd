class_name Analyzer
extends RefCounted
## Small alpha-beta engine + move classification in the style of chess.com's
## "Game Review": brilliant, great, best, excellent, good, book, inaccuracy,
## mistake, miss, blunder.
##
## The search is intentionally shallow so it runs in pure GDScript on a phone.
## Raise DEEP_DEPTH / DEPTH for stronger (slower) analysis, or replace
## root_scores() with a native engine (e.g. Stockfish through a GDExtension).

const MATE := 100000
const VAL := [0, 100, 320, 330, 500, 900, 0]
var DEPTH := 3 if OS.has_feature("pc") else 2   # normal positions (desktop can afford one more ply)
const DEEP_DEPTH := 3     # positions with few legal moves (cheap)

const PST_P := [
	0, 0, 0, 0, 0, 0, 0, 0,
	50, 50, 50, 50, 50, 50, 50, 50,
	10, 10, 20, 30, 30, 20, 10, 10,
	5, 5, 10, 25, 25, 10, 5, 5,
	0, 0, 0, 20, 20, 0, 0, 0,
	5, -5, -10, 0, 0, -10, -5, 5,
	5, 10, 10, -20, -20, 10, 10, 5,
	0, 0, 0, 0, 0, 0, 0, 0]
const PST_N := [
	-50, -40, -30, -30, -30, -30, -40, -50,
	-40, -20, 0, 0, 0, 0, -20, -40,
	-30, 0, 10, 15, 15, 10, 0, -30,
	-30, 5, 15, 20, 20, 15, 5, -30,
	-30, 0, 15, 20, 20, 15, 0, -30,
	-30, 5, 10, 15, 15, 10, 5, -30,
	-40, -20, 0, 5, 5, 0, -20, -40,
	-50, -40, -30, -30, -30, -30, -40, -50]
const PST_B := [
	-20, -10, -10, -10, -10, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 10, 10, 5, 0, -10,
	-10, 5, 5, 10, 10, 5, 5, -10,
	-10, 0, 10, 10, 10, 10, 0, -10,
	-10, 10, 10, 10, 10, 10, 10, -10,
	-10, 5, 0, 0, 0, 0, 5, -10,
	-20, -10, -10, -10, -10, -10, -10, -20]
const PST_R := [
	0, 0, 0, 0, 0, 0, 0, 0,
	5, 10, 10, 10, 10, 10, 10, 5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	0, 0, 0, 5, 5, 0, 0, 0]
const PST_Q := [
	-20, -10, -10, -5, -5, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 5, 5, 5, 0, -10,
	-5, 0, 5, 5, 5, 5, 0, -5,
	0, 0, 5, 5, 5, 5, 0, -5,
	-10, 5, 5, 5, 5, 5, 0, -10,
	-10, 0, 5, 0, 0, 0, 0, -10,
	-20, -10, -10, -5, -5, -10, -10, -20]
const PST_K := [
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-20, -30, -30, -40, -40, -30, -30, -20,
	-10, -20, -20, -20, -20, -20, -20, -10,
	20, 20, 0, 0, 0, 0, 20, 20,
	20, 30, 10, 0, 0, 10, 30, 20]
const PST_KE := [
	-50, -40, -30, -20, -20, -30, -40, -50,
	-30, -20, -10, 0, 0, -10, -20, -30,
	-30, -10, 20, 30, 30, 20, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30,
	-30, -10, 20, 30, 30, 20, -10, -30,
	-30, -30, 0, 0, 0, 0, -30, -30,
	-50, -30, -30, -30, -30, -30, -30, -50]

## A compact opening book (SAN). A move that keeps the game inside one of these
## lines is labelled "book".
const BOOK := [
	"e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3",
	"e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Nxe4 d4 Nd6 Bxc6 dxc6 dxe5 Nf5",
	"e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d3 d6",
	"e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Na5 Bb5 c6",
	"e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 Nxc6 bxc6 e5",
	"e4 e5 Nf3 Nf6 Nxe5 d6 Nf3 Nxe4 d4 d5 Bd3",
	"e4 e5 Nf3 d6 d4 Nf6 Nc3 Be7 Be2 O-O",
	"e4 e5 f4 exf4 Nf3 g5 h4 g4 Ne5",
	"e4 e5 Nc3 Nf6 f4 d5 fxe5 Nxe4",
	"e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Be3 e5",
	"e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 g6",
	"e4 c5 c3 d5 exd5 Qxd5 d4 Nf6 Nf3 e6",
	"e4 e6 d4 d5 Nc3 Nf6 Bg5 Be7 e5 Nfd7",
	"e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3",
	"e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5 Ng3 Bg6 h4 h6",
	"e4 d5 exd5 Qxd5 Nc3 Qa5 d4 Nf6",
	"e4 g6 d4 Bg7 Nc3 d6 Nf3 Nf6 Be2 O-O O-O",
	"e4 d6 d4 Nf6 Nc3 g6 f4 Bg7 Nf3 O-O Bd3",
	"d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3",
	"d4 d5 c4 c6 Nf3 Nf6 Nc3 dxc4 a4 Bf5",
	"d4 d5 c4 dxc4 Nf3 Nf6 e3 e6 Bxc4 c5",
	"d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 Nf3 O-O Be2 e5",
	"d4 Nf6 c4 e6 Nc3 Bb4 e3 O-O Bd3 d5 Nf3",
	"d4 Nf6 Nf3 e6 c4 b6 g3 Bb7 Bg2 Be7 O-O O-O",
	"d4 f5 g3 Nf6 Bg2 e6 Nf3 Be7 O-O O-O c4",
	"c4 e5 Nc3 Nf6 Nf3 Nc6 g3 d5 cxd5 Nxd5",
	"Nf3 d5 g3 Nf6 Bg2 e6 O-O Be7 d3",
	"Nf3 Nf6 c4 g6 Nc3 Bg7 e4 d6 d4 O-O",
]

var nodes := 0


# ---------------------------------------------------------------- evaluation

static func win_prob(cp: int) -> float:
	var c := clampi(cp, -2000, 2000)
	return 1.0 / (1.0 + exp(-0.00368208 * c))


## Display helper: "+1.23", "-0.40", "M3".
static func eval_text(cp_white: int) -> String:
	if absi(cp_white) > MATE - 200:
		# the score is for the position after the move, so one ply is already spent
		var plies := MATE - absi(cp_white) - 1
		if plies <= 0:
			return "1-0" if cp_white > 0 else "0-1"
		var n := int(ceil(plies / 2.0))
		return ("M%d" if cp_white > 0 else "-M%d") % n
	return "%+.2f" % (cp_white / 100.0)


func _pst(pt: int, s: int, color: int, endgame: bool) -> int:
	var idx := (7 - (s >> 3)) * 8 + (s & 7) if color == ChessBoard.WHITE else (s >> 3) * 8 + (s & 7)
	match pt:
		ChessBoard.PAWN: return PST_P[idx]
		ChessBoard.KNIGHT: return PST_N[idx]
		ChessBoard.BISHOP: return PST_B[idx]
		ChessBoard.ROOK: return PST_R[idx]
		ChessBoard.QUEEN: return PST_Q[idx]
		_: return PST_KE[idx] if endgame else PST_K[idx]


## Static evaluation in centipawns from the side to move's point of view.
func evaluate(b: ChessBoard) -> int:
	var npm := 0
	for s in 64:
		var pt := absi(b.sq[s])
		if pt > ChessBoard.PAWN and pt < ChessBoard.KING:
			npm += VAL[pt]
	var endgame := npm <= 2600
	var score := 0
	for s in 64:
		var p := b.sq[s]
		if p == 0:
			continue
		var pt := absi(p)
		var color := ChessBoard.WHITE if p > 0 else ChessBoard.BLACK
		score += color * (VAL[pt] + _pst(pt, s, color, endgame))
	return score * b.turn


# ---------------------------------------------------------------- search

func _order(b: ChessBoard, moves: PackedInt32Array) -> Array:
	var arr := []
	for m in moves:
		var f := m & 63
		var t := (m >> 6) & 63
		var victim := absi(b.sq[t])
		var sc := 20000
		if victim != 0:
			sc += 10 * VAL[victim] - VAL[absi(b.sq[f])] + 1000
		if ((m >> 12) & 7) != 0:
			sc += 8000
		arr.append((sc << 16) | m)
	arr.sort()
	arr.reverse()
	return arr


func _qs(b: ChessBoard, alpha: int, beta: int, ply: int) -> int:
	nodes += 1
	var stand := evaluate(b)
	if ply > 10:
		return stand
	if stand >= beta:
		return stand
	if stand > alpha:
		alpha = stand
	for e in _order(b, b.pseudo_moves(true)):
		var m: int = e & 0xFFFF
		var u := b.make(m)
		if b.is_attacked(b.king_sq[ChessBoard.ci(-b.turn)], b.turn):
			b.unmake(m, u)
			continue
		var sc := -_qs(b, -beta, -alpha, ply + 1)
		b.unmake(m, u)
		if sc >= beta:
			return sc
		if sc > alpha:
			alpha = sc
	return alpha


func _search(b: ChessBoard, depth: int, alpha: int, beta: int, ply: int) -> int:
	if depth <= 0:
		return _qs(b, alpha, beta, 0)
	nodes += 1
	var best := -MATE * 2
	var legal := 0
	for e in _order(b, b.pseudo_moves()):
		var m: int = e & 0xFFFF
		var u := b.make(m)
		if b.is_attacked(b.king_sq[ChessBoard.ci(-b.turn)], b.turn):
			b.unmake(m, u)
			continue
		legal += 1
		var sc := -_search(b, depth - 1, -beta, -alpha, ply + 1)
		b.unmake(m, u)
		if sc > best:
			best = sc
		if sc > alpha:
			alpha = sc
		if alpha >= beta:
			break
	if legal == 0:
		return (-MATE + ply) if b.in_check() else 0
	return best


## Score (centipawns, mover's point of view) of every legal move.
func root_scores(b: ChessBoard, depth: int) -> Dictionary:
	var res := {}
	for m in b.legal_moves():
		var u := b.make(m)
		var sc := -_search(b, depth - 1, -MATE * 2, MATE * 2, 1)
		b.unmake(m, u)
		res[m] = sc
	return res


## Picks a move for the computer player. level: 0 beginner, 1 casual, 2 strong.
func pick_move(fen: String, level: int) -> int:
	var b := ChessBoard.new()
	b.load_fen(fen)
	var legal := b.legal_moves()
	if legal.is_empty():
		return -1
	if legal.size() == 1:
		return legal[0]
	var depth: int = [1, 2, 3][clampi(level, 0, 2)]
	var best_m: int = legal[0]
	if level == 2:
		# strong: alpha-beta at the root, exact best move only
		var alpha := -MATE * 2
		for e in _order(b, legal):
			var mv: int = e & 0xFFFF
			var u := b.make(mv)
			var sc := -_search(b, depth - 1, -MATE * 2, -alpha, 1)
			b.unmake(mv, u)
			if sc > alpha:
				alpha = sc
				best_m = mv
		return best_m
	var noise: int = [140, 45][level]
	var scores := root_scores(b, depth)
	var best_v := -MATE * 4
	for mv in scores:
		var v: int = scores[mv] + randi_range(-noise, noise)
		if level == 0 and randf() < 0.12:
			v += randi_range(0, 250)
		if v > best_v:
			best_v = v
			best_m = mv
	return best_m


# ---------------------------------------------------------------- classification

static func in_book(sans: Array) -> bool:
	var clean: Array[String] = []
	for s in sans:
		clean.append(String(s).replace("+", "").replace("#", ""))
	for line in BOOK:
		var parts: PackedStringArray = line.split(" ")
		if parts.size() < clean.size():
			continue
		var ok := true
		for i in clean.size():
			if parts[i] != clean[i]:
				ok = false
				break
		if ok:
			return true
	return false


## True if the move puts a piece where it can be taken for less than it is worth.
func _is_sacrifice(b: ChessBoard, m: int) -> bool:
	var f := m & 63
	var t := (m >> 6) & 63
	var pt := absi(b.sq[f])
	if pt == ChessBoard.PAWN or pt == ChessBoard.KING:
		return false
	var captured: int = VAL[absi(b.sq[t])]
	var u := b.make(m)
	var attacker := b.min_attacker(t, b.turn)
	var defended := b.is_attacked(t, -b.turn)
	b.unmake(m, u)
	if attacker == 0:
		return false
	if VAL[pt] - captured < 200:
		return false
	var attacker_val: int = 20000 if attacker == ChessBoard.KING else VAL[attacker]
	return (not defended) or attacker_val < VAL[pt]


## Classifies the move `uci_played` played from position `fen`.
## prev_cls is the classification of the opponent's previous move ("" if none);
## sans is the list of SAN moves of the game up to and including this move.
func classify(fen: String, uci_played: String, prev_cls: String, sans: Array) -> Dictionary:
	var b := ChessBoard.new()
	b.load_fen(fen)
	var m := b.move_from_uci(uci_played)
	var us := b.turn
	var out := {"cls": "best", "loss": 0.0, "best_uci": "", "best_san": "", "cp": 0, "best_cp": 0}
	if m < 0:
		return out
	nodes = 0
	var legal := b.legal_moves()
	var depth := DEEP_DEPTH if legal.size() <= 12 else DEPTH
	# Pass 1: exact best move (alpha-beta at the root, others only bounded).
	var best_m := -1
	var best_sc := -MATE * 3
	for e in _order(b, legal):
		var mv: int = e & 0xFFFF
		var u := b.make(mv)
		var beta_c := MATE * 2 if best_m < 0 else -best_sc
		var sc := -_search(b, depth - 1, -MATE * 2, beta_c, 1)
		b.unmake(mv, u)
		if best_m < 0 or sc > best_sc:
			best_sc = sc
			best_m = mv
	# Pass 2: exact score of the played move (full window only when it differs).
	var played_sc := best_sc
	if m != best_m:
		var u2 := b.make(m)
		played_sc = -_search(b, depth - 1, -MATE * 2, MATE * 2, 1)
		b.unmake(m, u2)
	# Pass 3: does any other move come within 0.15 win-prob of the best?
	# (used for "great": the only good move). cp threshold via inverse logistic.
	var second_sc := -MATE * 3
	if m == best_m and legal.size() >= 3:
		var target_wp := win_prob(best_sc) - 0.15
		if target_wp > 0.02:
			var thr := int(log(target_wp / (1.0 - target_wp)) / 0.00368208)
			second_sc = thr
			for e in _order(b, legal):
				var mv: int = e & 0xFFFF
				if mv == best_m:
					continue
				var u3 := b.make(mv)
				var sc3 := -_search(b, depth - 1, -(thr + 1), -(thr - 1), 1)
				b.unmake(mv, u3)
				if sc3 > thr:
					second_sc = sc3
					break
	var wp_best := win_prob(best_sc)
	var wp_played := win_prob(played_sc)
	var loss := maxf(0.0, wp_best - wp_played)
	out["loss"] = loss
	out["best_uci"] = b.uci(best_m)
	out["best_san"] = b.san(best_m)
	out["cp"] = played_sc * us          # evaluation after the move, white's point of view
	out["best_cp"] = best_sc * us

	var cls := "best"
	if legal.size() == 1:
		cls = "best"
	elif loss <= 0.005:
		cls = "best"
	elif loss <= 0.02:
		cls = "excellent"
	elif loss <= 0.05:
		cls = "good"
	elif loss <= 0.10:
		cls = "inaccuracy"
	elif loss <= 0.20:
		cls = "miss" if (prev_cls == "mistake" or prev_cls == "blunder") else "mistake"
	else:
		cls = "blunder"

	if legal.size() > 1 and loss <= 0.02:
		# Brilliant: a real sacrifice that is still (nearly) the best move
		# and does not leave the side worse or in an already-won position.
		if _is_sacrifice(b, m) and wp_played >= 0.45 and wp_best < 0.90:
			cls = "brilliant"
		# Great: the only move that keeps / changes the evaluation.
		elif loss <= 0.005 and legal.size() >= 3 and second_sc > -MATE * 3 \
				and wp_best - win_prob(second_sc) >= 0.15 and wp_played > 0.35 and wp_best < 0.95:
			cls = "great"

	if (cls == "best" or cls == "excellent" or cls == "good") and in_book(sans):
		cls = "book"
	out["cls"] = cls
	return out


## Classification from externally computed (Stockfish) evaluations, both in
## centipawns from the mover's point of view: the position before the move
## (= value of the best move) and the position after the move played.
func classify_from_evals(fen: String, uci_played: String, prev_cls: String, sans: Array,
		cp_before_us: int, cp_after_us: int, best_uci: String, cp2_before_us: Variant = null) -> Dictionary:
	var b := ChessBoard.new()
	b.load_fen(fen)
	var m := b.move_from_uci(uci_played)
	var us := b.turn
	var out := {"cls": "best", "loss": 0.0, "best_uci": best_uci, "best_san": "", "cp": cp_after_us * us, "best_cp": cp_before_us * us}
	if m < 0:
		return out
	var bm := b.move_from_uci(best_uci) if best_uci != "" else -1
	if bm >= 0:
		out["best_san"] = b.san(bm)
	var legal := b.legal_moves()
	var wp_best := win_prob(cp_before_us)
	var wp_played := win_prob(cp_after_us)
	var same := best_uci == uci_played
	var loss := 0.0 if same else maxf(0.0, wp_best - wp_played)
	out["loss"] = loss
	var cls := "best"
	if legal.size() == 1 or same:
		cls = "best"
	elif loss <= 0.02:
		cls = "excellent"
	elif loss <= 0.05:
		cls = "good"
	elif loss <= 0.10:
		cls = "inaccuracy"
	elif loss <= 0.20:
		cls = "miss" if (prev_cls == "mistake" or prev_cls == "blunder") else "mistake"
	else:
		cls = "blunder"
	if legal.size() > 1 and loss <= 0.02:
		if _is_sacrifice(b, m) and wp_played >= 0.45 and wp_best < 0.90:
			cls = "brilliant"
		elif same and cp2_before_us != null and wp_best - win_prob(int(cp2_before_us)) >= 0.15 and wp_best < 0.95 and wp_played > 0.35:
			cls = "great"
		elif same and cp2_before_us == null and legal.size() >= 3 and (prev_cls == "mistake" or prev_cls == "blunder" or prev_cls == "miss") \
				and wp_played > 0.35 and wp_best < 0.95:
			cls = "great"
	if (cls == "best" or cls == "excellent" or cls == "good") and in_book(sans):
		cls = "book"
	out["cls"] = cls
	return out
