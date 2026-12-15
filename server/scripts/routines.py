#!/usr/bin/env python3
"""The routine library: ready-made sessions that sit in the active plan off the week.

Run with no arguments to write docs/ROUTINES.md. With --mutations <weekId> it prints the
sync mutations (missing moves, sessions, blocks, prescriptions) as JSON for POST /api/sync.
With --swim-mutations <weekId> [revs] --phase N it prints only the swims: pool blocks added to
the end of the lifting routines and the swim-only routines, leaving everything else as it is.
With --write-swims --phase N [--dry-run] it reads the server (CHALK_SERVER, CHALK_TOKEN) and
posts those swims itself; run it on the server after each passed exit test. Add --week N (or
--week now) to fill the drill slots from that week's rotation; --phase then defaults to the
week's calendar phase. With --drill-rotation it prints the 26 week rotation as a table.
Ids are stable (derived from names the same way StableId.named does), so running it again
updates the same records instead of adding copies.
"""
from __future__ import annotations

import hashlib
import json
import os
import sys
import uuid
from datetime import date, datetime, timedelta, timezone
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


# Climbing (docs/CLIMBING.md has the evidence behind each one). A climbing block is a dict:
# circuit blocks carry style and numbers, hangboard blocks their protocol, the rest a grade
# and minutes. Grades are for bouldering around V4 to V5; the app's progression and the
# block's phases adjust the lifting parts only.
CLIMB_WARMUP = [
    ("warmup", [("Band external rotation", 2, 12, 15, None, 30), ("Scapular pull-up", 2, 8, 10, None, 30)]),
    dict(type="circuit", grade="V0", circuit=dict(style="rounds", rounds=1, perRound=8, roundRestSeconds=0),
         notes="Eight easy problems, from V0 working up to about V3. Then two or three easy half-crimp hangs or problems before anything hard."),
]
CLIMB_COOLDOWN = ("cooldown", [("Thoracic opener", 2, 8, 10, None, 20), ("Shoulder pass-through", 2, 10, 12, None, 20)])

