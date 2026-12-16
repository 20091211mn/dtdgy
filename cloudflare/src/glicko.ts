// Glicko-2 (port of server/glicko.go). New players start at 1200 / RD 350.
export interface Rating {
  r: number;
  rd: number;
  vol: number;
  games: number;
}

export function newRating(): Rating {
  return { r: 1200, rd: 350, vol: 0.06, games: 0 };
}

export function provisional(x: Rating): boolean {
  return x.games < PROVISIONAL_GAMES;
}

/** Like chess.com: the first 5 games move the rating a lot, afterwards RD is capped so a
 * win between equal players is worth about +11 (and a loss about -11). */
const PROVISIONAL_GAMES = 5;
const SETTLED_RD = 65;
const SCALE = 173.7178;
const TAU = 0.5;
const gf = (phi: number) => 1 / Math.sqrt(1 + (3 * phi * phi) / (Math.PI * Math.PI));

/** Rating of `me` after one game against `opp` (score 1, 0.5 or 0). */
export function update(me: Rating, opp: Rating, score: number): Rating {
  const mu = (me.r - 1500) / SCALE;
  const phi = me.rd / SCALE;
  const muJ = (opp.r - 1500) / SCALE;
  const phiJ = opp.rd / SCALE;
  const g = gf(phiJ);
  const e = 1 / (1 + Math.exp(-g * (mu - muJ)));
  const v = 1 / (g * g * e * (1 - e));
  const delta = v * g * (score - e);
  const a = Math.log(me.vol * me.vol);
  const f = (x: number) => {
    const ex = Math.exp(x);
    return (ex * (delta * delta - phi * phi - v - ex)) / (2 * Math.pow(phi * phi + v + ex, 2)) - (x - a) / (TAU * TAU);
  };
  let A = a;
  let Bv: number;
  if (delta * delta > phi * phi + v) Bv = Math.log(delta * delta - phi * phi - v);
  else {
    let k = 1;
    while (f(a - k * TAU) < 0) k++;
    Bv = a - k * TAU;
  }
  let fA = f(A), fB = f(Bv);
  for (let i = 0; Math.abs(Bv - A) > 1e-6 && i < 100; i++) {
    const C = A + ((A - Bv) * fA) / (fB - fA);
    const fC = f(C);
    if (fC * fB <= 0) {
      A = Bv;
      fA = fB;
    } else fA /= 2;
    Bv = C;
    fB = fC;
  }
  const sigma = Math.exp(A / 2);
  const phiStar = Math.sqrt(phi * phi + sigma * sigma);
  const phiN = 1 / Math.sqrt(1 / (phiStar * phiStar) + 1 / v);
  const muN = mu + phiN * phiN * g * (score - e);
  let rd = Math.min(350, Math.max(45, phiN * SCALE));
  const games = me.games + 1;
  if (games >= PROVISIONAL_GAMES) rd = Math.min(rd, SETTLED_RD);
  return { r: muN * SCALE + 1500, rd, vol: sigma, games };
}
