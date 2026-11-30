# Decisions

Decisions made during the build that change or add to the other docs. Newest first.

## Phase 2 (30 November 2026)

1. **Recovery can be typed in.** Whoop arrives in Phase 4. Until then the score from the Whoop app is entered on Today (source `manual`), and it wins over the Health estimate. Order of preference: Whoop, typed, estimated.

2. **No schema change in Phase 2.** Everything new fits version 1:
   - Adjustments live in `AdaptationEvent` (kind, rule, inputs, a JSON payload, message).
   - Whether a past session was adjusted, for progression rule P4, is derived from its events rather than stored on the log.
   - The R4 target reduction is derived from `rest` events.
   - `WeeklyReview` is not frozen yet: weeks are computed live. Freezing comes with schema version 2, when the server needs it (Phase 3).

3. **How events change a session.**
   - A swap (R3) exchanges the `plannedSessionId` of the two scheduled sessions; undo exchanges them back.
   - A move (M2, M4) creates a new `ScheduledSession` with origin `engine`; the missed one stays missed.
   - A merge (M3) and moved hangs or prehab (R2a, M6) are overlays read by `Store.effectiveSteps`.
   - The plan itself is never edited.

4. **Each missed session is reshuffled once**, in day order, when first marked missed. ADAPTATION.md said one reshuffle per day; that wording was changed.

5. **Test vectors 4, 10, 11 and 12 were corrected.** As written they contradicted the spacing rules (Monday moved to Wednesday makes five training days in a row with this split). The rules stand; the vectors now match them. M4's choice of what to drop is spelled out in ADAPTATION.md §5.

6. **The minimum workout carries the prehab stage.** Its shoulder block is replaced by the current stage's exercises, so the 12 minutes always move the prehab forward.

7. **Automatic shoulder swaps show everywhere the session is shown:** Today, live logging, and the plan's session detail (which is headed "What you'll do"). The Plan tab's week list still shows the plan as written.

8. **Tabs are Today, Plan, Week, History.** Trends arrive in Phase 4 and will take History's place, with History moving behind Today's toolbar as DESIGN.md says.

9. **Session times can be set by hand** from Today and from a plan session's detail, so reminders work before Claude writes times (Phase 3).

10. **Debug hook for the missed-session rules.** `ChalkDebugSweepDay` (0 to 6) runs the sweep as if it were that day this week at 10 am, so moves and drops can be checked on any day. Debug builds only.

11. **HealthKit entitlement.** The app now carries the HealthKit capability. A device build needs a team with HealthKit enabled on the App ID.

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
