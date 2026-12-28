// Game hub: accounts, matchmaking, games, clocks (port of server/hub.go + store.go).
// Pure logic: no Cloudflare APIs, so it runs under Node for tests.
import { Position, uci } from "./chess.ts";
import { newRating, provisional, update, type Rating } from "./glicko.ts";

export interface Sock {
  send(s: string): void;
  close(): void;
}

export interface GameRec {
  id: string; white: string; black: string; result: string; reason: string;
  cat: string; moves: string[]; base: number; inc: number; at: number;
}

export interface Account {
  token: string;
  name: string;
  avatar?: number;
  country?: string;
  photo?: string;
  created: number;
  ratings: Record<string, Rating>;
  recent: GameRec[];
}

export interface Storage {
  loadAll(): Account[];
  save(a: Account): void;
}

interface Client {
  ws: Sock;
  acc: Account | null;
  game: Game | null;
  watching: Game | null;
  queue: QueueEntry | null;
  winStart: number;
  count: number;
  dead: boolean;
}

interface QueueEntry { c: Client; base: number; inc: number; rating: number; at: number }

interface Game {
  id: string;
  white: Account;
  black: Account;
  wc: Client | null;
  bc: Client | null;
  pos: Position;
  moves: string[];
  keys: Map<string, number>;
  base: number;
  inc: number;
  cat: string;
  clock: [number, number]; // ms remaining
  lastTick: number;
  timer: any;
  offer: number;
  ended: boolean;
  abandon: [any, any];
  spec: Set<Client>;
}

const CATS = ["bullet", "blitz", "rapid"];

export function category(base: number, inc: number): string {
  const est = base + 40 * inc;
  return est < 180 ? "bullet" : est < 600 ? "blitz" : "rapid";
}

const validTC = (b: number, i: number) =>
  Number.isInteger(b) && Number.isInteger(i) && b >= 30 && b <= 3 * 3600 && i >= 0 && i <= 60;

export function validPhoto(p: string): boolean {
  return p.length <= 24000 && /^[A-Za-z0-9+/=]*$/.test(p);
}

export function validName(n: string): boolean {
  return /^[A-Za-z0-9_]{3,16}$/.test(n);
}

function randHex(bytes: number): string {
  const a = new Uint8Array(bytes);
  crypto.getRandomValues(a);
  return [...a].map((x) => x.toString(16).padStart(2, "0")).join("");
}

const idx = (c: number) => (c > 0 ? 0 : 1);

export class Hub {
  store: Storage;
  byTok = new Map<string, Account>();
  byName = new Map<string, Account>();
  online = new Map<Account, Client>();
  games = new Map<string, Game>();
  byAcc = new Map<Account, Game>();
  queue: QueueEntry[] = [];
  started = Date.now();
  played = 0;
  tick: any = null;

  constructor(store: Storage) {
    this.store = store;
    for (const a of store.loadAll()) {
      this.byTok.set(a.token, a);
      this.byName.set(a.name.toLowerCase(), a);
    }
  }

  // ---- connection lifecycle -------------------------------------------------
  connect(ws: Sock): Client {
    return { ws, acc: null, game: null, watching: null, queue: null, winStart: Date.now(), count: 0, dead: false };
  }

  disconnect(c: Client): void {
    if (c.dead) return;
    c.dead = true;
    this.dequeue(c);
    this.unwatch(c);
    const a = c.acc;
    if (!a) return;
    if (this.online.get(a) === c) this.online.delete(a);
    const g = c.game;
    if (!g || g.ended) return;
    const col = g.white === a ? 1 : -1;
    if (col > 0) g.wc = null;
    else g.bc = null;
    this.cli(g, -col)?.ws.send(JSON.stringify({ t: "opp_left", grace: 45 }));
    g.abandon[idx(col)] = setTimeout(() => {
      if (g.ended || this.cli(g, col)) return;
      if (g.moves.length < 2) this.finish(g, "*", "aborted");
      else this.finish(g, col > 0 ? "0-1" : "1-0", "abandoned");
    }, 45000);
  }

