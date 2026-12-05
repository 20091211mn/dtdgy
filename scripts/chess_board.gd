class_name ChessBoard
extends RefCounted
## Complete chess rules engine: legal moves, check/mate/stalemate, castling,
## en passant, promotion, 50-move rule, repetition, insufficient material, FEN, SAN.
## Squares are 0..63 (a1 = 0, h1 = 7, a8 = 56). White pieces > 0, black < 0.
## A move is an int: from | (to << 6) | (promotion_piece_type << 12).

const EMPTY := 0
const PAWN := 1
const KNIGHT := 2
const BISHOP := 3
const ROOK := 4
const QUEEN := 5
const KING := 6
const WHITE := 1
const BLACK := -1
const CR_WK := 1
const CR_WQ := 2
const CR_BK := 4
const CR_BQ := 8

const KN_R := [-2, -2, -1, -1, 1, 1, 2, 2]
const KN_F := [-1, 1, -2, 2, -2, 2, -1, 1]
const DIR_R := [1, 1, 1, 0, 0, -1, -1, -1]
const DIR_F := [-1, 0, 1, -1, 1, -1, 0, 1]
const LETTERS := "PNBRQK"

var sq := PackedInt32Array()
var turn := WHITE
var castling := 15
var ep := -1
var halfmove := 0
var fullmove := 1
var king_sq := [4, 60]
var pos_keys: Array[String] = []
var _cr_mask := PackedInt32Array()


func _init() -> void:
	sq.resize(64)
	_cr_mask.resize(64)
	_cr_mask.fill(15)
	_cr_mask[0] = 15 - CR_WQ
	_cr_mask[7] = 15 - CR_WK
	_cr_mask[4] = 15 - CR_WK - CR_WQ
	_cr_mask[56] = 15 - CR_BQ
	_cr_mask[63] = 15 - CR_BK
	_cr_mask[60] = 15 - CR_BK - CR_BQ
	load_fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")


static func ci(color: int) -> int:
	return 0 if color == WHITE else 1


static func sq_name(s: int) -> String:
	return String.chr(97 + (s & 7)) + str((s >> 3) + 1)


static func name_to_sq(n: String) -> int:
	return (n.unicode_at(1) - 49) * 8 + (n.unicode_at(0) - 97)


static func m_from(m: int) -> int:
	return m & 63


static func m_to(m: int) -> int:
	return (m >> 6) & 63


static func m_promo(m: int) -> int:
	return (m >> 12) & 7


static func make_move_int(f: int, t: int, promo: int = 0) -> int:
	return f | (t << 6) | (promo << 12)


# ---------------------------------------------------------------- FEN

func load_fen(fen: String) -> bool:
	var parts := fen.strip_edges().split(" ")
	if parts.size() < 4:
		return false
	sq.fill(0)
	var rows := parts[0].split("/")
	if rows.size() != 8:
		return false
	for i in 8:
		var r := 7 - i
		var f := 0
		for ch in rows[i]:
			if ch.is_valid_int():
				f += int(ch)
			else:
				var idx := LETTERS.find(ch.to_upper())
				if idx < 0 or f > 7:
					return false
				var color := WHITE if ch == ch.to_upper() else BLACK
				sq[r * 8 + f] = (idx + 1) * color
				if idx + 1 == KING:
					king_sq[ci(color)] = r * 8 + f
				f += 1
	turn = WHITE if parts[1] == "w" else BLACK
	castling = 0
	if "K" in parts[2]: castling |= CR_WK
	if "Q" in parts[2]: castling |= CR_WQ
	if "k" in parts[2]: castling |= CR_BK
	if "q" in parts[2]: castling |= CR_BQ
	ep = -1 if parts[3] == "-" else name_to_sq(parts[3])
	halfmove = int(parts[4]) if parts.size() > 4 else 0
	fullmove = int(parts[5]) if parts.size() > 5 else 1
	pos_keys.clear()
	pos_keys.append(_key())
	return true


