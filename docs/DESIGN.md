# Design

Chosen from `mock/chalk.html`: **Chalk & Slate in light mode, Night Shift in dark mode.** The mock's Field Notebook direction is not used. The app follows the system appearance; there is no in-app theme switch.

The feeling to hit: trustworthy, dedicated, approachable. Not hype-fitness, not clinical. It should read like a coach's clipboard in daylight and like a quiet bar back-room at 1 am.

## 1. Tokens

Every colour is a named asset with a light and a dark value. Views use the names only.

| Token | Light (Chalk & Slate) | Dark (Night Shift) | Use |
|---|---|---|---|
| `paper` | `#EEF1EF` | `#151B26` | Screen background |
| `surface` | `#FBFCFB` | `#1E2634` | Cards, sheets |
| `ink` | `#22292D` | `#ECE6D8` | Primary text, done states |
| `mute` | `#5E6A6F` | `#97A0B2` | Secondary text |
| `line` | `#CCD4D0` | `#2E3849` | Dividers, empty tracks |
| `accent` | `#2F5F85` | `#E3A43C` | Primary button, current step, chart line |
| `onAccent` | `#F4F8FB` | `#1A1408` | Text on accent |
| `tint` | `#DCE7EF` | `#2B2A22` | Neutral chips, segmented track |
| `good` / `goodTint` | `#3F7A58` / `#D8E9DD` | `#7FC29B` / `#1F3A30` | Sent, done, green recovery |
| `warn` / `warnTint` | `#9A6A12` / `#F3E7CB` | `#E3A43C` / `#3A3020` | Shoulder caution, yellow recovery |
| `bad` / `badTint` | `#A6432F` / `#F2DAD3` | `#EE8A72` / `#40282A` | Red recovery only |
| `muscle` | `#E5482B` | `#FF7A57` | The glow on a move figure's working muscles only |
| `lift` | `#7A4F8F` | `#C59BDD` | Lifting sessions: kind mark, week strip word, chart bars |
| `climb` | `#2C7A77` | `#63C3B9` | Climbing sessions, the same places, and hardest sends in Trends |
| `mobility` | `#8A7240` | `#C8B488` | Prehab and the minimum workout |
| `swim` | `#4A55A2` | `#9AA6F0` | Swimming. Ultramarine, kept apart from `climb` teal and the blue accent; 5.9:1 on paper in light, 7.5:1 in dark |

Rules:
- Kind colours mark, they don't fill: a 4 pt upright bar at a row's leading edge, the kind word, or a chart series. The kind is always written as well.
- One accent per mode. The accent changes hue between modes on purpose: blue chalk-bag in daylight, amber bar light at night.
- `bad` is for red recovery and destructive actions. A missed session is shown in `mute`, never red.
- In dark mode `warn` equals `accent`. A caution chip is told apart by its tint background and its word, not by hue. Never rely on colour alone.
- Check contrast for every text and background pair at build time; body text must reach 4.5:1.

## 2. Type

- **Display:** Bricolage Grotesque (bundled, OFL), weight 650, tracking -2%. Screen titles, session names, the dial number. Scaled with `relativeTo:` so it follows Dynamic Type.
- **Text:** SF Pro through the system text styles. All body, labels and buttons.
- **Numbers:** SF Pro with `.monospacedDigit()` wherever a number can change in place: timers, sets, weights, scores.

Night Shift used Manrope in the mock. The app uses one type system across both modes, so Manrope is dropped.

| Role | Style |
|---|---|
| Screen title | Display 31, `relativeTo: .largeTitle` |
| Session name | Display 25, `relativeTo: .title` |
| Section heading | Display 19, `relativeTo: .title3` |
| Body | `.body` |
| Secondary | `.subheadline`, `mute` |
| Timer | SF Pro 38 bold monospaced; hangboard 84 |

Sentence case everywhere. No all-caps labels.

## 3. Layout

- Screen margin 18, card padding 16, 12 between cards, 26 above a section heading.
- Corner radius: cards 22 light / 16 dark is a mock artefact; the app uses **20 for cards, 14 for buttons and inputs, full for chips** in both modes.
- Cards are `surface` on `paper`. Light mode adds a very soft shadow; dark mode uses no shadow and no border.
- One card per screen, for the thing you act on: Today's session, the weekly split, Week's planned and done. Everything else is rows between hairlines on `paper` (`.ruled()`), so screens don't read as stacks of identical boxes.
- Left-aligned text. Numbers that belong to a row sit right-aligned on the same baseline.
- Minimum touch target 44 pt. Set ticks, steppers and the start button are deliberately larger: they are used with chalky or tired hands.
- One primary button per screen. The minimum workout is always the secondary button directly beneath it.

## 4. Motion