  private send(c: Client | null, v: object): void {
    if (!c || c.dead) return;
    try {
      c.ws.send(JSON.stringify(v));
    } catch {
      c.dead = true;
    }
  }

  private cli(g: Game, color: number): Client | null {
    return color > 0 ? g.wc : g.bc;
  }

  // ---- messages --------------------------------------------------------------
  handle(c: Client, raw: string): void {
    const now = Date.now();
    if (now - c.winStart > 1000) {
      c.winStart = now;
      c.count = 0;
    }
    if (++c.count > 30) {
      c.ws.close();
      return;
    }
    let m: any;
    try {
      m = JSON.parse(raw);
    } catch {
      return;
    }
    if (!m || typeof m !== "object") return;
    if (m.t === "hello") {
      if (c.acc) return;
      const a = this.login(String(m.token ?? ""), String(m.name ?? "").trim());
      this.attach(c, a);
      this.send(c, this.profile(a));
      return;
    }
    const a = c.acc;
    if (!a) return;
    switch (m.t) {
      case "queue":
        if (c.game || !validTC(m.base, m.inc)) return;
        this.enqueue(c, m.base, m.inc);
        break;
      case "cancel":
        this.dequeue(c);
        this.send(c, { t: "unqueued" });
        break;
      case "move":
        if (typeof m.uci === "string") this.handleMove(c, m.uci);
        break;
      case "resign":
        this.resign(c);
        break;
      case "draw":
        this.draw(c, String(m.kind));
        break;
      case "profile":
        a.avatar = Math.min(12, Math.max(1, Math.floor(Number(m.avatar) || 1)));
        a.country = /^[a-z]{2}$/.test(String(m.country ?? "")) ? String(m.country) : "";
        if (typeof m.photo === "string") a.photo = validPhoto(m.photo) ? m.photo : undefined;
        this.store.save(a);
        break;
      case "live":
        this.send(c, { t: "live", games: this.liveGames() });
        break;
      case "watch":
        this.watch(c, String(m.id ?? ""));
        break;
      case "unwatch":
        this.unwatch(c);
        break;
      case "rename":
        if (this.rename(a, String(m.name ?? ""))) this.send(c, this.profile(a));
        else this.send(c, { t: "error", msg: "name unavailable" });
        break;
      case "leaderboard": {
        const cat = CATS.includes(m.cat) ? m.cat : "blitz";
        this.send(c, { t: "leaderboard", cat, rows: this.leaderboard(cat, 50) });
        break;
      }
      case "history":
        this.send(c, { t: "history", games: a.recent });
        break;
      case "ping":
        this.send(c, { t: "pong" });
        break;
    }
  }

  // ---- accounts ----------------------------------------------------------------
  login(token: string, wanted: string): Account {
    const have = token ? this.byTok.get(token) : undefined;
    if (have) return have;
    let name = wanted;
    if (!validName(name) || this.byName.has(name.toLowerCase())) {
      do name = "Player" + randHex(2);
      while (this.byName.has(name.toLowerCase()));
    }
    const a: Account = { token: randHex(16), name, created: Math.floor(Date.now() / 1000), ratings: {}, recent: [] };
    this.byTok.set(a.token, a);
    this.byName.set(name.toLowerCase(), a);
    this.store.save(a);
    return a;
  }

  rename(a: Account, name: string): boolean {
    if (!validName(name)) return false;
    const o = this.byName.get(name.toLowerCase());
    if (o && o !== a) return false;
    this.byName.delete(a.name.toLowerCase());
    a.name = name;
    this.byName.set(name.toLowerCase(), a);
    this.store.save(a);
    return true;
  }

  rating(a: Account, cat: string): Rating {
    return (a.ratings[cat] ??= newRating());
  }

  profile(a: Account): object {
    const rs: Record<string, object> = {};
    for (const cat of CATS) {
      const r = this.rating(a, cat);
      rs[cat] = { r: Math.round(r.r), games: r.games, prov: provisional(r) };
    }
    return { t: "welcome", token: a.token, name: a.name, ratings: rs };
  }

