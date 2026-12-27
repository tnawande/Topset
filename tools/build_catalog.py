#!/usr/bin/env python3
"""Turns free-exercise-db into Topset's bundled catalogue.

    git clone --depth 1 https://github.com/yuhonas/free-exercise-db
    python3 tools/build_catalog.py free-exercise-db

It shrinks the photos to HEIC and works out what the dataset does not say:
which deltoid head "shoulders" means, how each exercise is loaded, and
sensible starting rep ranges, increments and rest times.

The photos aren't free to share, so keep Topset/Resources/ExerciseImages out of
git. Without them the app shows each exercise's initials.
"""
import concurrent.futures as cf
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Topset" / "Resources"
RENAME = {"middle back": "middleBack", "lower back": "lowerBack"}

REAR = r"rear|reverse fly|reverse machine fly|back flyes|sled reverse|face pull|pull apart|external rotation|row to neck"
SIDE = r"lateral|side lateral|upright|scaption|cuban|iron cross|crucifix|power partials|deltoid raise|pirate ships|dumbbell raise$|single dumbbell raise|battling"
FRONT = r"front|incline shoulder raise|straight raises"
PRESS = r"press|jerk|log lift|handstand|thruster|jammer|circus|turkish"


def primary_heads(name):
    n = name.lower()
    if n == "standing front barbell raise over head" or n.startswith("side laterals to front"):
        return ["frontDelts", "sideDelts"], []
    if re.search(REAR, n) or n == "bent over low-pulley side lateral":
        return ["rearDelts"], []
    if re.search(PRESS, n) and "upright" not in n:
        return ["frontDelts"], ["sideDelts"]
    if re.search(FRONT, n) and "lateral" not in n:
        return ["frontDelts"], []
    if re.search(SIDE, n):
        return ["sideDelts"], []
    return ["frontDelts"], []


def secondary_heads(e):
    n = e["name"].lower()
    p = e["primaryMuscles"][0]
    if p in ("lats", "middle back") or re.search(r"\brow\b|rows\b|pull-?up|chin-?up|pulldown|rear", n):
        return ["sideDelts"] if "upright" in n else ["rearDelts"]
    if p == "traps":
        return ["sideDelts"]
    return ["frontDelts"]


def muscles(e):
    extra, primary, secondary = [], [], []
    for m in e["primaryMuscles"]:
        if m == "shoulders":
            heads, extra = primary_heads(e["name"])
            primary += heads
        else:
            primary.append(RENAME.get(m, m))
    for m in e["secondaryMuscles"]:
        secondary += secondary_heads(e) if m == "shoulders" else [RENAME.get(m, m)]
    secondary = [m for m in dict.fromkeys(secondary + extra) if m not in primary]
    return list(dict.fromkeys(primary)), secondary


TIMED = {"Plank", "Side Bridge", "Farmer's Walk", "Plate Pinch", "Rickshaw Carry", "Yoke Walk", "Balance Board",
         "Downward Facing Balance", "Conan's Wheel", "Crucifix", "Isometric Chest Squeezes", "Battling Ropes",
         "Isometric Neck Exercise - Front And Back", "Isometric Neck Exercise - Sides",
         "Standing Olympic Plate Hand Squeeze", "Shadow Boxing", "Push Up to Side Plank", "Rope Jumping"}
# Bodyweight lifts people normally load with a belt or vest once they get strong.
LOADABLE = r"pull-?ups?\b|chin-?up|\bdips?\b|muscle up|glute.ham|hyperextension"
BODYWEIGHT_EXTRA = r"^(weighted pull ups|parallel bar dip|dips - chest version|ring dips|muscle up|kipping muscle up|" \
                   r"rocky pull-ups|side to side chins|mixed grip chin|gironda sternum chins|" \
                   r"one arm chin-up|one handed hang|hyperextensions \(back extensions\)|inverted row|suspended)"


