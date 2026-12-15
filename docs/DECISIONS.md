# Decisions

Decisions made during the build that change or add to the other docs. Newest first.

## Builder, retention and swim drills (15 December 2026)

Taken with Connor before Phase 11 (items 1 to 10) and during the build (from item 11). The three tracks (builder, retention, swim drills) came after one shared pre-step and were built one after another on one branch; their notes were folded in here, DESIGN.md §6d to §6f and ARCHITECTURE.md §13 to §15.

1. **Still one user, built to product quality.** Nothing becomes multi-user; the new work is held to the standard of a product strangers would judge.
2. **Retention is deliberate pressure.** Connor asked for Duolingo-level pull, guilt included. CLAUDE.md §8 and DESIGN.md §6 now have two voices: the calm coach for the plan and adaptation, and the mascot for the streak, which may use guilt and loss.
3. **Two guardrails outrank the pressure.** The app never tells him to push through pain: after a pain check-in of 3/10 or more, or on a red recovery day, the mascot asks only for the 12 minute version or offers rest, and says the streak holds. Planned rest days, engine rest days (R4) and the minimum workout always keep the streak, and the mascot says nothing guilty on them.
4. **A new mascot.** Its look was to be chosen from three drawn concepts. Connor found all three too simple and wants a professional render of an original, muscular stone figure (no real likeness), head and shoulders, that melts over an unanswered day. Until that model exists, Chip, a block of chalk drawn in SwiftUI shapes in `App/Shared`, is the mascot (item 15).
5. **The day runs until 4 am.** A workout started before 4 am counts for the day before if that day was still unanswered, because shifts end late. This changes the streak rule on the phone and on the server, with shared vectors.
6. **One earned freeze.** Meeting the weekly target earns one; he holds at most one; it covers one missed day. It is derived from history, not stored.
7. **Three nudges on an unanswered training day**, keyed to the session's time and escalating to a last call before the deadline, plus a morning-after notice when the streak is lost. All local; push stays out of scope.
8. **Accepted loopholes for now.** Clearing today's session late turns the day into rest and keeps the streak. Doing a session the app moved does not repair the missed day; only the freeze does.
9. **Superseded:**
   - Visual pass item 6, "No confetti, no streak language": the finish sheet gets a streak celebration and milestones.
   - Swimming item 8, "Drills are text cards ... not figures": drills get a library, detail screens and a side-on swimmer figure (its own view; `MoveFigure.swift` is still not edited).
   - Phase 5 item 8, "Editing is in place ... with no draft": a new session stays a draft until it has a name or a move (FIELD_NOTES, 30 November). Edits to existing records still save as you go.
   - Phase 5 item 11, changing a block's type: allowed within its family (lifting to lifting, climbing to climbing).
10. **Schema version 8** adds `SwimLog.drill` and `SwimLog.feel`, landed before the tracks so no track's build migrates a store another can't open. It is the only data-model change in Phase 11.

**The builder**

11. **Editing is in place, and nothing in the builder pushes a screen.** A row grows into a tray; one tray is open at a time. A new session is a draft until it has a name or something in it, so backing out leaves nothing in the list or the outbox.
12. **A block's type changes only to one edited the same way** (`BlockType.shapeMates`), such as bouldering to routes, where the target grade moves to the new scale's default. A type with different contents would leave the block meaningless, so the menu doesn't offer it. This narrows item 9's "within its family".
13. **Derived details.** A session's kind, place, length and shoulder and finger flags follow its contents until you set one yourself; from then on that field is yours.
14. **Suggestions are counted, not learned.** "Usually with <session>" and "Recent" in the move picker are plain counts over the logs and the plan, worked out each time the picker opens. Nothing is stored.

**Retention**

15. **Chip is the mascot for now.** Every screen draws it through `ChipView(mood:size:animated:)`, so a rendered character replaces the body of `ChipView` (one image per mood, bundled in the app and the widget) and nothing else changes. Moods follow ChalkKit's `Pressure.Mood`: proud, ready, waiting, worried, crumbling, wrecked, asleep.
16. **A gentle day** (a pain check-in of 3/10 or more in the last 24 hours, or a red recovery reading) gets one nudge, "An easy day counts", instead of three, and a morning note with no guilt.
17. **Streak nudges are turned on by the first permission ask.** Session reminders stay opt-in, as before. Quiet hours are off by default, 6 pm to 2 am when first turned on.
18. **Only today's nudges carry the count and Chip's voice.** Later days get neutral reminders with the session name, since the engine hasn't run on them yet.
19. **The finish sheet becomes the celebration after Save**, and can't be swiped away then; Done closes it.
20. **The widget works out a week of Chip's moments ahead**, as if the app is never opened again, so it decays on its own. The app rewrites them whenever Today refreshes.

**Swim drills**

21. **One catalogue.** `shared/swim-drills.json` holds every drill card. The server imports it, `routines.py` reads it, and ChalkKit gets a generated copy (`tools/make-swim-drills.py`) pinned by a test, since a Swift package can't read files outside itself. Drill ids never change.
22. **A drill is never continuous.** Drill swims are stored with `continuous` false wherever they're written, so they stay out of the 1500 m goal and the longest continuous swim.
23. **Feel is five words, not a number on screen:** fell apart, shaky, getting there, smooth, clicked, stored as 1 to 5 and only with a drill.
24. **The swimmer figure is its own model** (`SwimFigure` in ChalkKit, `SwimmerFigure` in the app), not `MoveFigure`, which is untouched. Each arm follows a phase that only moves forward, so a drill is two arm tracks, a kick rhythm and its gear.
25. **W6 swaps drills that load the shoulder** (ADAPTATION.md §14): a high-load drill, or one on the kickboard, becomes the first low-load drill off the board along its easier line. Single arm becomes doggy paddle; board kicks become kick with the snorkel.
26. **The drill rotation in `routines.py` is a dry run.** It turns each swim's drill week by week within the phase; writing it to the real plan waits for Connor. Single arm stays out of it because of the shoulder.

