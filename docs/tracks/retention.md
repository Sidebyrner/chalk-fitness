# Track B: retention

Notes for the integration pass (Phase 11). Fold into DESIGN.md, DECISIONS.md and ARCHITECTURE.md then.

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
