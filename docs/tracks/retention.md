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

## Checking

- Debug only: `-ChalkQASheet mascot` opens a gallery of every mood with a sample line; `-ChalkQAMood <mood>` forces a mood on the card.
- Checked in the simulator: the gallery, Today (light), Week (dark, accessibility large). Not yet seen: the Mac card on screen (it builds; a Debug Mac run would migrate and sync the real store), a phone.
