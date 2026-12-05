#!/usr/bin/env python3
"""Generates profiles/ready-or-not.json.

Menu numbers come from the AVCS4 "Ready or Not - SWAT Menus" reference (SemlerPDX,
veterans-gaming.com). Menu = middle click, then number keys; Tab = back.
Context matters: the same order has a different number on the floor vs. on a person.
Usage: tools/make_commands.py > profiles/ready-or-not.json
"""
import json

MENU_WAIT = 250   # ms after the middle click before the first number
STEP_WAIT = 200   # ms between submenu levels

def menu(*keys):
    steps = [{"mouse": "middle"}]
    for i, k in enumerate(keys):
        steps.append({"waitMs": MENU_WAIT if i == 0 else STEP_WAIT})
        steps.append({"key": str(k)})
    return steps

def cmd(phrases, steps, note=None):
    c = {"phrases": phrases, "steps": steps}
    if note: c["note"] = note
    return c

commands = [
    # Teams and basics (direct keys from Input.ini)
    cmd(["red team", "bravo team"], [{"key": "F7"}]),
    cmd(["blue team", "alpha team"], [{"key": "F6"}]),
    cmd(["gold team", "go team", "goal team", "all team"], [{"key": "F5"}]),
    cmd(["command", "default command"], [{"key": "Z"}]),
    cmd(["open menu"], [{"mouse": "middle"}]),
    cmd(["back", "go back"], [{"key": "Tab"}], "Command menu: back one level"),

    # Not looking at a door or person: 1 Move to, 2 Fall in, 3 Cover, 4 Deploy
    cmd(["move to", "move there"], menu(1), "Floor/area"),
    cmd(["fall in"], menu(2), "Floor/area"),
    cmd(["cover", "cover that"], menu(3), "Floor/area"),
    cmd(["deploy flashbang", "deploy flash", "deploy bang"], menu(4, 1)),
    cmd(["deploy stinger"], menu(4, 2)),
    cmd(["deploy gas", "deploy cs gas"], menu(4, 3)),
    cmd(["deploy chemlight", "drop chemlight"], menu(4, 4)),
    cmd(["deploy shield"], menu(4, 5)),

    # Looking at a person: 1 Restrain / Report target, 2 Move to, 3 Fall in, 4 Cover
    cmd(["restrain", "restrain target", "arrest target"], menu(1), "Person"),
    cmd(["report target", "report"], menu(1), "Person (dead/restrained)"),
    cmd(["move to target"], menu(2), "Person"),
    cmd(["fall in target", "fall in to target", "fall in on target"], menu(3), "Person"),
    cmd(["cover target", "cover that target"], menu(4), "Person"),

    # Closed door: 1 Stack up..., 2 Open..., 3 Breach..., 4 Open door
    cmd(["stack up"], menu(1, 1), "Closed door"),
    cmd(["mirror the door", "mirror under door", "mirror door"], menu(1, 2), "Closed door"),
    cmd(["disarm trap", "disarm the trap"], menu(1, 3), "Closed door"),
    cmd(["wedge door", "wedge the door"], menu(1, 4), "Closed door"),
    cmd(["open the door", "open door"], menu(4), "Closed door"),
    # Open... submenu assumed equal to the clear list (1 Clear, 2 Flashbang, 3 Stinger, 4 Gas)
    cmd(["open and clear"], menu(2, 1), "Closed door; Open submenu not in the reference, assumed"),
    cmd(["open bang and clear", "open flash and clear"], menu(2, 2), "Closed door; assumed"),
    cmd(["open sting and clear", "open stinger and clear"], menu(2, 3), "Closed door; assumed"),
    cmd(["open gas and clear"], menu(2, 4), "Closed door; assumed"),
    # Breach: 1 Kick..., 2 Shotgun..., 3 C2... -> 1 Clear, 2 Flashbang, 3 Stinger, 4 Gas
    cmd(["kick and clear"], menu(3, 1, 1), "Closed door"),
    cmd(["kick bang and clear", "kick flash and clear"], menu(3, 1, 2), "Closed door"),
    cmd(["kick sting and clear", "kick stinger and clear"], menu(3, 1, 3), "Closed door"),
    cmd(["shotgun and clear"], menu(3, 2, 1), "Closed door"),
    cmd(["shotgun bang and clear", "shotgun flash and clear"], menu(3, 2, 2), "Closed door"),
    cmd(["shotgun sting and clear", "shotgun stinger and clear"], menu(3, 2, 3), "Closed door"),
    cmd(["breach and clear", "blast and clear"], menu(3, 3, 1), "Closed door, C2"),
    cmd(["breach bang and clear", "blast bang and clear", "breach flash and clear"], menu(3, 3, 2), "Closed door, C2"),
    cmd(["breach sting and clear", "blast sting and clear"], menu(3, 3, 3), "Closed door, C2"),

    # Open door: 1 Stack up..., 2 Move..., 3 Close door
    cmd(["close the door", "close door"], menu(3), "Open door"),
]

profile = {
    "schema": 1,
    "id": "ready-or-not",
    "name": "Ready or Not",
    "author": "vvelc",
    "description": "SWAT team orders: teams, stack up, breach and clear, deploy, restrain. Menu numbers from the AVCS4 reference; the Open… submenu is assumed.",
    "appMatch": ["readyornot"],
    "locale": "en-US",
    "cooldownMs": 1200,
    "defaultHoldMs": 50,
}

# One command per line: readable and easy to edit by hand.
head = json.dumps(profile, indent=2, sort_keys=True)[:-2]
lines = [json.dumps(c, ensure_ascii=False, sort_keys=True, separators=(",", ":")) for c in commands]
print(head + ',\n  "commands" : [\n    ' + ',\n    '.join(lines) + '\n  ]\n}')
