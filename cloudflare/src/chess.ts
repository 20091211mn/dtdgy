// Chess rules (port of server/chess.go). Squares a1=0..h8=63. Pieces +1..+6 white P,N,B,R,Q,K, negative = black.
export const P = 1, N = 2, B = 3, R = 4, Q = 5, K = 6;
const cWK = 1, cWQ = 2, cBK = 4, cBQ = 8;

export interface Move {
  from: number;
  to: number;
  promo: number; // 0 or N,B,R,Q
}

export class Position {
  sq: number[] = new Array(64).fill(0);
  turn = 1; // 1 white, -1 black
  castle = 0;
  ep = -1;
  half = 0;
  full = 1;

  clone(): Position {
    const p = new Position();
    p.sq = this.sq.slice();
    p.turn = this.turn;
    p.castle = this.castle;
    p.ep = this.ep;
    p.half = this.half;
    p.full = this.full;
    return p;
  }

  static start(): Position {
    return Position.fromFEN("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")!;
  }

  static fromFEN(fen: string): Position | null {
    const f = fen.trim().split(/\s+/);
    if (f.length < 4) return null;
    const p = new Position();
    const rows = f[0].split("/");
    if (rows.length !== 8) return null;
    for (let i = 0; i < 8; i++) {
      const rank = 7 - i;
      let file = 0;
      for (const ch of rows[i]) {
        if (ch >= "1" && ch <= "8") {
          file += ch.charCodeAt(0) - 48;
          continue;
        }
        const t = "pnbrqk".indexOf(ch.toLowerCase());
        if (t < 0 || file > 7) return null;
        p.sq[rank * 8 + file] = ch === ch.toLowerCase() ? -(t + 1) : t + 1;
        file++;
      }
      if (file !== 8) return null;
    }
    p.turn = f[1] === "w" ? 1 : -1;
    for (const c of f[2]) {
      if (c === "K") p.castle |= cWK;
      else if (c === "Q") p.castle |= cWQ;
      else if (c === "k") p.castle |= cBK;
      else if (c === "q") p.castle |= cBQ;
    }
    if (f[3] !== "-" && f[3].length === 2) p.ep = (f[3].charCodeAt(1) - 49) * 8 + (f[3].charCodeAt(0) - 97);
    return p;
  }

  attacked(s: number, by: number): boolean {
    const f = s & 7, r = s >> 3;
    const pr = r - by;
    for (const df of [-1, 1]) {
      if (onBoard(f + df, pr) && this.sq[pr * 8 + f + df] === by * P) return true;
    }
    for (const d of KNIGHT) {
      if (onBoard(f + d[0], r + d[1]) && this.sq[(r + d[1]) * 8 + f + d[0]] === by * N) return true;
    }
    for (const d of KING) {
      if (onBoard(f + d[0], r + d[1]) && this.sq[(r + d[1]) * 8 + f + d[0]] === by * K) return true;
    }
    for (const d of BISHOP) {
      for (let x = f + d[0], y = r + d[1]; onBoard(x, y); x += d[0], y += d[1]) {
        const v = this.sq[y * 8 + x];
        if (v !== 0) {
          if (v === by * B || v === by * Q) return true;
          break;
        }
      }
    }
    for (const d of ROOK) {
      for (let x = f + d[0], y = r + d[1]; onBoard(x, y); x += d[0], y += d[1]) {
        const v = this.sq[y * 8 + x];
        if (v !== 0) {
          if (v === by * R || v === by * Q) return true;
          break;
        }
      }
    }
    return false;
  }

  kingSq(c: number): number {
    return this.sq.indexOf(c * K);
  }

  inCheck(c: number): boolean {
    const k = this.kingSq(c);
    return k >= 0 && this.attacked(k, -c);
  }

  private pseudo(): Move[] {
    const ms: Move[] = [];
    const us = this.turn;
    const add = (from: number, to: number, promo: number) => ms.push({ from, to, promo });
    for (let s = 0; s < 64; s++) {
      const v = this.sq[s];
      if (v === 0 || v > 0 !== us > 0) continue;
      const f = s & 7, r = s >> 3;
      const t = Math.abs(v);
      if (t === P) {
        const dir = us;
        const start = us > 0 ? 1 : 6;
        const last = us > 0 ? 7 : 0;
        const nr = r + dir;
        if (nr >= 0 && nr < 8) {
          if (this.sq[nr * 8 + f] === 0) {
            if (nr === last) for (const pt of [Q, R, B, N]) add(s, nr * 8 + f, pt);
            else {
              add(s, nr * 8 + f, 0);
              if (r === start && this.sq[(r + 2 * dir) * 8 + f] === 0) add(s, (r + 2 * dir) * 8 + f, 0);
            }
          }
          for (const df of [-1, 1]) {
            if (!onBoard(f + df, nr)) continue;
            const to = nr * 8 + f + df;
            const tv = this.sq[to];
            if ((tv !== 0 && tv > 0 !== us > 0) || to === this.ep) {
              if (nr === last) for (const pt of [Q, R, B, N]) add(s, to, pt);
              else add(s, to, 0);
            }
          }
        }
      } else if (t === N || t === K) {
        for (const o of t === K ? KING : KNIGHT) {
          const x = f + o[0], y = r + o[1];
          if (!onBoard(x, y)) continue;
          const tv = this.sq[y * 8 + x];
          if (tv === 0 || tv > 0 !== us > 0) add(s, y * 8 + x, 0);
        }
        if (t === K) this.castles(s, ms);
      } else {
        const dirs: number[][] = [];
        if (t !== R) dirs.push(...BISHOP);
        if (t !== B) dirs.push(...ROOK);
        for (const o of dirs) {
          for (let x = f + o[0], y = r + o[1]; onBoard(x, y); x += o[0], y += o[1]) {
            const tv = this.sq[y * 8 + x];
            if (tv === 0) {
              add(s, y * 8 + x, 0);
              continue;
            }
            if (tv > 0 !== us > 0) add(s, y * 8 + x, 0);
            break;
          }
        }
      }
    }
    return ms;
  }