ROUTINES += [
    dict(name="Limit bouldering", detail="max strength and power, with max hangs", kind="climb", intensity="hard",
         minutes=90, place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=CLIMB_WARMUP + [
        dict(type="hangboard", hang=dict(edgeMm=20, grip="halfCrimp", loadLb=0, hangSeconds=10, restSeconds=0, reps=1, sets=3, setRestSeconds=180),
             notes="Max hangs: 10 seconds on a load you could hold for 13. Bodyweight or less: take weight off with a pulley or your feet. Never added weight at your level."),
        dict(type="limitBoulder", grade="V5", minutes=45,
             notes="Sections of 3 to 5 moves on problems one or two grades above your best send. Rest 3 to 5 minutes between attempts and stop when attempts get worse. Skip big dynos, wide gastons and straight-arm deadpoints for the shoulder."),
        CLIMB_COOLDOWN,
    ]),
    dict(name="4x4 bouldering", detail="power endurance", kind="climb", intensity="hard", minutes=60,
         place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=CLIMB_WARMUP + [
        dict(type="circuit", grade="V2", circuit=dict(style="rounds", rounds=4, perRound=4, roundRestSeconds=240),
             notes="Four problems two or three grades below your best send, climbed back to back. Rest about 4 minutes, then go again: four rounds. Run it for 2 to 4 weeks, then switch. Stop if the climbing turns sloppy and swinging."),
        CLIMB_COOLDOWN,
    ]),
    dict(name="On the minute", detail="power endurance and technique under fatigue", kind="climb", intensity="hard",
         minutes=55, place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=CLIMB_WARMUP + [
        dict(type="circuit", grade="V2", circuit=dict(style="everyInterval", rounds=2, perRound=8, workSeconds=60, roundRestSeconds=300),
             notes="Start a problem two to four grades below your best send at the top of every minute, rest for what's left of it. Eight minutes, rest 5, then eight more."),
        CLIMB_COOLDOWN,
    ]),
    dict(name="Linked circuits", detail="boulder intervals", kind="climb", intensity="hard", minutes=55,
         place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=CLIMB_WARMUP + [
        dict(type="circuit", grade="V1", circuit=dict(style="rounds", rounds=5, perRound=3, roundRestSeconds=240),
             notes="Link three problems three or four grades below your best send into one circuit of 15 to 25 moves without stepping off. Rest about 4 minutes between rounds; five rounds."),
        CLIMB_COOLDOWN,
    ]),
    dict(name="ARC endurance", detail="easy continuous climbing", kind="climb", intensity="easy", minutes=50,
         place="Climbing gym", group="Climbing", blocks=[
        ("warmup", [("Band external rotation", 2, 12, 15, None, 30)]),
        dict(type="circuit", grade="V0", circuit=dict(style="timed", rounds=2, perRound=1, workSeconds=1200, roundRestSeconds=600),
             notes="Climb without stopping on easy, low-angle terrain: no pump, effort about 2 of 10. Twenty minutes, rest 10, twenty more. Good after a snowboard day, on a low recovery day or in a deload week."),
        CLIMB_COOLDOWN,
    ]),
    dict(name="Route intervals", detail="1 minute on, 1 off", kind="climb", intensity="moderate", minutes=45,
         place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=[
        ("warmup", [("Band external rotation", 2, 12, 15, None, 30)]),
        dict(type="circuit", grade="5.9", circuit=dict(style="timed", rounds=1, perRound=10, workSeconds=60, restSeconds=60),
             notes="Climb for a minute and rest for a minute, ten times, on a less steep wall at about 4 of 10. Never to failure. As it gets easy, stretch the climbing to 80, then 100 seconds."),
        CLIMB_COOLDOWN,
    ]),
    dict(name="Hangboard repeaters", detail="finger strength endurance, short", kind="climb", intensity="moderate",
         minutes=30, place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=[
        ("warmup", [("Band external rotation", 2, 12, 15, None, 30), ("Scapular pull-up", 2, 8, 10, None, 30)]),
        dict(type="hangboard", hang=dict(edgeMm=20, grip="halfCrimp", loadLb=0, hangSeconds=7, restSeconds=3, reps=6, sets=4, setRestSeconds=180),
             notes="7 seconds on, 3 off, six hangs a set. About half your max effort: take weight off with a pulley or your feet if bodyweight is too much. Shoulders engaged, never a passive hang."),
    ]),
    dict(name="Open climbing", detail="climb what you like and log it", kind="climb", intensity="moderate", minutes=90,
         place="Climbing gym", group="Climbing", stresses_fingers=True, blocks=[
        dict(type="openClimb", minutes=90, notes="Climb what you like. Log each climb as you finish it."),
    ]),
]

# Swimming (docs/SWIMMING.md section 7). A swim set is (role, stroke, reps, metres, rest,
# effort, gear, drill), one planned swim block each, the same fields as SwimSet in ChalkKit.
# The numbers change by phase: run with --phase N when Claude moves the swimmer on. The pool
# is at the commercial gym, so climbing days have no swim.
SWIM_PHASES = {
    1: dict(label="Settle", main=4, main_rest=20, pull=0, continuous=200, quality="aerobic"),
    2: dict(label="Aerobic base", main=6, main_rest=15, pull=2, continuous=600, quality="aerobic"),
    3: dict(label="Threshold", main=8, main_rest=15, pull=2, continuous=1100, quality="css"),
    4: dict(label="Distance and speed", main=8, main_rest=15, pull=2, continuous=1400, quality="css", speed=True),
    5: dict(label="Consolidate", main=8, main_rest=15, pull=2, continuous=1500, quality="css", speed=True),
}


def swim(role, distance, reps=1, stroke="free", rest=0, effort="easy", gear=(), drill=None):
    assert drill is None or drill in DRILLS, f"unknown drill {drill}"
    return (role, stroke, reps, distance, rest, effort, list(gear), drill)