- Answer actions; do not decorate. Ticking a set fills the tick and starts the rest bar. Switching recovery state cross-fades the changed lines.
- Rest and hang timers move once a second. Nothing else animates on its own.
- Respect Reduce Motion: replace movement with a fade.
- Haptics: a light tap on set tick, a firmer one when a rest or hang ends, and a selection click at each notch of the weight ruler.
- Plates slide onto the bar and spring as the weight changes: they answer the drag, so they are allowed to move. Reduce Motion turns them into a fade. On a dip belt they drop onto the chain from above.
- Three small moments, each once: the tick's checkmark bounces; a record set's "Best yet" line gets one accent sweep and a medium tap; the finish sheet's numbers count up from zero and saving gives a success tap. Reduce Motion fades them in.

## 5. Components

- **Recovery dial:** ring filled to the score in the band colour, number inside, source and the two inputs beside it. "Estimated" replaces "Whoop" when the score comes from Health.
- **Session card (hero):** name, time, length, place; the change note; start button; minimum button.
- **Change note:** a 3 pt bar in the band colour on the leading edge, a short bold line, one or two sentences with the number, and "Do it as planned".
- **Caution chip:** "Shoulder" on `warnTint`, with the suggested substitute on the line beneath the exercise name.
- **Set row:** set number, weight, reps, RPE, tick. Pre-filled from the target; tap a cell to change it.
- **Stepper:** large minus and plus around a big value (grade, attempts, reps, RPE).
- **Weight picker:** the set sheet's top half. The weight in display type with "lb", one line saying what it means ("25 + 5 a side on the 45 lb bar", "Each dumbbell", "Under the 65 lb safety bar. The weight counts the bar."), a picture of the load (a bar with its plates, or a dumbbell whose heads grow), a ruler dragged under an accent marker, and jumps: "Last 105", −5, +5, +10. Plates of 25 lb and up are accent, smaller ones ink. Tapping the number types a weight. A bar lift with nothing picked opens at the empty bar.
- **Load line:** above a bar lift's set rows, a small bar with the next set's plates and "Load 25 + 5 a side." For a weighted pull-up or dip, a small belt and "Hang 25 + 10 on the belt."
- **Best yet:** under a lift's sets after a record set, on `tint` with an accent arrow: "Best yet: 8 × 55 lb."
- **Kind mark:** a 4 pt capsule in the session kind's colour at a row's leading edge.
- **Hang timer:** phase word, very large seconds, one pill per rep.
- **Week strip:** seven days, today on `surface`, session kind under each letter in its kind colour, rest days in `mute`.
- **Stat tile:** large number in display type, short label, a thin rule on its leading edge; four across, two by two at accessibility sizes. Used only on the scorecard, and hidden until something is logged.
- **Step list:** each step with its move's figure at 36 pt (a climbing or hand symbol for climbs and hangs), rows between hairlines.
- **Charts:** Swift Charts, `ink` bars, `accent` lines, kind colours where a chart splits by kind, one sentence of plain-language finding under each. On the Mac, the week under the pointer shows its numbers.

## 6. Copy in the UI

Voice: calm coach, the same in both modes. Second person, present tense. Describe, do not judge. No exclamation marks, no emoji, no medical claims, no guilt.

Every automatic change follows one pattern: **what changed, then why, with the number.**

| Situation | Copy |
|---|---|
| Title, Today | Here's today. |
| Green | No changes today. Do it as written. |
| Yellow | Eased back a little. Main lifts stop at RPE 7, not 8. Each accessory loses a set. Recovery is 52%. |
| Red | Today is the short one. Recovery is 24% after 4 h 50 of sleep. Upper pull moves to Thursday. |
| Override | Do it as planned |
| Minimum button | Short on time? Do the 12 minute version |
| Missed, moved | Monday's session moved to Wednesday. Wednesday was free. |
| Dropped | Friday is off the list after two low mornings. It doesn't count against you. |
| No recovery data | No recovery reading this morning. The plan stands. |
| Shoulder caution | Hard on an AC joint. Try landmine press. |
| Needs a time | Needs a time |
| Scorecard title | Four of five |

Buttons say what happens: "Start workout", "Log send", "Log, not sent", "Finish early and save". The same action keeps the same name everywhere.

Words to avoid: crush, smash, beast, grind, fail, cheat, lazy, should have.

## 6a. Moves and figures

