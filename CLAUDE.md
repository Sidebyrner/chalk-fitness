# CLAUDE.md: Chalk

A personal iOS app (with a Mac companion) that keeps one person consistent with climbing and lifting around irregular work shifts, and holds the training plan Claude writes for him.

---

## 0. Read this first

**The one-sentence product:** open the app, and within a few seconds know exactly what to do today, already adjusted for how recovered you are, with a 12 minute version one tap away.

**What this is not**
- Not a plan generator. Claude writes plans through the MCP server; the in-app builder is the fallback. No in-app AI in v1.
- Not a wearable dashboard. Whoop and Apple Health own biometrics. Chalk reads them and acts.
- Not a calendar. Planner owns the calendar. Claude books workout times there and writes them into Chalk.
- Not a product. One user, no accounts, no onboarding, no App Store requirements. Hard-coding his setup is fine.

**User context**
- Shift work, irregular day and night shifts. Trains 5 days a week: climbing gym about twice, commercial gym for lifting.
- Goals for the next 3 to 6 months: consistency first, then climbing progression, then strength and physique.
- A shoulder that needs looking after. See §5.
- Consistency breaks for three reasons, and each has a feature that answers it:
  1. Fatigue and poor recovery → recovery-aware scaling (`docs/ADAPTATION.md`).
  2. Walking in without a plan → the Today screen.
  3. Competing projects → the minimum workout (10 to 15 minutes, always counts).

**Private context.** Personal details (job, injury history, time zone) live in `CLAUDE.local.md`, which is gitignored. Read it if it exists.

**The docs.** This file is the product spec and build plan. The other four are `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md`, `docs/DESIGN.md` and `docs/ADAPTATION.md`. Decisions made during the build go in `docs/DECISIONS.md` (create it when the first one arises). What it's like to use the app, and what got in the way, goes in `docs/FIELD_NOTES.md`: read it before changing the app, and turn open notes into fixes or Ship Log backlog items. The evidence and planning rules behind the climbing routines are in `docs/CLIMBING.md`, and behind the swimming track in `docs/SWIMMING.md`, with the research behind each swim drill in `docs/SWIM_DRILLS.md`. The step 1 mock is `mock/chalk.html`.

---

## 1. Build methodology

Prototype-first, five files, then phases.

1. Single-file HTML mock (`mock/chalk.html`). Done. Direction chosen: Chalk & Slate in light mode, Night Shift in dark mode.
2. This package.
3. SwiftUI build in the phases of §9. **Each phase must leave an app that is usable on its own.** Do not start a phase until the previous phase's checklist is ticked.

---

## 2. Stack and constraints

- **App:** SwiftUI multiplatform (iOS first, macOS in Phase 6), SwiftData, WidgetKit, ActivityKit, HealthKit (read only), Swift Charts. Swift 6, strict concurrency complete. XcodeGen (`project.yml`), bundle prefix `co.connor`, bundle id `co.connor.chalk`, App Group `group.co.connor.chalk`.
- **Logic:** `ChalkKit`, a local Swift package that imports only Foundation, never calls `Date()` (time is passed in), and carries the tests.
- **Server:** `server/`, TypeScript on Node 22, Express, zod, SQLite through `node:sqlite`, `@modelcontextprotocol/sdk`. One operations layer behind both the sync API and the MCP tools. Modelled on `../planner`.
- **Hosting:** a new Proxmox LXC on the home server, systemd service, reached over Tailscale.
- **No third-party Swift packages** unless a phase checklist names one.
- **Never write to Apple Health.**
- **No push notifications.** Reminders are local (§6.6).

---

## 3. Integrations

| Source | What | Where it runs |
|---|---|---|
| Apple Health | Workouts, heart rate, sleep, HRV, resting HR. Read only. Garmin data arrives here. | Phone |
| Whoop API (v2) | Recovery, strain, sleep | Server (OAuth and polling) |
| Strava | Activities: runs, rides, anything recorded there | Server (OAuth and polling) |
| Planner MCP | Calendar blocks. Chalk never calls it; Claude does, then calls Chalk's `schedule_session` | Claude |