# Week by week, each swim's drill slot moves through drills that suit its job and the phase
# (the catalogue's `phases`), so a drill comes back every few weeks instead of the same two
# all block. Without a week the slots keep the fixed drills written on 14 December 2026.
# Left out of the rotation: single arm (high shoulder load; 3-3-3 covers it, and Claude can
# still write it by hand for a 25), the kicks (the aerobic swim has its own kick set) and
# bobs and push and glide, which are wall skills for warm-ups rather than lengths.
DRILL_SLOTS = {
    # After pull and push days, so nothing heavy on the shoulder: balance and timing first.
    "technique": ["six-kick-switch", "catch-up", "kick-on-side", "doggy-paddle", "three-three-three", "front-scull",
                  "fingertip-drag", "breaststroke-arms"],
    "aerobic": ["kick-on-side", "fingertip-drag", "front-scull", "fist-swim", "doggy-paddle", "breaststroke-arms"],
    # Before CSS repeats and fast 25s: drills that sharpen the catch and the kick's timing.
    "css": ["fingertip-drag", "fist-swim", "snorkel-swim", "zero-to-six", "catch-up"],
    "speed": ["zero-to-six", "fist-swim", "catch-up", "snorkel-swim"],
    "short": ["catch-up", "six-kick-switch", "doggy-paddle", "kick-on-side", "fingertip-drag"],
    # The long swim's drill stays the snorkel swim: an even stroke before the distance.
    "long": ["snorkel-swim"],
}
FIXED_DRILLS = {"technique": None, "aerobic": None, "css": None, "speed": None, "short": "catch-up", "long": "snorkel-swim"}
SWIM_START = date(2026, 12, 14)  # Monday of week 1 (SwimPlan.start in the app)


