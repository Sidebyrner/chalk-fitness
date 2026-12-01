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

### 2026-11-30: "New session" leaves an empty session behind
- **What happened:** "New session on Wednesday" from a day's menu on the Plan tab creates the session the moment it's tapped and opens the editor. Backing out without adding anything leaves an empty "New session" (moderate, 45 min) on Wednesday, and it syncs to the server and Claude's view of the week. The same happens from "Add a session" in the plan editor; an earlier empty one sat in the routine list until it was deleted by hand.
- **Where:** Plan tab day menu and the plan editor, iPhone; seen in Claude's `get_week` on 30 November.
- **How much it mattered:** slowed me; it also shows Claude a session that isn't real.
- **Idea:** create the session only once it has a name or a move (a draft until then), or remove an untouched one when the editor closes.
- **Status:** fixed. A session still called "New session", with no detail, no blocks and no workouts, is removed when you return to the Plan tab or the plan editor, and after 10 minutes when the phone or Mac refreshes (`Store.pruneUntouchedSessions`).
