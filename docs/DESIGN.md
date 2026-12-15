# Design

**Chalk on stone** (December 2026). Chalk marks on dark stone, in a gym at any hour. It replaces the first look (Chalk & Slate by day, Night Shift by night), which read as generic. The app follows the system appearance; there is no in-app theme switch.

The feeling to hit: trustworthy, dedicated, approachable, and made by hand. Not hype-fitness, not clinical. Every screen has one hero, one loud moment and a lot of quiet.

## 0. The rules that make it

1. **One hero per screen.** The thing you act on or look at first is big. Often it is a stone surface. Nothing else on the screen competes with it.
2. **The figure is the signature.** The animated move figures (`MoveFigure`) get one large moment per screen where a move is in play: Today's hero, the live exercise, a move's detail. Elsewhere they are 44 pt thumbnails.
3. **Words before numbers.** One coach sentence leads; the metrics follow.
4. **Amber only on what you press,** and on the current step.
5. **Hand-made marks over system defaults:** chalk tally, chalk tick, ruled rows, grain. No SF Symbol + label + chevron rows repeated down a page unless it is a real list.
6. **Cut hard.** Live logging shows the current move, its sets and one line about what's next.

## 1. Tokens

Colours are in `App/Shared/Palette.swift`. Views use the names only.

| Token | Light (Daylight) | Dark (Night Shift) | Use |
|---|---|---|---|
| `paper` | `#F3F0E8` | `#0D1116` | Screen background, with grain |
| `surface` | `#FFFDF8` | `#161C24` | Cards, sheets |
| `tint` | `#EAE5D9` | `#222A35` | Filled tiles: chips, thumbnails, pills |
| `ink` | `#17191C` | `#F1ECE0` | Primary text |
| `mute` | `#62666D` | `#9AA2AF` | Secondary text |
| `line` | `#E0DACD` | `#252D38` | Hairlines, empty tracks |
| `stone` | `#1B2127` | `#1A222C` | The hero surface. Dark in both modes |
| `accent` | `#E9A23B` | `#EFAA45` | Amber. Primary button fill, current step, plates, markers. Never text on paper |
| `onAccent` | `#1A1205` | `#1A1205` | Text on amber |
| `accentText` | `#8A5A00` | `#F0B35A` | Links and accent text |
| `good` / `goodTint` | `#2A7347` / `#DCEBDD` | `#6FD39A` / `#183427` | Done, sent, green recovery |
| `warn` / `warnTint` | `#8F5E00` / `#F6E6C4` | `#F0B35A` / `#3A2E19` | Shoulder caution, yellow recovery |
| `bad` / `badTint` | `#B0391F` / `#F6DDD5` | `#FF8A70` / `#3E2224` | Red recovery and destructive actions only |
| `lift` | `#6A4BD8` | `#A890FF` | Lifting |
| `climb` | `#08766A` | `#3CCDB8` | Climbing |
| `swim` | `#2B5FD9` | `#7AA2FF` | Swimming |
| `mobility` | `#776033` | `#CDB78A` | Prehab and the minimum |
| `muscle` | `#E5482B` | `#FF7A57` | The glow on a figure's working muscles only |

`Glow.lift`, `.climb`, `.swim`, `.mobility`, `.rest`, `.amber` (and `SessionKind.glow`) are the fixed, vivid colours lighting a stone surface.

Rules:
- Kind colours are text-safe on paper and may now fill: a done day in the week strip, a chart series, a kind pill's dot, a tile behind a kind symbol at 12%. The kind is always written as well.
- A missed session is `mute`, never red.
- Every text and background pair reaches 4.5:1 (checked when the palette was set).

## 2. Type

Bricolage Grotesque, cut from the variable font into static weights in `App/Shared/Fonts`, plus SF Pro. All in `App/Shared/Typography.swift`, all scaled with `relativeTo:`.