def swim_week(on: date) -> int:
    return max(1, (on - SWIM_START).days // 7 + 1)


def guide_phase(week: int) -> int:
    """SwimPhase.guide(week:): the calendar default when no exit test has moved it."""
    return 1 if week <= 4 else 2 if week <= 10 else 3 if week <= 16 else 4 if week <= 22 else 5


def used_slots(phase: int) -> list[str]:
    """The drill slots this phase's swims have (CSS swims from phase 3, speed from phase 4),
    the shortest lists first so they get their pick."""
    p = SWIM_PHASES[phase]
    return (["css"] if p["quality"] == "css" else []) + (["speed"] if p.get("speed") else []) + \
        ["short", "technique", "aerobic", "long"]


def week_drills(week: int, phase: int) -> dict[str, str]:
    """One drill per slot for the week: each slot's list, cut to the drills the catalogue gives
    this phase (reaching back a phase at a time while that leaves fewer than three), turned on
    by one each week. A drill another swim already has that week is skipped when the slot has
    another; the long swim's fixed snorkel swim doesn't count."""
    chosen: dict[str, str] = {}
    for slot in used_slots(phase):
        ids = DRILL_SLOTS[slot]
        ok, back = [], 0
        while len(ok) < 3 and back < phase:
            ok = [i for i in ids if any(phase - k in DRILLS[i]["phases"] for k in range(back + 1))]
            back += 1
        ok = ok or ids[:1]
        turned = ok[(week - 1) % len(ok):] + ok[:(week - 1) % len(ok)]
        taken = {d for k, d in chosen.items() if k != "long"}
        chosen[slot] = next((i for i in turned if i not in taken), turned[0])
    return chosen


def slot_drill(slot, phase, week):
    if week is None:
        fixed = {"technique": "catch-up" if phase % 2 else "six-kick-switch",
                 "aerobic": "kick-on-side" if phase == 1 else "fingertip-drag"}
        return fixed.get(slot, FIXED_DRILLS[slot])
    return week_drills(week, phase)[slot]


def drill_set(slot, distance, rest, phase, week):
    """The drill set; the CSS and speed swims had a freestyle build here until the rotation."""
    drill = slot_drill(slot, phase, week)
    if drill is None:
        return swim("drill", distance, 4, rest=rest, effort="steady")
    return swim("drill", distance, 6 if slot == "technique" else 4, "drill", rest, drill=drill)


def swim_template(name, phase, week=None):
    p = SWIM_PHASES[phase]
    if name == "technique":
        return [swim("warmup", 200, stroke="choice"),
                drill_set("technique", 50, 20, phase, week),
                swim("main", 50, 4, rest=15),
                swim("cooldown", 100, stroke="back")]
    if name == "aerobic":
        sets = [swim("warmup", 200), drill_set("aerobic", 25, 20, phase, week),
                swim("main", 100, p["main"], rest=p["main_rest"], effort="steady")]
        if p["pull"]:
            sets.append(swim("main", 100, p["pull"], "pull", p["main_rest"], "steady", ["pullBuoy"]))
        return sets + [swim("kick", 25, 4, "kick", 20, gear=["kickboard"]),
                       swim("cooldown", 100, stroke="breast" if phase >= 3 else "back")]
    if name == "css":
        return [swim("warmup", 200), drill_set("css", 50, 20, phase, week),
                swim("main", 100, p["main"], rest=15, effort="css"), swim("cooldown", 100, stroke="breast")]
    if name == "speed":
        return [swim("warmup", 200), drill_set("speed", 50, 20, phase, week),
                swim("main", 25, 10, rest=40, effort="fast"), swim("main", 100, 2, rest=120, effort="steady"),
                swim("cooldown", 100, stroke="breast")]
    if name == "short":
        return [swim("warmup", 100), drill_set("short", 25, 15, phase, week),
                swim("main", 25, 4, rest=15, effort="steady"), swim("cooldown", 100)]
    if name == "long":
        return [swim("warmup", 200), drill_set("long", 50, 20, phase, week),
                swim("main", p["continuous"], effort="steady"), swim("cooldown", 100, stroke="back")]
    raise KeyError(name)


def rotation_table(weeks=26):
    """The dry run: each week's phase and the drill in every slot, as a Markdown table."""
    out = ["| Week | From | Phase | Technique | Aerobic | CSS | Speed | Short | Long |", "|---|---|---|---|---|---|---|---|---|"]
    for w in range(1, weeks + 1):
        ph = guide_phase(w)
        d = week_drills(w, ph)
        cells = [DRILL_NAMES[d[k]] if k in d else "–" for k in ("technique", "aerobic", "css", "speed", "short", "long")]
        out.append(f"| {w} | {(SWIM_START + timedelta(days=7 * (w - 1))).strftime('%-d %b')} | {ph} | " + " | ".join(cells) + " |")
    return "\n".join(out)


# Which swim follows which lifting routine (SWIMMING.md, "Where the swims go").
def host_swim(routine, phase):
    p = SWIM_PHASES[phase]
    quality = {"Legs for the mountain": p["quality"],
               "Snowboard power and balance": "speed" if p.get("speed") else p["quality"],
               "Full body": "aerobic",
               "Pull strength": "technique", "Push and arms": "technique", "Short: pull and core": "technique",
               "Short: legs and push": "short"}
    return quality.get(routine)


def swim_routines(phase, week=None):
    p = SWIM_PHASES[phase]
    return [
        dict(name="Long swim", detail=f"{p['continuous']} m without stopping", kind="swim", intensity="moderate", minutes=40,
             place="Commercial gym", group="Swimming", swims=swim_template("long", phase, week),
             notes="Swim the main set without stopping, at a pace you could talk at. Stop and rest at the wall if you need to; the watch keeps the distance."),
        dict(name="Technique swim", detail="drills and easy lengths", kind="swim", intensity="easy", minutes=25,
             place="Commercial gym", group="Swimming", swims=swim_template("technique", phase, week)),
        dict(name="Short swim", detail="400 m that always counts", kind="swim", intensity="easy", minutes=12,
             place="Commercial gym", group="Swimming", swims=swim_template("short", phase, week),
             notes="The swim version of the 12 minute workout."),
        dict(name="Swim test: 100 m and longest", detail="the week 1 baseline", kind="swim", intensity="hard", minutes=30,
             place="Commercial gym", group="Swimming", swims=[
                 swim("warmup", 200), swim("drill", 50, 4, rest=20, effort="steady"),
                 swim("test", 100, effort="test"), swim("main", 300, effort="easy"), swim("cooldown", 100, stroke="back")],
             notes="Swim the 100 steady but honest and enter the time. Count strokes on the second length. Rest fully, then swim easy as far as you can without stopping, up to 300 m."),
        dict(name="Swim test: CSS", detail="a 400 and a 200, timed", kind="swim", intensity="hard", minutes=40,
             place="Commercial gym", group="Swimming", swims=[
                 swim("warmup", 300), swim("drill", 50, 4, rest=20, effort="steady"),
                 swim("test", 400, effort="test"), swim("test", 200, effort="test"), swim("cooldown", 100, stroke="back")],
             notes="Swim the 400 as fast as you can hold evenly, then rest 5 to 10 minutes, easy, before the 200. Enter both times: the app works out your CSS."),
    ]


SWIM_LABELS = {"warmup": "Warm-up", "drill": "Drills", "main": "Main", "kick": "Kick", "cooldown": "Cool-down", "test": "Test"}
STROKE_LABELS = {"free": "freestyle", "back": "backstroke", "breast": "breaststroke", "kick": "kick", "pull": "pull",
                 "drill": "drill", "choice": "any stroke"}
EFFORT_LABELS = {"easy": "easy", "steady": "steady", "css": "at CSS", "fast": "fast", "test": "for time"}
# The drill catalogue. SWIM_DRILLS names it when the script is fed over stdin (server/README.md).
DRILLS = {d["id"]: d for d in json.loads(
    Path(os.environ.get("SWIM_DRILLS") or Path(__file__).resolve().parents[2] / "shared" / "swim-drills.json").read_text())["drills"]}


def inline_name(name):
    """The name inside a sentence, as ChalkKit's SwimDrill.inlineName: "catch-up", "6-kick switch"."""
    return name if len(name) > 1 and name[1].isupper() else name[:1].lower() + name[1:]


DRILL_NAMES = {i: inline_name(d["name"]) for i, d in DRILLS.items()}
GEAR_LABELS = {"kickboard": "kickboard", "pullBuoy": "pull buoy", "snorkel": "snorkel", "paddles": "paddles"}


def swim_line(sets):
    parts = []
    for role, stroke, reps, dist, rest, effort, gear, drill in sets:
        text = (f"{reps} × {dist}" if reps > 1 else f"{dist}") + f" {STROKE_LABELS[stroke]}"
        if stroke != "drill":
            text += f" {EFFORT_LABELS[effort]}"
        else:
            text += f" ({DRILL_NAMES.get(drill, drill)})" if drill else ""
        if gear:
            text += " with " + " and ".join(GEAR_LABELS[g] for g in gear)
        if reps > 1 and rest:
            text += f", {rest} s rest"
        parts.append(text)
    metres = sum(s[2] * s[3] for s in sets)
    return "; ".join(parts) + f". {metres} m."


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


CLIMB_LABELS = {"circuit": "Circuit", "hangboard": "Hangboard", "limitBoulder": "Limit boulders",
                "openClimb": "Open climbing", "volume": "Volume", "routes": "Routes"}


def mins(seconds):
    return f"{seconds} s" if seconds < 60 else f"{seconds // 60} min" if seconds % 60 == 0 else f"{seconds // 60}:{seconds % 60:02d}"


def climb_line(b):
    grade = f" around {b['grade']}" if b.get("grade") else ""
    if b["type"] == "circuit":
        c = b["circuit"]
        between = f", {mins(c['roundRestSeconds'])} between rounds" if c["rounds"] > 1 and c.get("roundRestSeconds") else ""
        if c["style"] == "rounds":
            what = f"{c['rounds']} × {c['perRound']} problems{between}"
        elif c["style"] == "everyInterval":
            what = f"a problem every {mins(c['workSeconds'])}, {c['perRound']} a round, {c['rounds']} rounds{between}"
        elif c["perRound"] == 1:
            what = f"{mins(c['workSeconds'])} continuous, {c['rounds']} bouts{between}"
        else:
            what = f"{mins(c['workSeconds'])} on, {mins(c['restSeconds'])} off, {c['perRound']} reps"
        return f"{what}{grade}. {b.get('notes', '')}".strip()
    if b["type"] == "hangboard":
        h = b["hang"]
        return (f"{h['edgeMm']} mm, half crimp, {h['hangSeconds']} s on" + (f" {h['restSeconds']} s off × {h['reps']}" if h["reps"] > 1 else "")
                + f", {h['sets']} sets, {mins(h['setRestSeconds'])} between. {b.get('notes', '')}").strip()
    minutes = f"{b['minutes']} min" if b.get("minutes") else ""
    return f"{minutes}{grade}. {b.get('notes', '')}".strip(". ").strip()


def markdown(phase=1):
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
        for b in r["blocks"]:
            if isinstance(b, dict):
                out.append(f"- **{CLIMB_LABELS[b['type']]}:** {climb_line(b)}")
                continue
            btype, moves = b
            parts = []
            for m, sets, lo, hi, rpe, rest in moves:
                parts.append(f"{m} {sets} × {amount(m, lo, hi)}" + (f" @ RPE {rpe:g}" if rpe else ""))
            out.append(f"- **{labels[btype]}:** " + "; ".join(parts))
        if host_swim(r["name"], phase):
            out.append(f"- **After: pool ({host_swim(r['name'], phase)}):** " + swim_line(swim_template(host_swim(r["name"], phase), phase)))
        out.append("")
    out += ["## Swimming", "",
            f"Phase {phase}, {SWIM_PHASES[phase]['label'].lower()} (docs/SWIMMING.md section 7). The lifting routines above carry their "
            "pool after the lifting; these are for a day you only swim. Run the script with `--phase N` when you pass a phase's exit test.", ""]
    for r in swim_routines(phase):
        out += [f"### {r['name']}", f"{r['detail'][0].upper() + r['detail'][1:]}. {r['minutes']} min, {r['place'].lower()}.", ""]
        if r.get("notes"):
            out += [r["notes"], ""]
        out += ["- " + swim_line(r["swims"]), ""]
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
            "stressesShoulder": r.get("stresses_shoulder", False), "stressesFingers": r.get("stresses_fingers", False), "place": r["place"],
            "notes": r.get("notes", "")})
        for bi, b in enumerate(r["blocks"]):
            bid = stable_id(f"routine|{r['name'].lower()}|block|{bi}")
            if isinstance(b, dict):
                h, c = b.get("hang"), b.get("circuit")
                put("plannedBlocks", bid, {
                    "sessionId": sid, "order": bi, "type": b["type"], "notes": b.get("notes", ""),
                    "targetGrade": b.get("grade"), "targetMinutes": b.get("minutes"),
                    "edgeMm": h and h["edgeMm"], "grip": h and h["grip"], "loadLb": h and h.get("loadLb", 0),
                    "hangSeconds": (h and h["hangSeconds"]) or (c and c.get("workSeconds")),
                    "restSeconds": (h["restSeconds"] if h else c.get("restSeconds") if c else None),
                    "reps": (h and h["reps"]) or (c and c["perRound"]), "sets": (h and h["sets"]) or (c and c["rounds"]),
                    "setRestSeconds": (h and h["setRestSeconds"]) or (c and c.get("roundRestSeconds", 240)),
                    "circuit": c and c["style"]})
                continue
            btype, moves = b
            put("plannedBlocks", bid, {
                "sessionId": sid, "order": bi, "type": btype, "notes": "", "targetGrade": None, "targetMinutes": None,
                "edgeMm": None, "grip": None, "loadLb": None, "hangSeconds": None, "restSeconds": None, "reps": None,
                "sets": None, "setRestSeconds": None, "circuit": None})
            for mi, (m, sets, lo, hi, rpe, rest) in enumerate(moves):
                pid = stable_id(f"routine|{r['name'].lower()}|block|{bi}|{mi}")
                put("plannedExercises", pid, {
                    "blockId": bid, "order": mi, "exerciseId": ex_id(m), "sets": sets, "repMin": lo, "repMax": hi,
                    "targetLoadLb": None, "rpeTarget": rpe, "restSeconds": rest,
                    "progression": progression(btype)})
    return muts


