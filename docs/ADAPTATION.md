# Adaptation

How the plan adjusts itself. Rules-based, transparent, undoable. The engine lives in `ChalkKit/Sources/ChalkKit/Engine` and runs on the phone only, so it works offline.

## 1. Principles

1. **Overlay, never rewrite.** The engine writes `AdaptationEvent`s against scheduled sessions. The plan Claude or the user wrote is untouched.
2. **Say what and why.** Every event carries the rule id, the input values, and a one or two sentence message with the number that caused it.
3. **The user wins.** "Do it as planned" undoes today's events and stops the engine re-applying them that day.
4. **Deterministic.** Same inputs, same output. `now` is a parameter. No randomness.
5. **Conservative under doubt.** With missing data the plan stands; the engine never invents a reason to push harder.

## 2. Inputs

- Today's `RecoverySnapshot`: Whoop if present, otherwise the estimate from Health, otherwise none.
- Sleep hours for the night just ended.
- Yesterday's band.
- This week's scheduled sessions with status, intensity, priority, `stressesShoulder`, `stressesFingers`.
- Latest `ShoulderCheckIn`, and `Settings`.

Bands: green is 67 and above, red is 33 and below, yellow is between. Thresholds are settings.

## 3. When it runs

- On app open and on each sync, for today (recovery rules) and for past days this week (missed-session rules).
- Once per day per session for recovery rules. Re-running with the same inputs changes nothing.
- A session that is in progress or done is never adjusted.

## 4. Recovery rules

**R1 Green.** Do the session as written. No event.

**R2 Yellow.** Keep the session, lower the cost.
- Lifting: each main lift's RPE target drops by 1. Each accessory and shoulder accessory with more than one set loses one set.
- Climbing: limit boulder and project blocks become volume about two grades under the recent max. Max-hang blocks are removed today and moved by R2a.
- Prehab is unchanged.

**R2a Moving max hangs.** Attach the removed hangboard block to the next climbing session this week that is at least 48 hours after the last hard finger session. If none exists, drop the block for the week and say so.

**R3 Red.** No hard training today.
- If a session of lower intensity is scheduled later this week and swapping keeps the spacing rules in §6, swap the two.
- Otherwise today becomes the minimum workout, and the original session is treated as missed and handed to §5.
- If today's session is already easy, apply R2 instead.

**R4 Second red day in a row.** Today is rest. The session is dropped and the week's target is reduced by one, so adherence is not penalised.

**R5 Short sleep.** Under 5 hours of sleep, whatever the score: treat a green day as yellow, and remove max hangs, limit bouldering and any set planned at RPE 9 or above.

**R6 No data.** The plan stands. Today shows "No recovery reading this morning. The plan stands."

Order of evaluation: R6, R4, R3, R5, R2, R1. The first that applies wins, except R5, which can add to R2.

## 5. Missed-session rules

**M1 Mark.** A scheduled session with no log by the end of its day becomes missed. A session converted by R3 counts as missed for these rules.

**M2 Move.** Place it on the earliest later day this week that has no session and passes §6. It gets no clock time; the app shows "Needs a time" until Claude books one.

**M3 Merge.** If no day passes, fold its main lifts into the nearest later session of the same kind. That session sheds accessories, lowest priority first, until its estimate is within 10 minutes of its original length. Climbing sessions do not merge.

**M4 Drop.** If neither works, drop the lowest-priority session among the missed one and those remaining, and say which. Protection order, highest first: climbing sessions, main lifts, accessories.

**M5 Week boundary.** Nothing carries into next week. Unplaced sessions on the last day are dropped.

**M6 Prehab.** Prehab is never dropped. When its host session is dropped or missed, it attaches to the next session, or to the minimum workout.

Each missed session is reshuffled once, in day order, when it is first marked missed. Every reshuffle is applied at once and can be undone.

**M4 detail.** The least protected of the missed session and the sessions still planned is chosen (climbing above lifting above anything else, then by priority, later days losing ties). If that is the missed session, it is dropped. Otherwise the missed session takes that session's day if §6 allows, and that session is dropped; if §6 does not allow it, the missed session is dropped.