Running, cycling, snowboarding and other sports are imported and count toward consistency. They are not programmed in v1. Swimming is the one exception: it is programmed as a pool block after lifting sessions and on swim-only days (`docs/SWIMMING.md`, Phase 10).

---

## 4. Core domains

- **Plan:** plan → weeks → sessions → blocks → exercises, with progression rules.
- **Schedule:** a session on a date, optionally with a clock time from Planner.
- **Logs:** lifting sets, climbs, hangboard sets, shoulder check-ins.
- **Recovery:** one snapshot per day from Whoop, or an estimate from Health.
- **Adaptation:** an overlay of logged, undoable adjustments. The base plan is never rewritten by the engine.
- **Activities:** imported and deduplicated workouts from other sports.
- **Consistency:** sessions per week, plan adherence, minutes per week, daily streak.

---

## 5. Shoulder

Handled three ways, all required:

1. **A dedicated prehab track** with its own stages and progression, attached to sessions and to the minimum workout. It never takes a training day and is never dropped.
2. **Shoulder accessories inside lifting days** (face pulls, external rotation, scapular work) as a distinct block type.
3. **Caution flags** on risky movements (heavy overhead pressing, dips, wide-grip work, anything behind the neck) with a suggested substitute. Advisory by default; a pain check-in of 3/10 or more makes substitution automatic for 7 days.

Prehab is not physiotherapy. The app makes no medical claims and never tells the user to push through pain.

---

## 6. Features

### 6.1 Today (home)
Answers "what do I do today" before anything else: the scheduled session, recovery-adjusted, with what changed and why, one tap to start, and the minimum workout as the second button. Below: the exercise list and the week strip.

### 6.2 Logging
Two modes: live tap-through during a session, and quick entry or editing afterward.
- **Lifting:** exercise, sets, reps, weight, RPE. Rest timer. Last-time values and PR hints inline.
- **Climbing:** per climb: grade, style (boulder, top rope, lead, spray wall), attempts, sent. Hangboard: edge, grip, load, hang and rest seconds, reps, sets, with a running timer. Campus and weighted pull-up work log as sets.

### 6.3 Training plan
Created and edited two ways: by Claude through MCP (primary), and by the in-app builder (templates, weekly split, exercise selection, progression rules). Planning logic sits behind a `PlanAuthor` protocol so on-device inference can be added later without touching the views.

### 6.4 Adaptation
Rules-based, transparent, undoable. Full rules and test vectors in `docs/ADAPTATION.md`.

### 6.5 Consistency
All four measures are tracked. Surfaces: weekly scorecard (planned vs done), streaks, and trends (volume, grades, strength, adherence against recovery). The streak is the centre of the app's pull (Phase 11): a mascot whose mood follows the day, a streak on Today and the widget, one earned freeze, and a training day that runs until 4 am.

### 6.6 Notifications
Local only. Workout reminders fire from the scheduled times Claude writes; a weekly summary fires on Sunday evening. On a training day that is still unanswered, three nudges escalate toward the deadline and stop the moment the day counts; the morning after a missed day says the streak is lost (Phase 11). The app keeps the next 14 days scheduled and rebuilds them on opening Today, in background app refresh, and after plan, schedule and Settings changes.

### 6.7 Widgets and Live Activity
Today's session on the home and lock screen, with the streak and the mascot, whose mood worsens through an unanswered day without the app being opened. A Live Activity during an active session: current exercise, set, rest timer (date-based, no push).

### 6.8 Mac app
Same code and sync. Focused on charts, history and plan editing. No HealthKit on the Mac; it reads recovery through sync.

### 6.9 Export
CSV and JSON for all data.

---

## 7. Screens

Tabs: **Today, Plan, Week, Trends.** Live logging is a full-screen cover started from Today. History and Settings are reached from Today's toolbar. The mock is the reference for content and hierarchy.

