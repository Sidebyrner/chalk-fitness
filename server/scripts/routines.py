#!/usr/bin/env python3
"""The routine library: ready-made sessions that sit in the active plan off the week.

Run with no arguments to write docs/ROUTINES.md. With --mutations <weekId> it prints the
sync mutations (missing moves, sessions, blocks, prescriptions) as JSON for POST /api/sync.
Ids are stable (derived from names the same way StableId.named does), so running it again
updates the same records instead of adding copies.
"""
from __future__ import annotations

import hashlib
import json
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path


def stable_id(key: str) -> str:
    b = bytearray(hashlib.sha256(key.encode()).digest()[:16])
    b[6] = (b[6] & 0x0F) | 0x50
    b[8] = (b[8] & 0x3F) | 0x80
    return str(uuid.UUID(bytes=bytes(b))).upper()


# Moves the routines use that the app library may not have yet. Same fields as
# App/ChalkCore/Seed/MoveLibrary.swift; the id comes from the name, so the app and this
# script make the same record.
NEW_MOVES = {
    "Ankle dorsiflexion rock": dict(category="mobility", pattern="stretch", equipment="", muscles=["calves", "ankles"],
                                    cue="Knee travels over the toes, heel stays down. Snowboard stance lives here."),
    "90/90 hip switch": dict(category="mobility", pattern="stretch", equipment="", muscles=["hips"],
                             cue="Sit tall and rotate both knees side to side without using your hands."),
    "World's greatest stretch": dict(category="mobility", pattern="stretch", equipment="", muscles=["hips", "thoracic spine"],
                                     cue="Lunge, elbow to instep, then rotate and reach the same arm to the ceiling."),
    "Lateral lunge": dict(category="lift", pattern="lunge", equipment="Dumbbell or kettlebell", muscles=["adductors", "glutes", "quads"],
                          increment=2.5),
    "Cossack squat": dict(category="lift", pattern="lunge", equipment="Bodyweight or kettlebell", muscles=["adductors", "quads"],
                          increment=2.5, cue="Shift side to side as deep as the hips allow, heel of the working leg down."),
    "Wall sit": dict(category="lift", pattern="squat", equipment="Wall", muscles=["quads"], measure="seconds", increment=0,
                     cue="Thighs near parallel. Builds the quad endurance a long run asks for."),
    "Box jump": dict(category="lift", pattern="squat", equipment="Box", muscles=["quads", "glutes"], increment=0,
                     cue="Jump up, land soft and quiet, step down. Stop the set when the landings get loud."),
    "Single-leg Romanian deadlift": dict(category="lift", pattern="hinge", equipment="Dumbbell or kettlebell",
                                         muscles=["hamstrings", "glutes"], increment=2.5),
}