  private castles(s: number, ms: Move[]): void {
    const us = this.turn;
    const home = us > 0 ? 0 : 56;
    const ks = us > 0 ? cWK : cBK;
    const qs = us > 0 ? cWQ : cBQ;
    if (s !== home + 4 || this.inCheck(us)) return;
    const q = this.sq;
    if ((this.castle & ks) !== 0 && q[home + 5] === 0 && q[home + 6] === 0 && q[home + 7] === us * R &&
      !this.attacked(home + 5, -us) && !this.attacked(home + 6, -us)) ms.push({ from: s, to: home + 6, promo: 0 });
    if ((this.castle & qs) !== 0 && q[home + 3] === 0 && q[home + 2] === 0 && q[home + 1] === 0 && q[home] === us * R &&
      !this.attacked(home + 3, -us) && !this.attacked(home + 2, -us)) ms.push({ from: s, to: home + 2, promo: 0 });
  }

  apply(m: Move): Position {
    const q = this.clone();
    const { from, to } = m;
    const v = q.sq[from];
    const cap = q.sq[to];
    q.sq[from] = 0;
    q.sq[to] = v;
    q.ep = -1;
    if (Math.abs(v) === P) {
      if (to === this.ep && cap === 0 && (from & 7) !== (to & 7)) q.sq[to - 8 * this.turn] = 0;
      if (to - from === 16 || from - to === 16) q.ep = (from + to) >> 1;
      if (m.promo !== 0) q.sq[to] = m.promo * this.turn;
    }
    if (Math.abs(v) === K) {
      if (to - from === 2) {
        q.sq[to - 1] = q.sq[to + 1];
        q.sq[to + 1] = 0;
      } else if (from - to === 2) {
        q.sq[to + 1] = q.sq[to - 2];
        q.sq[to - 2] = 0;
      }
      if (this.turn > 0) q.castle &= ~(cWK | cWQ);
      else q.castle &= ~(cBK | cBQ);
    }
    for (const s of [from, to]) {
      if (s === 0) q.castle &= ~cWQ;
      else if (s === 7) q.castle &= ~cWK;
      else if (s === 56) q.castle &= ~cBQ;
      else if (s === 63) q.castle &= ~cBK;
    }
    if (Math.abs(v) === P || cap !== 0) q.half = 0;
    else q.half++;
    if (this.turn < 0) q.full++;
    q.turn = -this.turn;
    return q;
  }

  legal(): Move[] {
    const out: Move[] = [];
    for (const m of this.pseudo()) {
      if (!this.apply(m).inCheck(this.turn)) out.push(m);
    }
    return out;
  }

  parseUCI(u: string): Move | null {
    for (const m of this.legal()) if (uci(m) === u) return m;
    return null;
  }

  key(): string {
    let ep = -1;
    if (this.ep >= 0) {
      for (const m of this.legal()) {
        if (m.to === this.ep && Math.abs(this.sq[m.from]) === P) {
          ep = this.ep;
          break;
        }
      }
    }
    let s = "";
    for (const v of this.sq) s += String.fromCharCode(v + 8 + 65);
    return s + this.turn + "|" + this.castle + "|" + ep;
  }

  insufficientMaterial(): boolean {
    let minors = 0, knights = 0;
    const bishopColors = [0, 0];
    for (let s = 0; s < 64; s++) {
      const t = Math.abs(this.sq[s]);
      if (t === P || t === R || t === Q) return false;
      if (t === N) { minors++; knights++; }
      if (t === B) { minors++; bishopColors[((s >> 3) + (s & 7)) & 1]++; }
    }
    if (minors <= 1) return true;
    return knights === 0 && (bishopColors[0] === 0 || bishopColors[1] === 0);
  }

  hasMatingMaterial(c: number): boolean {
    let minors = 0;
    for (const v of this.sq) {
      if (v === 0 || v > 0 !== c > 0) continue;
      const t = Math.abs(v);
      if (t === P || t === R || t === Q) return true;
      if (t === N || t === B) minors++;
    }
    return minors >= 2;
  }
}

const KNIGHT = [[1, 2], [2, 1], [2, -1], [1, -2], [-1, -2], [-2, -1], [-2, 1], [-1, 2]];
const KING = [[1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]];
const BISHOP = [[1, 1], [-1, 1], [-1, -1], [1, -1]];
const ROOK = [[1, 0], [0, 1], [-1, 0], [0, -1]];

function onBoard(f: number, r: number): boolean {
  return f >= 0 && f < 8 && r >= 0 && r < 8;
}

function sqName(s: number): string {
  return String.fromCharCode(97 + (s & 7)) + String.fromCharCode(49 + (s >> 3));
}

export function uci(m: Move): string {
  return sqName(m.from) + sqName(m.to) + (m.promo ? "  nbrq"[m.promo] : "");
}
