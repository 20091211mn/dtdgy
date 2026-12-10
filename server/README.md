# Chess server

Stand-alone Go server (standard library only) for online play: accounts (guest token), Glicko-2 ratings
(bullet / blitz / rapid, start 1200), matchmaking by rating, server-side rules + clocks, draw/resign,
reconnect (45 s grace), leaderboard and recent-game history. Accounts are kept in one JSON file.

    cd server && go test ./... && go run . -addr :8080 -data data/accounts.json

Endpoints: `GET /ws` (WebSocket, JSON frames), `GET /healthz`, `GET /stats`.

## Deploy on an Oracle Cloud Always Free VM (Ubuntu or Oracle Linux)

1. Create an Always Free VM (Ampere A1: 2 OCPU / 12 GB is the current free allowance). Open ports 80 and 443
   in the VCN security list **and** in the VM firewall (`sudo iptables`/`firewalld`).
2. Install Docker (`curl -fsSL https://get.docker.com | sh`), then:

        git clone <this repo> && cd <repo>/server
        docker build -t chessd .
        docker run -d --name chessd --restart unless-stopped -p 127.0.0.1:8080:8080 -v chessdata:/data chessd

3. TLS (needed so phones can use `wss://`): point a DNS name at the VM (a free one from duckdns.org works) and
   run Caddy, which gets certificates automatically:

        # /etc/caddy/Caddyfile
        chess.example.com {
            reverse_proxy 127.0.0.1:8080
        }

4. In the GitHub repo add a **variable** (Settings → Secrets and variables → Actions → Variables)
   `SERVER_URL = wss://chess.example.com/ws`. New builds then use it as the default server.
   (Players can also type the address on the "Play online" screen.)

Oracle may reclaim Always Free VMs that stay idle; keep it busy or check on it, and back up `/data/accounts.json`.