## 6. Spacing rules (used by R3, M2, M3)

- At least 48 hours between sessions with `stressesFingers` and hard intensity.
- No two `stressesShoulder` sessions on consecutive days.
- No more than three training days in a row. A minimum workout does not count as a training day here.
- Never move a session to a day in the past or to today after 9 pm.

`Spacing.conflict` names the rule a day would break (fingers, shoulder, too many in a row) so the Plan tab's session picker can say why. The picker warns and still lets you choose; the engine's own moves (R3, M2, M3) never break these rules.

## 7. Shoulder rules

**S1 Caution.** An exercise with `shoulderRisk` of caution or avoid shows the chip and its first substitute. In advisory mode nothing changes unless the user taps the swap.

**S2 Pain check-in.** Pain of 3 or more sets `shoulderAutoUntil` to 7 days ahead. Until then every caution or avoid exercise is substituted automatically, and the prehab track drops one stage (not below the first).

**S3 Avoid.** An exercise marked avoid is always substituted, whatever the mode.

**S4 Prehab progression.** A clean prehab session is one where every target was hit and the check-in (if any) was 0 to 1. Two clean sessions in a row advance one stage. Any check-in of 3 or more resets the count.

## 8. Progression rules (applied when the next session is prepared, not an adaptation event)

**P1 Double progression (default).** All working sets at the top of the rep range at or under the RPE target: add the exercise's smallest increment next time and aim for the bottom of the range.

**P2 Hold and deload.** A miss is any working set under the bottom of the range. Two sessions in a row with a miss: hold. Three: reduce by 10% and rebuild.

**P3 Hang load.** All reps of all sets completed: add 5 lb next time. Any failed rep: repeat the load.

**P4 Adjusted days do not count.** Sets done under R2, R3 or R5 are logged but are not used to trigger P1 or P2.

**P5 Overload: reps hold, the weight climbs** (Phase 8; the default for loaded lifts, progression type `overload`). The target is the bottom of the rep range. Every planned set at the target reps, at or under the RPE target: one increment. Sets that beat the target by 2 or more reps, or come in 1.5 RPE or more under the target: the next weight comes from the estimated max (Epley, counting reps in reserve as 10 minus RPE, 0 to 4), sized for the target reps at the target RPE, rounded down to the increment and capped at 5% of the last weight (never less than one increment). A short set holds the weight; three short sessions in a row deload 10% (P2). Moves with no weight to add (increment 0) keep P1. Deload weeks keep last week's weight and are not used for progression, like P4.

## 9. Messages

One template per rule, filled with the inputs. Wording follows `DESIGN.md` §6: what changed, then why, with the number. Example for R2: "Eased back a little. Main lifts stop at RPE 7, not 8. Each accessory loses a set. Recovery is 52%."

## 10. Test vectors

Run as Swift tests in `ChalkKit/Tests/ChalkKitTests/AdaptationTests.swift`, named by vector number (adaptation is phone-only, so nothing else needs them). Vectors 4, 10, 11 and 12 were corrected during Phase 2: as first written they contradicted the spacing rules in §6. The week used below, unless stated: Mon lift (upper pull, hard, shoulder), Tue climb (limit + max hangs, hard, fingers), Wed rest, Thu lift (lower, moderate), Fri climb (volume, moderate), Sat lift (upper push, hard, shoulder), Sun rest.

