// End-to-end test: two clients play fool's mate over the real server.
const url = process.env.URL || "ws://127.0.0.1:18080/ws";
function client(name) {
  const ws = new WebSocket(url);
  const q = [], waiters = [];
  ws.onmessage = (e) => { const m = JSON.parse(e.data); const w = waiters.findIndex(f => f(m)); if (w >= 0) waiters.splice(w, 1); else q.push(m); };
  const open = new Promise(r => ws.onopen = r);
  return {
    ws, name, open,
    send: (o) => ws.send(JSON.stringify(o)),
    next: (t, ms = 5000) => new Promise((res, rej) => {
      const i = q.findIndex(m => m.t === t); if (i >= 0) return res(q.splice(i, 1)[0]);
      const to = setTimeout(() => rej(new Error("timeout waiting " + t + " for " + name)), ms);
      waiters.push(m => m.t === t ? (clearTimeout(to), res(m), true) : false);
    }),
  };
}
const assert = (c, m) => { if (!c) { console.error("FAIL:", m); process.exit(1); } else console.log("ok:", m); };
const a = client("alice"), b = client("bob");
await Promise.all([a.open, b.open]);
a.send({ t: "hello", name: "alice" }); b.send({ t: "hello", name: "bob" });
const wa = await a.next("welcome"), wb = await b.next("welcome");
assert(wa.name === "alice" && wa.ratings.blitz.r === 1200, "welcome with 1200 rating");
a.send({ t: "queue", base: 300, inc: 0 }); b.send({ t: "queue", base: 300, inc: 0 });
const ga = await a.next("game"), gb = await b.next("game");
assert(ga.id === gb.id && ga.color === -gb.color && ga.cat === "blitz", "matched into one blitz game");
const white = ga.color === 1 ? a : b, black = ga.color === 1 ? b : a;
white.send({ t: "move", uci: "e2e5" });
await white.next("illegal"); assert(true, "illegal move rejected");
await white.next("game");
const seq = [[white, "f2f3"], [black, "e7e5"], [white, "g2g4"], [black, "d8h4"]];
for (const [p, u] of seq) {
  p.send({ t: "move", uci: u });
  const m1 = await a.next("move"), m2 = await b.next("move");
  assert(m1.uci === u && m2.uci === u, "move " + u + " broadcast");
}
const ea = await a.next("end"), eb = await b.next("end");
assert(ea.result === "0-1" && ea.reason === "checkmate", "fool's mate detected: " + ea.result);
const loser = white === a ? ea : ea;
assert(ea.wdelta < 0 && ea.bdelta > 0, "ratings moved: " + ea.wdelta + "/" + ea.bdelta);
a.send({ t: "leaderboard", cat: "blitz" }); const lb = await a.next("leaderboard");
assert(Array.isArray(lb.rows), "leaderboard responds");
a.send({ t: "history" }); const hist = await a.next("history");
assert(hist.games.length === 1 && hist.games[0].moves.length === 4, "history saved");
// reconnect with token resumes nothing after game end, but account persists
const a2 = client("alice2"); await a2.open;
a2.send({ t: "hello", token: wa.token }); const w2 = await a2.next("welcome");
assert(w2.name === "alice" && w2.ratings.blitz.games === 1, "token login keeps account");
console.log("ALL OK"); process.exit(0);
