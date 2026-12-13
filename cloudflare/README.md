# Online server on Cloudflare (free, no card)

Same protocol and rules as `../server` (Go), but runs as one Cloudflare Durable Object, so it needs no VM,
no TLS setup and never "sleeps" while players are connected. Accounts/ratings live in the object's SQLite storage.

## Deploy from GitHub only (works from a phone)
1. Create a free account at https://dash.cloudflare.com/sign-up (no payment card needed).
   In the dashboard open **Workers & Pages** once and pick a `workers.dev` subdomain when asked.
2. Copy your **Account ID** (Workers & Pages page, right column).
3. Create an API token: My Profile → API Tokens → Create Token → template **Edit Cloudflare Workers**.
4. In the GitHub repo: Settings → Secrets and variables → Actions → **Secrets**, add
   `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`.
5. Run the workflow **Deploy online server (Cloudflare)** (Actions tab → Run workflow).
   Its log prints the URL, like `https://chess-server.<you>.workers.dev`.
6. Add a **Variable** `SERVER_URL` = `wss://chess-server.<you>.workers.dev/ws`, then run the game build again.

## Limits of the free plan (Cloudflare Durable Objects)
100k requests/day (WebSocket messages count 1:20), 100k row writes/day (only 2 per finished game), 5 GB storage.
Roughly 10k+ games/day. Games in progress live in memory: a redeploy or crash ends running games (accounts are safe).

## Tests
`node --experimental-strip-types test/run.ts` (Node 22): perft, Glicko-2, matchmaking, full game flow, persistence.