# The library. Each block is (type, [(move, sets, repMin, repMax, rpe, rest)]).
# Hard by default: main lifts stop at RPE 8.5, accessories at 8. Every lifting routine keeps
# shoulder work, and most end with mobility for snowboard season.
ROUTINES = [
    dict(name="Pull strength", detail="weighted pull-ups and rows", kind="lift", intensity="hard", minutes=55,
         place="Commercial gym", group="Full gym, 45 to 60 minutes", blocks=[
        ("warmup", [("Scapular pull-up", 2, 8, 10, None, 45)]),
        ("mainLift", [("Weighted pull-up", 4, 4, 6, 8.5, 180), ("Chest-supported row", 4, 6, 8, 8.5, 150)]),
        ("accessory", [("One-arm dumbbell row", 3, 8, 10, 8, 90), ("Hammer curl", 3, 8, 12, 8, 60),
                       ("Hanging knee raise", 3, 10, 12, None, 60)]),
        ("shoulderAccessory", [("Face pull", 3, 12, 15, None, 60), ("Cable external rotation", 2, 12, 15, None, 45)]),
        ("cooldown", [("Thoracic opener", 2, 8, 10, None, 20), ("Shoulder pass-through", 2, 10, 12, None, 20)]),
    ]),
    dict(name="Push and arms", detail="shoulder-safe pressing", kind="lift", intensity="hard", minutes=50,
         place="Commercial gym", group="Full gym, 45 to 60 minutes", stresses_shoulder=True, blocks=[
        ("warmup", [("Scapular push-up", 2, 10, 12, None, 45)]),
        ("mainLift", [("Floor press", 4, 5, 7, 8.5, 150), ("Half-kneeling landmine press", 3, 6, 8, 8.5, 120)]),
        ("accessory", [("Incline dumbbell press", 3, 8, 10, 8, 90), ("Cable lateral raise", 3, 12, 15, None, 60),
                       ("Triceps pushdown", 3, 10, 12, None, 60), ("Barbell curl", 3, 8, 10, 8, 60)]),
        ("shoulderAccessory", [("Prone Y raise", 2, 10, 12, None, 45), ("Side-lying external rotation", 2, 12, 15, None, 45)]),
        ("cooldown", [("Thoracic opener", 2, 8, 10, None, 20), ("Wall slide", 2, 10, 12, None, 20)]),
    ]),
    dict(name="Legs for the mountain", detail="strength for long runs", kind="lift", intensity="hard", minutes=55,
         place="Commercial gym", group="Full gym, 45 to 60 minutes",
         notes="Lower the squats over three seconds: that slow way down is what carving asks of your quads.", blocks=[
        ("warmup", [("Ankle dorsiflexion rock", 2, 10, 10, None, 20), ("90/90 hip switch", 2, 8, 8, None, 20)]),
        ("mainLift", [("Trap-bar deadlift", 4, 4, 6, 8.5, 180), ("Safety-bar squat", 3, 5, 7, 8.5, 180)]),
        ("accessory", [("Lateral lunge", 3, 8, 10, 8, 90), ("Bulgarian split squat", 3, 8, 10, 8, 90),
                       ("Wall sit", 3, 40, 60, None, 60), ("Pallof press", 3, 10, 12, None, 60)]),
        ("shoulderAccessory", [("Band pull-apart", 2, 15, 20, None, 45)]),
        ("cooldown", [("Couch stretch", 2, 45, 60, None, 15), ("Pigeon stretch", 2, 45, 60, None, 15)]),
    ]),
    dict(name="Full body", detail="hinge, pull, press, lunge", kind="lift", intensity="hard", minutes=50,
         place="Commercial gym", group="Full gym, 45 to 60 minutes", blocks=[
        ("mainLift", [("Romanian deadlift", 3, 6, 8, 8.5, 150), ("Chin-up", 3, 5, 8, 8.5, 150)]),
        ("accessory", [("Neutral-grip dumbbell press", 3, 6, 8, 8.5, 120), ("Reverse lunge", 3, 8, 10, 8, 90),
                       ("Seated cable row", 3, 8, 10, 8, 90), ("Ab wheel rollout", 3, 8, 10, None, 60)]),
        ("shoulderAccessory", [("Face pull", 3, 12, 15, None, 60)]),
        ("cooldown", [("World's greatest stretch", 2, 5, 5, None, 15)]),
    ]),
    dict(name="Snowboard power and balance", detail="single-leg, lateral, rotation", kind="lift", intensity="hard",
         minutes=45, place="Commercial gym", group="Full gym, 45 to 60 minutes", blocks=[
        ("warmup", [("Ankle dorsiflexion rock", 2, 10, 10, None, 20), ("Cat-cow", 2, 8, 10, None, 15)]),
        ("mainLift", [("Box jump", 4, 3, 5, None, 90), ("Cossack squat", 3, 6, 8, 8, 90)]),
        ("accessory", [("Step-up", 3, 8, 10, 8, 90), ("Single-leg Romanian deadlift", 3, 8, 10, 8, 90),
                       ("Cable woodchop", 3, 10, 12, None, 60), ("Side plank", 2, 30, 45, None, 45)]),
        ("shoulderAccessory", [("Band external rotation", 2, 12, 15, None, 45)]),
        ("cooldown", [("Couch stretch", 2, 45, 60, None, 15), ("90/90 hip switch", 2, 8, 8, None, 15)]),
    ]),
    dict(name="Short: pull and core", detail="for a tight shift day", kind="lift", intensity="hard", minutes=25,
         place="Commercial gym", group="Short gym, 25 to 30 minutes", blocks=[
        ("mainLift", [("Weighted pull-up", 3, 4, 6, 8.5, 150), ("Chest-supported row", 3, 6, 8, 8.5, 120)]),
        ("accessory", [("Hanging knee raise", 2, 10, 12, None, 60)]),
        ("shoulderAccessory", [("Face pull", 2, 12, 15, None, 45)]),
    ]),
    dict(name="Short: legs and push", detail="for a tight shift day", kind="lift", intensity="hard", minutes=30,
         place="Commercial gym", group="Short gym, 25 to 30 minutes", blocks=[
        ("mainLift", [("Trap-bar deadlift", 3, 4, 6, 8.5, 150), ("Floor press", 3, 5, 7, 8.5, 120)]),
        ("accessory", [("Bulgarian split squat", 2, 8, 10, 8, 90)]),
        ("shoulderAccessory", [("Cable external rotation", 2, 12, 15, None, 45)]),
        ("cooldown", [("Couch stretch", 1, 60, 60, None, 0)]),
    ]),
    dict(name="After climbing: push and shoulder", detail="antagonist work at the gym", kind="lift", intensity="moderate",
         minutes=15, place="Climbing gym", group="After climbing, 15 to 20 minutes", blocks=[
        ("accessory", [("Push-up", 3, 10, 15, 8, 60), ("Reverse wrist curl", 2, 15, 20, None, 45)]),
        ("shoulderAccessory", [("Prone Y raise", 2, 10, 12, None, 45), ("Band external rotation", 2, 12, 15, None, 45)]),
    ]),
    dict(name="After climbing: core and hips", detail="core, then open the hips", kind="lift", intensity="moderate",
         minutes=20, place="Climbing gym", group="After climbing, 15 to 20 minutes", blocks=[
        ("accessory", [("Hollow body hold", 3, 20, 30, None, 45), ("Hanging knee raise", 3, 8, 12, None, 60),
                       ("Side plank", 2, 30, 45, None, 45)]),
        ("cooldown", [("90/90 hip switch", 2, 8, 8, None, 15), ("Pigeon stretch", 2, 45, 60, None, 15)]),
    ]),
    dict(name="Home strength", detail="pull-up bar, kettlebell, band", kind="lift", intensity="hard", minutes=35,
         place="Home", group="At home", blocks=[
        ("mainLift", [("Pull-up", 4, 5, 8, 8.5, 120), ("Kettlebell swing", 4, 12, 15, 8, 90)]),
        ("accessory", [("Goblet squat", 3, 8, 12, 8, 90), ("Close-grip push-up", 3, 10, 15, 8.5, 60),
                       ("Lateral lunge", 3, 8, 10, 8, 60)]),
        ("shoulderAccessory", [("Band pull-apart", 2, 15, 20, None, 45), ("Band external rotation", 2, 12, 15, None, 45)]),
    ]),
    dict(name="Mobility for the mountain", detail="ankles, hips, upper back", kind="prehab", intensity="easy", minutes=25,
         place="Anywhere", group="Mobility and recovery", blocks=[
        ("cooldown", [("Cat-cow", 2, 8, 10, None, 15), ("Ankle dorsiflexion rock", 2, 10, 10, None, 15),
                      ("90/90 hip switch", 2, 8, 8, None, 15), ("World's greatest stretch", 2, 5, 5, None, 15),
                      ("Couch stretch", 2, 60, 60, None, 15), ("Pigeon stretch", 2, 60, 60, None, 15),
                      ("Thoracic opener", 2, 8, 10, None, 15), ("Shoulder pass-through", 2, 10, 12, None, 15)]),
    ]),
    dict(name="Recovery day", detail="for a low score or a late shift", kind="prehab", intensity="easy", minutes=20,
         place="Anywhere", group="Mobility and recovery", blocks=[
        ("shoulderAccessory", [("Isometric external rotation hold", 2, 30, 30, None, 30), ("Wall slide", 2, 10, 10, None, 30)]),
        ("cooldown", [("Dead hang", 3, 20, 30, None, 45), ("Cat-cow", 2, 8, 10, None, 15),
                      ("Thoracic opener", 2, 8, 10, None, 15), ("Hip flexor stretch", 2, 45, 45, None, 15)]),
    ]),
]