# One dumbbell held in both hands, so "per hand" would be wrong.
SINGLE_DUMBBELL = r"goblet|plie|pullover|^standing dumbbell triceps extension|calf raise on a dumbbell"
# Machines the dataset lacks.
EXTRAS = [
    {"id": "Topset_Assisted_Pull-Up_Machine", "name": "Assisted Pull-Up Machine", "equipment": "machine",
     "category": "strength", "mechanic": "compound", "level": "beginner", "primary": ["lats"],
     "secondary": ["biceps", "middleBack", "rearDelts"], "images": [], "kind": "assisted",
     "low": 6, "high": 10, "increment": 5, "rest": 120,
     "instructions": ["Set the assistance weight. More weight makes the lift easier.",
                      "Kneel or stand on the pad and pull until your chin clears the bar.",
                      "Lower under control to straight arms."]},
    {"id": "Topset_Assisted_Dip_Machine", "name": "Assisted Dip Machine", "equipment": "machine",
     "category": "strength", "mechanic": "compound", "level": "beginner", "primary": ["chest"],
     "secondary": ["triceps", "frontDelts"], "images": [], "kind": "assisted",
     "low": 6, "high": 10, "increment": 5, "rest": 120,
     "instructions": ["Set the assistance weight. More weight makes the lift easier.",
                      "Kneel or stand on the pad with straight arms.",
                      "Lower until your upper arms are about level with the floor, then press up."]},
]


def loading(e, primary):
    """(kind, low, high, increment, rest). For timed work, low and high are seconds."""
    n, eq, cat = e["name"], e["equipment"], e["category"]
    low = n.lower()
    compound = e["mechanic"] == "compound"
    lower = primary[0] in ("quadriceps", "hamstrings", "glutes")
    if cat in ("stretching", "cardio") or n in TIMED:
        return "timed", 30, 60, 0, 60
    if "assisted" in low:
        return "assisted", 6, 10, 5, 120
    if eq == "body only" or re.search(BODYWEIGHT_EXTRA, low):
        if re.search(LOADABLE, low) and "gorilla" not in low and "bench dips" not in low and "scapular" not in low:
            return "bodyweight", 6, 10, 5, 150
        return "bodyweight", 10, 20, 0, 75
    if cat in ("plyometrics",) or eq == "foam roll":
        return "bodyweight", 5, 10, 0, 90
    if cat == "olympic weightlifting":
        return "weighted", 2, 5, 5, 180
    if re.search(SINGLE_DUMBBELL, low) and eq in ("dumbbell", "kettlebells"):
        return "weighted", 8, 12, 5, 90
    if eq in ("dumbbell", "kettlebells"):
        return ("dumbbell", 8, 12, 5, 120) if compound else ("dumbbell", 10, 15, 5, 75)
    if eq == "barbell":
        if not compound:
            return "weighted", 8, 12, 5, 90
        return ("weighted", 5, 8, 10 if lower else 5, 180)
    if eq in ("machine", "cable"):
        return ("weighted", 8, 12, 10 if lower else 5, 120) if compound else ("weighted", 10, 15, 5, 75)
    if eq in ("exercise ball", "bands"):
        return "bodyweight", 10, 20, 0, 75
    return "weighted", 8, 12, 5, 90


def main():
    src = Path(sys.argv[1]).resolve()
    data = json.loads((src / "dist" / "exercises.json").read_text())
    images = OUT / "ExerciseImages"
    images.mkdir(parents=True, exist_ok=True)
    out, jobs = [], []
    for e in data:
        primary, secondary = muscles(e)
        kind, lo, hi, inc, rest = loading(e, primary)
        names = []
        for i, path in enumerate(e["images"]):
            source = src / "exercises" / path
            if not source.is_file():
                continue
            name = f'{e["id"]}_{i}.heic'
            names.append(name)
            if not (images / name).exists():
                jobs.append((source, images / name))
        out.append({
            "id": e["id"], "name": e["name"], "equipment": e["equipment"] or "other", "category": e["category"],
            "mechanic": e["mechanic"], "level": e["level"], "primary": primary, "secondary": secondary,
            "instructions": e["instructions"], "images": names,
            "kind": kind, "low": lo, "high": hi, "increment": inc, "rest": rest,
        })

    def shrink(job):
        subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "45", "-Z", "540",
                        str(job[0]), "--out", str(job[1])], check=True, stdout=subprocess.DEVNULL)

    with cf.ThreadPoolExecutor(max(2, (os.cpu_count() or 4) // 2)) as pool:
        list(pool.map(shrink, jobs))
    out += EXTRAS
    out.sort(key=lambda e: e["name"].lower())
    (OUT / "exercises.json").write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    print(len(out), "exercises,", sum(len(e["images"]) for e in out), "images")


if __name__ == "__main__":
    main()