| Role | Font |
|---|---|
| Hero title (session name on stone) | `.heroTitle`: ExtraBold 38, tracking -0.8 |
| Screen title | `ScreenTitle` / `.screenTitle`: ExtraBold 36, tracking -0.9 |
| Session name elsewhere | `.sessionTitle`: Bold 26 |
| Section title | `SectionTitle(text:trailing:)`: Bold 21, 32 above |
| Eyebrow (date, kind, phase over a title) | `Eyebrow` / `.eyebrow`: footnote semibold, `mute` |
| Big numbers | `.numerals(size, relativeTo:)`: Condensed ExtraBold, with `.monospacedDigit()` and `.contentTransition(.numericText())` when they change |
| Quiet display labels | `.displayMedium(size, relativeTo:)` |
| Body, labels, buttons | SF Pro text styles |

One very large thing per screen, then body, then small labels. Avoid screens carried by grey `.subheadline`. Sentence case everywhere; no all-caps labels.

## 3. Layout and surfaces

All in `App/ChalkCore/Design/Surfaces.swift`.

- `Metrics`: margin 20, card padding 18, card radius 24, hero radius 30, control radius 16, section gap 32.
- `.screenBackground()`: paper with grain. Every screen.
- `.stone(glow:)`: the hero. Stone, a mesh glow from the top trailing corner, grain, a lit top edge and a deep shadow. **Content inside renders in dark mode**, so `ink`, `mute` and the figure read as chalk on stone. At most one per screen.
- `.card()`: surface with a hairline and a soft two-layer shadow in light mode. For a secondary grouped thing (the week on Today, a chart). Not for every section.
- `.ruled()` rows between hairlines on paper for lists. Thumbnail 44, 14 between thumbnail and text, 12 vertical padding, hairline inset to the text.
- Left-aligned text. Numbers that belong to a row sit right-aligned in `.subheadline.weight(.medium).monospacedDigit()` at ink 80%.
- Minimum touch target 44 pt; set ticks, steppers and Start are larger.
- One primary button per screen.
- Glass (`glassEffect`, iOS and macOS 26, behind `if #available`) only on floating controls, never on content.

## 4. Motion

`App/ChalkCore/Design/Motion.swift`: `Motion.snappy` (state changes), `Motion.gentle` (arrivals), `Motion.press`, and `.entrance(i)`: a section rises in once, i beats after the screen opens.