---

## 8. Copy and tone

Two voices (decided 15 December 2026, see `docs/DECISIONS.md`):

- **The coach** speaks for the plan, adaptation, recovery, the shoulder and logging. Calm, second person, present tense. Describe, do not judge. Every automatic change says what changed and why in one or two short sentences, with the number that caused it.
- **The mascot** speaks for the streak: nudges, the widget, the morning after a missed day, the finish celebration. It is allowed pressure, guilt and loss: "Three days, and I'm starting to crack. Twelve minutes fixes it."

Both voices: no exclamation marks, no emoji, no medical claims.

Two guardrails override the mascot every time:

1. **Never push through pain.** After a pain check-in of 3/10 or more, or on a red recovery day, the pressure asks only for the 12 minute version or offers a rest day, and says the streak holds either way.
2. **Rest always counts.** Planned rest days, engine rest days and the minimum workout keep the streak. The mascot sleeps on rest days and says nothing guilty.

Examples and rules in `docs/DESIGN.md` §6.

---

## 9. Build plan and definition of done

### Phase 1: Daily driver (local only)
- [x] XcodeGen project, `ChalkKit` package, SwiftData models with `VersionedSchema`, UUID ids and `updatedAt` on every record
- [x] Seeded data: exercise library with shoulder flags and substitutes, a 5 day split, the prehab track, the minimum workout
- [x] Today screen with start and minimum fallback
- [x] Live lifting log with rest timer and last-time values
- [x] Live climbing log and hangboard timer
- [x] Quick entry and editing of past sessions; history list
- [x] JSON export
- [x] Works in airplane mode (no networking code exists yet); light, dark and large Dynamic Type checked
- [x] Bundle Bricolage Grotesque (see `docs/DECISIONS.md`, "Display font")
- [ ] Two weeks of real use on a device before Phase 2

### Phase 2: Recovery and consistency
- [x] HealthKit read; estimated recovery from sleep, HRV and resting HR (built; not yet checked against real Health data on a device)
- [x] Typed-in recovery, for the Whoop score until Phase 4
- [x] Adaptation engine in `ChalkKit` passing every vector in `docs/ADAPTATION.md`
- [x] "What changed and why" on Today, with undo and "do it as planned"
- [x] Missed-session reshuffle
- [x] Shoulder check-in and prehab stage progression
- [x] Weekly scorecard, streak, PRs
- [x] Local reminders from manually set times (built; delivery not yet seen on a device); CSV export

### Phase 3: Server, sync, MCP
- [x] `server/` with ops layer, SQLite store, sync API, bearer auth
- [x] App outbox and sync engine; two-writer test passes
- [x] MCP tools and prompts; OAuth for claude.ai; Funnel guard so only `/mcp`, `/oauth`, `/.well-known` answer publicly
- [x] Claude writes a plan and a session time; the phone pulls both (checked end to end against a local server)
- [x] Nightly backup
- [x] Deploy to the Proxmox LXC and publish the Funnel paths (`server/README.md`)
- [ ] Connect Claude to the MCP connector and run `plan_next_week` once
- [ ] See a reminder fire from a time Claude set, on a device

### Phase 4: Imports and trends
- [x] Whoop and Strava OAuth and polling on the server (built and tested against stand-in providers; not yet connected to the real accounts)
- [x] Deduplication; imported sports count toward consistency
- [x] Trends with Swift Charts; adherence against recovery
- [x] Health workouts upload as activity sources; schema version 2 with a lightweight migration
- [x] Register and connect Chalk's Whoop app (`server/README.md`); Strava skipped for now, its API needs a paid subscription
- [ ] See one real workout recorded by the watch, Strava and Whoop arrive as one activity

### Phase 5: Glanceable
- [x] Home and lock screen widgets (Lock Screen sizes built; not yet seen on a device)
- [x] Live Activity for the active session
- [x] In-app plan builder

### Phase 6: Mac
- [x] macOS target: charts, history, plan editing (checked on screen; Release build in /Applications)
- [x] Weekly summary notification and review polish (tap-to-open not yet seen on a device)

