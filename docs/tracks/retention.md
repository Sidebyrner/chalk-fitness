# Track B: retention

Notes for the integration pass (Phase 11). ARCHITECTURE.md is already updated (§2, §3, §4, §10, §11 and a new §13, "Streak and Chip"). The rest goes into DESIGN.md, DECISIONS.md and CLAUDE.md, as listed at the end.

**Status:** stages 1 to 6 done (`dddd357`, `407033d`, `762d4d8`, `38df751`, `4523aba`, `f28265e` and this note). Nothing pushed. Not seen on a device.

## The rules (stage 1)

- A training day runs 4 am to 4 am (`Consistency.dayEndHour`). `Adapter.markMissed` waits until 4 am.
- `Consistency.run`: met and rest days add one; a missed day uses the one held freeze or ends the streak. Reaching the week's target earns a freeze from the next day; only one is held. Derived from history, never stored. Longest streak and milestones (7, 14, 30, 50, 100, then every 100).
- `Stats.dayState` is one pass over the logs instead of a fetch per day. `Stats.streakToday` gives the run, today's state and the day count.
- `server/src/metrics.ts` and the streak lines of `ops.ts` mirror the rules for MCP; `shared/vectors/consistency.json` gained vectors for the 4 am rule and the freeze, read by both test suites.
- `Pressure` (ChalkKit, with tests): moods through an unanswered day (ready, waiting from the session time or 1 pm, worried from 8 pm, crumbling from midnight, wrecked at 4 am), and three nudges placed from the session time, kept apart and out of quiet hours.

## The mascot

- **Chip, a block of chalk, is the first version.** Connor rejected the three flat concepts (`mock/mascots.html`) as too simple and wants a professional 3D render: an original, muscular stone figure (not David, no real likeness), shown head and shoulders, that melts over an unanswered day into a fleshy, sad heap. That needs a sculpted model, which is not ready. Until it is, Chip ships, drawn in SwiftUI shapes (`App/Shared/Chip.swift`).
- **Swapping it later.** Every screen draws the mascot through `ChipView(mood:size:animated:)` and `ChipMood`. A rendered character replaces the body of `ChipView` (one image per mood, bundled in the app and the widget), with nothing else changing. Blender 5.3.1 is installed on the Mac for the melt and the renders.
- Moods follow ChalkKit's `Pressure.Mood` by name: proud, ready, waiting, worried, crumbling, wrecked, asleep. The app animates Chip with small idle motions; widgets and Reduce Motion get the still pose.

## The streak on screen

- `StreakStatus.make(store:now:)` (`App/ChalkCore/Services/StreakStatus.swift`) gives the count, the mood and Chip's line for now. `StreakCard` shows them on Today, on Week (this week only, replacing the "Day streak" tile) and on Mac Today. The streak text left the week tally's note.
- Chip's lines follow the mascot voice. On a gentle day (a pain check-in of 3/10 or more in the last 24 hours, or a red recovery reading) every line short of proud and asleep becomes "Today the 12 minute version is enough, or rest. The streak holds either way."
- The detail line under it is the coach: freeze held or how to earn one, how many days to the next milestone, and the best streak when it is longer.

## The widget

- `WidgetSnapshot.moments` (optional, so older files still load and show the older layout) holds a week of Chip's moments: time, mood, count and line. `WidgetPublisher.moments` works them out as if the app is never opened again. Today follows `Pressure`; each later day is unanswered unless it is a planned rest day, which adds one and sleeps. At 4 am an unanswered day uses the freeze or ends the streak. Each training day's first moment is at 4 am, since the hours before belong to the day before.
- The widget makes an entry now, at each midnight and at each moment, so Chip worsens through an unanswered day without the app being opened. The app rewrites the file whenever Today refreshes, so a finished workout turns Chip proud.
- Small: Chip and the count on top, the session and time below. Medium adds recovery, Chip's line and the first exercises while they fit. Lock Screen rectangular: one-colour Chip, session, time and streak. New circular "Streak" widget: Chip and the count. Tinted and clear Home Screens and the Lock Screen draw Chip in outlines (`ChipView(mono:)`).
- The session shown still changes at midnight, while Chip's day runs to 4 am. Between midnight and 4 am the widget shows tomorrow's session above Chip's "before 4 am" line. Today does the same. Worth deciding in integration whether Today and the widget should follow the 4 am day too.
- On a rest day after a missed one, Chip sleeps rather than saying the streak is lost (rest days carry no guilt). The morning-after notice is left to the nudges in stage 4.

## Checking

- Debug only: `-ChalkQASheet mascot` opens a gallery of every mood with a sample line; `-ChalkQAMood <mood>` forces a mood on the card and the widget (launch on the Today tab, where the widget file is written).
- Checked in the simulator: the gallery, Today (light), Week (dark, accessibility large); the medium widget ready and crumbling, in default and tinted Home Screens; the week of moments in the widget file; a pre-streak widget file still decodes. Not yet seen: the small, Lock Screen and circular widgets placed on a screen (the small one only in the widget gallery), the Mac card on screen (it builds; a Debug Mac run would migrate and sync the real store), a phone.

## Nudges and Settings (stage 4)