| # | Given | Expect |
|---|---|---|
| 1 | Mon, recovery 78, sleep 7.2 h | No events (R1) |
| 2 | Mon, recovery 52, sleep 6.2 h | R2: pull-up RPE 8→7, press RPE 8→7; row 3→2 sets, face pull 3→2, external rotation 3→2, curl 2→1 |
| 3 | Tue, recovery 41 | R2: limit block → volume at max minus 2; hangboard removed; R2a attaches it to Fri |
| 4 | Tue, recovery 45; week is Tue hard climb with hangs, Wed hard climb, Thu moderate climb | No later climbing day keeps 48 hours from a hard finger session; R2a drops the hangs for the week |
| 5 | Mon, recovery 24, sleep 4.8 h | R3: swap Mon (hard) with Thu (moderate); Thu now upper pull |
| 6 | Sat, recovery 24, no easier session left | R3: Sat becomes minimum; upper push is missed; M5 drops it on Sun |
| 7 | Thu 28 (red), Fri 31 (red) | Thu by R3; Fri by R4: rest, session dropped, week target 5→4 |
| 8 | Mon, recovery 81, sleep 4.5 h | R5: treated as yellow; R2 applied; no set at RPE 9+ |
| 9 | Mon, no snapshot | R6: no events, "plan stands" note |
| 10 | Thu missed, today Fri | M2: moves to Sun (Fri, Sat, Sun is three in a row), no clock time |
| 11 | Tue climb missed, today Wed | Wed and Sun each make four in a row; climbing does not merge; Sat is within 48 hours of Fri's climb; M4 drops the climb |
| 12 | Mon missed, today Tue | Wed makes five in a row, Sun puts two shoulder days together; M3 folds the main lifts into Thu, which sheds accessories to stay within 10 minutes |
| 13 | Sat missed, today Sun after 9 pm | M5: dropped |
| 13b | Custom week: Thu climb (priority 2) missed, today Fri; Fri lift (priority 3), Sat lift (1), Sun lift (2) | M4: the climb takes Fri, and Fri's lift is dropped |
| 14 | Check-in pain 4 on Mon | S2: `shoulderAutoUntil` = Mon + 7; Sat dips and overhead press substituted; prehab stage 2→1 |
| 15 | Two clean prehab sessions at stage 2 | S4: stage 3 |
| 16 | User taps "Do it as planned" after vector 2 | Events marked undone; engine re-run the same day creates no new events |
| 17 | Vector 2 re-run with identical inputs | No duplicate events |
| 18 | Pull-up 3×7 at RPE 7, range 5 to 7, on a green day | P1: +5 lb next time, target 5 reps |
| 19 | Same sets logged on a yellow day | P4: no progression |
| 20 | Session already in progress when recovery arrives | No events |
| 21 | Squat 3×5 at 185, RPE 8; target 5, RPE 8, overload | P5: 190 × 5 |
| 22 | Squat 3×9 at 300, RPE 8 | P5: estimated max 410; 5 at RPE 8 is 332, capped at 315 |
| 23 | Squat 3×5 at 300, RPE 6 | P5: 315 (easy sets earn the bigger step) |
| 24 | 5, 5, 4 at 200, three sessions running | P2 under P5: hold, then 180 |
| 25 | 3×5 at 200 at RPE 9; and an adjusted day before a normal one | Hold at 200; the adjusted day is skipped (P4) |
| 26 | Default block from Monday 30 November | Weeks: build, build, intensify, deload, then build again; a date before the start is week 1 |
| 27 | Phase effects | Intensify 4 × RPE 8.5 main → RPE 9; deload 4 sets RPE 8.5 → 2 at 6.5; deload shoulder block unchanged; maintain leg accessory 3 → 2 |
| 28 | Red, red, yellow, red, red, red, green | B4: deload this week |
| 29 | Push-up 3×15 at RPE 7, three sessions running, range 10 to 15 | G1: suggest the harder version |
| 30 | One of those sessions 15, 15, 14, or at RPE 9 | G1: nothing |
| 31 | An adjusted session between them | G1 still fires: adjusted days are skipped |
| 32 | Loaded move, 4 of the last 6 sessions short | G2: suggest a different version |

Vectors 21 to 32 run in `ChalkKit/Tests/ChalkKitTests/GrowthTests.swift`. Strength by movement (Trends and `get_block_review`) is checked on both sides against `shared/vectors/strength.json`.

## 11. Training blocks (Phase 8)

A plan carries a phase pattern, one phase per week, repeating from a Monday (`Plan.phases`, `Plan.blockStart`; default build, build, intensify, deload). The phase is an overlay applied to a session's steps before recovery rules; the plan is never rewritten.