27. **An update never pushes fields it has only just learned.** Empty fields are left out of the sync hash, and when a build sends different field names from the last one, records unchanged since the last sync are taken as sent and everything is pulled again (ARCHITECTURE.md §6). An edit made on a device since its last sync, and then the app updated before it synced, can still lose to the server's copy if the server's copy changed too; that is the same rule as any plan conflict.

**Open, for Connor**

- Today and the widget change the session they show at midnight, while the streak day runs to 4 am. Should they follow the 4 am day too?
- The morning-after notice is dropped if the app is opened between 4 am and 10 am that morning, since the rebuild only schedules today's. Is the wrecked Chip on screen enough, or should the notice survive?
- A rest day after a missed day sleeps instead of saying the streak is lost. Keep it that way?
- The research also says to leave single arm out after a hard upper-body session (W5). That is one more adaptation change.
- Write the drill rotation to the real plan, and who runs it each week (Claude, or a timer on the server).

## Redesign: Chalk on stone (14 December 2026)

The first look read as generic: every screen the same grey page of text rows, one display weight, colour only as a 4 pt bar, and the figures shown as thumbnails. `docs/DESIGN.md` now describes the new system; these are the choices behind it.

1. **What did not change.** Every flow, button and rule, the data model, adaptation, sync and the server. `MoveFigure.swift` and the bar, plate and belt drawing in `WeightPicker.swift` were not edited; figures are placed larger and on new surfaces.
2. **One stone hero per screen.** A dark surface in both appearances, lit by a `MeshGradient` glow in the session kind's colour, with grain. Today's session, the live step, the finish sheet, the Plan block and the Trends lead use it. Only one per screen; everything else is a quieter card.
3. **Colour.**
   - Amber (`#E9A23B` light, `#EFAA45` dark) is the one accent, on the thing you press. Links in light mode use `accentText` (`#8A5A00`), since amber text fails contrast on paper.
   - Session kinds became vivid enough to fill: lift violet, climb teal, swim blue, mobility sand, each with a light and dark value and a separate set for the stone glow. Light-mode `climb` was darkened to `#066B60` for 4.5:1 on paper.
   - This replaces the S2 ultramarine `swim` (Swimming, item 12) with `#2B5FD9` light and `#7AA2FF` dark.
   - The Mac app gets an amber `AccentColor` asset so its sidebar selection is not system blue.
4. **Type.** Bricolage Grotesque now carries hero titles at a heavy weight and big numerals in a condensed width; body text stays the system font. One very large thing per screen.
5. **Chalk marks.** The week's sessions are a hand-drawn tally (four upright, the fifth across), and ticks and the live progress line are strokes with round caps. Ghost strokes for what is still to do sit at 55% opacity.
6. **Motion** stays "answer actions, don't decorate": a zoom from the Today hero into the live session, one staggered entrance per screen, rolling numbers, and haptics on start, tick, rest end and save. Reduce Motion turns them into fades. Frequent actions (ticking a set) stay quick.
7. **Behaviour fixes found in the review round**, kept because they were small and plainly right:
   - The live session can't be swiped away; finishing or the close button ends it.
   - The Mac's Today follows the calendar day.
   - The length stepper in quick entry moves by five from the logged value.
   - Long change notes show their first sentence with More.
   - The widget snapshot carries the session kind, so widgets colour by kind rather than guessing from the place.
8. **How it was built.** Today and the design system first, then six parallel agents (Live, Week and Trends, Plan, Moves/History/Settings, Mac, widgets), each in its own worktree with disjoint files, then three review agents on screenshots and one fix round.
9. **Not yet seen:** the widgets and the Live Activity on screen, haptics on a phone, and Trends hover on the Mac with a real pointer.

## Swimming (14 December 2026)

Taken with the swimming plan; the evidence is in `docs/SWIMMING.md`.

1. **Swimming is the one programmed endurance sport in v1** (CLAUDE.md §3 and §10). Running and cycling stay imported only.
2. **A swim is blocks at the end of a lifting session** ("After: pool"), with a `swim` session kind only for days you just swim. The pool is at the commercial gym, so climbing days have no swim.
3. **Counting:**
   - A swim after a lift is part of that session and never adds one.
   - A swim-only day is one session.
   - An easy or technique swim-only day is not a training day for the three-in-a-row rule; a CSS, speed or test day is.
4. **Swim rules W1 to W8** (ADAPTATION.md §14), built in ChalkKit in S1.
5. **Paddles:**
   - None before phase 4.
   - After that, at most one set a week of 400 m or less, and only 56 days clear of a shoulder check-in of 3 or more (W7).