func to_fen() -> String:
	var s := ""
	for i in 8:
		var r := 7 - i
		var empty := 0
		for f in 8:
			var p := sq[r * 8 + f]
			if p == 0:
				empty += 1
			else:
				if empty > 0:
					s += str(empty)
					empty = 0
				var ch := LETTERS[absi(p) - 1]
				s += ch if p > 0 else ch.to_lower()
		if empty > 0:
			s += str(empty)
		if r > 0:
			s += "/"
	var cr := ""
	if castling & CR_WK: cr += "K"
	if castling & CR_WQ: cr += "Q"
	if castling & CR_BK: cr += "k"
	if castling & CR_BQ: cr += "q"
	if cr == "": cr = "-"
	var eps := "-" if ep < 0 else sq_name(ep)
	return "%s %s %s %s %d %d" % [s, "w" if turn == WHITE else "b", cr, eps, halfmove, fullmove]


func clone() -> ChessBoard:
	var b := ChessBoard.new()
	b.load_fen(to_fen())
	b.pos_keys.assign(pos_keys)
	return b


func _ep_capturable() -> bool:
	if ep < 0:
		return false
	var r := ep >> 3
	var f := ep & 7
	var pr := r - turn  # rank of the pawns that could capture (side to move)
	for df in [-1, 1]:
		var nf: int = f + df
		if nf >= 0 and nf < 8 and pr >= 0 and pr < 8 and sq[pr * 8 + nf] == PAWN * turn:
			return true
	return false


func _key() -> String:
	var parts := to_fen().split(" ")
	return "%s %s %s %s" % [parts[0], parts[1], parts[2], parts[3] if _ep_capturable() else "-"]


# ---------------------------------------------------------------- attacks

func is_attacked(s: int, by: int) -> bool:
	var r := s >> 3
	var fl := s & 7
	var pr := r - by
	if pr >= 0 and pr < 8:
		if fl > 0 and sq[pr * 8 + fl - 1] == PAWN * by:
			return true
		if fl < 7 and sq[pr * 8 + fl + 1] == PAWN * by:
			return true
	for i in 8:
		var nr: int = r + KN_R[i]
		var nf: int = fl + KN_F[i]
		if nr >= 0 and nr < 8 and nf >= 0 and nf < 8 and sq[nr * 8 + nf] == KNIGHT * by:
			return true
	for i in 8:
		var dr: int = DIR_R[i]
		var df: int = DIR_F[i]
		var diag := dr != 0 and df != 0
		var nr: int = r + dr
		var nf: int = fl + df
		var first := true
		while nr >= 0 and nr < 8 and nf >= 0 and nf < 8:
			var p := sq[nr * 8 + nf]
			if p != 0:
				if (p > 0) == (by > 0):
					var pt := absi(p)
					if pt == QUEEN or (diag and pt == BISHOP) or (not diag and pt == ROOK):
						return true
					if first and pt == KING:
						return true
				break
			first = false
			nr += dr
			nf += df
	return false


## Piece type (1..6) of the cheapest attacker of square s by colour `by`, or 0.
func min_attacker(s: int, by: int) -> int:
	var best := 0
	var r := s >> 3
	var fl := s & 7
	var pr := r - by
	if pr >= 0 and pr < 8:
		if (fl > 0 and sq[pr * 8 + fl - 1] == PAWN * by) or (fl < 7 and sq[pr * 8 + fl + 1] == PAWN * by):
			return PAWN
	for i in 8:
		var nr: int = r + KN_R[i]
		var nf: int = fl + KN_F[i]
		if nr >= 0 and nr < 8 and nf >= 0 and nf < 8 and sq[nr * 8 + nf] == KNIGHT * by:
			return KNIGHT
	for i in 8:
		var dr: int = DIR_R[i]
		var df: int = DIR_F[i]
		var diag := dr != 0 and df != 0
		var nr: int = r + dr
		var nf: int = fl + df
		var first := true
		while nr >= 0 and nr < 8 and nf >= 0 and nf < 8:
			var p := sq[nr * 8 + nf]
			if p != 0:
				if (p > 0) == (by > 0):
					var pt := absi(p)
					var cand := 0
					if pt == QUEEN:
						cand = QUEEN
					elif diag and pt == BISHOP:
						cand = BISHOP
					elif not diag and pt == ROOK:
						cand = ROOK
					elif first and pt == KING:
						cand = KING
					if cand != 0 and (best == 0 or cand < best):
						best = cand
				break
			first = false
			nr += dr
			nf += df
	return best