- `Reminders.rebuild(store:now:)` keeps its signature and now builds a list of requests, sorts them soonest first and adds at most 60 (iOS keeps 64). Session reminders and the Sunday summary still follow the "Workout reminders" toggle; the streak nudges have their own toggle.
- **Today:** up to three nudges from `Pressure.nudges(for:quiet:)` in Chip's voice with the count (waiting, worried, crumbling, never better than the mood at that time). A pain check-in of 3/10 or more, or a red day, gets one nudge, "An easy day counts", asking only for the 12 minute version or rest. Rest days get nothing.
- **Morning after:** a notice at 10 am the day after an unanswered training day, scheduled with today's nudges: "You left me. N days, gone." Plain after a gentle day ("The streak starts again today."), the freeze line when a freeze covers it, nothing when there was no streak. Rebuilt away the moment the day counts.
- **Later days:** six more days of nudges in a neutral voice with the session name and no count, since the engine has not run on them. Rest days and days with nothing planned get none.
- **Clearing:** `Reminders.dayChanged(store:now:rebuildIfOpen:)` removes the training day's nudges and morning-after notice once it counts. Called from `LiveSessionModel.finish` and `discard`, and first in `TodayScreen.refresh` (which then rebuilds everything after sync as before).
- **Permission:** `Reminders.askOnce()` on the first Today refresh asks for notifications and turns the nudges on if allowed. Session reminders stay off until switched on, as before.
- **Quiet hours:** UserDefaults, off by default, 6 pm to 2 am when first turned on. Converted to `Pressure` minutes by `Reminders.quietRange`; a range starting before 4 am belongs to the night and moves a day on.
- **Debug:** Settings, Streak, "Pending notifications" (DEBUG only), also `-ChalkQASheet pending`; `-ChalkQAGentle YES` treats today as a pain day.
- Ids: `chalk.nudge.<yyyy-mm-dd>.<level>` and `chalk.lost.<yyyy-mm-dd>`, keyed to the training day.

Checked in the simulator: the permission prompt on first open; three nudges plus the morning-after notice on an unanswered day; nothing on the rest day; neutral nudges on later days; one gentle nudge and the plain morning note with `-ChalkQAGentle`; all of today's gone after finishing the 12 minute version; quiet hours 6 pm to 2 am moving 8:30 pm to 5:45 pm and 12:30 am to 2:05 am. The cap is enforced in code but was not reached (16 requests at most here). Not seen: a nudge actually delivered, on the simulator or a device.

Known gap: opening the app after 4 am on the morning after a missed day rebuilds without the previous day's notice, so it only fires if the app stays closed until 10 am. Today and the widget already show the wrecked Chip by then.

## Finish celebration (stage 5)

- `FinishSheet` captures the streak when it opens. "Save workout" now swaps the form for `FinishCelebration` (`App/Chalk/Live/FinishCelebration.swift`) instead of closing; Done closes. Discard is unchanged. The sheet can't be swiped away during the celebration.
- **What it shows:** Chip in the day's mood (crumbling, worried and so on; ready if he was proud or asleep), restored to proud with a spring and a success haptic, then the count ticking from the old streak to the new one. Chip's line: "Chalked up. N days.", "Day one again. I'm back together." after a lost streak, "N days. I've never been this solid." on a milestone (7, 14, 30, 50, 100, then every 100), "Already counted today. Still N days." for a second workout. Under it the freeze just earned, or how many more to the next milestone and the best streak. Then this week's tally (`WeekTally`, strokes drawing in) and "Best yet" lines from `LiveSessionModel.records()`: the best rep record per move against earlier workouts, and a send harder than any before it.
- Reduce Motion: no spring or count; the final state shows at once. At accessibility sizes it aligns leading.
- **Live Activity:** `SessionLiveActivity.end(logId:finished:summary:)` ends on a summary state: "57 days in a row", "Done in 45 min, 12 sets", the step bar full, no buttons. New optional `ContentState.finishedMinutes` stops the session timer in the Dynamic Island, which used to keep counting for the 15 minutes the ended activity stays.
- Debug: `-ChalkQASheet celebrate` shows it as if today had just been answered from a crumbling Chip, with two sample records; `-ChalkQAMilestone N` sets the count after.

Checked in the simulator: the real flow (a second workout today: "Already counted today", tally 1 to 2 of 5, no records, Done closes); the debug sheet in light, and at 100 days in dark mode at accessibility large; the first frames showing the crumbling Chip at the old count. Not seen: the ended Live Activity summary on a Lock Screen, and the celebration on a device.

## For the integration pass

- **CLAUDE.md §9:** tick Track B. Its open item for a device is the full check: the nudges arriving, the Lock Screen widgets and Live Activity summary, and the celebration on the phone.
- **CLAUDE.md §6.6** says reminders rebuild on "HealthKit background delivery". There is no HealthKit background delivery in the app; reminders rebuild on opening Today, in background app refresh and after plan, schedule and Settings changes. Fix the wording, or build the delivery.
- **DESIGN.md §6:** add Chip's lines as examples: the moods through the day, the nudge titles ("Chip is worried"), the gentle nudge "An easy day counts", the morning-after "You left me. N days, gone. Start again today." and its plain form, and the celebration lines ("Chalked up. N days.", "Day one again. I'm back together.", "N days. I've never been this solid.", "Already counted today.").
- **DECISIONS.md, new entries:**
  - Chip, a chalk block in SwiftUI shapes, is the mascot until a rendered stone character is ready. The swap point is the body of `ChipView`.
  - A gentle day (pain 3/10 or more in 24 hours, or red recovery) gets one nudge, not three, and a morning note with no guilt.
  - Streak nudges are turned on by the first permission ask; session reminders stay opt-in as before.
  - Only today's nudges carry the count and Chip's voice; later days are neutral until the engine has run on them.
  - The finish sheet becomes the celebration after Save and can't be swiped away then; Done closes it.
- **Open questions for Connor:**
  - Today and the widget change the session they show at midnight, while the streak day runs to 4 am. Should they follow the 4 am day too?
  - The morning-after notice is dropped if the app is opened between 4 am and 10 am that morning, since the rebuild only schedules today's. Is Chip wrecked on screen enough, or should the notice survive?
  - A rest day after a missed day sleeps instead of saying the streak is lost.