def swim_block_data(session_id, order, swim_set):
    role, stroke, reps, dist, rest, effort, gear, drill = swim_set
    return {"sessionId": session_id, "order": order, "type": "swim", "notes": "", "targetGrade": None, "targetMinutes": None,
            "edgeMm": None, "grip": None, "loadLb": None, "hangSeconds": None, "restSeconds": rest, "reps": reps, "sets": None,
            "setRestSeconds": None, "circuit": None, "swimRole": role, "swimStroke": stroke, "swimDistanceM": dist,
            "swimEffort": effort, "swimGear": gear, "swimDrill": drill}


def swim_mutations(week_id: str, phase: int, revs: dict[str, int] | None = None, live: set[str] | None = None,
                   week: int | None = None):
    """Adds swims and nothing else: pool blocks at the end of the lifting routines (order 100 on,
    after anything already there) and the swim-only routines. Existing sessions keep their day,
    blocks and edits. Running it again at another phase rewrites only these swim blocks; a host
    whose new swim is shorter has its extra old blocks removed. `revs` is the server's current
    rev for each record by id (from GET /api/sync, removed ones too), sent as baseRev so updates
    apply; `live` is the ids not removed, and defaults to every id in `revs`."""
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"
    muts = []
    revs = revs or {}
    live = set(revs) if live is None else live

    def put(entity, rid, data, deleted=None):
        m = {"mutationId": f"swims|{entity}|{rid}|{now}", "entity": entity, "id": rid, "updatedAt": now,
             "data": {**data, "updatedAt": now, "deletedAt": deleted}}
        if rid in revs:
            m["baseRev"] = revs[rid]
        muts.append(m)

    def remove_extra(sid, key, count):
        # Blocks past the new swim's length from an earlier run.
        i = count
        while stable_id(f"{key}|swim|{i}") in live:
            put("plannedBlocks", stable_id(f"{key}|swim|{i}"), swim_block_data(sid, 100 + i, swim("main", 0)), deleted=now)
            i += 1

    for r in ROUTINES:
        kind = host_swim(r["name"], phase)
        if not kind:
            continue
        sid = stable_id(f"routine|{r['name'].lower()}")
        key = f"routine|{r['name'].lower()}"
        sets = swim_template(kind, phase, week)
        for i, st in enumerate(sets):
            put("plannedBlocks", stable_id(f"{key}|swim|{i}"), swim_block_data(sid, 100 + i, st))
        remove_extra(sid, key, len(sets))

    for i, r in enumerate(swim_routines(phase, week)):
        key = f"routine|{r['name'].lower()}"
        sid = stable_id(key)
        put("plannedSessions", sid, {
            "weekId": week_id, "dayOffset": None, "order": 200 + i, "name": r["name"], "detail": r["detail"],
            "kind": "swim", "intensity": r["intensity"], "priority": 2, "estimatedMinutes": r["minutes"],
            "stressesShoulder": False, "stressesFingers": False, "place": r["place"], "notes": r.get("notes", "")})
        for bi, st in enumerate(r["swims"]):
            put("plannedBlocks", stable_id(f"{key}|swim|{bi}"), swim_block_data(sid, bi, st))
        remove_extra(sid, key, len(r["swims"]))
    return muts


