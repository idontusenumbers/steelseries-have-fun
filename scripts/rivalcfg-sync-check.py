#!/usr/bin/env python3 -I
"""Compares two snapshots of the generated rivalcfg data (old and new directories, each with
rivalcfg-devices.json and rivalcfg-tests.json). Prints a Markdown summary and exits with:
  0  nothing changed
  1  changed, Rival 3 untouched (safe to release automatically)
  2  changed, including the Rival 3 (needs a person to look)
"""
import json, sys
from pathlib import Path

RIVAL3 = "rival3"

def load(d):
    d = Path(d)
    devices = {p["key"]: p for p in json.loads((d / "rivalcfg-devices.json").read_text())}
    tests = json.loads((d / "rivalcfg-tests.json").read_text())
    return devices, tests

old_dev, old_tests = load(sys.argv[1])
new_dev, new_tests = load(sys.argv[2])
if old_dev == new_dev and old_tests == new_tests:
    print("No changes to the device definitions or tests.")
    sys.exit(0)

def names(p): return ", ".join(m["name"] for m in p["models"])
added = sorted(set(new_dev) - set(old_dev))
removed = sorted(set(old_dev) - set(new_dev))
changed = sorted(k for k in set(old_dev) & set(new_dev) if old_dev[k] != new_dev[k])
r3_tests = lambda ts: [t for t in ts if t["device"] == RIVAL3]
rival3_changed = RIVAL3 in added + removed + changed or r3_tests(old_tests) != r3_tests(new_tests)

for title, keys, src in (("Added", added, new_dev), ("Removed", removed, old_dev), ("Changed", changed, new_dev)):
    if keys:
        print(f"**{title}:**")
        for k in keys: print(f"- `{k}`: {names(src[k])}")
print(f"\nTests: {len(old_tests)} → {len(new_tests)} byte-for-byte cases.")
if rival3_changed:
    print("\n⚠️ The Rival 3 (the tested model) is affected, so this needs a review before release.")
sys.exit(2 if rival3_changed else 1)