SECONDS = {"Wall sit", "Hollow body hold", "Side plank", "Couch stretch", "Pigeon stretch", "Isometric external rotation hold",
           "Dead hang", "Plank", "Hip flexor stretch"}
NO_PROGRESSION_BLOCKS = {"warmup", "cooldown"}


def progression(btype: str) -> str:
    """P5 for lifts (reps hold, weight climbs); reps for shoulder work; nothing for warm-ups and mobility."""
    if btype in NO_PROGRESSION_BLOCKS:
        return "none"
    return "doubleProgression" if btype == "shoulderAccessory" else "overload"


# The snowboard-season block written with the routines (Phase 8): finish preseason, deload,
# then hold strength through riding season and deload again.
BLOCK = {
    "phases": ["build", "intensify", "deload", "maintain", "maintain", "maintain", "deload"],
    "blockStart": "2026-11-30",
    "focus": "Preseason into riding season: legs and mobility first, keep pulling strength.",
}


def amount(move, lo, hi):
    unit = " s" if move in SECONDS else ""
    return f"{lo}{unit}" if lo == hi else f"{lo} to {hi}{unit}"


def markdown():
    out = ["# Routines", "",
           "Ready-made sessions in the active plan, off the week. Start one from Today with \"Start something else\", "
           "or give it a day in the plan editor. Written by `server/scripts/routines.py`; edit there and run it again.", "",
           "Hard by default: main lifts stop at RPE 8.5, accessories at 8. Recovery adjustments still ease them on bad days. "
           "Every lifting routine keeps shoulder work, and most end with mobility for snowboard season.", "",
           "Lifts progress by overload (P5): the reps hold at the bottom of the range and the weight climbs; beat the reps and "
           "the next step is bigger. Shoulder work progresses by reps; warm-ups and mobility don't progress. The block's phase "
           "(build, intensify, deload, maintain) adjusts sets and effort each week without changing these sessions.", "",
           "Block written with them: " + ", ".join(BLOCK["phases"]) + f", from {BLOCK['blockStart']}. {BLOCK['focus']}", ""]
    group = None
    labels = {"warmup": "Warm-up", "mainLift": "Main", "accessory": "Accessory", "shoulderAccessory": "Shoulder",
              "cooldown": "Mobility"}
    for r in ROUTINES:
        if r["group"] != group:
            group = r["group"]
            out += [f"## {group}", ""]
        out += [f"### {r['name']}", f"{r['detail'].capitalize()}. {r['minutes']} min, {r['place'].lower()}.", ""]
        if r.get("notes"):
            out += [r["notes"], ""]
        for btype, moves in r["blocks"]:
            parts = []
            for m, sets, lo, hi, rpe, rest in moves:
                parts.append(f"{m} {sets} × {amount(m, lo, hi)}" + (f" @ RPE {rpe:g}" if rpe else ""))
            out.append(f"- **{labels[btype]}:** " + "; ".join(parts))
        out.append("")
    return "\n".join(out)