**B1 Position.** The week's phase is the pattern's entry for the weeks since the block start (weeks before it count as its first week). A template week's own `phase`, or `isDeload`, overrides it.

**B2 Effects.** Only main-lift and accessory blocks change; warm-ups, shoulder work and mobility never do.
- build: as written.
- intensify: main lifts' RPE target +0.5, capped at 9. Reps hold, so P5 carries the weight.
- deload: sets halved, rounded up, minimum 1; RPE −2 (not below 5); weight held at last week's.
- maintain (in season): leg-area accessories lose a set (minimum 1); everything else as written.

**B3 Messages.** Today shows "Week 2 of 4: building." with the phase's line, the block's focus, and in the last week "This block ends Sunday. Claude can plan the next one." A changed step says what the phase did: "Deload week: 2 sets instead of 3, stop at RPE 6, not 8. Same weight as last time."

**B4 Forced deload.** Five or more red days in the last seven make the current week a deload, once per week. It is an AdaptationEvent of kind `phase` on the week (its `scheduledSessionId` is `StableId.named("week|yyyy-MM-dd")`), undoable from Today; undoing it does not let it fire again that week.

## 12. Harder versions (Phase 8)

Moves link to a harder and an easier version (`Exercise.harderId`, `easierId`). Suggestions are `ProgressionStep` records; nothing changes until the user accepts.

**G1 Step up.** A move with no weight to add, at the top of its range at or under the RPE target in all planned sets, three unadjusted sessions in a row: suggest its harder version.

**G2 Stalled.** A loaded move with 4 of its last 6 unadjusted sessions short of the target: suggest its first substitute, else its easier version.

Checked after each finished workout. One waiting suggestion per move; a dismissed one waits for three more sessions of that move. Accepting changes the move in every session of the active plan, routines included (sets and reps stay, progression becomes P5) and can be undone the same day.

## 13. Climbing circuits and open climbing

A `circuit` block holds a climbing circuit; `Circuit` in ChalkKit runs it. Three styles:

- **Rounds** (4x4s, linked circuits): self-paced. Each climb logged in the block counts one problem; when a round's problems are logged, the round rest timer starts. The round counter comes from the number of climbs logged against the block (`ClimbLog.plannedBlockId`), so it survives a relaunch.
- **On the minute:** a problem starts at the top of each interval for `perRound` intervals, then the round rest.
- **Timed intervals** (ARC bouts, 1 on 1 off): fixed work and rest seconds, `perRound` reps a round.

Clocked styles run from a start time on the live screen (`phase(atElapsed:)`), so they need no timer state of their own. Circuits are not scaled by recovery yet; pick ARC or open climbing on a red day (see `docs/CLIMBING.md`). An `openClimb` block has no structure: log what you climb.

**Open climbing** can also be started from "Start something else" with no plan session. It is a climbing workout with no planned session, walked as one open-climbing step, and counts toward consistency like any other workout.

Vectors are in `CircuitTests.swift`: a 4x4's position after 0, 3, 4 and 16 climbs; an on-the-minute clock at prep, inside an interval, in the round rest and done; timed work and rest; ARC bouts; and the spacing conflict reasons.

## 14. Swims (Phase 10)

A swim is a list of sets (`SwimSet`: role, stroke, repeats × distance, rest, effort, gear) at the end of a lifting session, or a session of its own. `SwimRules.apply` in ChalkKit eases it. It runs after the host session's recovery rules and changes only the swim. The rules change the swim the same way each time.

On the phone (S4) the result is one `swim` adaptation event on today's session, holding each planned swim set as the rules left it. Today shows it under a "Pool" label with its own "Do it as planned", which also comes with the session's "Do it as planned". Unlike R1 to R5 it is worked out again whenever what it reads changes (a reading arrives, a check-in is logged), until either undo is used that day. The message gives the reasons, then the main set, once: "main set 8 × 100 freestyle steady, not 8 × 100 pull at CSS with pull buoy".