  leaderboard(cat: string, n: number): { name: string; r: number; games: number }[] {
    const rows: { name: string; r: number; games: number }[] = [];
    for (const a of this.byTok.values()) {
      const r = a.ratings[cat];
      if (r && r.games >= 5 && !provisional(r)) rows.push({ name: a.name, r: Math.round(r.r), games: r.games });
    }
    rows.sort((x, y) => y.r - x.r);
    return rows.slice(0, n);
  }

  stats(): object {
    return { online: this.online.size, games: this.games.size, queue: this.queue.length, played: this.played,
      accounts: this.byTok.size, uptime_s: Math.floor((Date.now() - this.started) / 1000) };
  }

  attach(c: Client, a: Account): void {
    const old = this.online.get(a);
    if (old && old !== c) {
      this.send(old, { t: "error", msg: "logged in elsewhere" });
      const g0 = old.game;
      old.ws.close();
      this.disconnect(old);
      if (g0) old.game = null;
    }
    this.online.set(a, c);
    c.acc = a;
    const g = this.byAcc.get(a);
    if (g && !g.ended) {
      c.game = g;
      const col = g.white === a ? 1 : -1;
      if (col > 0) g.wc = c;
      else g.bc = c;
      const t = g.abandon[idx(col)];
      if (t) {
        clearTimeout(t);
        g.abandon[idx(col)] = null;
      }
      if (this.clockRunning(g)) {
        g.clock[idx(g.pos.turn)] -= Date.now() - g.lastTick;
        g.lastTick = Date.now();
      }
      this.send(c, this.snapshot(g, col));
      this.send(this.cli(g, -col), { t: "opp_back" });
    }
  }

  // ---- matchmaking -------------------------------------------------------------
  private enqueue(c: Client, base: number, inc: number): void {
    this.dequeue(c);
    const e: QueueEntry = { c, base, inc, rating: this.rating(c.acc!, category(base, inc)).r, at: Date.now() };
    c.queue = e;
    this.queue.push(e);
    this.send(c, { t: "queued", base, inc });
    this.matchmake();
    if (!this.tick && this.queue.length) this.tick = setInterval(() => this.matchmake(), 1000);
  }

  private dequeue(c: Client): void {
    if (!c.queue) return;
    const i = this.queue.indexOf(c.queue);
    if (i >= 0) this.queue.splice(i, 1);
    c.queue = null;
    if (!this.queue.length && this.tick) {
      clearInterval(this.tick);
      this.tick = null;
    }
  }

  matchmake(): void {
    const now = Date.now();
    for (let i = 0; i < this.queue.length; i++) {
      const a = this.queue[i];
      for (let j = i + 1; j < this.queue.length; j++) {
        const b = this.queue[j];
        if (a.base !== b.base || a.inc !== b.inc || a.c.acc === b.c.acc) continue;
        const wait = Math.max(now - a.at, now - b.at) / 1000;
        if (Math.abs(a.rating - b.rating) <= 100 + 25 * wait) {
          this.queue.splice(j, 1);
          this.queue.splice(i, 1);
          a.c.queue = b.c.queue = null;
          this.startGame(a.c, b.c, a.base, a.inc);
          i--;
          break;
        }
      }
    }
    if (!this.queue.length && this.tick) {
      clearInterval(this.tick);
      this.tick = null;
    }
  }

  private startGame(x: Client, y: Client, base: number, inc: number): void {
    if (Math.random() < 0.5) [x, y] = [y, x];
    const cat = category(base, inc);
    const g: Game = {
      id: randHex(5), white: x.acc!, black: y.acc!, wc: x, bc: y, pos: Position.start(), moves: [],
      keys: new Map(), base, inc, cat, clock: [base * 1000, base * 1000], lastTick: Date.now(),
      timer: null, offer: 0, ended: false, abandon: [null, null], spec: new Set(),
    };
    g.keys.set(g.pos.key(), 1);
    this.games.set(g.id, g);
    this.byAcc.set(g.white, g);
    this.byAcc.set(g.black, g);
    x.game = y.game = g;
    this.send(x, this.snapshot(g, 1));
    this.send(y, this.snapshot(g, -1));
  }

