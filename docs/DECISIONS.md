# Decisions

Decisions made during the build that change or add to the other docs. Newest first.

## Phase 1 (30 November 2026)

1. **ChalkCore compiles into the app target.** ARCHITECTURE.md §3 describes it as its own layer, and it is, by folder. It becomes a framework in Phase 5, when the widget extension needs to share it. Nothing outside `App/ChalkCore` may be imported by it in the meantime, so the split stays a move, not a rewrite.

2. **Plan sessions carry a `dayOffset`.** DATA_MODEL.md had no way to say which weekday a template session falls on. `PlannedSession.dayOffset` (0 Monday to 6 Sunday, nil for the minimum workout) fills that gap. A plan's weeks repeat as a cycle from `Plan.startDate`; `Store.ensureWeekScheduled` turns the template into `ScheduledSession`s for the week being viewed.

3. **Progression is stored on the planned exercise, not as a separate `ProgressionRule`.** `PlannedExercise.progressionRaw` plus the exercise's `defaultIncrement` is all Phase 1 needs. A `ProgressionRule` entity can be added later without migrating logs.

4. **Small field additions** beyond DATA_MODEL.md: `PlannedSession.detail` and `place`; `PlannedBlock.setRestSeconds`; `WorkoutLog.plannedSessionId` and `name`; `SetLog`, `ClimbLog`, `HangLog` gain `loggedAt`. All are additive.

5. **Sessions can be started from the Plan tab, any day.** Shifts move. Doing a session on another day counts as that week's entry for it (its `ScheduledSession` is marked done). Doing the minimum workout counts for today. This is a manual version of the M2 "move" rule that Phase 2 automates.

6. **Live state is written to SwiftData as it happens.** Every ticked set, climb and hang set is saved at once, so a killed app resumes the open workout from Today. A workout with nothing logged still saves as partial if you choose Save; Discard removes it (soft delete, kept in export).

7. **Bodyweight exercises show "BW" for zero added load** in the set cells, "+25 lb" otherwise. An exercise is bodyweight when its category is climbing strength, it needs no equipment, or it uses a pull-up bar or dip bars.

8. **Large text sizes.** Plan rows and step lists stack vertically at accessibility sizes. The seven-day week strip is capped at xxLarge and carries a full spoken label per day instead.

9. **Display font not bundled yet.** `Font.display` asks for Bricolage Grotesque and falls back to the system font at the same size. Bundling it needs the font file (OFL, from Google Fonts) added to the app and listed under `UIAppFonts`.

10. **Debug-only demo history.** `DemoHistory` fills two weeks of made-up logs for screenshots when `ChalkDemoHistory` is set in the app's defaults. It is compiled out of release builds.