- **W5's host test** is a shoulder-flagged lift that works the upper body (back squat is flagged but is not), hangboard, limit bouldering or campus, in the session as adjusted.
- **The phase** for W7 is the calendar default from week 1 on 14 December 2026 (`SwimPlan`). Claude writes paddles only after a passed exit test, so the calendar only has to hold them back.
- **W3's short swim** joins the 12 minute version as a pool step, offered and never required.

**W1 Green.** The swim is done as written. No event.

**W2 Yellow** (after R5, or red on an easy host that R3 only scaled):
- Warm-up, drills and cool-down are unchanged.
- Main and kick sets lose a quarter of their repeats (rounded down, minimum 1).
- CSS, fast and test sets are swum steady.
- Paddles come off.

**W3 Red.**
- If R3 made the host the minimum, the short swim (400 m, `SwimTemplates.shortSwim`) stands in, offered but not required.
- If R4 made the day rest, there is no swim.
- Nothing else is applied.

**W4 Short sleep** (under 5 hours): CSS, fast and test sets are swum steady over the same distance. A test becomes a steady swim.

**W5 Hard upper-body host.** If the host stresses the shoulder or has hangboard or limit work:
- The pull buoy and paddles come off, and pull sets become freestyle.
- Hard sets are swum steady.

**W6 Shoulder** (a check-in of 3 or more in the last 7 days, S2):
- Test sets are removed.
- The pull buoy and paddles come off.
- Main and kick sets, and any hard set, are swum easy.
- The main set is halved (rounded down, minimum 1).
- A drill that loads the shoulder is swapped. That means a high-load drill, or one done on the kickboard, which holds the arms overhead. It becomes the first drill along its "easier" line (`shared/swim-drills.json`) that is low-load and off the board. Single arm becomes doggy paddle, and kick with the board becomes kick with the snorkel. A plain kick set on the kickboard also becomes kick with the snorkel. The message names each swap: "and doggy paddle instead of single arm".
- The message ends "Stop the swim if the shoulder hurts."

**W7 Paddle gate.** Paddles come off before phase 4, and for 56 days after a check-in of 3 or more.

**W8 Deload.** In a deload week, main and kick repeats are multiplied by 0.6, rounded up, and test sets are removed.

**Order:** W3 first, then W6, W7, W4, W5, W2, W8. A rule is reported only when it changed the swim. With no recovery reading (R6), the swim stands.

| # | Given | Expect |
|---|---|---|
| W-1 | Leg day, green, 8 × 100 at CSS | No change |
| W-2 | Same, yellow, recovery 52 | W2: 6 × 100 steady; warm-up and drills unchanged |
| W-3 | Host became the minimum, recovery 24 | W3: the short swim, offered |
| W-4 | Host became rest (R4) | W3: no swim |
| W-5 | Green, 4.5 h sleep (R5 makes it yellow), 8 × 100 at CSS | W4, W2: 6 × 100 steady |
| W-6 | Green, 4 h sleep, a 400 and 200 test | W4: two steady swims, 400 and 200 |
| W-7 | Host stresses the shoulder; 8 × 100 pull at CSS with the pull buoy | W5: 8 × 100 freestyle steady, no pull buoy |
| W-8 | Shoulder flag; 6 × 100 pull steady with the pull buoy | W6: 3 × 100 freestyle easy, no pull buoy |
| W-8b | Shoulder flag; 4 × 25 single arm, 4 × 25 kick with the board | W6: 4 × 25 doggy paddle, 4 × 25 kick with the snorkel, both named in the message |
| W-8c | Shoulder flag; 4 × 25 kick with the kickboard | W6: 4 × 25 kick with the snorkel |
| W-9 | Phase 4, paddles, a check-in of 3 forty days ago | W7: same set, no paddles |
| W-10 | Phase 4, paddles, the check-in seventy days ago, or never | Paddles stay |
| W-11 | Deload week: 10 × 100, 4 × 25 kick, a 100 test | W8: 6 × 100, 3 × 25 kick, no test |
| W-12 | The same inputs twice | The same swim |

Vectors are in `SwimTests.swift`, with CSS, pace and swim totals checked against `shared/vectors/swim.json`.