### Phase 7: Moves and flexible workouts
- [x] Movement patterns, animated figures and default prescriptions in `ChalkKit`, with tests
- [x] Schema version 4 (exercise pattern, `WorkoutLogItem`); sync and server support; library top-up
- [x] Moves library and detail on iOS and Mac; "Add moves" in the session editor fills sets, reps and block
- [x] In a live workout: add, swap and skip moves, and "How it's done"; changes survive a relaunch
- [x] "Start something else" on Today: pick moves, start empty, or any plan session
- [x] Save a workout as a session, from the finish sheet or History
- [ ] Check the figures and live changes on a device, in dark mode and at large Dynamic Type

### Phase 8: Growth
- [x] P5 overload (reps hold, weight climbs, bigger step when reps are beaten), with vectors
- [x] Training blocks: phase pattern on the plan, overlay on steps, B4 forced deload, Today line, plan editor section
- [x] Harder versions: ladders, G1 and G2 suggestions, accept and undo
- [x] Strength by movement in Trends, shared vectors with the server
- [x] MCP `get_block_review`, `set_block`, prompt `review_block`; `set_week` keeps routines
- [x] Write the routine library and the snowboard block to the real plan (`server/scripts/routines.py`, `docs/ROUTINES.md`)
- [x] Change any day of the week from the Plan tab on the phone: swap, move, add a routine, rest day
- [x] Show the block line on the Mac's Today screen
- [ ] Run `review_block` with Claude when the first block ends (around 18 January 2027)
- [ ] See a step-up suggestion and a deload week (from 14 December) on a device

### Phase 9: Climbing circuits
- [x] Research-based climbing routines with evidence labels (`docs/CLIMBING.md`), generated by `server/scripts/routines.py`
- [x] `Circuit` in `ChalkKit` (rounds, on the minute, timed intervals) with tests; schema version 6 (`circuit`, `ClimbLog.plannedBlockId`); sync and MCP `upsert_session` support
- [x] Live circuit screen: round counter with round rest, or a clock for timed circuits
- [x] Open climbing from "Start something else" and as a block
- [x] "Choose for <day>" sheet on the Plan tab: swap, move, grouped routines, spacing warnings
- [ ] Write the eight climbing routines to the real plan
- [ ] Run a 4x4 and an open climbing session at the gym on a device

### Phase 10: Swimming
- [x] Swimming research with evidence labels, the 26 week progression and drill cards (`docs/SWIMMING.md`)
- [ ] S0: Claude writes each week's swims into the lifting sessions' notes; Garmin and Whoop swims count as imports
- [x] S1: `SwimPace` (CSS, pace, validity), `SwimProgress`, `SwimDrill`, swim rules W1 to W8 (ADAPTATION.md §14) with vectors in `ChalkKit`; `shared/vectors/swim.json`
- [x] S2: schema version 7 (`BlockType.swim`, swim fields on `PlannedBlock`, `SwimLog`, `SessionKind.swim`), a `swim` colour token, sync, server, `upsert_session` and `log_workout` swims, `get_swim_summary`, dedup claims one activity per sport family, shared swim vectors
- [x] S3: "After: pool" checklist with "Done as planned", the swim edit sheet, quick entry, "Start something else → Swim", the Live Activity line, swims in History on iPhone and Mac (Mac builds; not yet seen on screen)
- [x] S4: W rules on Today with "what changed and why" and undo; swim trends (metres a week, longest continuous, CSS, 100 m) (Mac Trends builds; not yet seen on screen)
- [x] S5: write the swim library with `routines.py` and add swim blocks to the lifting routines (phase 1 written 14 December 2026; `server/README.md` "Swims in the plan")
- [ ] See one swim after a leg day on a device, with the Garmin and Whoop swim merged into that log and counted once
- [ ] Run the week 10 CSS test and see it in Trends