- **Figure:** a stick figure on a floor line. Near limbs and torso in ink, far limbs in mute at 75%, weights in the accent, fixed props (bar, bench, rungs, cable) in line or mute. Round caps and joins. One rep loops at the move's tempo with a short pause at each end. Each move is framed to the box its rep stays inside.
- **Thumbnail:** the end of the rep, static, in a 46 pt tile on the tint colour, lines 1.7 times heavier so they read at that size.
- **Detail:** a 260 pt figure card, "Tap the figure to pause it." under it, then the name, "Squat, barbell. Quads, glutes.", the cue, the shoulder caution, your last three times, and "Add to a session".
- **Picking:** body-area chips over a searchable list; picked moves show their order in an accent circle; the info button opens the detail. The footer says sets and reps fill in and can be changed after.
- **Live:** under the exercise name, the thumbnail and "How it's done", and a menu with "Swap for another move" and "Skip today" ("Remove from today" for an added move). A + at the end of the progress bar adds moves.
- **Copy:** "Added today" under a move added to a planned workout. "Start something else", "Pick the moves", "Start empty". "Save as a session in your plan."

## 6b. Growth

- **Today:** under the recovery row, "Week 2 of 4: building." in semibold ink, then the phase's line in mute ("Sets as written; the weight goes up when you earn it."), the block's focus if set, and in the last week "This block ends Sunday. Claude can plan the next one." A forced deload shows its reason with an Undo link.
- **Step-up card:** "Ready for weighted pull-ups?" with the reason ("3 × 8 at RPE 7, three sessions running.") and what switching changes; Switch (primary) and Not yet (secondary). After switching, one line with Undo for the rest of the day.
- **Live:** a phase change reads "Deload week: 2 sets instead of 3, stop at RPE 6, not 8. Same weight as last time." An overload step reads "You got 9 at 300 lb against a target of 5, so today is 15 lb heavier."
- **Trends:** "Strength by movement": each movement's weekly best estimated max as a change from its first week, up to five, in accent, good, bad, ink and mute (accent and warn match in dark mode), with one finding line over four weeks.
- **Plan editor:** a Training block section: one picker per week, add or remove a week, the Monday it counts from, and a focus line.

## 6c. Climbing and choosing a day

- **Choose for <day>:** a sheet from the Plan tab. "On <day> now" with Edit and "Make <day> a rest day" (in bad), then "Swap with another day" or "Move here from another day" with a footer saying what happens to the other day, then the saved sessions grouped by what they are, then "New session on <day>". Each row: icon, name, what it is, minutes on the right with a "Hard" or "Hard on fingers" tag under them, and a warning in warn on its own line below when the day breaks a spacing rule: "Within 48 hours of Monday's limit climbing. Hard finger days need two days between them."
- **Circuit, live:** the line above the title says how it runs ("Back to back, 4 min between rounds, around V3"); the title is the circuit ("4 rounds of 4", "On the minute"). One card: the round and problem, one capsule a problem grouped by round, the grade stepper, then Sent (primary) and Fell (secondary). After a round, "Rest 4 min before round 2. The timer is running." and the rest bar. Clocked circuits show a dial with the phase word, the seconds left in 72 pt and one capsule an interval; "Start the clock" and "Stop the circuit".
- **Copy:** "Open climbing", "Climb what you like and log each climb."

## 7. Widgets and Live Activity

- **Small widget:** session name, time, band colour dot. Rest day: "Rest day" and tomorrow's session.
- **Medium widget:** the same plus the change note's first line and the first three exercises.
- **Lock screen:** session name and time; circular: recovery dial.
- **Live Activity:** exercise name, "Set 2 of 3", the set to load in accent ("6 × 95 lb") with the plates under it in mute ("25 a side"), and the rest timer counting down. When the move is done, the next move and its first set ("Next: Romanian deadlift, 8 × 95 lb"). Dynamic Island compact: timer; expanded: exercise, set, and the set and plates on one line.
- **Live Activity buttons:** at most two, under the details on the Lock Screen and in the expanded Dynamic Island. "Done" (accent fill) while a set is waiting logs it as shown and starts the rest. "Skip rest" (outlined) while resting. "Next move" (accent fill) once the move's sets are all ticked. With buttons showing, the progress bar is left out and lines stay single, to fit the Lock Screen's height.

Widgets use the same tokens and follow the system appearance.

## 8. Mac

Sidebar (Today, Plan, Moves, History, Week, Trends) and a wide content area. Charts get more room and hover values; plan editing uses a two-column layout (week on the left, session editor on the right), and so does Moves (library on the left, the move on the right). Today puts recovery, the block line, the session and the week strip on the left and the step list on the right. History keeps to a readable column. Follow macOS conventions for toolbars, menus and keyboard shortcuts instead of stretching the phone layout.

## 9. Accessibility

- Dynamic Type through accessibility sizes on every screen; set rows reflow to two lines.
- VoiceOver: a set row reads as one element ("Set 2, 25 pounds added, 6 reps, RPE 7, not done"); the dial reads score, band and source.
- Colour is never the only signal: bands carry a word, chips carry a label.
- Timers announce the end of a rest or hang with a haptic and, if enabled, a sound.
