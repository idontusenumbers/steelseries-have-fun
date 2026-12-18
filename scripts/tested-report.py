#!/usr/bin/env python3 -I
"""Reads a "This mouse works" issue (GitHub event JSON), validates the profile key against the
known devices and adds it to tested-models.json. Prints key=/name= or reason= for $GITHUB_OUTPUT.
The issue body is untrusted: only a known profile key and its catalogue name are ever output."""
import json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "SteelSeriesKit/Sources/SteelSeriesKit/Resources"
event = json.loads(Path(sys.argv[1]).read_text())
issue = event["issue"]
body = issue.get("body") or ""

# Issue forms render each field as "### Label\n\nvalue".
fields = dict(re.findall(r"^### (.+?)\s*\n+(.*?)\s*$", body, re.M))
key = fields.get("Profile", "").strip()
devices = {p["key"]: p for p in json.loads((RES / "rivalcfg-devices.json").read_text())}
tested_path = RES / "tested-models.json"
tested = json.loads(tested_path.read_text())

if key not in devices:
    print("reason=The profile in this report isn't one the app knows, so it can't be marked as tested automatically.")
    sys.exit(0)
if key in tested:
    print(f"reason={devices[key]['name']} is already marked as tested. Thanks for confirming!")
    sys.exit(0)

model = re.sub(r"[^\w .()/-]", "", fields.get("Model", ""))[:80] or devices[key]["name"]
firmware = re.sub(r"[^\w.]", "", fields.get("Firmware", ""))[:20]
tested[key] = f"Reported working ({model}, firmware {firmware or '?'}) in #{issue['number']}"
tested_path.write_text(json.dumps(dict(sorted(tested.items())), indent=2, ensure_ascii=False) + "\n")
print(f"key={key}")
print(f"name={devices[key]['name']}")
