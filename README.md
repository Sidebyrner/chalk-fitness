# Chalk

A personal iOS and Mac app for climbing and lifting around an irregular work schedule. Open it and you know what to do today, already adjusted for how recovered you are, with a 12 minute version one tap away.

Chalk is built for one person: someone who trains five days a week (climbing twice, lifting three times) around day and night shifts, and who wants consistency more than anything else. Claude writes the training plan. The app runs it, adapts it, and logs it.

**Swift 6 · SwiftUI · SwiftData · WidgetKit · ActivityKit · HealthKit · TypeScript · SQLite · MCP**

<p align="center">
  <img src="docs/screenshots/today-light.png" width="260" alt="Today in light mode: recovery 63, a lower body session eased back a little, with Start workout and a 12 minute version">
  &nbsp;
  <img src="docs/screenshots/today-dark.png" width="260" alt="The same Today screen in the dark Night Shift theme">
  &nbsp;
  <img src="docs/screenshots/week-light.png" width="260" alt="The Week scorecard: two of five planned sessions done, 155 minutes, a six day streak">
</p>
<p align="center"><sub>Today, in Chalk & Slate (light) and Night Shift (dark), and the weekly scorecard. Demo data.</sub></p>

---

## Chalk and Planner work as one system

Chalk is half of a pair. **[Planner](https://github.com/Sidebyrner/planner)** holds the calendar and tasks; Chalk holds the training. Neither app calls the other. Claude sits between them, connected to both over MCP, and does the joining.

```
                 ┌──────────────────────────┐
                 │          Claude          │
                 │ (claude.ai, Code, phone) │
                 └──────┬────────────┬──────┘
               MCP      │            │      MCP
     ┌──────────────────▼───┐    ┌───▼────────────────────┐
     │       Planner        │    │         Chalk          │
     │ shifts, tasks, free  │    │ plan, sessions, logs,  │
     │ time, booked blocks  │    │ recovery, consistency  │
     └──────────────────────┘    └───────────┬────────────┘
                                             │ sync
                                    iPhone · Mac · widgets
```

A typical week:

1. You ask Claude to plan next week. It reads your training from Chalk (`get_week`, `get_consistency`, `get_recovery`) and your shifts from Planner.
2. It finds free time around work: about an hour for lifting, 90 minutes for climbing, 48 hours between hard climbing days.
3. It books each workout as a block in Planner, then calls Chalk's `schedule_session` with the same time and the Planner event id.
4. Your phone pulls the times and schedules local reminders. The workout is on your calendar and in your training app, and both point at the same block.
5. When a shift moves, the `reschedule_week` prompt moves the Planner blocks and the Chalk sessions together, and tells you which session to drop if something no longer fits.

The calendar stays in one place, the training stays in another, and Claude keeps them in step.

---

## What it does

<p align="center">
  <img src="docs/screenshots/weight-light.png" width="260" alt="The weight picker: 95 lb on a drag ruler, with plates drawn on the bar and 10 + 5 a side on the 65 lb safety bar">
  &nbsp;
  <img src="docs/screenshots/move-figure.gif" width="260" alt="An animated figure doing a safety-bar squat, with the quads and glutes glowing">
  &nbsp;
  <img src="docs/screenshots/trends-dark.png" width="260" alt="Trends: sessions each week against the target, and adherence against recovery">
</p>
<p align="center"><sub>The weight picker, a move figure that lights up the muscles worked, and Trends.</sub></p>

**Today.** The scheduled session, adjusted for recovery, with what changed and why in one sentence and an undo. One tap to start, and the minimum workout (shoulder prehab and mobility, about 12 minutes) as the second button. It always counts.

**Live logging.** Sets, reps, weight and RPE with a rest timer, last-time values and PR hints. A weight picker with a drag ruler and plates loading onto a drawn bar. Climbing logs per climb (grade, style, attempts, sent), a hangboard timer, and circuits like 4x4s with round counters. A Live Activity on the Lock Screen and Dynamic Island logs the next set without opening the app.

**Adaptation.** A rules engine eases, swaps or reshuffles sessions based on recovery and missed days. Every change is an overlay with a reason and an undo; the base plan is never rewritten. The rules and their test vectors are in [`docs/ADAPTATION.md`](docs/ADAPTATION.md).

**Progression.** Reps hold while weight climbs, with a bigger step when you beat the rep range. Training blocks with planned and forced deloads. Harder versions of moves suggested when you are ready.

**Recovery.** Whoop recovery from the server, or an estimate from Apple Health sleep, HRV and resting heart rate against a 14 day baseline.

**A weak shoulder, handled.** A prehab track that progresses on its own, shoulder accessories on every lifting day, and caution flags on risky movements with a safer substitute. A pain check-in of 3/10 or more makes substitution automatic for a week.

**Consistency.** Weekly scorecard, streaks, PRs, and trends with Swift Charts. Runs, rides and snowboard days from Apple Health, Whoop and Strava are deduplicated into one activity each and count toward the week.

**Moves library.** Animated figures for each movement pattern that light up the muscles worked.

**Widgets, reminders, export.** Home and Lock Screen widgets, local reminders from the times Claude books, a Sunday summary, and JSON and CSV export of everything.

---

## How it is built

```
 iPhone and Mac (SwiftUI)                 Home server (Node 22, systemd)
 ┌─────────────────────────────┐          ┌──────────────────────────────────┐
 │ Today · Plan · Week · Trends│  tailnet │ /api   sync                      │
 │ SwiftData + outbox sync     │◀────────▶│ /mcp   30 tools, 4 prompts ─▶ ops ─▶ SQLite
 │ ChalkKit: adaptation,       │  HTTPS   │ /oauth for Claude connectors     │
 │   progression, metrics      │          │ Whoop and Strava importers       │
 │ Widgets + Live Activity     │          │ nightly backups                  │
 └──────────▲──────────────────┘          └──────────────▲───────────────────┘
            │ read only                                  │ only /mcp, /oauth and
      Apple Health                                       │ /.well-known are public
                                                      Claude
```

- **`ChalkKit`** is a pure Swift package: the adaptation engine, progression, metrics and grades. It imports only Foundation and never reads the clock, so every rule is tested with fixed dates.
- **`App/`** is one SwiftUI codebase for iPhone, Mac and widgets, generated with XcodeGen. No third-party Swift packages.
- **`server/`** is one TypeScript service with a single operations layer behind both the sync API and the MCP tools, so the app and Claude can never disagree about what an action does. It follows the same pattern as Planner.
- **`shared/vectors`** holds test vectors that both the Swift and TypeScript code must pass, so consistency numbers match on the phone, the Mac and in Claude.
- The phone owns adaptation, the server owns deduplication, and Claude owns session times. Sync resolves conflicts by who owns each field.
- Nothing is ever written to Apple Health. No push notifications, no analytics, no accounts.

More detail: [Architecture](docs/ARCHITECTURE.md) · [Data model](docs/DATA_MODEL.md) · [Design](docs/DESIGN.md) · [Adaptation rules](docs/ADAPTATION.md) · [Climbing evidence](docs/CLIMBING.md) · [Decisions](docs/DECISIONS.md) · [Field notes](docs/FIELD_NOTES.md)

---

## Build in public

Chalk is built with Claude Code, one phase at a time, and each phase has to leave an app that is usable on its own. The full spec and checklist live in [`CLAUDE.md`](CLAUDE.md). [`docs/FIELD_NOTES.md`](docs/FIELD_NOTES.md) records what using it at the gym is actually like and what got fixed because of it.

| Phase | | Status |
| --- | --- | --- |
| 1 | Daily driver: Today, live logging, history, offline | Done |
| 2 | Recovery, adaptation, shoulder track, scorecard | Done |
| 3 | Server, sync, MCP, OAuth for Claude | Done |
| 4 | Whoop, Strava, deduplication, trends | Done |
| 5 | Widgets, Live Activity, plan builder | Done |
| 6 | Mac app | Done |
| 7 | Moves library, animated figures, flexible workouts | Done |
| 8 | Progressive overload, training blocks, deloads | Done |
| 9 | Climbing circuits and research-based routines | In progress |

---

## Run it

The app needs Xcode 16 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
```

```bash
open Chalk.xcodeproj
```

The app works fully offline on one device. The server is optional and adds sync, the Mac app, imports and the MCP connector.

```bash
cd server && npm ci && npm test
```

```bash
cd ChalkKit && swift test
```

Server setup, including Tailscale, the Claude connector and Whoop, is in [`server/README.md`](server/README.md).

---

Chalk is a personal project, released under the [MIT License](LICENSE). It makes no medical claims; the shoulder work is prehab, not physiotherapy.