func in_check() -> bool:
	return is_attacked(king_sq[ci(turn)], -turn)


# ---------------------------------------------------------------- generation

func _add_pawn(out: PackedInt32Array, f: int, t: int, promo: bool) -> void:
	if promo:
		for pp in [QUEEN, ROOK, BISHOP, KNIGHT]:
			out.append(f | (t << 6) | (pp << 12))
	else:
		out.append(f | (t << 6))


func pseudo_moves(caps_only: bool = false) -> PackedInt32Array:
	var out := PackedInt32Array()
	var us := turn
	var enemy := -us
	for s in 64:
		var p := sq[s]
		if p == 0 or (p > 0) != (us > 0):
			continue
		var pt := absi(p)
		var r := s >> 3
		var f := s & 7
		if pt == PAWN:
			var nr := r + us
			if nr < 0 or nr > 7:
				continue
			var promo_rank := 7 if us == WHITE else 0
			var fwd := nr * 8 + f
			if sq[fwd] == 0:
				if not caps_only or nr == promo_rank:
					_add_pawn(out, s, fwd, nr == promo_rank)
				if not caps_only and r == (1 if us == WHITE else 6) and sq[(r + 2 * us) * 8 + f] == 0:
					out.append(s | (((r + 2 * us) * 8 + f) << 6))
			for df in [-1, 1]:
				var nf: int = f + df
				if nf < 0 or nf > 7:
					continue
				var t := nr * 8 + nf
				var tp := sq[t]
				if (tp != 0 and (tp > 0) != (us > 0)) or (tp == 0 and t == ep):
					_add_pawn(out, s, t, nr == promo_rank)
		elif pt == KNIGHT or pt == KING:
			if pt == KNIGHT:
				for i in 8:
					var nr: int = r + KN_R[i]
					var nf: int = f + KN_F[i]
					if nr < 0 or nr > 7 or nf < 0 or nf > 7:
						continue
					var t := nr * 8 + nf
					var tp := sq[t]
					if tp == 0:
						if not caps_only:
							out.append(s | (t << 6))
					elif (tp > 0) != (us > 0):
						out.append(s | (t << 6))
			else:
				for i in 8:
					var nr: int = r + DIR_R[i]
					var nf: int = f + DIR_F[i]
					if nr < 0 or nr > 7 or nf < 0 or nf > 7:
						continue
					var t := nr * 8 + nf
					var tp := sq[t]
					if tp == 0:
						if not caps_only:
							out.append(s | (t << 6))
					elif (tp > 0) != (us > 0):
						out.append(s | (t << 6))
				if not caps_only:
					_gen_castling(out, s, us, enemy)
		else:
			for i in 8:
				var dr: int = DIR_R[i]
				var df: int = DIR_F[i]
				var diag := dr != 0 and df != 0
				if pt == BISHOP and not diag:
					continue
				if pt == ROOK and diag:
					continue
				var nr: int = r + dr
				var nf: int = f + df
				while nr >= 0 and nr < 8 and nf >= 0 and nf < 8:
					var t := nr * 8 + nf
					var tp := sq[t]
					if tp == 0:
						if not caps_only:
							out.append(s | (t << 6))
					else:
						if (tp > 0) != (us > 0):
							out.append(s | (t << 6))
						break
					nr += dr
					nf += df
	return out


