# Architecture

Section numbers like (§6.6) refer to `CLAUDE.md`.

## 1. Shape

```
 iPhone (SwiftUI)                         Home server: Proxmox LXC, systemd
 ┌─────────────────────────────┐          ┌──────────────────────────────────────┐
 │ Views: Today, Log, Plan,    │          │ chalk-server (TypeScript, Node 22)   │
 │        Week, Trends         │          │                                      │
 │ ChalkCore: SwiftData store, │  tailnet │  /api  sync + REST  ─┐               │
 │   HealthKitReader, Outbox,  │◀────────▶│  /mcp  MCP tools    ─┼─▶ ops layer ─▶ SQLite
 │   SyncEngine, Notifications │  HTTPS   │  /oauth (Claude)    ─┘      ▲        │
 │ ChalkKit (pure Swift):      │          │  importers: Whoop, Strava ──┘        │
 │   adaptation, progression,  │          │  nightly backup (VACUUM INTO)        │
 │   metrics, grades           │          └───────────▲──────────────────────────┘
 │ Widgets + Live Activity     │                      │ Tailscale Funnel: only
 └──────────▲──────────────────┘                      │ /mcp, /oauth, /.well-known
            │ read only                               │
     Apple Health                         Claude (claude.ai, Code, mobile)
                                            └─ also talks to Planner MCP for times
 Mac app: same SwiftUI code and sync, no HealthKit
```

## 2. Repository layout

```
CLAUDE.md
docs/            ARCHITECTURE, DATA_MODEL, DESIGN, ADAPTATION, (DECISIONS)
mock/chalk.html
project.yml      XcodeGen
App/
  Chalk/         SwiftUI views, one folder per tab plus Live/
  ChalkCore/     Store/ Services/ Sync/ Design/ Seed/
  ChalkWidgets/  widgets and the Live Activity
  ChalkMac/      the Mac app's shell (sidebar, Today, two-column Plan, Settings); the rest is shared
  Shared/        compiled into both the app and the widgets: colour tokens, the widget snapshot, the Live Activity attributes
ChalkKit/        Sources/ChalkKit/{Domain,Engine}  Tests/
server/
  src/           store.ts ops.ts api.ts mcp.ts auth.ts oauth.ts backup.ts
                 integrations/{whoop,strava}.ts  dedup.ts metrics.ts
  deploy/        chalk.service update.sh
shared/vectors/  JSON test vectors read by both ChalkKit and server tests
```

## 3. Layers on the phone

- **Views** read SwiftData through `@Query` and call intent methods on `@Observable` models. No business rules in views.
- **ChalkCore** owns persistence and side effects: the SwiftData container (shared with widgets through the App Group), HealthKit, notifications, sync.
- **ChalkKit** owns every rule: adaptation, progression, PR detection, consistency metrics, grade conversion. It takes plain value types and a `now` parameter and returns plain value types. It is the only place these rules exist on the phone.
- **Planning seam (§6.3):** `protocol PlanAuthor { func proposeWeek(context:) async throws -> WeekDraft }`. v1 has one conformer, the template-based builder. A local-inference author can be added later.

## 4. Data flow on open

1. Load today from SwiftData and render at once. The screen never waits on the network.
2. In parallel: read HealthKit since the last anchor; pull from the server if reachable.
3. Pick today's recovery: the Whoop snapshot from the server if present, otherwise the estimate from Health.
4. Run the adaptation engine. Write any new `AdaptationEvent`s.
5. Rebuild local notifications for the next 14 days.
6. Push the outbox.

Every step can fail without stopping the others. The plan always shows.

## 5. Server

One process. `ops.ts` holds every operation (create plan, schedule session, upsert log, and so on) and is the only code that touches `store.ts`. `api.ts` and `mcp.ts` are thin front ends over it, so the app and Claude obey the same rules. Every write records the actor (app, mcp, engine, import) in the change log.

Reused from `../planner/src/server`: the store and migration approach, `auth.ts`, `oauth.ts`, the Funnel request filter in `app.ts`, `backup.ts`, and `deploy/`.

## 6. Sync

- **Identity:** UUIDs made on the client. Every synced record has `updatedAt`, a server-assigned increasing `rev`, and `deletedAt`.
- **Pull:** `GET /api/sync?since=<rev>` returns changed records and tombstones in `rev` order, paged.
- **Push:** `POST /api/sync` with an ordered list of mutations `{mutationId, entity, id, baseRev, updatedAt, data}`. Every write is an upsert; a delete is an upsert with `deletedAt` set. The server applies each once (replays of a `mutationId` are no-ops) and returns each record as it now stands, which the phone writes back.
- **Outbox:** derived. The phone hashes each record's fields and pushes any whose hash differs from the last one sent or received (`App/ChalkCore/Sync/SyncEngine.swift`). Nothing has to remember to enqueue, and a failed sync just runs again.
- **Shared ids:** a template session's entry on a day has the same id on both sides (`StableId.scheduled`, `scheduledId`), so either may create it first.
- **Storage:** the server keeps every record as JSON in one `records` table with a global revision (`server/src/store.ts`). See `server/README.md` for the full contract and setup.

### Conflict handling: by ownership

