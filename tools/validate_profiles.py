#!/usr/bin/env python3
"""Validates community profiles. Same rules as Sources/Saystroke/Validation.swift.

Usage: tools/validate_profiles.py profiles/*.json      (exit code 1 if anything fails)
Known key names are read from Sources/Saystroke/Injector.swift, so they never drift.
"""
import json, re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
INJECTOR = (ROOT / "Sources/Saystroke/Injector.swift").read_text()
table = INJECTOR[INJECTOR.index("static let table"):]
KEYS = {k.replace('\\\\', '\\') for k in re.findall(r'"((?:[^"\\]|\\.)+)": 0x', table)}
MOUSE = {"left", "right", "middle", "button4", "button5", "back", "forward"}
MAX_STEPS, MAX_MS = 30, 5000
ALLOWED_TOP = {"schema", "id", "name", "author", "description", "appMatch", "locale",
               "cooldownMs", "defaultHoldMs", "commands"}
ALLOWED_CMD = {"phrases", "steps", "disabled", "note"}
ALLOWED_STEP = {"key", "down", "up", "holdMs", "waitMs", "mouse"}

def words(s):
    return re.sub(r"[^\w']+", " ", s.lower()).split()

def check(path):
    errs = []
    try:
        p = json.loads(pathlib.Path(path).read_text())
    except Exception as e:
        return [f"not valid JSON: {e}"]
    if not isinstance(p, dict): return ["top level must be an object"]
    errs += [f"unknown field '{k}'" for k in p if k not in ALLOWED_TOP]
    if not str(p.get("name", "")).strip(): errs.append("missing name")
    if p.get("id") != pathlib.Path(path).stem: errs.append(f"id must match the file name ('{pathlib.Path(path).stem}')")
    matches = [m.strip() for m in p.get("appMatch", []) if isinstance(m, str) and m.strip()]
    if not matches: errs.append("appMatch must name the game (a profile may never act in any app)")
    errs += [f"appMatch '{m}' is too short" for m in matches if len(m) < 3]
    cmds = p.get("commands", [])
    if not cmds: errs.append("no commands")
    seen = set()
    for i, c in enumerate(cmds, 1):
        w = f"command {i}"
        errs += [f"{w}: unknown field '{k}'" for k in c if k not in ALLOWED_CMD]
        phrases = [" ".join(words(x)) for x in c.get("phrases", []) if isinstance(x, str)]
        if not any(phrases): errs.append(f"{w}: no phrase")
        for ph in phrases:
            if ph and not c.get("disabled"):
                if ph in seen: errs.append(f"{w}: phrase '{ph}' used twice")
                seen.add(ph)
        steps = c.get("steps", [])
        if not steps: errs.append(f"{w}: no steps")
        if len(steps) > MAX_STEPS: errs.append(f"{w}: more than {MAX_STEPS} steps")
        for s in steps:
            errs += [f"{w}: unknown step field '{k}'" for k in s if k not in ALLOWED_STEP]
            actions = [k for k in ("key", "down", "up", "mouse", "waitMs") if k in s]
            if len(actions) != 1: errs.append(f"{w}: each step must do exactly one thing ({s})"); continue
            for k in ("key", "down", "up"):
                if k in s and str(s[k]).lower() not in KEYS: errs.append(f"{w}: unknown key '{s[k]}'")
            if "mouse" in s and str(s["mouse"]).lower() not in MOUSE: errs.append(f"{w}: unknown mouse button '{s['mouse']}'")
            for k in ("waitMs", "holdMs"):
                if k in s and not (isinstance(s[k], int) and 0 <= s[k] <= MAX_MS):
                    errs.append(f"{w}: {k} must be an integer 0-{MAX_MS}")
    return errs

def main(paths):
    bad = 0
    for path in paths:
        if path.endswith("index.json"): continue
        errs = check(path)
        print(("FAIL " if errs else "ok   ") + path)
        for e in errs: print("     - " + e)
        bad += bool(errs)
    sys.exit(1 if bad else 0)

if __name__ == "__main__":
    main(sys.argv[1:])
