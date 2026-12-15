# Inspicado reference pass, 15 December 2026

Three screens of the iOS app (Today, Week and live logging) compared with real fitness app screens from Inspicado's public catalogue, after the Chalk on stone redesign. The catalogue is read-only and lexical: semantic search and image similarity are off. I opened every reference below with `get_screen` and looked at the image itself; search cards alone were not used as evidence.

Searches: "rest timer", "this week" and "start workout" on iOS Health & Fitness screens, plus Fitbod's "Logging a set" flow.

## References

| Ref | App, edition | What it shows | Link |
|---|---|---|---|
| F1 | Fitbod, ed. 92 | A move's sets with one red "LOG SET" button while sets remain | [95917d9d](https://inspicado.com/reference/3bdabe9b-9287-43ff-9758-82b6558538a9/95917d9d-901a-474c-b86c-ef7994cb5181) |
| F2 | Fitbod, ed. 95 | Rest as a compact bottom panel: "0:11", −10 and +10, pause; the rest also shows inline between set rows | [253d6da9](https://inspicado.com/reference/3bdabe9b-9287-43ff-9758-82b6558538a9/253d6da9-a4af-4e03-b74a-3662133cbcd9) |
| F3 | Fitbod, ed. 98 | All three sets ticked: only now a "DONE" button to leave the move | [4916bf3c](https://inspicado.com/reference/3bdabe9b-9287-43ff-9758-82b6558538a9/4916bf3c-f6ac-4138-873d-2f09817b2a89) |
| F4 | Fitbod, ed. 170 | Home: two big numbers and one "Start Workout" button | [9e711507](https://inspicado.com/reference/3bdabe9b-9287-43ff-9758-82b6558538a9/9e711507-9195-46d0-aeca-9cbc9cad98ad) |
| H1 | Hevy, ed. 69 | Log workout: a tick on each set row, Finish top right, no full-width "next" | [6fea1a9d](https://inspicado.com/reference/cf2a2ec4-b4c9-4a33-96b3-c316e7165a3b/6fea1a9d-357c-4d40-a2eb-9cd50a2b8a78) |
| H2 | Hevy, ed. 118 | Timer: −15 s and +15 s beside the clock | [2ae07c12](https://inspicado.com/reference/cf2a2ec4-b4c9-4a33-96b3-c316e7165a3b/2ae07c12-4429-41ff-9444-103806f75005) |
| S1 | Strava, ed. 75 | Weekly goals, each said once: "This week • 3 achieved", "3 / 2 runs completed" | [fd5e4a0c](https://inspicado.com/reference/1ac190cf-46ee-4c65-845d-38bb8354219d/fd5e4a0c-1c91-43e6-97cb-63fe2623fea6) |
| G1 | Gentler Streak, ed. 18 | Home: the day's verdict as the headline, one gauge, two recommendations | [89addee0](https://inspicado.com/reference/ccc0bb26-39b3-48fa-862d-2df69182840e/89addee0-a199-4220-bf7c-5fc6b916e1da) |
| G2 | Gentler Streak, ed. 19 | Past activities: one row each, headline value first | [48b8ee77](https://inspicado.com/reference/ccc0bb26-39b3-48fa-862d-2df69182840e/48b8ee77-469e-4900-9479-8d419e72775a) |

Also opened and not used: Hevy rest-timer picker (1a6e554f), Fitbod exercise settings (2a63996b). They are about setting the timer's length, which Chalk does not ask for.

## Decisions

### Live logging

1. **Controls: the button that moves on stays quiet until the move is done.** Changed. On a fresh move, Chalk's amber footer read "Next: Romanian deadlift" while the amber ring on set 1 was the thing to press. Fitbod's only loud button logs the set while sets remain and becomes "Done" once all are ticked (F1, F3). Hevy has no full-width "next" at all (H1). DESIGN.md rule 4 already says amber goes only on what you press next. "Next: …" and "Finish and save" now use the secondary style until every set of the move is ticked (for climbs, hangs and the pool, once something is logged), then turn amber. They do the same thing either way. New style: `AdvanceButtonStyle` (`.advance(lit:)`) in `Controls.swift`.
2. **Layout: the rest banner at accessibility sizes.** Changed. At Accessibility Large the banner (eyebrow, 48 pt clock and pills) plus Next took about a third of the screen and covered the set rows. Fitbod's rest panel is a single compact band (F2). At accessibility sizes the "Rest" eyebrow is dropped (the clock's spoken label still says "Rest") and the clock stops growing past xxxLarge. The +30 s and Skip buttons keep their full size.
3. **Feedback: rest controls.** Kept. Hevy and Fitbod offer a small step down and up (H2, F2). Chalk's +30 s and Skip cover the same need with fewer targets.

### Week

4. **Content priority: say the sessions count once.** Changed. The hero said "One of five so far", the tally showed one of five marks, and the first figure repeated "1 of 5 Done". Strava gives each weekly goal one line and one ratio (S1). The Done figure is gone; the row is now % of the plan, minutes, and streak (or days trained for a past week). All four consistency measures are still on the screen.
5. **Content priority: a day's done line.** Changed. With demo data Monday read "Swim, 1 min; Swim, 0 min; Open climbing, 0 min; Minimum, 42 min": the entry that counted came last and "0 min" read as nothing. Gentler Streak shows one activity per row with the headline first (G2). Logs that answer the plan ("Done", "Minimum") now come first, entries with no minutes show without a time, and after two entries the line ends "and N more". History keeps the full list.
6. **Copy.** "and it count" now reads "and it counts", and "One other session as well, which count" now reads "which counts".

### Today

7. **Kept as is.** Gentler Streak leads with the day's verdict, one gauge and its recommendations (G1); Fitbod's home is two numbers and one Start button (F4). Chalk's Today already has that order in its own system: recovery dial and sentence, block line, one stone hero with Start, then "Start something else" as a text link. Nothing in the references argues for a change.

## Taste, not evidence

- Whether Today's title should be the day's verdict ("A lighter day.") rather than "Here's today." Gentler Streak does this (G1), but DESIGN.md §6 fixes the title. That is a voice call for Connor.
- Whether Week's hero needs the tally when the title gives the count. Kept as the redesign's signature mark.

## Limits

- Screenshots show layout, not timing or gestures. Nothing here says anything about motion.
- The references are captures of recorded editions (Fitbod's from 2022). The apps' current versions may differ.
- An earlier pass on 14 December reached similar findings on branch `claude/inspicado-pass-a3ab60`. That branch also carries unrelated work and was not merged. This pass re-inspected the references and made the changes on `main` on its own.