def write_swims(server: str, token: str, phase: int, dry_run: bool, week: int | None = None):
    """Reads every planned session and block from the server, finds the active plan's first
    template week, and posts the swim mutations with the current revs. Run on the server
    itself (server http://127.0.0.1:8787, token DEVICE_TOKEN)."""
    import urllib.request

    def call(path, body=None):
        req = urllib.request.Request(server + path, data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": f"Bearer {token}", "content-type": "application/json"})
        with urllib.request.urlopen(req) as r:
            return json.load(r)

    records, since = [], 0
    while True:
        page = call(f"/api/sync?since={since}")
        records += page["records"]
        since = page["cursor"]
        if not page["more"]:
            break
    live = {}
    for r in records:
        live[(r["entity"], r["id"])] = r
    revs = {rid: r["rev"] for (e, rid), r in live.items() if e in ("plannedBlocks", "plannedSessions")}
    live = {k: r for k, r in live.items() if not r.get("deletedAt")}
    live_ids = {rid for (e, rid) in live if e in ("plannedBlocks", "plannedSessions")}
    hosts = [r["name"] for r in ROUTINES if host_swim(r["name"], phase)]
    missing = [n for n in hosts if stable_id(f"routine|{n.lower()}") not in live_ids]
    if missing:
        sys.exit(f"These routines are not on the server: {', '.join(missing)}.")
    # The swim routines go in the same week as the lifting routines.
    week_id = live[("plannedSessions", stable_id(f"routine|{hosts[0].lower()}"))]["data"]["weekId"]
    plan_week = live.get(("planWeeks", week_id))
    plan = plan_week and live.get(("plans", plan_week["data"]["planId"]))
    if not plan or not plan["data"].get("isActive"):
        sys.exit("The routines' week is not in the active plan.")
    muts = swim_mutations(week_id, phase, revs, live_ids, week)
    drills = f", drills for week {week}" if week else ""
    print(f"Plan {plan['data'].get('name')}, week {week_id}: {len(muts)} changes for phase {phase}{drills}.")
    if dry_run:
        return
    results = call("/api/sync", {"mutations": muts})["results"]
    statuses = {}
    for r in results:
        statuses[r["status"]] = statuses.get(r["status"], 0) + 1
    print(statuses)


def week_arg():
    """--week N picks the drill rotation's week (1 is from 14 December 2026); --week now
    works it out from today. Without it the drill slots stay fixed."""
    if "--week" not in sys.argv:
        return None
    value = sys.argv[sys.argv.index("--week") + 1]
    return swim_week(date.today()) if value == "now" else int(value)


def phase_arg(default=1):
    if "--phase" in sys.argv:
        return int(sys.argv[sys.argv.index("--phase") + 1])
    week = week_arg()
    return guide_phase(week) if week else default


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "--write-swims":
        import os
        write_swims(os.environ.get("CHALK_SERVER", "http://127.0.0.1:8787"), os.environ["CHALK_TOKEN"], phase_arg(),
                    dry_run="--dry-run" in sys.argv, week=week_arg())
        sys.exit(0)
    if len(sys.argv) >= 2 and sys.argv[1] == "--drill-rotation":
        print(rotation_table())
        sys.exit(0)
    if len(sys.argv) >= 3 and sys.argv[1] == "--swim-mutations":
        revs = json.loads(sys.argv[3]) if len(sys.argv) > 3 and not sys.argv[3].startswith("--") else {}
        print(json.dumps({"mutations": swim_mutations(sys.argv[2], phase_arg(), revs, week=week_arg())}))
        sys.exit(0)
    if len(sys.argv) >= 3 and sys.argv[1] == "--mutations":
        ids = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
        if isinstance(ids, list):
            ids = {n: None for n in ids}
        print(json.dumps({"mutations": mutations(sys.argv[2], set(ids), {k: v for k, v in ids.items() if v})}))
    else:
        path = Path(__file__).resolve().parents[2] / "docs" / "ROUTINES.md"
        path.write_text(markdown(phase_arg()) + "\n")
        print(f"wrote {path}")