func _gen_castling(out: PackedInt32Array, s: int, us: int, enemy: int) -> void:
	if us == WHITE and s == 4:
		if (castling & CR_WK) and sq[5] == 0 and sq[6] == 0 and sq[7] == ROOK \
				and not is_attacked(4, enemy) and not is_attacked(5, enemy) and not is_attacked(6, enemy):
			out.append(4 | (6 << 6))
		if (castling & CR_WQ) and sq[3] == 0 and sq[2] == 0 and sq[1] == 0 and sq[0] == ROOK \
				and not is_attacked(4, enemy) and not is_attacked(3, enemy) and not is_attacked(2, enemy):
			out.append(4 | (2 << 6))
	elif us == BLACK and s == 60:
		if (castling & CR_BK) and sq[61] == 0 and sq[62] == 0 and sq[63] == -ROOK \
				and not is_attacked(60, enemy) and not is_attacked(61, enemy) and not is_attacked(62, enemy):
			out.append(60 | (62 << 6))
		if (castling & CR_BQ) and sq[59] == 0 and sq[58] == 0 and sq[57] == 0 and sq[56] == -ROOK \
				and not is_attacked(60, enemy) and not is_attacked(59, enemy) and not is_attacked(58, enemy):
			out.append(60 | (58 << 6))


func legal_moves() -> PackedInt32Array:
	var res := PackedInt32Array()
	for m in pseudo_moves():
		var u := make(m)
		var ok := not is_attacked(king_sq[ci(-turn)], turn)
		unmake(m, u)
		if ok:
			res.append(m)
	return res


func has_legal_move() -> bool:
	for m in pseudo_moves():
		var u := make(m)
		var ok := not is_attacked(king_sq[ci(-turn)], turn)
		unmake(m, u)
		if ok:
			return true
	return false


# ---------------------------------------------------------------- make / unmake

## Applies a (pseudo-legal) move. Returns an undo record for unmake().
func make(m: int) -> Array:
	var f := m & 63
	var t := (m >> 6) & 63
	var promo := (m >> 12) & 7
	var p := sq[f]
	var pt := absi(p)
	var us := turn
	var cap := sq[t]
	var cap_sq := t
	var u := [0, t, castling, ep, halfmove, p]
	if pt == PAWN and t == ep and cap == 0 and (f & 7) != (t & 7):
		cap_sq = t - 8 * us
		cap = sq[cap_sq]
		sq[cap_sq] = 0
	u[0] = cap
	u[1] = cap_sq
	sq[t] = p
	sq[f] = 0
	if promo != 0:
		sq[t] = promo * us
	if pt == KING:
		king_sq[ci(us)] = t
		if t - f == 2:
			sq[f + 1] = sq[f + 3]
			sq[f + 3] = 0
		elif f - t == 2:
			sq[f - 1] = sq[f - 4]
			sq[f - 4] = 0
	castling &= _cr_mask[f] & _cr_mask[t]
	ep = (f + t) >> 1 if (pt == PAWN and absi(t - f) == 16) else -1
	halfmove = 0 if (pt == PAWN or cap != 0) else halfmove + 1
	if us == BLACK:
		fullmove += 1
	turn = -us
	return u


func unmake(m: int, u: Array) -> void:
	turn = -turn
	var us := turn
	var f := m & 63
	var t := (m >> 6) & 63
	var p: int = u[5]
	var pt := absi(p)
	sq[t] = 0
	sq[f] = p
	sq[u[1]] = u[0]
	if pt == KING:
		king_sq[ci(us)] = f
		if t - f == 2:
			sq[f + 3] = sq[f + 1]
			sq[f + 1] = 0
		elif f - t == 2:
			sq[f - 4] = sq[f - 1]
			sq[f - 1] = 0
	castling = u[2]
	ep = u[3]
	halfmove = u[4]
	if us == BLACK:
		fullmove -= 1


# ---------------------------------------------------------------- notation

func uci(m: int) -> String:
	var s := sq_name(m & 63) + sq_name((m >> 6) & 63)
	var promo := (m >> 12) & 7
	if promo != 0:
		s += LETTERS[promo - 1].to_lower()
	return s


