# Inspicado reference pass, December 2026

A reference pass over Today, Week and live logging after the Chalk on stone redesign. The references come from Inspicado's public catalogue (read-only, lexical search; semantic search and image similarity are off). I opened every reference below with `get_screen` and looked at the image itself. Search cards alone were not used as evidence.

Chalk was checked on the iPhone 17 Pro Max simulator with demo data. It is not synced to a server.

## References

| Ref | App, edition | Screen | Link |
|---|---|---|---|
| G1 | Gentler Streak, ed. 18 | Home: the day's verdict as the headline, a gauge, recommendations | [89addee0](https://inspicado.com/reference/ccc0bb26-39b3-48fa-862d-2df69182840e/89addee0-a199-4220-bf7c-5fc6b916e1da) |
| G2 | Gentler Streak, ed. 19 | Home, scrolled: past activities as one row each | [48b8ee77](https://inspicado.com/reference/ccc0bb26-39b3-48fa-862d-2df69182840e/48b8ee77-469e-4900-9479-8d419e72775a) |
| H1 | Hevy, ed. 117 | Log workout, clock: −15 s and +15 s beside the timer | [472959e5](https://inspicado.com/reference/cf2a2ec4-b4c9-4a33-96b3-c316e7165a3b/472959e5-3ea0-4383-aa0b-2ad54714d579) |
| H2 | Hevy, ed. 118 | The same clock while running | [2ae07c12](https://inspicado.com/reference/cf2a2ec4-b4c9-4a33-96b3-c316e7165a3b/2ae07c12-4429-41ff-9444-103806f75005) |
| H3 | Hevy, ed. 69 | Log workout: a set table with a tick on each row; Finish top right; no global "next" button | [6fea1a9d](https://inspicado.com/reference/cf2a2ec4-b4c9-4a33-96b3-c316e7165a3b/6fea1a9d-357c-4d40-a2eb-9cd50a2b8a78) |
| H4 | Hevy, ed. 106 | Log workout with the exercise thumbnail beside the name | [81d8f95c](https://inspicado.com/reference/cf2a2ec4-b4c9-4a33-96b3-c316e7165a3b/81d8f95c-25d8-4753-8450-e1a5471c471f) |
| S1 | Strava, ed. 75 | Goals: "This week • 3 achieved", "3 / 2 runs completed", each stated once | [fd5e4a0c](https://inspicado.com/reference/1ac190cf-46ee-4c65-845d-38bb8354219d/fd5e4a0c-1c91-43e6-97cb-63fe2623fea6) |
| R1 | Runna, ed. 212 | Missed workouts: each choice says what it does to this week, with the number | [321454f7](https://inspicado.com/reference/ebef7392-8560-4e35-99c9-e6321a9f9ad2/321454f7-be6f-48af-999a-4bb5f4d2f09d) |

Strong, Fitbod screens, Streaks, Flighty, Crouton and Any Distance were not used. Strong is not in the catalogue. The others turned up nothing that bore on these three screens.

## Findings, ranked by user impact

### 1. Live: the amber button says "Next" before you have logged a set (controls, content priority). Changed.

**Observed in Chalk:** on a fresh move, the footer's amber primary reads "Next: Romanian deadlift", while the amber ring on set 1 is the thing to press. Two amber targets compete, and the louder one skips the move. It stays primary while resting between sets.

**Evidence:** Hevy keeps the tick on each set row as the action and has no full-width "next" button during sets (H3, H4). Chalk's own Live Activity already follows this rule. DESIGN.md §7 says "Done" applies while a set is waiting, and "Next move" gets the amber fill only once the move's sets are all ticked.

**Change:** "Next: …" and "Finish and save" stay where they are and do the same thing. They use the secondary style until the current step is done (every set ticked; for climbs, hangs and swims, once anything is logged), then become the amber primary. Rule 4, amber only on what you press next, now holds.

### 2. Week: one number said four ways (content priority). Changed.

**Observed:** the hero says "One of five so far", the tally shows one of five marks, the sentence ends "4 to go", and the first stat tile repeats "1 of 5 Done".

**Evidence:** Strava gives each weekly goal one line and one ratio (S1). Gentler Streak states the verdict once and lets the gauge carry the rest (G1).

**Change:** I dropped the "Done" tile. The row is now % of the plan, minutes, and streak (or days trained for a past week). All four consistency measures are still on the screen, and the sessions count lives in the hero.

### 3. Week: a day's done line can become a semicolon list (content priority, state handling). Changed.

**Observed:** with demo data, Monday reads "Swim, 1 min; Swim, 0 min; Open climbing, 0 min; Minimum, 42 min". The entry that counted comes last, and "0 min" reads like nothing happened. A swim logged by distance has no minutes.

**Evidence:** Gentler Streak shows one activity per row, with the headline value first (G2).

**Change:** the logs that answer the plan come first ("Done", "Minimum"). Any other log with 0 minutes shows without a time. After two entries the line ends "and N more". The full list stays in History.

### 4. Week: "and it count" (copy). Fixed.

The sentence for a single minimum workout now reads "and it counts".

### 5. Live, at accessibility sizes: the floating footer takes about a third of the screen while resting (layout). Not changed.

At Accessibility Large, the rest banner plus Next cover the set rows. A fix would mean a compact rest layout at large sizes. That needs its own design check, so it is left for a later pass.

### 6. Live: blank band in the hero under the move name (layout). Not changed.

The figure's 120 × 140 frame sits bottom-aligned with today's ask, so about 55 pt of the hero above the ask is empty. The drawing's framing lives in `MoveFigure`, which this pass does not edit. Noted for the figure work.

## Evidence against change (kept as is)

- **Rest timer controls.** Hevy offers −15 s and +15 s (H1, H2). Chalk already has "+30 s" and "Skip" in the rest banner, which covers the same need with fewer targets.
- **Today's structure.** Gentler Streak leads with a verdict headline, a gauge, then recommendations (G1). Chalk's Today already does the same in its own system: the recovery dial and its sentence, the block line, then one stone hero with Start. The demo state (today already done) offered nothing the evidence says to change.
- **Coach tone.** Runna's missed-workout sheet (R1) is a useful structure (each option states its effect on the week with a number), which Chalk already follows. Its tone, with exclamation marks and "You've got this!", is the opposite of Chalk's voice.

## Taste, not evidence

- Whether Today's title should state the day's verdict ("A lighter day.") instead of "Here's today." Gentler Streak does this (G1), but DESIGN.md §6 fixes the title, and this is a voice decision for Connor.
- Whether the Week hero needs the tally when the title already gives the count. I kept it as the redesign's signature mark.

## Limits

- Screenshots show layout, not timing. No reference here says anything about motion.
- References are still captures from recorded editions. Their current app versions may differ.
