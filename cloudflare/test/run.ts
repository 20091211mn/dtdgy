import assert from "node:assert/strict";
import { Position } from "../src/chess.ts";
import { newRating, update } from "../src/glicko.ts";
import { Hub, type Account, type Storage } from "../src/hub.ts";

function perft(p: Position, d: number): number {
  if (d === 0) return 1;
  let n = 0;
  for (const m of p.legal()) n += perft(p.apply(m), d - 1);
  return n;
}
for (const [fen, d, n] of [
  ["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 4, 197281],
  ["r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", 3, 97862],
  ["8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", 4, 43238],
  ["r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", 3, 9467],
] as [string, number, number][]) {
  assert.equal(perft(Position.fromFEN(fen)!, d), n, fen);
}
console.log("ok: perft");

const a = newRating(), b = newRating();
const na = update(a, b, 1), nb = update(b, a, 0);
assert(na.r > 1200 && nb.r < 1200 && na.rd < 350);
assert(Math.abs(update(a, b, 0.5).r - 1200) < 1e-6);
console.log("ok: glicko");

class Mem implements Storage {
  m = new Map<string, Account>();
  loadAll() { return [...this.m.values()].map((x) => JSON.parse(JSON.stringify(x))); }
  save(x: Account) { this.m.set(x.token, JSON.parse(JSON.stringify(x))); }
}
function fake(hub: Hub) {
  const got: any[] = [];
  const ws = { send: (s: string) => got.push(JSON.parse(s)), close: () => {} };
  const c = hub.connect(ws);
  return {
    c, got,
    send: (o: object) => hub.handle(c, JSON.stringify(o)),
    take: (t: string) => { const i = got.findIndex((m) => m.t === t); assert(i >= 0, "missing " + t); return got.splice(i, 1)[0]; },
    has: (t: string) => got.some((m) => m.t === t),
  };
}

const store = new Mem();
const hub = new Hub(store);
const x = fake(hub), y = fake(hub);
x.send({ t: "hello", name: "alice" }); y.send({ t: "hello", name: "bob" });
const wx = x.take("welcome");
assert.equal(wx.name, "alice"); assert.equal(wx.ratings.blitz.r, 1200);
const dup = fake(hub); dup.send({ t: "hello", name: "ALICE" });
assert.notEqual(dup.take("welcome").name.toLowerCase(), "alice");
x.send({ t: "queue", base: 300, inc: 0 }); y.send({ t: "queue", base: 300, inc: 0 });
const gx = x.take("game"), gy = y.take("game");
assert.equal(gx.id, gy.id); assert.equal(gx.color, -gy.color); assert.equal(gx.cat, "blitz");
const [white, black] = gx.color === 1 ? [x, y] : [y, x];
white.send({ t: "move", uci: "e2e5" });
white.take("illegal");
black.send({ t: "move", uci: "e7e5" });
assert(black.has("error"), "not your turn");
for (const [p, u] of [[white, "f2f3"], [black, "e7e5"], [white, "g2g4"], [black, "d8h4"]] as const) {
  p.send({ t: "move", uci: u });
}
const ex = x.take("end");
assert.equal(ex.result, "0-1"); assert.equal(ex.reason, "checkmate");
assert(ex.wdelta < 0 && ex.bdelta > 0);
x.send({ t: "history" });
assert.equal(x.take("history").games[0].moves.length, 4);
// persistence: a new hub on the same store knows the account and rating
const hub2 = new Hub(store);
const z = fake(hub2); z.send({ t: "hello", token: wx.token });
const wz = z.take("welcome");
assert.equal(wz.name, "alice"); assert.equal(wz.ratings.blitz.games, 1);
console.log("ok: hub game flow + persistence");

// draw offer + resign + abort
const p = fake(hub), q = fake(hub);
p.send({ t: "hello", name: "pp1" }); q.send({ t: "hello", name: "qq1" });
p.send({ t: "queue", base: 600, inc: 5 }); q.send({ t: "queue", base: 600, inc: 5 });
const gp = p.take("game"); q.take("game");
const [w2, b2] = gp.color === 1 ? [p, q] : [q, p];
w2.send({ t: "resign" });
assert.equal(w2.take("end").reason, "aborted");
b2.take("end");
p.send({ t: "queue", base: 600, inc: 5 }); q.send({ t: "queue", base: 600, inc: 5 });
const gp2 = p.take("game"); q.take("game");
const [w3, b3] = gp2.color === 1 ? [p, q] : [q, p];
for (const [pl, u] of [[w3, "e2e4"], [b3, "e7e5"]] as const) pl.send({ t: "move", uci: u });
w3.send({ t: "draw", kind: "offer" });
b3.take("draw_offer");
b3.send({ t: "draw", kind: "accept" });
const ed = w3.take("end");
assert.equal(ed.result, "1/2-1/2"); assert.equal(ed.reason, "agreement");
console.log("ok: abort and draw by agreement");

// rating-range matchmaking: far-apart ratings don't pair immediately
const r1 = fake(hub), r2 = fake(hub);
r1.send({ t: "hello", name: "rr1" }); r2.send({ t: "hello", name: "rr2" });
r1.c.acc!.ratings.rapid = { r: 2000, rd: 60, vol: 0.06, games: 50 };
r1.send({ t: "queue", base: 900, inc: 0 }); r2.send({ t: "queue", base: 900, inc: 0 });
assert(!r1.has("game") && !r2.has("game"), "rating gap keeps them apart");
r1.send({ t: "cancel" }); r2.send({ t: "cancel" });
r1.take("queued"); assert(r1.has("unqueued"));
console.log("ok: matchmaking range");
{
  const pa = fake(hub), pb = fake(hub); pa.send({ t: "hello", name: "pfa" }); pb.send({ t: "hello", name: "pfb" });
  pa.send({ t: "profile", avatar: 7, country: "ly" }); pb.send({ t: "profile", avatar: 99, country: "zzz" });
  pa.send({ t: "queue", base: 600, inc: 0 }); pb.send({ t: "queue", base: 600, inc: 0 });
  const g = pa.take("game") as any;
  assert(g.wav === 7 || g.bav === 7, "avatar in snapshot");
  assert(g.wcc === "ly" || g.bcc === "ly", "country in snapshot");
  assert(g.wav === 12 || g.bav === 12, "avatar clamped");
  console.log("ok: profile avatar/country");
}
{
  const a = fake(hub), b = fake(hub), w = fake(hub);
  a.send({ t: "hello", name: "spa" }); b.send({ t: "hello", name: "spb" }); w.send({ t: "hello", name: "spw" });
  a.send({ t: "profile", avatar: 3, country: "ly", photo: "QUJD" }); b.send({ t: "profile", avatar: 4, country: "eg", photo: "bad photo!" });
  a.send({ t: "queue", base: 600, inc: 0 }); b.send({ t: "queue", base: 600, inc: 0 });
  const ga = a.take("game") as any, gb = b.take("game") as any;
  assert(ga.wph === "QUJD" || ga.bph === "QUJD", "photo in snapshot");
  assert(ga.wph === "" || ga.bph === "", "invalid photo rejected");
  const white = ga.color > 0 ? a : b;
  const wg = ga.color > 0 ? ga : gb;
  white.send({ t: "move", uci: "e2e4" });
  w.send({ t: "live" });
  const lv = w.take("live") as any;
  assert(lv.games.length >= 1, "live list");
  const id = lv.games.find((x: any) => x.id === wg.id).id;
  w.send({ t: "watch", id });
  const sg = w.take("game") as any;
  assert(sg.color === 0 && sg.moves.length === 1, "spectator snapshot");
  const black = ga.color > 0 ? b : a;
  black.send({ t: "move", uci: "e7e5" });
  assert(w.has("move"), "spectator receives moves");
  white.send({ t: "resign" });
  assert(w.has("end"), "spectator receives end");
  console.log("ok: photo + spectating");
}
hub.stats();
process.exit(0);