6. **Strokes:** freestyle is the main stroke; backstroke and breaststroke are easy variety; no butterfly in the six months.
7. **No live swim clock.** The Garmin times the swim, and Chalk logs each set with one tap ("Done as planned") or an edit.
8. **Drills are text cards** (`SwimDrill`: what for, three cues, stop if), not figures.
9. **A `swim` colour token**, finalised on screen with contrast checks in S2; it has to read apart from `climb` and the light-mode accent.
10. **Schema 7** adds the swim fields on `PlannedBlock` and a `SwimLog`, as a lightweight migration with a JSON export first.
11. **Names in ChalkKit.**
    - Effort is `SwimEffort` (easy, steady, css, fast, test).
    - `SwimPace` is the maths.
    - The progression's phases are `SwimPhase`, kept apart from the training block's `Phase`. A swimmer moves on by passing the exit test, so the phase is stored; `SwimPhase.guide(week:)` is only the calendar default.
    - Swim totals are `SwimProgress` rather than part of `Consistency`. The counting rules in item 3 come in with the swim kind in S2.
12. **S2 choices.**
    - The `swim` colour is ultramarine (`#4A55A2` light, `#9AA6F0` dark). A cerulean read too close to the blue accent and to `climb` teal.
    - The migration to schema 7 has no separate export step. It is lightweight (new optional fields and one new entity), and the app already exports JSON on demand.
    - Dedup lets a log with swims in it take one swim activity on top of its one other activity. Other logs still take one, so a run that overlaps a lift is not hidden.
    - Swim blocks are stored and synced in S2 but don't show in a session's steps until S3 adds the "After: pool" checklist.
    - An easy swim-only day is not a training day for three-in-a-row, but it does fill the day, so the missed-session rules don't move another session onto it.
13. **S3 choices.**
    - Swim blocks in a row make one step, "Pool", after the lifting. Each block is a row with "Done as planned" and "Change"; a test set asks for its time instead.
    - The pool never makes a lifting session partial. "Finish" says when the pool is not logged, and the session still counts as done. A swim-only workout is complete when every planned set is logged.
    - CSS shows on the pool step once a 400 and a 200 test are logged in the same workout.
    - Moves added during a workout go before the cool-down or the pool, whichever comes first.
    - "Start something else → Swim" opens an empty pool step: add each set, or one set for the whole distance.
    - The Live Activity shows "Pool" with "Set n of N", and "Next: pool, <main set>" while the lifting is still going.
    - The in-app builder gets swim fields (part, stroke, effort, drill, repeats, metres, rest, gear), since a Swim block with the exercise list made no sense.
    - "Save as a session" shows only when lifting sets were logged; it never carried climbs, hangs or swims.
    - Debug builds take a `ChalkDemoSwim` flag that adds a pool to today's session and a "Swim tests" routine, under the same no-server guard as the demo history.
14. **S4 choices.**
    - The swim rules write one `swim` adaptation event per session and day. The pool step reads it, and its sets are copies of the planned blocks with today's numbers, so "Done as planned" logs what today asks for against the planned set.
    - Unlike the recovery rules, the swim event is worked out again when its inputs change, and stops for the day once either "Do it as planned" is used.
    - The phase for the paddle gate is the calendar's, from 14 December 2026. Storing the phase would need a schema change, and Claude already writes paddles only after a passed exit test.
    - W5 counts a shoulder-flagged lift only when it works the upper body, so a leg day with back squat keeps its CSS set.
    - Trends adds three swim charts: metres each week (with watch swims not logged in Chalk shown apart), the longest swim without stopping, and CSS and 100 m tests per 100 m.
    - The demo swim flag also adds eight weeks of past swims with two CSS tests, for the charts.