### Phase 11: Builder, retention and swim drills
Three tracks after a shared pre-step, built one after another on one branch and folded into the docs on 15 December 2026 (DECISIONS.md, "Builder, retention and swim drills").
- [x] P0: tone rules rewritten (§8, DESIGN.md §6, DECISIONS.md), schema version 8 (`SwimLog.drill`, `SwimLog.feel`), `App/Chalk/Swim` in the Mac target
- [x] Track A, builder: one-screen session builder with inline trays, drag between blocks, duplicate and undo, draft until content, derived defaults, length estimate and coverage, pool composer and circuit presets, move suggestions
- [x] Track B, retention: Chip (a chalk block, until a rendered stone character is ready), 4 am day end and earned freeze on phone and server, decaying widget, streak on Today, Week and the Mac, three escalating nudges and quiet hours, finish celebration
- [x] Track C, swim drills: researched catalogue in `shared/swim-drills.json`, drill names everywhere, drill logging with feel, drills library and detail with a side-on swimmer, W6 drill swap, rotation dry run in `routines.py`
- [x] Integration: the notes folded into the docs, the builder's drill row opens the drill's page, "Browse swim drills" on the Plan menu
- [x] Run the Mac app on screen: Today with the streak card, the builder and Swim drills checked on 15 December against the real store (migrated to schema 8, backed up beside it first), and the Release in /Applications rebuilt
- [x] Restore the 53 pool blocks a sync push emptied on 14 December, and stop an updated build pushing empty new fields (FIELD_NOTES.md, 15 December)
- [x] Install this build on the phone (15 December, 12:31: it re-pulled once and sent nothing)
- [ ] On the phone: build a six-move session from a rest day, see the nudges arrive and clear after a finish, the Lock Screen and circular widgets, the Live Activity summary and the celebration, and log a drill and see it in History, its page and the export
- [ ] Decide with Connor: Today and the widget following the 4 am day, the morning-after notice surviving an early open, single arm on W5 days, and writing the drill rotation to the real plan

---

## 10. Out of scope for v1

Nutrition, supplements, alcohol tracking, social or sharing, in-app AI, Apple Watch app, writing to Apple Health, programmed running or cycling plans (swimming is programmed, see Phase 10), push notifications, EventKit access, Kilter/Moon/Tension board integration.

---

## 11. Decisions taken before build

1. **Backend is the Planner pattern, not PocketBase.** One TypeScript service; one operations layer for the app and for Claude.
2. **Whoop and Strava tokens live on the server.** Chalk gets its own Whoop app registration, separate from Nocturne's.
3. **Adaptation runs on the phone only; deduplication on the server only; metrics on both,** checked against one shared set of test vectors.
4. **Reminders are local only.** Revisit APNs only if stale reminders become a real problem.
5. **No EventKit.** Planner owns the calendar.
6. **Design:** Chalk on stone (December 2026), which replaced Chalk & Slate and Night Shift. See `docs/DESIGN.md` and `docs/DECISIONS.md`.
7. **Open:** whether Nocturne's training section is retired once Chalk reaches Phase 2.

---

## Build & visual QA

- Use MobileBuildMCP tools instead of raw xcodebuild/xcrun/simctl. Project and scheme defaults go in `.mobilebuildmcp/config.yaml`. Run `xcodegen generate` if the project is stale.
- After any UI change: build and run in the simulator, then screenshot (and `snapshot_ui`) every affected screen. Check spacing, alignment, type, color, Dark Mode and Dynamic Type before calling it done.
- For single-view tweaks, use the Xcode MCP's SwiftUI preview rendering (needs Xcode open) instead of a full build.
- For the macOS build, run it and use Peekaboo to screenshot the app window. Check it against macOS conventions, not just the iOS layout.
- Check Apple's Human Interface Guidelines and current SwiftUI docs through Sosumi instead of relying on memory.
- `ChalkKit` changes: run `swift test` in `ChalkKit/`. Server changes: run `npm test` in `server/`.
- Commit messages are plain imperative sentences, no prefixes.
