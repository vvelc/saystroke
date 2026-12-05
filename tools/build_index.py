#!/usr/bin/env python3
"""Regenerates profiles/index.json (the community catalog) from the profiles in that folder.

Usage: tools/build_index.py            writes profiles/index.json
       tools/build_index.py --check    fails if index.json is out of date (used by CI)
"""
import json, sys, pathlib

DIR = pathlib.Path(__file__).resolve().parent.parent / "profiles"

def build():
    out = []
    for f in sorted(DIR.glob("*.json")):
        if f.name == "index.json": continue
        p = json.loads(f.read_text())
        out.append({
            "id": p["id"], "name": p["name"], "author": p.get("author"),
            "description": p.get("description"), "file": f.name, "locale": p.get("locale", "en-US"),
            "commands": sum(1 for c in p.get("commands", []) if not c.get("disabled")),
        })
    return json.dumps({"profiles": out}, indent=2, ensure_ascii=False) + "\n"

if __name__ == "__main__":
    text = build()
    idx = DIR / "index.json"
    if "--check" in sys.argv:
        if not idx.exists() or idx.read_text() != text:
            print("profiles/index.json is out of date: run tools/build_index.py"); sys.exit(1)
        print("index ok")
    else:
        idx.write_text(text); print(f"wrote {idx}")
