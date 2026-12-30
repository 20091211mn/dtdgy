# Chess (Godot 4.7) — Local, LAN and Bluetooth

A chess game with chess.com-style look and **move classification marks** on every move
(brilliant `!!`, great `!`, best `★`, excellent, good, book, inaccuracy `?!`, mistake `?`,
miss `✕`, blunder `??`). Arabic and English UI.

## Downloads (built automatically by GitHub Actions)
Every push to `main` builds and publishes a release with:
- `Chess-android.apk` – Android (debug-signed; allow "install unknown apps").
- `Chess-iphone-unsigned.ipa` – iPhone. It is **unsigned**: iOS only installs signed apps, so
  sideload it with AltStore / Sideloadly (free Apple ID, re-sign every 7 days) or sign it
  with your own Apple Developer account.
- `Chess-windows.zip` – Windows (single `.exe`).

## Run from source
1. Open this folder in Godot 4.7.x (`project.godot`).
2. Press F5.

## Modes
- **Play on this device** – two players, one screen.
- **LAN** – one device taps *Host LAN game*, the other *Join LAN game*. Hosts are discovered
  automatically by UDP broadcast (port 24778); you can also type the host's IP. Game traffic
  uses ENet on UDP port **24777** (allow it in the firewall).
- **Bluetooth** – Godot has no built-in Bluetooth, so this needs the Android plugin in
  `android/ChessBluetooth` (Bluetooth Classic / RFCOMM). Pair the two phones in Android
  settings first, then *Host* on one and *Join* (tap the paired device) on the other.

## Move marks
Each move is analysed on a background thread by `scripts/analyzer.gd` (alpha-beta, depth 2–3
+ quiescence, win-probability loss like chess.com/Lichess). The mark appears on the
destination square, in the move list, and under the move list with the best alternative.
The search is deliberately shallow so it runs in pure GDScript; marks (especially
brilliant/great) are therefore only a rough approximation of chess.com's. Increase
`Analyzer.DEPTH` for better accuracy, or plug a native engine into `Analyzer.root_scores()`.

## Pieces
Without assets the pieces are Unicode glyphs from a system font. For a chess.com look drop
SVG/PNG files named `wp wn wb wr wq wk bp bn bb br bq bk` into `assets/pieces/`
(e.g. `assets/pieces/wk.svg`); they are picked up automatically. Check each set's licence.

## Android Bluetooth plugin
1. Build `android/ChessBluetooth` as an AAR following the Godot docs
   ("Android plugins", v2) and put the godot-lib AAR matching your engine in `libs/`.
2. Install the Android build template in Godot, copy the AAR + plugin into
   `android/plugins/`, enable the plugin in the export preset, and enable the permissions
   `BLUETOOTH_CONNECT` and `BLUETOOTH_SCAN` (and `INTERNET`, `ACCESS_WIFI_STATE` for LAN).

## Project layout
- `scripts/chess_board.gd` – complete rules engine (legal moves, castling, en passant,
  promotion, mate/stalemate, 50-move, repetition, insufficient material, FEN, SAN)
- `scripts/analyzer.gd` – evaluation, search, move classification, opening book
- `scripts/board_view.gd` – board drawing, drag & drop, promotion picker, badges
- `scripts/net.gd` – autoload; LAN (ENet + UDP discovery) and Bluetooth bridge
- `scripts/main.gd` – menu, lobby, game screen, clocks, move list, result screen
- `scripts/i18n.gd`, `scripts/eval_bar.gd`

## Status
The code was written without access to a Godot editor, so it has **not been run yet**.
Expect to fix a few small errors on first launch; `ChessBoard.perft()` can be used to verify
the rules engine (start position: depth 1 = 20, 2 = 400, 3 = 8902, 4 = 197281).

## Credits
- Font: Cairo, SIL Open Font License (`assets/fonts/OFL.txt`).
- Chess pieces: "cburnett" by Colin M.L. Burnett, GPLv2+ (via lichess-org/lila). See `assets/pieces/CREDITS.md`.
- Move-classification badges are original artwork drawn for this project.