| Records | Writers | Rule |
|---|---|---|
| Logs (`WorkoutLog`, `SetLog`, `ClimbLog`, `HangLog`, `ShoulderCheckIn`) | Phone; Claude only through `log_workout` / `edit_log` | Last write wins per record |
| Plan (`Plan` … `PlannedExercise`, `Exercise`, `PrehabTrack`) | Both | Push carries `baseRev`. If the server has moved on, the server copy of that session wins; the app shows "Plan updated by Claude" and the losing edit is kept in the change log |
| `ScheduledSession` | Both, different fields | Claude owns `startAt`, `endAt`, `plannerEventId`; the phone owns `status`. Merged by field |
| `AdaptationEvent` | Phone only | No conflict |
| `RecoverySnapshot` | Server (Whoop), phone (estimate) | Keyed by date and source; both kept, Whoop preferred |
| `Activity` | Server (dedup) | The phone may change only `countsTowardConsistency`; it cannot create one |
| `ActivitySource` | Server (Whoop, Strava), phone (Health) | Last write wins; the server keeps `activityId`, which it assigns |

## 7. Integrations

**Apple Health (phone).** Read-only authorisation for workouts, heart rate, sleep analysis, HRV (SDNN) and resting HR. Anchored queries; observer queries with background delivery for workouts and sleep, which also give the app a chance to sync. Start from `../Nocturne/App/NocturneCore/Services/HealthKitReader.swift`. Normalised workouts and daily recovery inputs are uploaded so Claude can see them.

**Estimated recovery (phone).** From Health sleep, HRV and resting HR against a 14 day baseline, ported from Nocturne's `ProxyRecovery`. It is a different `source`, always labelled "Estimated".

**Whoop and Strava (server, `server/src/integrations/`).** OAuth runs on the server: the client secret stays off the device, rotating refresh tokens have one holder, and Claude sees fresh data even when the phone is closed. The app asks `/api/integrations/<provider>/link` for a one-time sign-in link and opens it in Safari; the redirect URL is the tailnet HTTPS address. Tokens are encrypted at rest (AES-256-GCM, `INTEGRATION_KEY`). Poll every 30 minutes; no webhooks in v1. Whoop uses v2 endpoints only (recovery, sleep, cycles, workouts). Chalk has its own Whoop app registration. Setup is in `server/README.md`.

**Health workouts (phone, `HealthWorkouts.swift`).** The last 60 days are read on each refresh and written as `ActivitySource` records (source health) with ids derived from the workout's UUID. They sync up; the server merges them.

## 8. Deduplication (server, `dedup.ts`)

1. **Exact:** same source and external id; or a Health sample whose source bundle is Strava or Whoop when that provider's copy is already imported.
2. **Fuzzy:** same sport family, and either overlap of at least 70% of the shorter activity or start times within 5 minutes.
3. A match attaches as another `ActivitySource` on the same `Activity`. Field priority: distance and elevation from Strava, heart rate and strain from Whoop, duration from the original recorder.
4. An in-app `WorkoutLog` overlapping an imported workout links to it and counts once.

Offline, the phone counts its own logs plus Health workouts and reconciles on the next pull.

## 9. MCP server

Stateless Streamable HTTP at `/mcp`: a fresh server and transport per POST, tools registered with zod schemas and `readOnlyHint`. A read-only token registers only the read tools.

- **Read:** `get_today`, `get_week`, `get_plan`, `list_logs`, `get_exercise_history`, `get_prs`, `get_climbing_summary`, `get_recovery`, `list_activities`, `get_consistency`, `get_weekly_review`, `list_adaptations`, `list_exercises`, `get_shoulder_status`.
- **Write:** `create_plan`, `update_plan`, `set_week`, `upsert_session`, `delete_session`, `schedule_session`, `unschedule_session`, `move_session`, `upsert_exercise`, `set_prehab_stage`, `log_workout`, `edit_log`, `set_activity_counts`, `update_settings`.
- **Prompts:** `plan_next_week`, `weekly_review`, `reschedule_week`. Each tells Claude to book times through Planner first, then call `schedule_session` with the start, end and Planner event id.
- `get_today` says whether the phone has run adaptation yet, because Claude may be looking at the unadjusted day.
- The server `instructions` string states the shoulder constraints and the rule that the engine overlays the plan.

**Auth.** Bearer tokens (full or read-only, rate limited) for Claude Code and for the app's device token. OAuth with a password consent page for claude.ai connectors.

**Reach.** Tailscale Funnel exposes `/mcp`, `/oauth` and `/.well-known` on 443. Requests carrying `Tailscale-Funnel-Request` for any other path get 404. `/api` and the provider redirects are served on the tailnet only.

## 10. Notifications

Local only. `NotificationScheduler` rebuilds from `ScheduledSession` on every sync: one reminder per session with a clock time (30 minutes before, configurable), and a Sunday evening weekly summary whose text is computed at the last sync. iOS caps pending local notifications at 64; 14 days stays well under it.

## 11. Widgets and Live Activity

Widgets read a snapshot the app writes to the App Group (`App/Shared/WidgetSnapshot.swift`; see DECISIONS.md, Phase 5), covering today as adjusted and the next six days, and are reloaded when it changes. The Live Activity is started and updated by the app during a session; the rest timer uses a date-based timer so it counts down without updates. Start from `../planner/apple/Planner/LiveActivities.swift`. Its buttons (Done, Skip rest, Next move) are `LiveActivityIntent`s in `App/Shared/SessionActivityIntents.swift`: the widget draws them, and they run in the app's process, where `LiveActivityRouter` hands them to the open `LiveSessionModel`, or builds one from the store when the app wasn't showing the workout.

## 12. Privacy and backup

No analytics, no third-party SDKs. The phone talks to one host, the home server. The server talks to Whoop and Strava. Nightly `VACUUM INTO` backups with rotation, plus the Proxmox snapshot. Export (JSON, CSV) is available on the phone from Phase 1.
