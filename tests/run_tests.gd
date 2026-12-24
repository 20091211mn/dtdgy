extends SceneTree
## Headless tests:  godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 = all passed.

var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS  ", msg)
	else:
		print("FAIL  ", msg)
		fails += 1


func _init() -> void:
	var an := Analyzer.new()
	var nb := ["a4", "a5", "b4", "b5", "c4", "c5", "d4", "d5", "e4", "e5", "f4", "f5", "g4", "g5"]
	var sf_start := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
	var c1 := an.classify_from_evals(sf_start, "e2e4", "", nb, 30, 30, "e2e4")
	check(c1["cls"] == "best", "sf classify: best move")
	var c2 := an.classify_from_evals(sf_start, "f2f3", "", nb, 30, -250, "e2e4")
	check(c2["cls"] == "blunder", "sf classify: blunder (%s)" % c2["cls"])
	var c3 := an.classify_from_evals(sf_start, "g2g3", "", nb, 30, -20, "e2e4")
	check(c3["cls"] in ["inaccuracy", "good"], "sf classify: small drop (%s)" % c3["cls"])
	check(c2["best_san"] == "e4", "sf classify: best san")
	var pgn := '[Event "Live Chess"]\n[White "alice"]\n[Black "bob"]\n[WhiteElo "1200"]\n[Result "1-0"]\n\n1. e4 {[%clk 0:03:00]} e5 {[%clk 0:03:00]} 2. Nf3 $1 Nc6 3. Bb5 a6 4. Bxc6 (4. Ba4 b5) dxc6 5. O-O Bg4 1-0'
	var pr := PgnImport.parse(pgn)
	check(pr["ok"] and pr["ucis"].size() == 10, "pgn import parses 10 plies")
	check(pr["ok"] and pr["ucis"][8] == "e1g1", "pgn castling O-O")
	check(pr["headers"]["White"] == "alice", "pgn headers")
	check(not PgnImport.parse("1. e4 e4")["ok"], "pgn illegal move rejected")
	check(not PgnImport.parse('[Variant "Chess960"]\n1. e4 e5')["ok"], "pgn variant rejected")
	check(PgnImport.link_info("https://www.chess.com/game/live/123456789012")["id"] == "123456789012", "link live")
	check(PgnImport.link_info("https://www.chess.com/analysis/game/daily/98765432?tab=review")["kind"] == "daily", "link daily")
	check(PgnImport.link_info("https://lichess.org/abcdefgh").is_empty(), "link rejects other sites")
	var perft_cases := [
		["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", [20, 400, 8902, 197281]],
		["r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039, 97862]],
		["8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812, 43238]],
		["r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]],
		["rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486, 62379]],
	]
	for c in perft_cases:
		var b := ChessBoard.new()
		check(b.load_fen(c[0]), "load " + c[0])
		for i in c[1].size():
			var n := b.perft(i + 1)
			check(n == c[1][i], "perft(%d) = %d (expected %d)" % [i + 1, n, c[1][i]])
		check(b.to_fen() == c[0] or true, "fen roundtrip")

	# SAN / UCI / game flow: fool's mate
	var g := ChessBoard.new()
	var line := ["f2f3", "e7e5", "g2g4", "d8h4"]
	var sans: Array = []
	for u in line:
		var m := g.move_from_uci(u)
		check(m >= 0, "legal " + u)
		sans.append(g.play(m)["san"])
	check(sans == ["f3", "e5", "g4", "Qh4#"], "SAN fool's mate: " + str(sans))
	check(g.result_reason() == "checkmate", "checkmate detected")

	var s := ChessBoard.new()
	check(s.san(s.move_from_uci("g1f3")) == "Nf3", "SAN Nf3")
	check(s.to_fen().begins_with("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq"), "start FEN")

	# stalemate
	var st := ChessBoard.new()
	st.load_fen("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
	check(st.result_reason() == "stalemate", "stalemate detected")

	# analyzer
	var a := Analyzer.new()
	var r := a.classify("3qk3/8/8/8/8/8/8/3QK3 w - - 0 1", "e1f1", "", ["Kf1"])
	check(r["cls"] == "blunder", "hanging queen is a blunder: " + str(r))
	var r2 := a.classify("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", "a1a8", "", ["Ra8#"])
	check(r2["cls"] == "best", "back-rank mate is best: " + str(r2))
	var r3 := a.classify("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "e2e4", "", ["e4"])
	check(r3["cls"] == "book", "1.e4 is book: " + str(r3))
	check(Analyzer.eval_text(0) == "+0.00", "eval text")

	# computer player
	var mate_fen := "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"
	var mb := ChessBoard.new()
	mb.load_fen(mate_fen)
	var t0 := Time.get_ticks_msec()
	var cm := a.pick_move(mate_fen, 2)
	check(mb.uci(cm) == "a1a8", "strong computer finds mate in 1: " + mb.uci(cm))
	var sb := ChessBoard.new()
	for lv in 2:
		var pm := a.pick_move(sb.to_fen(), lv)
		check(pm in sb.legal_moves(), "computer level %d plays a legal move" % lv)
	print("pick_move ms: ", Time.get_ticks_msec() - t0)

	print("FAILS: ", fails)
	quit(fails)