- Answer actions. Don't add motion to frequent actions beyond a quick press and a tap.
- Bigger moments: starting (zoom from Today's hero into the live session), ticking a set (chalk tick draws, light haptic), a record (accent sweep, medium tap), finishing (numbers count up, success tap), the week filling in (a tally stroke draws).
- Numbers roll with `.contentTransition(.numericText())`.
- Haptics with `sensoryFeedback`: selection on pickers and steppers, impact on start, success on save and rest end.
- Reduce Motion turns every movement into a fade (`.entrance` and the tally already do).
- The figures and the weight picker's plates keep their own motion, unchanged.

## 5. Components

- **Buttons:** `.primary` (amber, 56 tall, lit top edge, press scale), `.secondary` (filled `ink` 7%, no outline), `.textLink` (`accentText` semibold, 44 tall).
- **Chips:** `Chip(text:tone:)`, `ShoulderChip`, `KindPill(kind:onStone:)` (dot + word), `KindMark` (4 pt bar).
- **Pills:** `PillPicker`: selected `ink` fill, others `tint` fill, no outlines, selection haptic.
- **Stepper:** `BigStepper`: round `tint` buttons 52, value in numerals 36 that rolls.
- **Chalk marks** (`App/Shared/ChalkMarks.swift`, also in widgets): `ChalkTally(done:target:)`, `ChalkTick(on:)`, `ChalkStroke` shape, `GrainLayer`.
- **Recovery dial:** an open 270 degree arc in the band colour, score in numerals, fills on appear.
- **Change note:** a 3 pt bar in the band colour, a bold first sentence, the rest in footnote, "Do it as planned" as a text link, on a faint `ink` 6% tile.
- **Today hero:** stone with the kind's glow; kind, time and length pills; the name in hero type with the detail and place; the first main move's figure animating at 132 × 150 on the trailing side (an SF Symbol for climbs, swims and rest); change notes; Start; the 12 minute version.
- **Week tally:** `WeekTally(done:target:note:)` beside the count in numerals.
- **Week scorecard:** the hero carries sessions done (title, tally, "N to go"); the row under it is % of the plan, minutes and streak, so the count is not said twice. A day's done line leads with what answered the plan, drops "0 min", and stops after two entries with "and N more".
- **Live footer:** "Next: <move>" and "Finish and save" are secondary while the step has work left, and turn primary once every set is ticked (for climbs, hangs and swims, once anything is logged). The set's amber ring is the one thing to press until then, as on the Live Activity.
- **Week strip:** seven tiles: dashed kind outline while planned, filled kind colour with a white chalk tick when done, a short dash on rest days, an ink ring on today.
- **Block line:** the phase sentence with a row of week capsules, the current one amber.
- **Caution:** "Shoulder" chip on `warnTint`, substitute on the line under the name.
- **Weight picker, load line, belt, Best yet:** behaviour and drawing unchanged (`WeightPicker.swift` is not edited); only the chrome around them follows this system.
- **Charts:** Swift Charts. Kind colours where a chart splits by kind, `ink` bars, `accent` lines and marks, rounded bar ends, no grid clutter, one plain finding sentence above each chart in the eyebrow-then-sentence pattern. Mac shows values under the pointer.

## 6. Copy in the UI

Two voices, the same in light and dark (CLAUDE.md §8). Neither uses exclamation marks, emoji or medical claims.

**The coach** speaks for the plan, adaptation, recovery, the shoulder and logging. Second person, present tense. Describe, do not judge. Every automatic change follows one pattern: **what changed, then why, with the number.**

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

**The mascot** speaks for the streak, in the first person: nudges, the widget line, the missed-day notice, the finish celebration and milestones. It may use pressure, guilt and loss, always with the way out named, and the way out is usually twelve minutes.

| Situation | Mascot copy |
|---|---|
| Session time passed | It's 6:40. Upper pull is still waiting, and so am I. |
| Evening | Four days in a row, and tonight is where it ends unless you move. |
| Last call | I'm crumbling. Twelve minutes before 4 am keeps all 23 days. |
| Streak lost | You left me. 23 days, gone. Start again today. |
| Freeze used | Your freeze covered yesterday. That was the only one. |
| Done | Chalked up. 24 days. |
| Rest day | Rest day. I'm sleeping too. |
| Pain 3/10 or more, red day | Today the 12 minute version is enough, or rest. The streak holds either way. |
| Nudge title | Chip is waiting. Chip is worried. Chip is crumbling. |
| Gentle nudge (pain or red day, the only one) | An easy day counts |
| Morning after, plain (after a gentle day) | The streak starts again today. |
| Done, after a lost streak | Day one again. I'm back together. |
| Milestone (7, 14, 30, 50, 100, then every 100) | 30 days. I've never been this solid. |
| Second workout in a day | Already counted today. Still 24 days. |

The mascot never asks for more than the minimum on a pain or red day, never speaks on a rest day except to rest, and never names a number of sets, a weight or an effort: that is the coach's job.

Buttons say what happens: "Start workout", "Log send", "Log, not sent", "Finish early and save". The same action keeps the same name everywhere.

Words to avoid in both voices: crush, smash, beast, grind, cheat, lazy, push through. The coach also avoids fail and should have.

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

## 6d. The builder

- **One screen.** A session's blocks and their rows in one list; nothing pushes a screen. Tapping a row grows it into a tray in place, one open at a time. Steppers coarse-step on the round buttons and take a typed number when you tap the value.
- **Swipe** to duplicate or remove, with an Undo banner for 8 seconds. Hold and drag to reorder, even into another block.
- **Bottom strip:** "About 1 h 00", moves and sets, and body-area chips, with a gap shown dashed ("No legs"). Under it the add bar: Moves (primary), Climbing, Pool, Block.
- **Pool composer:** every swim set in one list, with swim shapes as one tap. A drill set's tray shows the swimmer thumbnail, the drill's purpose and "How it's done", which opens the drill's page as a sheet.
- **Move picker:** "Usually with <session>" and "Recent" above the list, hidden while searching. Section titles are footnote semibold in mute, as rows rather than pinned headers.
- At accessibility text sizes, trays, actions and the details row stack vertically, and the stepper buttons scale with the text.

## 6e. Chip and the streak

- **Chip** is a block of chalk drawn in shapes, in seven moods: proud, ready, waiting, worried, crumbling, wrecked, asleep. The app gives it small idle motions; widgets and Reduce Motion get the still pose; tinted and Lock Screen modes draw it in outlines.
- **Streak card** on Today, Week (this week) and Mac Today: Chip, the count in numerals, Chip's line, then a coach line: the freeze held or how to earn one, days to the next milestone, and the best streak when it is longer.
- **Finish celebration:** after Save the finish sheet becomes the celebration. Chip starts in the day's mood and springs back to proud with a success haptic, the count ticks from the old streak to the new one, then the week's tally strokes draw in and "Best yet" lines follow. Done closes it. With Reduce Motion the final state shows at once.

## 6f. Swim drills

- **Library:** filter pills (All, This phase, Easy on the shoulder, No gear) over a searchable list. Each row: a swimmer thumbnail cropped to the head and arms, the name with a "Shoulder" chip on a high-load drill, the purpose, then phases, gear and how many times you've swum it in mute.
- **Detail:** a hero on stone with the swim glow, the moving swimmer (tap to pause), the load chip and the purpose; then "How it's done" (numbered cues, then "It should feel" on a swim-coloured bar), "If it goes wrong" (each fault with its fix), the shoulder box (amber when the load is high, with "Stop the drill if ..."), your history with a feel chart, easier and harder drills, "Add to a session", and the evidence label.
- **Swimmer:** side-on, under a tinted water line. Goggles turn toward you on the breath, bubbles on the breath out, the snorkel, board, wall and pool floor when the drill uses them. It loops at the drill's pace; with Reduce Motion, or in a list, it holds the drill's key moment.
- **Feel chips:** "How did it feel?" with five chips: Fell apart, Shaky, Getting there, Smooth, Clicked. Tap again to clear.

## 7. Widgets and Live Activity

- **Small widget:** Chip and the streak count on top, the session name and time below. Rest day: "Rest day" and tomorrow's session.
- **Medium widget:** the same plus recovery, Chip's line and the first exercises while they fit.
- **Lock Screen:** rectangular: one-colour Chip, session, time and streak. Circular "Streak": Chip and the count.
- **Through the day:** the widget steps through Chip's moods with no app open (ready, waiting from the session time, worried from 8 pm, crumbling from midnight, wrecked at 4 am), and turns proud once the app saves a workout.
- **Live Activity summary:** at the finish it ends on the streak ("57 days in a row"), "Done in 45 min, 12 sets" and a full step bar, with no buttons, and stays 15 minutes.
- **Live Activity:** exercise name, "Set 2 of 3", the set to load in accent ("6 × 95 lb") with the plates under it in mute ("25 a side"), and the rest timer counting down. When the move is done, the next move and its first set ("Next: Romanian deadlift, 8 × 95 lb"). Dynamic Island compact: timer; expanded: exercise, set, and the set and plates on one line.
- **Live Activity buttons:** at most two, under the details on the Lock Screen and in the expanded Dynamic Island. "Done" (accent fill) while a set is waiting logs it as shown and starts the rest. "Skip rest" (outlined) while resting. "Next move" (accent fill) once the move's sets are all ticked. With buttons showing, the progress bar is left out and lines stay single, to fit the Lock Screen's height.

Widgets use the same tokens and follow the system appearance.

## 8. Mac

Sidebar (Today, Plan, Moves, History, Week, Trends, Swim drills, ⌘1 to ⌘7) and a wide content area. Charts get more room and hover values; plan editing uses a two-column layout (week on the left, session editor on the right), and so do Moves and Swim drills (the library on the left, the move or drill on the right). The streak card sits on Today. Today puts recovery, the block line, the session and the week strip on the left and the step list on the right. History keeps to a readable column. Follow macOS conventions for toolbars, menus and keyboard shortcuts instead of stretching the phone layout.

## 9. Accessibility

- Dynamic Type through accessibility sizes on every screen; set rows reflow to two lines.
- VoiceOver: a set row reads as one element ("Set 2, 25 pounds added, 6 reps, RPE 7, not done"); the dial reads score, band and source.
- Colour is never the only signal: bands carry a word, chips carry a label.
- Timers announce the end of a rest or hang with a haptic and, if enabled, a sound.
