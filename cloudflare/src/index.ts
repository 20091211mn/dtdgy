// Cloudflare Worker entry + Durable Object that hosts the whole chess hub.
import { DurableObject } from "cloudflare:workers";
import { Hub, type Account, type Storage } from "./hub.ts";

interface Env {
  HUB: DurableObjectNamespace;
}

class SqlStorage implements Storage {
  sql: any;
  constructor(sql: any) {
    this.sql = sql;
    sql.exec("CREATE TABLE IF NOT EXISTS accounts (token TEXT PRIMARY KEY, data TEXT NOT NULL)");
  }
  loadAll(): Account[] {
    const out: Account[] = [];
    for (const row of this.sql.exec("SELECT data FROM accounts")) {
      try {
        out.push(JSON.parse(row.data as string));
      } catch {
        /* skip corrupt row */
      }
    }
    return out;
  }
  save(a: Account): void {
    this.sql.exec("INSERT INTO accounts (token, data) VALUES (?, ?) ON CONFLICT(token) DO UPDATE SET data = excluded.data",
      a.token, JSON.stringify(a));
  }
}

export class ChessHub extends DurableObject {
  hub: Hub;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.hub = new Hub(new SqlStorage(ctx.storage.sql));
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/stats") {
      return new Response(JSON.stringify(this.hub.stats()), { headers: { "content-type": "application/json" } });
    }
    if (request.headers.get("Upgrade") !== "websocket") return new Response("ok");
    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    server.accept();
    const c = this.hub.connect({ send: (s: string) => server.send(s), close: () => { try { server.close(1008, "bye"); } catch { /* closed */ } } });
    server.addEventListener("message", (ev: MessageEvent) => {
      if (typeof ev.data === "string" && ev.data.length < 65536) this.hub.handle(c, ev.data);
    });
    const gone = () => this.hub.disconnect(c);
    server.addEventListener("close", gone);
    server.addEventListener("error", gone);
    return new Response(null, { status: 101, webSocket: client });
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/healthz") return new Response("ok");
    if (url.pathname === "/ws" || url.pathname === "/stats") {
      const stub = env.HUB.get(env.HUB.idFromName("main"));
      return stub.fetch(request);
    }
    return new Response("Chess server. Connect to /ws", { status: 200 });
  },
};