15. **S5 choices.**
    - The swims are added, not rewritten with the routines. The days on the real week are the routine records themselves, and re-running the whole routine library would take them off their days and undo any edits. `--write-swims` writes only pool blocks (order 100 on, after the lifting) and the swim-only routines.
    - The swim numbers change by phase from one table in `routines.py`. A phase change rewrites the same blocks by stable id and removes any left over, sending each record's current rev so the server takes the update.
    - Hosts follow SWIMMING.md: technique after Pull strength, Push and arms and Short: pull and core; aerobic after Legs for the mountain, Full body and Snowboard power and balance (CSS from phase 3, speed on the snowboard day from phase 4); the short swim after Short: legs and push. No paddles are written; Claude adds them only through the W7 gate.
    - Five swim-only routines: long swim (the phase's continuous distance), technique swim, short swim, the week 1 test (100 m for time and the longest easy swim) and the CSS test.
    - On 14 December 2026 the home server was updated to the swim build, the phone got a build with swimming (schema 7), and then phase 1 was written: 53 swim blocks and 5 swim-only routines, with every session keeping its day.

## Visual pass (14 December 2026)

1. **Session kinds have their own colours:** plum for lifting, teal for climbing, sand for prehab and the minimum (DESIGN.md §1). They mark a row with a short upright bar (`KindMark`) or colour the kind word in the week strip and the Trends minutes bars. Never a fill behind text, and never the only cue: the kind is always also written.
2. **One card per screen.** The weekly split is one card with ruled rows; prehab, the minimum, Week's other sports, changes and records, and Today's step list are rows between hairlines on the background (`.ruled()`). Week's stat tiles are a row of numbers with a thin rule, not four cards.
3. **Week before anything is logged** reads "Five planned this week. Nothing logged yet." with no numbers and no comparison.
4. **Moves show their figure wherever they are listed:** Today's step list, a plan session's detail and the prehab stage, as well as the Moves library and the live screen.
5. **Weighted pull-ups, chin-ups and dips load a dip belt.** `LoadTool.belt` and `PlateMath.stack` (ChalkKit, tested) give the fewest plates for the added weight. The set sheet draws the plates hanging from a belt with the bar's spring, the load line says "Hang 25 + 10 on the belt.", and the Live Activity says the same. The app picks the belt for bodyweight moves on a pull-up bar or dip bars, or named pull-up, chin-up or dip; nothing in the data model changed.
6. **Moments, kept small.** A ticked set's checkmark bounces once. A set that beats every earlier one, this workout's included, shows "Best yet: 8 × 55 lb." with one accent sweep and a medium tap. The finish sheet opens on two or three numbers counting up once (minutes, then sets and pounds or climbs and sends), and saving gives a success tap. Reduce Motion fades each in instead. No confetti, no streak language.
7. **Mac.** Today adds the block line, the week strip and the week's count in its left column (the Phase 8 item). Moves is a list with the chosen move beside it, in explicitly sized columns so the figure can't push the list off screen. History keeps to a 760 pt column. Trends' sessions, minutes and adherence charts show a week's numbers under the pointer (also with a pointer on iPad); not yet seen with a real pointer, since screenshots were taken without one.

## Display font (14 December 2026)

1. **Bricolage Grotesque is bundled as one static cut**, `App/Shared/Fonts/BricolageGrotesque-SemiBold.ttf`, with its licence (OFL, no reserved name) beside it. Google Fonts ships only the variable font, whose named instances pin optical size to 14, which reads loose and wide at title sizes. The cut was made with fontTools from the variable font at weight 650 (DESIGN.md §2), width 100 and optical size 24, the middle of the 19 to 31 pt title range, and named `BricolageGrotesque-SemiBold` so `Font.display` finds it unchanged. 90 KB.
2. **The iOS app lists it in `UIAppFonts`, the Mac app finds it through `ATSApplicationFontsPath`.** The widgets don't use display type and leave it out.
3. **Debug launch arguments on the Mac for screenshots:** `-ChalkMacSection`, `-ChalkQAAppearance dark` and `-ChalkQAMove "<name>"` (`App/ChalkMac/MacQA.swift`). `-AppleInterfaceStyle` does not change a running app's appearance, so the hook sets `NSApp.appearance`. Compiled out of Release.

## Figures with a body (10 December 2026)

Borrowed from a 3D mannequin rig (the "stickfit-reel" skill: Python poses with 2-bone IK, rendered in Blender) without bringing in 3D, video or Blender. Phase 7 §2 still holds: figures are drawn, not filmed.

1. **The body has volume.** Limbs are tapered capsules, thicker at the hip and shoulder than at the knee and wrist. The torso is a smooth outline with chest, waist and seat from the side, and shoulders wider than the waist from the front. Drawn in `MoveFigure.swift`; ChalkKit still only knows joints.
2. **Feet.** `FigureJoints` has a heel and toe for each foot. Near the floor the toe stays down and the foot pivots on it, so the heel lifts as the ankle rises (the back foot of a lunge, push-up toes); in the air it hangs relaxed from the shin. A `.foot` anchor now places the sole on the point, with the ankle `ankleHeight` above.
3. **Tempo has four parts.** `Tempo(out:holdEnd:back:holdStart:)` replaces one rep length, so a figure lowers slower than it lifts and holds a squeeze or a pause. Moves with in-between keyframes are eased once across the whole phase, so they don't stop at each keyframe.
4. **Loaded bars travel over midfoot.** Squat, hinge and overhead press keyframes were solved (squat 5, hinge 3, press 4) so the bar stays over the middle of the foot; a test holds it within 0.04 of the frame. Push-ups pivot on fixed toes, the plank is a straight line from shoulder to toe, and a test keeps every point above the floor.
5. **Depth without shading.** A soft shadow sits under whatever touches the floor and fades as the body lifts. Near limbs cut a thin gap in whatever is behind them, starting a third of the way down the upper arm so the shoulder stays joined. Front views are one colour, since nothing is behind anything. `faceUp` draws the bench press lying on its back.
6. **Not taken from the rig:** real 3D, glossy shading and spotlights (they don't read at thumbnail size and would fight the palette), and rewriting poses around IK (angles plus an anchor already keep feet and hands planted).
7. **Considered, not used: AI-generated mannequin videos.** An X article (magsimich, "Create free GYM training animation using AI", 15 November 2026) describes making a faceless white mannequin in an image model, posing it per exercise with the target muscle glowing, and animating it in Google Flow. It would mean bundled video per move, a look that isn't Chalk & Slate or Night Shift, and form that a video model only claims is accurate. The idea worth keeping was the glowing target muscle, which the drawn figures now have (9).
8. **Not yet:** seeing the figures on a device at large Dynamic Type.
9. **The working muscles glow.** `MuscleRegion` in ChalkKit maps an exercise's muscle names to twelve patches of the drawn body (quads, glutes, upper back, biceps and so on); names it has no patch for, like adductors, are left out, and with none left it uses the pattern's usual muscles. The figure paints those patches in `muscle`, a red used nowhere else, clipped to the body and soft at the edges. Limb patches sit on the front or back of the limb and turn with it. The glow brightens toward the hardest point of the rep (`MoveAnimation.effort`). The move's detail, the new-move form and the list thumbnails (the Moves list and the live workout's move rows) all show it; at thumbnail size it reads as a spot of colour that matches the muscles named beside it. VoiceOver reads the muscles with the figure's label.
10. **A move can have its own figure.** Every stretch shared one figure, a kneeling lunge with the arms up, which drew the 90/90 hip switch wrongly. `MoveAnimation.for(_:named:)` now gives a named move its own figure when its pattern's would mislead; the 90/90 is the first. It is seen face on, seated, and switches sides: the knees lift with the feet planted, pass straight up and settle the other way. Its keyframes were solved from where each knee and foot should be, and a test keeps every knee and ankle clear of the floor through the switch. To draw it, front-view legs can now be foreshortened (`legScale`) like arms, and a front-view foot sits under its ankle instead of always on the floor. Cat-cow and pigeon now have their own side-view figures too. For cat-cow the back can bend (`Pose.spine`, side view only): the spine is two halves turned apart, drawn as one curve, and the torso's lean is solved for each bend so the hands and knees stay planted while the back arches and rounds. Pigeon sits with the front shin folded across (foreshortened) and the back leg long on the floor, then folds forward over the front leg. Couch stretch got its own figure after all: the back knee down in the corner of a wall (a new `wall` prop) with that shin running up it, hands on the front knee, the hips driving forward as the chest comes up. The stretched back leg is the near one, so it reads in front and carries the glow; each keyframe was solved so the back knee and front foot stay planted. World's greatest still uses the lunge figure, which is close to it.

## Live Activity buttons (1 December 2026)

1. **Done, Skip rest and Next move work from the Lock Screen,** without opening the app. They are App Intents (`LiveActivityIntent`), which run in the app's process; the system launches the app in the background if it isn't running.
2. **A button logs the set it shows.** The Live Activity carries the set's weight, reps and RPE, the step's id, and how many sets were done. The weights picked for upcoming sets are only kept in memory, so after iOS closes the app they would be gone; carrying them keeps a tap exact.
3. **Stale taps do nothing.** If the step's logged sets no longer match the count the button carried (it was ticked in the app meanwhile), the tap only refreshes the activity. A tap on a finished or discarded workout ends the activity.
4. **The open session is reused when there is one** (`LiveActivityRouter`), so the app on screen stays in step. Otherwise a session is built from the store, the same way Today resumes a workout, and actions find their step by id, not by position.
5. **They work without unlocking,** like any Live Activity button. That is fine for a workout log; a wrong tick can be removed in the app.
6. **Not yet:** changing weight or reps from the Lock Screen; buttons for climbing and hangboard steps beyond Next move; seeing it on a real phone.

## Picking a weight (1 December 2026)

1. **Drag, don't type.** Typing weights mid-set was the main pain in the first real session (FIELD_NOTES, 1 December). The set sheet now leads with a ruler that clicks at each notch, quick jumps (last time, −5, +5, +10), and a picture of the load. Typing is still there behind a tap on the number.
2. **A bar's weight is the total, bar included; a dumbbell's is one dumbbell.** Nothing said this before, and the first trap-bar log (50 lb) reads like plates only. The picker now says it in words ("Under the 65 lb safety bar. The weight counts the bar.").
3. **Bar weights are assumed from the equipment name** (`LoadTool` in ChalkKit): barbell 45, trap bar 45, safety squat bar 65, EZ bar 25. Gyms differ; if the user's trap bar or safety bar weighs something else, these become a setting.
4. **Plate maths lives in ChalkKit** (`PlateMath`), greedy over 45, 35, 25, 10, 5 and 2.5, rounding down to what can be loaded, with tests.
5. **The ruler steps by the move's increment, at most 5 lb,** so a 10 lb increment still lets you pick any loadable weight.
6. **Not yet:** a per-gym plate set or bar weight, kilograms, cable stacks (shown as a plain ruler), and seeing it on the Mac (it builds; not checked on screen).

## Climbing circuits (30 November 2026)

1. **Climbing routines come from the research, labelled by strength of evidence.** `docs/CLIMBING.md` lists each protocol with [R] (a study supports it) or [C] (coaching convention). Eight routines: limit bouldering with max hangs, 4x4s, on the minute, linked circuits, ARC, route intervals, hangboard repeaters and open climbing, each with the same warm-up and cool-down.
2. **One `circuit` block type with three styles,** not a block type per protocol. Rounds, on the minute and timed intervals cover every circuit in the library, and the clock is a pure function of the start time.
3. **Circuit numbers reuse the hangboard fields** (rounds in `sets`, per round in `reps`, work in `hangSeconds`) and add only `circuit` for the style. Schema 6 is a lightweight migration.
4. **Climbs know their block** (`ClimbLog.plannedBlockId`), so a session with a circuit and a volume block counts each separately, and the round count survives a relaunch.
5. **Open climbing is a workout with no plan,** like "Start empty", with one open-climbing step. No new entity.
6. **Choosing a day's session is one sheet.** Tapping a rest day or the arrows on a day opens "Choose for <day>": what is on it now, swap or move from another day, every saved session grouped (climbing, after climbing, lifting, short, at home, mobility), and a new one. Spacing breaks are a warning on the row, not a block, because the user knows their week better than the rule.
7. **Not yet:** recovery scaling for circuits, circuits on the Mac's live screen (the Mac has no live logging), and writing the eight routines to the real plan.

## Phase 8 (30 November 2026)

1. **Overload replaces double progression for loaded lifts.** The user wants reps to hold while the weight climbs, and beating the reps to mean a bigger step. P5 does that with an RPE-adjusted estimated max, capped at 5% a session. Bodyweight moves keep double progression and feed G1. `ProgressionType.overload` is the default for new lifts; existing prescriptions keep their type until changed in the editor.
2. **The app runs the block; Claude reviews it.** Phases are a repeating pattern on the plan (`phases`, `blockStart`, `focusNote`), applied as an overlay on steps like recovery scaling, so sessions and routines are never rewritten. At a block's end Claude reads `get_block_review` (prompt `review_block`) and writes the next one with `set_block`. There is no in-app AI.
3. **Deload weeks don't count for progression**, but only weeks inside the block: workouts from before `blockStart` were never under a phase. (Found in testing: without this, setting week 1 to deload hid all earlier history.)
4. **A forced deload (B4) hangs on the week.** Weeks have no record, so the event's `scheduledSessionId` is a stable id for the week. The server reads it too, so Claude sees the forced deload in `get_plan` and the review.
5. **Harder versions are suggested, never applied.** G1 and G2 write a `ProgressionStep`; accepting swaps the move in every session of the active plan, routines included, and keeps the ids for undo. Ladders are seeded by name in `MoveLibrary.ladders` and only filled where empty, so Claude's or the user's links stay. Two new rungs: weighted push-up and hanging leg raise.
6. **Every move carries its pattern.** The library top-up backfills `pattern` on older moves so the server can group strength by movement; the server has no pattern inference of its own.
7. **`set_week` keeps the routine library.** It used to delete every session in the week before rewriting it, which would have wiped saved sessions and routines (no day). They stay unless `replaceSaved` is true.
8. **Not yet:** the step-up card is unit-tested but not yet seen on screen with real history; per-week volume landmarks; season dates as data (seasons are expressed as phase patterns for now).

## Phase 7 (30 November 2026)

1. **Moves are the unit you build with.** Every exercise has a movement pattern (`MovementPattern` in ChalkKit, 20 of them). The pattern picks its figure, its body-area filter and its default prescription. It is stored on the exercise (`pattern`), and when missing it is inferred from the name, then the muscles, then the category, so moves Claude or older installs added still get one.
2. **Figures are drawn, not filmed.** One animation per pattern, defined as joint angles in ChalkKit (`MoveAnimation`): two or three keyframes, an anchor (a planted foot, a hand on a bar, the hips on a bench), props and a tempo. The app draws it with `Canvas` in a `TimelineView`, near limbs in ink, far limbs muted, weights in the accent. Each move is framed to the box its whole rep stays inside. Tap pauses; Reduce Motion shows the start and end side by side. Tests keep limb lengths constant, planted feet still and every frame inside its box. Figures show what a move is, not how to do it well; a chin-up and a pulldown share one.
3. **Defaults, then your history.** `DefaultPrescription` gives sets, reps or seconds, RPE, rest, progression and a role (main, accessory, shoulder, mobility) from pattern, category and measure. Your most recent prescription for the same move wins over it. The role picks the block, and a third main lift in a session goes to accessory. Blocks are still in the data, but you no longer make one first.
4. **The library grows by name, once.** About 40 moves were added (`MoveLibrary`), each with a stable id from its name, so the phone and the Mac adding the same move before they sync make one record. Missing moves are added at every launch; nothing already there is changed.
5. **Changing today never changes the plan.** A move added, swapped or skipped during a workout is a `WorkoutLogItem` on that workout. An added move becomes a step backed by a `PlannedExercise` and `PlannedBlock` built from the item and never inserted, so the live logger, rest timer and Live Activity treat it like a planned exercise; its sets link to the item's id. This replaced the planned `StepSpec` refactor, which would have touched the logger, adaptation and widgets for the same result. Swaps are now stored as items too, so a swap survives a relaunch before any set is logged. A step can be skipped only while nothing is logged on it.
6. **Workouts from nothing.** "Start something else" on Today offers: pick the moves, start empty, or any session of the plan. An unplanned workout is a `WorkoutLog` with no planned session; the live screen walks a stand-in session carrying its name. It counts toward minutes and days like other unscheduled workouts.
7. **Save as a session.** From the finish sheet (on by default for a workout built from nothing) or from History. It makes a session in the current plan week, off the week until you give it a day, with each lifting move's sets, rep range and top weight from what you did. Climbs and hangs are not carried over.
8. **Not yet:** "Add to today's workout" from the library outside a live workout (inside one, the + on the progress bar does it), per-exercise figures, and editing a figure.

## Phase 6 (30 November 2026)

1. **A separate macOS target, not Catalyst.** `ChalkMac` compiles ChalkCore without the iOS-only services (HealthKit, ActivityKit, background refresh, the widget publisher). It reuses the phone's History, Week, Trends and plan editor views, plus `TodayParts` and `TodayComponents`, through small `#if os(iOS)` guards (`inlineTitle()`, `decimalKeyboard()`, the Edit buttons). It adds its own shell in `App/ChalkMac`. The colour tokens build an `NSColor` on the Mac.
2. **The Mac reads and edits; the phone logs.** The Mac never runs the adaptation engine (adaptation stays on the phone, §11.3), never reads Health and never schedules reminders. Today on the Mac is read only and shows the phone's adjustments as they sync. Live logging is not on the Mac.
3. **Layout (DESIGN.md §8).** A sidebar with Today, Plan, History, Week and Trends. ⌘1 to ⌘5 switch sections and ⌘R syncs. The server is set in a Settings window (⌘,). Plan editing is two columns: the plan and its week on the left, and the chosen session's editor on the right, with its blocks and exercises pushed there. The plan editor takes an `open` closure so it can open sessions beside itself.
4. **Sync on the Mac:** on open, every five minutes while the window is up, when it becomes active, and on ⌘R. Same server and device token; the token stays in the Mac's Keychain. A fresh Mac store starts from the seed and drops it on the first sync, as the phone does.
5. **Shared rows moved out of Live.** `SetDraft`, `ClimbRow` and `SetEditorSheet` moved to `History/LogRows.swift`, and `RecoveryDial` and `ChangeNote` to `Today/TodayComponents.swift`, so the Mac compiles History and Today without the live logger.
6. **Weekly summary.** The Sunday 8 pm notification now gives planned sessions, other sessions, time and days trained, and opens the Week tab when tapped (`NotificationRouter`; the tab is kept in `ChalkTab`). Its numbers are the week as of the last time Chalk refreshed.
7. **Week in review.** The Week header adds a plain comparison with the week before: time and planned sessions, more or fewer, without judging. A finished week reads as its review; the Mac's Week view shows the same.
8. **Not yet:** hover values on the Trends charts, a Mac app icon, and a signed Release build in /Applications.

## Phase 5 (30 November 2026)

1. **Widgets read a snapshot, not the store.** ARCHITECTURE.md section 11 had the widgets reading the shared SwiftData container. Instead the app writes `widget.json` to the App Group (`App/Shared/WidgetSnapshot.swift`, written by `WidgetPublisher`): today as Today shows it (recovery-adjusted, the adjustment's first sentence, the first three exercises), then the next six days as planned, and today's recovery. The phone's store stays where it is (no move into the group container, no migration), ChalkCore stays compiled into the app, and the extension shares only `App/Shared` (colour tokens, the snapshot, the activity attributes). The snapshot is rewritten when Today refreshes, after background refresh and when a workout starts; widgets reload only when it changed. Because it covers a week, the widget rolls over at midnight without the app.
2. **Widget set.** One "Today" widget in small, medium, Lock Screen rectangular and inline; a separate "Recovery" widget for the circular Lock Screen slot (a gauge of today's score, a dash when there is no reading). A rest day shows the next session; a logged session says "Done today"; a running one says "In progress."
3. **Live Activity.** Started when a live session opens and updated from the session model whenever the step, a logged set or the rest timer changes (`SessionLiveActivity`). The rest timer is drawn from its end date, so it counts down while the phone is locked with no updates. Finishing leaves it on the Lock Screen for 15 minutes; discarding removes it at once. Starting a new workout ends any activity left from another. No push: the app never updates it from the server.
4. **Dynamic Island.** Compact: an icon and the rest countdown, or the session's elapsed time when no rest is running. Expanded: session name and step on top, the exercise and "Set 2 of 3" across the full width with the countdown beside it (the leading region alone truncated exercise names).
5. **ActivityKit naming.** The app's own `Activity` model (imported sports) shadows ActivityKit's type, so the controller writes `ActivityKit.Activity`. ActivityKit's `Activity` is not Sendable; the controller looks activities up inside nonisolated helpers and passes only ids and content across.

6. **Plan builder behind `PlanAuthor`.** `App/ChalkCore/Planning/` holds plain-value drafts (`WeekDraft` and below) and `protocol PlanAuthor`. The one author in v1 is `TemplateAuthor`, with three templates: five days (the seed split), four days and three days. All use only library exercises and keep a shoulder block in every lifting day. The Store turns a draft into records.
7. **A template makes a new plan.** It is written by author "user", starts this week, and comes with its own 12 minute workout. The old plan goes inactive but is kept, and prehab is untouched. `minimumSession()` on the phone and `plan()` on the server both prefer the active plan's 12 minute workout.
8. **Editing is in place and saves as you go.** The split, sessions, blocks and prescriptions are edited straight on the records, with no draft and no save button. Picking a session for a day swaps it with the one already there. "Rest" takes a session off the week but keeps it in the plan.
9. **This week follows the edits.** Only upcoming planned entries of the sessions you changed are touched. Past, done, missed and in-progress entries stay. No entry is made for a day already gone, or for a session already done this week. A session moved back to a day gets its earlier entry restored, because entry ids are stable per session and day. A time Claude booked for a session you move is not carried over: the moved session needs a time again.
10. **One navigation path on the Plan tab.** Every editor screen is registered at the root and pushed by value. Mixing an `isPresented` destination with value links popped the editor as soon as a session opened.
11. **Not in the builder:** editing weeks other than the current template week of a multi-week plan, changing a block's type (delete it and add a new one), and finger-day spacing across the weekend in the three-day template when the days you pick wrap around.

## Phase 4 (30 November 2026)

1. **Schema version 2 adds `Activity` and `ActivitySource`.** It reuses every version 1 model and adds the two, so the migration is lightweight. Checked on a simulator holding version 1 data: plans, exercises and scheduled sessions came through unchanged.

2. **Activities are the server's; the phone may only say whether one counts.** Activity sources from Health are the phone's, except which activity the server grouped them into. The server rejects an activity created on the phone. Grouping keeps a source's own `updatedAt`, so a later edit from the phone still wins.

3. **Grouping is incremental.** A source already in a live activity stays there; new sources join an existing activity or start one. Activity ids stay stable, so the phone sees few changes. ARCHITECTURE.md section 8's rules are unchanged, plus one: a Health workout written by the Strava or Whoop app matches that provider's record when they start within 10 minutes, whatever the sports say.

4. **What imported activities count for.** They add to sessions (one per day per sport family), minutes, training days and the streak. They never fill a planned session, so adherence is unchanged by them. An activity that overlaps a workout logged in Chalk links to it and counts once, as the log. `shared/vectors/consistency.json` carries the counting rule for both sides.

5. **Offline, the phone counts Health workouts the server hasn't merged yet** when they don't overlap an activity or a log, by the same time rule as the server. They show as "from Apple Health" until the next sync.

6. **Every sport counts by default, walks included.** Any single activity can be switched off from the Week screen or by Claude (`set_activity_counts`). A later setting could exclude a sport outright if walks turn out to be noise.

7. **Health workouts are read on each refresh**, for the last 60 days, through the same Apple Health switch as the recovery estimate (now "Read Apple Health"). Ids are `StableId.named("source|health|<workout uuid>")`, so re-reading never duplicates. A workout deleted from Health inside the window is marked deleted.

8. **Whoop recovery belongs to the day you wake up:** the local date the sleep ended, or the cycle's start. Prior-day strain is the cycle before. Unscored recoveries are skipped. The band uses the thresholds in settings.

9. **Sign-in starts from the app.** It asks `/api/integrations/<provider>/link` for a one-time link (10 minutes) and opens it in Safari; the provider sends the browser to the server's tailnet address, which Funnel never serves. Tokens are encrypted with AES-256-GCM under `INTEGRATION_KEY`. Polls write only records that changed, so a quiet poll leaves no revisions. First import reaches back 60 days; later ones overlap the last by three days, since Whoop scores arrive late.

10. **Trends replaces History as the fourth tab**, as DESIGN.md planned. History opens from Today's toolbar. Trends shows sessions against the target, adherence against average recovery, minutes by kind, hardest send and flash each week, and an estimated one-rep max per lift, over 3 or 6 months, each with one plain sentence. The comparison of adherence by recovery needs two weeks on each side of the green threshold before it says anything (`TrendMath`).

11. **Demo history now covers eight weeks**, with Whoop-style recovery and a few other sports, for checking Trends. Debug builds only, as before.

12. **Max heart rate and zones (schema version 3).** Activities and sources carry `maxHR` and `hrZoneSeconds`, six whole-second totals for Whoop's zones 0 to 5. Max HR comes from Whoop, then Health, then Strava, like the other body fields; zones come only from Whoop, since Strava needs a request per activity and Health has none. Version 2 stays as shipped and a lightweight stage moves stores to version 3.

13. **Backing out of a workout.** The live screen has Cancel at the top left. With nothing logged it discards the workout at once; once a set, climb or hang is logged it asks first. Today's in-progress card also offers Discard, for a workout left open after the app closed. Both soft-delete the log and return a scheduled session to planned.

## Phase 3 (30 November 2026)

1. **The server stores records generically.** One `records` table holds every app record as JSON with its entity, id, a global revision, `updated_at`, `deleted_at` and the last writer. Sync and MCP share it. The field names are the app's export names, so the phone, the server and the export speak one shape. `server/src/ops.ts` is the only code that interprets fields.

2. **The phone's outbox is derived, not recorded.** Each record's encoded fields are hashed. A record whose hash differs from the one last sent or received is pushed, with a mutation id built from that hash. No write path needed changing, an edit can't slip past, and an interrupted sync simply runs again. Bookkeeping (cursor and hashes) lives in `chalk-sync-state.json` beside the store, not in SwiftData, so the schema stays at version 1. DATA_MODEL.md's `OutboxItem` and `SyncCursor` are this file.

3. **Scheduled entries for template sessions have shared ids.** Both sides derive the id from the session and the local day (SHA-256, shaped as a v5-style UUID; `StableId.scheduled` and `scheduledId`), checked against `shared/vectors/ids.json`. Claude can schedule a day the phone hasn't opened yet without creating a duplicate. Older random-id entries are merged after each pull. An entry with the shared id anywhere (moved, or removed) stops the phone recreating it.

4. **Changing the active plan retires the old plan's upcoming entries** that are still planned, on both server and phone. Done, missed and past entries stay as history.

5. **ChalkKit uses CryptoKit** for the shared id hash. It is the one framework beyond Foundation: pure computation, no I/O.

6. **Times and days on the server use `TIME_ZONE`.** Required; weeks run Monday to Sunday as on the phone.

7. **Background refresh** (`co.connor.chalk.refresh`, about hourly, at iOS's discretion) pulls, runs the engine and rebuilds reminders. This addresses the stale-reminder risk without push notifications. It is not yet seen working on a device.

8. **Sync runs** when the app opens, after the engine runs, when it goes to the background, and from Settings.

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

9. **Display font not bundled yet.** `Font.display` asks for Bricolage Grotesque and falls back to the system font at the same size. (Bundled on 14 December 2026; see "Display font".)

10. **Debug-only demo history.** `DemoHistory` fills two weeks of made-up logs for screenshots when `ChalkDemoHistory` is set in the app's defaults. It is compiled out of release builds. It never runs on a device with a server set, and a device that holds demo history refuses to sync (added after a simulator synced its demo history to the real server on 30 November 2026; those records were removed).
