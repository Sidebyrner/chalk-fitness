# Field notes

What using Chalk is actually like: anything that got in the way, felt slow or surprised you, written as it happens. Every Claude Code session reads this before changing the app (CLAUDE.md §0). Notes about training itself (how a session felt, the shoulder, a change of plan) go in the app instead, in the workout's notes and check-in, where Claude reads them through MCP.

**How to add one.** Newest first. Write it yourself, or tell Claude Code "add a field note: …". Keep it to a few lines:

```
### 2026-12-01: Short title
- **What happened:** what you did and what the app did.
- **Where:** screen, device (phone, Mac), light or dark.
- **How much it mattered:** blocked me / slowed me / minor.
- **Idea:** optional.
- **Status:** open / fixed in <commit> / won't fix (why).
```

When a note is fixed, set its status and keep it: the history of what hurt is useful context.

---

### 2026-12-15: Every pool block says "0 freestyle easy"
- **What happened:** today's pool on the Mac (and the phone's swim adjustment) reads "main set 0 freestyle easy". All 53 swim blocks on the server have lost their role, distance, stroke and drill. `routines.py` wrote them correctly at 21:53 UTC on 14 December; a sync push at 22:51 UTC replaced them with empty swim fields. A client stores the hash of its own encoding of a pulled record (`SyncEngine.swift`), so a build that didn't know the swim fields hashed them away, and after upgrading to a build that did, the new empty fields looked like a local edit and were pushed over the server's copy. Any future field added to a synced record will do the same.
- **Where:** Mac Today and the builder; the phone's swim adjustment; the server.
- **How much it mattered:** blocked the swims: every pool shows 0 m.
- **Idea:** re-run `routines.py --write-swims` to put the 14 December swims back, and have the sync engine re-pull instead of push when its codec gains fields.
- **Status:** fixed on 15 December. The sync engine leaves empty fields out of its hashes and, after an update, re-pulls instead of pushing (ARCHITECTURE.md §6); reproduced and checked against a local server with the old and new builds. The 14 December swims were written back at 17:26 UTC (58 changes), and the phone and the Mac pulled them.

### 2026-12-15: The Mac Plan section is cut off in a narrow window
- **What happened:** below about 900 points wide, the Plan section with the builder is wider than the window: the sidebar is clipped on the left and the builder on the right. At 1300 wide it all fits.
- **Where:** Mac, Plan, light.
- **How much it mattered:** minor.
- **Idea:** give the window a minimum width that fits the sidebar, the session list and the builder.
- **Status:** open.

### 2026-12-15: Building a workout by hand is slow
- **What happened:** changing one move's reps meant three pushed screens (session, block, exercise), nothing told you how long the session would run, and there was no way to start from what you usually do.
- **Where:** Plan tab session editor, iPhone and Mac.
- **How much it mattered:** slowed me; it's why sessions get written by Claude instead of by hand.
- **Idea:** one screen where every move, climbing block, circuit and swim set opens in place; the most satisfying builder there is.
- **Status:** fixed on the `claude/inspicado-pass-a3ab60` branch (Phase 11, Track A). One screen with trays that open in place, drag between blocks, swipe to duplicate or remove with Undo, a live length estimate and body-area coverage, circuit and pool presets, "Usually with this session" and "Recent" at the top of the move picker, Duplicate and Save as a routine, and Edit on a session's detail. Checked in the simulator in light, dark and the largest text size; not yet on a phone, and the Mac builds but has not been seen on screen.

### 2026-12-07: The Live Activity Done and Skip rest buttons work on the phone
- **What happened:** tapped Done on the Live Activity during a workout, and it logged the set without opening the app. Skip rest works too.
- **Where:** Live Activity, iPhone 16 Pro, Debug build of 478517d.
- **How much it mattered:** minor (confirmation, nothing in the way).
- **Status:** works. Next move not yet tried on the phone.

### 2026-12-01: The Live Activity doesn't show the next set
- **What happened:** during "Legs for the mountain" the Live Activity showed the current exercise, "Set 2 of 3" and the rest timer, but not what the next set is. To see the weight and reps coming up you have to open the app.
- **Where:** Lock Screen and Dynamic Island Live Activity, iPhone, first real gym session.
- **How much it mattered:** slowed me.
- **Idea:** add the next set to `SessionActivityAttributes.ContentState`, for example "Next: 8 × 105 lb", or "Next: Bulgarian split squat" when the exercise changes. Update it when a set is logged, the same way the activity is updated now.
- **Status:** fixed. The Live Activity shows the set coming up ("6 × 95 lb") and, for a bar lift, the plates a side; once a move is done it shows the next move and its first set. It updates whenever a set is ticked or its weight changes. It also has buttons: Done logs the set shown, Skip rest ends the timer, and Next move moves on once a move is done, all without opening the app (DECISIONS, "Live Activity buttons"). Seen on the Lock Screen and Dynamic Island in the simulator, including with the app closed; not yet on a phone.

### 2026-12-01: Picking a weight is slow
- **What happened:** the set sheet changes weight with a +/− stepper in the exercise's increment (5 lb by default), or a typed field underneath. Getting from the prefilled number to the weight you actually loaded took too many taps or a trip to the keyboard.
- **Where:** set editor sheet in the live log (`SetEditorSheet`), iPhone.
- **How much it mattered:** slowed me.
- **Idea:** the pain was typing. Picking a weight should be easy and fun, and that may change the workout screen too.
- **Status:** fixed. The set sheet leads with a weight picker: a ruler you drag with a click at every notch, plates loading onto a drawn bar (or a dumbbell that grows), and jumps for last time, −5, +5 and +10. Typing is behind a tap on the number. The workout screen shows what to load for the next set ("Load 25 + 5 a side."). Bar weights count the bar (DECISIONS, "Picking a weight").

### 2026-12-01: Chalk workouts don't reach Garmin or Apple Health
- **What happened:** the Chalk log didn't appear in Garmin Connect. The only strength workout in Apple Health and Whoop was the one the watch or Whoop auto-detected. The server merged it with the Chalk log correctly ("counted once, as the log").
- **Where:** after finishing a lift session on the iPhone.
- **How much it mattered:** minor, but it's confusing that the workout lives in Chalk only.
- **Idea:** Chalk never writes to Apple Health (a v1 rule in CLAUDE.md §2). Writing finished workouts to Health would make them show up in Fitness and other apps, but it reverses that rule. Garmin Connect doesn't read workouts from Health, so the only way to get a workout into Garmin is to record it on the Garmin watch.
- **Status:** open; decision needed on writing to Health.

### 2026-11-30: "New session" leaves an empty session behind
- **What happened:** "New session on Wednesday" from a day's menu on the Plan tab creates the session the moment it's tapped and opens the editor. Backing out without adding anything leaves an empty "New session" (moderate, 45 min) on Wednesday, and it syncs to the server and Claude's view of the week. The same happens from "Add a session" in the plan editor; an earlier empty one sat in the routine list until it was deleted by hand.
- **Where:** Plan tab day menu and the plan editor, iPhone; seen in Claude's `get_week` on 30 November.
- **How much it mattered:** slowed me; it also shows Claude a session that isn't real.
- **Idea:** create the session only once it has a name or a move (a draft until then), or remove an untouched one when the editor closes.
- **Status:** fixed. A session still called "New session", with no detail, no blocks and no workouts, is removed when you return to the Plan tab or the plan editor, and after 10 minutes when the phone or Mac refreshes (`Store.pruneUntouchedSessions`). Since 15 December a new session is a draft that is not saved at all until it has a name or something in it (35f6e47); the prune stays as a safety net.