  private snapshot(g: Game, color: number): object {
    const rw = this.rating(g.white, g.cat), rb = this.rating(g.black, g.cat);
    return {
      t: "game", id: g.id, color, base: g.base, inc: g.inc, cat: g.cat, white: g.white.name, black: g.black.name,
      wr: Math.round(rw.r), br: Math.round(rb.r), wprov: provisional(rw), bprov: provisional(rb),
      wav: g.white.avatar ?? 0, bav: g.black.avatar ?? 0, wcc: g.white.country ?? "", bcc: g.black.country ?? "",
      wph: g.white.photo ?? "", bph: g.black.photo ?? "",
      moves: g.moves, wms: g.clock[0], bms: g.clock[1], turn: g.pos.turn,
    };
  }

  private both(g: Game, v: object): void {
    this.send(g.wc, v);
    this.send(g.bc, v);
    for (const s of g.spec) this.send(s, v);
  }

  private liveGames(): object[] {
    const rows: { id: string; white: string; black: string; wr: number; br: number; cat: string; base: number; inc: number; n: number }[] = [];
    for (const g of this.games.values()) {
      if (g.ended || g.moves.length < 1) continue;
      rows.push({ id: g.id, white: g.white.name, black: g.black.name, wr: Math.round(this.rating(g.white, g.cat).r),
        br: Math.round(this.rating(g.black, g.cat).r), cat: g.cat, base: g.base, inc: g.inc, n: g.moves.length });
    }
    rows.sort((x, y) => y.wr + y.br - (x.wr + x.br));
    return rows.slice(0, 30);
  }

  private watch(c: Client, id: string): void {
    const g = this.games.get(id);
    if (!g || g.ended) {
      this.send(c, { t: "error", msg: "game not found" });
      return;
    }
    if (c.game === g) return;
    this.unwatch(c);
    if (g.spec.size >= 200) return;
    g.spec.add(c);
    c.watching = g;
    const snap: any = this.snapshot(g, 0);
    if (this.clockRunning(g)) snap[g.pos.turn > 0 ? "wms" : "bms"] -= Date.now() - g.lastTick;
    snap.spectators = g.spec.size;
    this.send(c, snap);
  }

  private unwatch(c: Client): void {
    if (c.watching) c.watching.spec.delete(c);
    c.watching = null;
  }

  // ---- gameplay ----------------------------------------------------------------
  private clockRunning(g: Game): boolean {
    return g.moves.length >= 2;
  }

  private armTimer(g: Game): void {
    if (g.timer) clearTimeout(g.timer);
    g.timer = null;
    if (!this.clockRunning(g) || g.ended) return;
    const ply = g.moves.length;
    const ms = g.clock[idx(g.pos.turn)];
    g.timer = setTimeout(() => {
      if (g.ended || g.moves.length !== ply) return;
      g.clock[idx(g.pos.turn)] = 0;
      const loser = g.pos.turn;
      if (!g.pos.hasMatingMaterial(-loser)) this.finish(g, "1/2-1/2", "timeout vs insufficient material");
      else this.finish(g, loser > 0 ? "0-1" : "1-0", "timeout");
    }, Math.max(0, ms) + 30);
  }

