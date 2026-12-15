# Track A: the builder

Notes for the Phase 11 integration pass. Fold them into `CLAUDE.md` §9, `docs/DESIGN.md` and `docs/DECISIONS.md`, then delete this file.

## What shipped

Five commits on `claude/inspicado-pass-a3ab60`, each leaving a usable app:

1. **0588f7e** `SessionEstimate` in ChalkKit (with tests). `Store+Builder`: duplicate a move, block or session; move a move between blocks; remove and restore with one `Removal` value; draft sessions with `materialize`; change a block's type to another edited the same way; and derived details (kind, place, length, shoulder and fingers flags) that follow the contents until you change one yourself.
2. **0eefc13** One-screen `SessionBuilderView` replaces `SessionEditorView`. A flat `List` of `BuilderRow`s (block header, move, body, empty) so moves drag between blocks. Tapping a row opens its tray in place (`BuilderTray`, `BuilderControls`). Swipe to duplicate or remove; an Undo banner stays for 8 seconds. A strip at the bottom shows the estimated length, moves and sets, and body-area coverage chips, with "No legs" style gaps dashed. The add bar holds Moves, Climbing, Pool and Block.
3. **35f6e47** Draft until content. "New session" holds an unsaved `PlannedSession` until it has a name or something in it, from the Plan tab, the plan editor, the session picker and the Mac. Backing out leaves nothing in the list or the outbox. `pruneUntouchedSessions` stays as a safety net.
4. **d3d386e** Climbing, hangboard, circuits and the pool edit in place (`BlockTrays`, `PoolComposer`); `BlockEditorView` is gone, so nothing in the builder pushes a screen. `SessionPresets` holds the circuit presets (4x4, linked, on the minute, ARC), hang presets and swim shapes from `docs/SWIMMING.md`. The pool composer uses existing drill ids only.
5. **This commit.**
   - The move picker opens with "Usually with <session>" and "Recent" (`Store+MoveSuggestions`). "Usually with" scores moves logged in this session's workouts and moves shared with similar sessions in the plan. "Recent" lists the newest logged moves. Both leave out moves already in the session, and both hide while searching or filtering.
   - The picker's section titles and footer are plain rows. A plain list pinned the titles over the rows with no background and put the footer on a white band.
   - The builder's "…" menu offers Duplicate, plus Save as a routine for a session on a day. Each copy can be undone from the banner.
   - A session's detail on the Plan tab has an Edit button that opens the builder.
   - Haptics: a selection tick when a tray opens or a menu row changes, and when a move is dropped into another block. Success plays when something is added, and a light impact when something is removed.

## For DECISIONS.md

- **Editing is in place.** The builder never pushes a screen, which supersedes "Editing is in place ... with no draft" (P0 already marked it). A new session is a draft until it has content.
- **Change a block's type only to one edited the same way** (`BlockType.shapeMates`), for example bouldering to routes, where the target grade moves to the new scale's default. A type with different contents would leave the block meaningless, so the menu doesn't offer it.
- **Derived details.** A session's kind, place, length and flags follow its contents until you set one yourself. From then on that field is yours, and the builder stops changing it.
- **Suggestions are counted, not learned.** Both suggestion rows are plain counts over the logs and the plan, worked out each time the picker opens. Nothing is stored.

## For DESIGN.md

- Trays: a row grows in place, and only one tray is open at a time. Steppers coarse-step on the round buttons and accept a typed number when you tap the value.
- At accessibility text sizes, trays, actions and the details row stack vertically (`AnyLayout`), and the stepper buttons scale with `@ScaledMetric`.
- Picker section titles are footnote semibold in the mute colour, as rows rather than pinned headers.

## Checked

- `swift test` in ChalkKit (SessionEstimate). The Chalk and ChalkMac schemes both build.
- In the simulator (iPhone 17 Pro Max), across stages:
  - a six-move session with a tray open;
  - drag between blocks;
  - swipe to remove, with Undo;
  - "Remove the pool" and its Undo;
  - backing out of a draft;
  - every block type's tray;
  - the picker suggestions and footer;
  - Duplicate, with Undo removing the copy in the store;
  - the session menu on a day session;
  - Edit from a session's detail.

  Seen in light, dark and the largest accessibility text size.

## Not checked

- **The Mac app on screen.** Running a Debug build opens the real Mac store, which syncs to the live server, and migrates it to schema 8 ahead of the build in /Applications. Do it with Connor's OK, at integration, then rebuild the Release.
- **Haptics.** They need a phone; the simulator plays none.
- **The Recent row with real history.** The simulator has one logged set, so the row hid as designed.
- **The whole builder on a phone.**

## Follow-ups

- At integration, link the pool composer's drill chip to the drill detail from Track C.
- Consider a Mac context menu for Duplicate and Remove on builder rows. Swipe actions on the Mac need a trackpad.