func move_from_uci(s: String) -> int:
	if s.length() < 4:
		return -1
	var f := name_to_sq(s.substr(0, 2))
	var t := name_to_sq(s.substr(2, 2))
	var promo := 0
	if s.length() > 4:
		promo = LETTERS.find(s[4].to_upper()) + 1
	for m in legal_moves():
		if (m & 63) == f and ((m >> 6) & 63) == t and ((m >> 12) & 7) == promo:
			return m
	return -1


func san(m: int) -> String:
	var f := m & 63
	var t := (m >> 6) & 63
	var promo := (m >> 12) & 7
	var pt := absi(sq[f])
	var s := ""
	if pt == KING and absi(t - f) == 2:
		s = "O-O" if t > f else "O-O-O"
	else:
		var is_cap := sq[t] != 0 or (pt == PAWN and (f & 7) != (t & 7))
		if pt == PAWN:
			if is_cap:
				s += String.chr(97 + (f & 7))
		else:
			s += LETTERS[pt - 1]
			var ambiguous := false
			var same_file := false
			var same_rank := false
			for om in legal_moves():
				if om != m and ((om >> 6) & 63) == t and absi(sq[om & 63]) == pt:
					ambiguous = true
					if (om & 7) == (f & 7):
						same_file = true
					if ((om & 63) >> 3) == (f >> 3):
						same_rank = true
			if ambiguous:
				if not same_file:
					s += String.chr(97 + (f & 7))
				elif not same_rank:
					s += str((f >> 3) + 1)
				else:
					s += sq_name(f)
		if is_cap:
			s += "x"
		s += sq_name(t)
		if promo != 0:
			s += "=" + LETTERS[promo - 1]
	var u := make(m)
	if in_check():
		s += "#" if not has_legal_move() else "+"
	unmake(m, u)
	return s


# ---------------------------------------------------------------- playing & results

## Plays a legal move on the real game, tracking repetition history.
## Returns info for UI/sounds: san, uci, capture, check, castle, promo, mate.
func play(m: int) -> Dictionary:
	var f := m & 63
	var t := (m >> 6) & 63
	var pt := absi(sq[f])
	var info := {
		"san": san(m),
		"uci": uci(m),
		"from": f,
		"to": t,
		"piece": sq[f],
		"capture": sq[t] != 0 or (pt == PAWN and (f & 7) != (t & 7)),
		"castle": pt == KING and absi(t - f) == 2,
		"promo": (m >> 12) & 7,
	}
	make(m)
	pos_keys.append(_key())
	info["check"] = in_check()
	return info


## "" while the game goes on, else: checkmate, stalemate, insufficient, fifty, repetition.
func result_reason() -> String:
	if not has_legal_move():
		return "checkmate" if in_check() else "stalemate"
	if _insufficient_material():
		return "insufficient"
	if halfmove >= 100:
		return "fifty"
	var k := pos_keys[pos_keys.size() - 1]
	var n := 0
	for x in pos_keys:
		if x == k:
			n += 1
	if n >= 3:
		return "repetition"
	return ""


func _insufficient_material() -> bool:
	var minors := 0
	var bishops_white_sq := []
	var bishops_black_sq := []
	for s in 64:
		var pt := absi(sq[s])
		if pt == 0 or pt == KING:
			continue
		if pt == PAWN or pt == ROOK or pt == QUEEN:
			return false
		minors += 1
		if pt == BISHOP:
			if sq[s] > 0:
				bishops_white_sq.append(((s >> 3) + (s & 7)) & 1)
			else:
				bishops_black_sq.append(((s >> 3) + (s & 7)) & 1)
	if minors <= 1:
		return true
	if minors == 2 and bishops_white_sq.size() == 1 and bishops_black_sq.size() == 1:
		return bishops_white_sq[0] == bishops_black_sq[0]
	return false


func perft(depth: int) -> int:
	if depth == 0:
		return 1
	var n := 0
	for m in pseudo_moves():
		var u := make(m)
		if not is_attacked(king_sq[ci(-turn)], turn):
			n += 1 if depth == 1 else perft(depth - 1)
		unmake(m, u)
	return n
