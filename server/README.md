# chalk-server

The home server for Chalk: the sync API the app talks to over Tailscale, and the MCP server Claude uses to read your training and write plans and session times. One process, one SQLite file. Design notes are in [`docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md).

```
src/store.ts     records table (every app record as JSON, with a global revision), tokens, change log
src/sync.ts      pull since a revision; push with replay protection and ownership-based conflict rules
src/ops.ts       every operation Claude can perform; the MCP tools call this
src/mcp.ts       MCP tools, prompts and instructions (stateless Streamable HTTP)
src/auth.ts      device, MCP and OAuth-issued bearer tokens; rate limits
src/oauth.ts     OAuth 2.1 for claude.ai connectors (ported from Planner)
src/backup.ts    nightly VACUUM INTO copies with rotation
src/metrics.ts   consistency arithmetic, mirrored in ChalkKit and checked by shared/vectors
src/time.ts      days and weeks in the athlete's time zone; shared scheduled ids
```

## Develop

```bash
npm ci
npm test
TIME_ZONE=America/New_York npm run dev
```

With no tokens set the server is open (development only; it refuses to start that way with `NODE_ENV=production`). Point the app's Settings › Home server at `http://<this Mac's address>:8787` with any token.

## Run it on the Proxmox box

These steps follow Planner's setup, in a container of its own so it has its own Tailscale name and its own Funnel.

1. **Container.** On Proxmox, create an unprivileged Debian 12 LXC named `chalk` (1 core, 512 MB, 4 GB is plenty). Give it `/dev/net/tun` for Tailscale, the same way as Planner's container.

2. **Node and Tailscale.** Inside it, install Node 22.13 or newer (Node 24 LTS is fine) and Tailscale, then `tailscale up` and name the machine `chalk`.

3. **Code.** The repository has no remote yet. Either push it somewhere private and `git clone` it to `/opt/chalk`, or copy it across:
   ```bash
   rsync -a --exclude node_modules --exclude build --exclude .build ./ root@chalk:/opt/chalk/
   ```
   Then:
   ```bash
   useradd --system --home /opt/chalk --shell /usr/sbin/nologin chalk
   install -d -o chalk -g chalk -m 700 /var/lib/chalk
   chown -R chalk:chalk /opt/chalk
   cd /opt/chalk/server && runuser -u chalk -- npm ci && runuser -u chalk -- npm run build
   ```

4. **Secrets.** `install -m 600 deploy/chalk.env.example /etc/chalk.env`, then fill it in. Make each token with `openssl rand -base64 32`. `TIME_ZONE` must be yours: days and weeks are counted in it.

5. **Service.**
   ```bash
   install -m 644 deploy/chalk.service /etc/systemd/system/chalk.service
   systemctl daemon-reload && systemctl enable --now chalk
   curl http://127.0.0.1:8787/healthz
   ```

6. **Two front doors.**
   - Tailnet only, for the app: `tailscale serve --bg --https=8443 http://127.0.0.1:8787`. In the app: Settings › Home server, address `https://chalk.<tailnet>.ts.net:8443`, token `DEVICE_TOKEN`.
   - Public, for Claude, through Funnel on 443, three paths only:
     ```bash
     tailscale funnel --bg --set-path /mcp http://127.0.0.1:8787/mcp
     tailscale funnel --bg --set-path /oauth http://127.0.0.1:8787/oauth
     tailscale funnel --bg --set-path /.well-known http://127.0.0.1:8787/.well-known
     ```
     The server also answers 404 to anything else that arrives through Funnel, so `/api` stays private even if a path is published by mistake.

7. **Check from outside the tailnet** (phone on cellular): `https://chalk.<tailnet>.ts.net/.well-known/oauth-authorization-server` returns JSON whose addresses start with your `PUBLIC_URL`, and `https://chalk.<tailnet>.ts.net/api/status` returns 404.

8. **Backups.** The server copies the database nightly to `BACKUP_DIR` and keeps `BACKUP_KEEP`. Add the container to the Proxmox nightly `vzdump` job as well. `POST /api/backup` (device token) takes one now.

Update later with `/opt/chalk/server/deploy/update.sh` (pull, test, build, restart).

## Connect Claude

- **Claude Code:** `claude mcp add --transport http chalk https://chalk.<tailnet>.ts.net/mcp --header "Authorization: Bearer <MCP_TOKEN>"`.
- **claude.ai and the Claude apps:** Customize › Connectors › Add custom connector, URL `https://chalk.<tailnet>.ts.net/mcp`, no header, then Connect. Chalk's sign-in page opens: enter `APP_PASSWORD` and choose read and change, or read only.

Claude also needs your Planner connector to book times: the prompts (`plan_next_week`, `weekly_review`, `reschedule_week`) tell it to book in Planner first, then call `schedule_session` with the Planner event id.

## Tools

Read: `get_today`, `get_week`, `get_plan`, `list_logs`, `get_exercise_history`, `get_prs`, `get_climbing_summary`, `get_recovery`, `get_consistency`, `get_weekly_review`, `list_adaptations`, `list_exercises`, `get_shoulder_status`.

Write: `create_plan`, `update_plan`, `set_week`, `upsert_session`, `delete_session`, `schedule_session`, `unschedule_session`, `move_session`, `upsert_exercise`, `set_prehab_stage`, `log_workout`, `edit_log`, `update_settings`.

A read-only token (`MCP_READ_TOKEN`, or a connector approved as read only) sees only the read tools.

## Sync contract

- `GET /api/sync?since=<rev>&limit=500` returns `{records, cursor, more}`: changed records and tombstones in revision order.
- `POST /api/sync` takes `{mutations: [{mutationId, entity, id, baseRev, updatedAt, data}]}` and returns a result per mutation with the record as it now stands. A replayed `mutationId` changes nothing.
- Conflicts by ownership: logs, adaptation events, recovery and settings are last-write-wins; the plan keeps the server's copy when Claude changed it after the phone's `baseRev` (the phone's version goes to `change_log`); scheduled sessions merge by field, Claude's time and Planner link with the phone's status.