  private handleMove(c: Client, u: string): void {
    const g = c.game;
    if (!g || g.ended) return;
    const me = g.white === c.acc ? 1 : -1;
    if (g.pos.turn !== me) {
      this.send(c, { t: "error", msg: "not your turn" });
      return;
    }
    const m = g.pos.parseUCI(u);
    if (!m) {
      this.send(c, { t: "illegal", uci: u });
      this.send(c, this.snapshot(g, me));
      return;
    }
    const now = Date.now();
    if (this.clockRunning(g)) {
      const i = idx(me);
      g.clock[i] -= now - g.lastTick;
      if (g.clock[i] <= 0) {
        g.clock[i] = 0;
        this.finish(g, me > 0 ? "0-1" : "1-0", "timeout");
        return;
      }
      g.clock[i] += g.inc * 1000;
    }
    g.lastTick = now;
    g.pos = g.pos.apply(m);
    g.moves.push(uci(m));
    g.offer = 0;
    const k = g.pos.key();
    g.keys.set(k, (g.keys.get(k) ?? 0) + 1);
    this.both(g, { t: "move", uci: uci(m), wms: g.clock[0], bms: g.clock[1], ply: g.moves.length });
    const legal = g.pos.legal();
    if (legal.length === 0 && g.pos.inCheck(g.pos.turn)) this.finish(g, me > 0 ? "1-0" : "0-1", "checkmate");
    else if (legal.length === 0) this.finish(g, "1/2-1/2", "stalemate");
    else if (g.pos.insufficientMaterial()) this.finish(g, "1/2-1/2", "insufficient material");
    else if ((g.keys.get(k) ?? 0) >= 3) this.finish(g, "1/2-1/2", "repetition");
    else if (g.pos.half >= 100) this.finish(g, "1/2-1/2", "fifty-move rule");
    else this.armTimer(g);
  }

  finish(g: Game, result: string, reason: string): void {
    if (g.ended) return;
    g.ended = true;
    if (g.timer) clearTimeout(g.timer);
    for (const t of g.abandon) if (t) clearTimeout(t);
    const aborted = g.moves.length < 2;
    const out: Record<string, any> = { t: "end", result, reason, aborted, wms: g.clock[0], bms: g.clock[1] };
    if (aborted) {
      out.result = "*";
      out.reason = "aborted";
    } else {
      const sw = result === "1-0" ? 1 : result === "0-1" ? 0 : 0.5;
      const rw = this.rating(g.white, g.cat), rb = this.rating(g.black, g.cat);
      const nw = update(rw, rb, sw), nb = update(rb, rw, 1 - sw);
      out.wdelta = Math.round(nw.r) - Math.round(rw.r);
      out.bdelta = Math.round(nb.r) - Math.round(rb.r);
      out.wr = Math.round(nw.r);
      out.br = Math.round(nb.r);
      g.white.ratings[g.cat] = nw;
      g.black.ratings[g.cat] = nb;
      const rec: GameRec = { id: g.id, white: g.white.name, black: g.black.name, result, reason, cat: g.cat,
        moves: g.moves.slice(), base: g.base, inc: g.inc, at: Math.floor(Date.now() / 1000) };
      for (const a of [g.white, g.black]) {
        a.recent.push(rec);
        if (a.recent.length > 30) a.recent.splice(0, a.recent.length - 30);
        this.store.save(a);
      }
      this.played++;
    }
    this.both(g, out);
    for (const s of g.spec) s.watching = null;
    g.spec.clear();
    for (const a of [g.white, g.black]) {
      this.byAcc.delete(a);
      const c = this.online.get(a);
      if (c && c.game === g) c.game = null;
    }
    this.games.delete(g.id);
  }

  private resign(c: Client): void {
    const g = c.game;
    if (!g || g.ended) return;
    if (g.moves.length < 2) this.finish(g, "*", "aborted");
    else this.finish(g, g.white === c.acc ? "0-1" : "1-0", "resignation");
  }

  private draw(c: Client, kind: string): void {
    const g = c.game;
    if (!g || g.ended || g.moves.length < 2) return;
    const me = g.white === c.acc ? 1 : -1;
    const opp = this.cli(g, -me);
    if (kind === "offer" && g.offer === 0) {
      g.offer = me;
      this.send(opp, { t: "draw_offer" });
    } else if (kind === "accept" && g.offer === -me) this.finish(g, "1/2-1/2", "agreement");
    else if (kind === "decline" && g.offer === -me) {
      g.offer = 0;
      this.send(opp, { t: "draw_declined" });
    }
  }
}