def mutations(week_id: str, existing_names: set[str], ids: dict[str, str] | None = None):
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    muts = []

    def put(entity, rid, data):
        muts.append({"mutationId": f"routines|{entity}|{rid}|{now}", "entity": entity, "id": rid, "updatedAt": now,
                     "data": {**data, "updatedAt": now, "deletedAt": None}})

    def ex_id(name):
        # The server's own id when the move exists (moves from the first seed have random
        # ids); otherwise the stable id the app's library uses.
        return (ids or {}).get(name.lower()) or stable_id(f"exercise|{name.lower()}")

    for name, m in NEW_MOVES.items():
        if name.lower() in existing_names:
            continue
        put("exercises", ex_id(name), {
            "name": name, "category": m["category"], "equipment": m.get("equipment", ""), "muscleGroups": m["muscles"],
            "shoulderRisk": "none", "substitutionIds": [], "cautionNote": "", "measure": m.get("measure", "reps"),
            "defaultIncrement": m.get("increment", 0), "cue": m.get("cue", ""), "pattern": m["pattern"]})

    for i, r in enumerate(ROUTINES):
        sid = stable_id(f"routine|{r['name'].lower()}")
        put("plannedSessions", sid, {
            "weekId": week_id, "dayOffset": None, "order": 100 + i, "name": r["name"], "detail": r["detail"],
            "kind": r["kind"], "intensity": r["intensity"], "priority": 2, "estimatedMinutes": r["minutes"],
            "stressesShoulder": r.get("stresses_shoulder", False), "stressesFingers": False, "place": r["place"],
            "notes": r.get("notes", "")})
        for bi, (btype, moves) in enumerate(r["blocks"]):
            bid = stable_id(f"routine|{r['name'].lower()}|block|{bi}")
            put("plannedBlocks", bid, {
                "sessionId": sid, "order": bi, "type": btype, "notes": "", "targetGrade": None, "targetMinutes": None,
                "edgeMm": None, "grip": None, "loadLb": None, "hangSeconds": None, "restSeconds": None, "reps": None,
                "sets": None, "setRestSeconds": None})
            for mi, (m, sets, lo, hi, rpe, rest) in enumerate(moves):
                pid = stable_id(f"routine|{r['name'].lower()}|block|{bi}|{mi}")
                put("plannedExercises", pid, {
                    "blockId": bid, "order": mi, "exerciseId": ex_id(m), "sets": sets, "repMin": lo, "repMax": hi,
                    "targetLoadLb": None, "rpeTarget": rpe, "restSeconds": rest,
                    "progression": progression(btype)})
    return muts


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "--mutations":
        ids = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
        if isinstance(ids, list):
            ids = {n: None for n in ids}
        print(json.dumps({"mutations": mutations(sys.argv[2], set(ids), {k: v for k, v in ids.items() if v})}))
    else:
        path = Path(__file__).resolve().parents[2] / "docs" / "ROUTINES.md"
        path.write_text(markdown() + "\n")
        print(f"wrote {path}")
