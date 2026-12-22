#!/usr/bin/env python3
"""mac_checks.py -- the Mac app's in-app checks on a hosted runner, one to a job (.github/workflows/mac-app.yml).

    mac_checks.py plan          which checks this run does, as a GitHub output line: checks=["masks", …]
    mac_checks.py run ID        one check whole, as `gate.py full` runs it

The list and the commands are tools/gate_components.json's, through gate.py itself, so a check added to the table is
run here with nothing to add. What `plan` picks, from the pushed commit's message (COMMIT_MESSAGE) or, on a run started
by hand, its `checks` box (CHECKS_INPUT):

    [checks]              every check
    [checks: masks,lut]   those
    neither               none: the push is built and self-tested only
"""
import json
import os
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "app" / "SpektraLab" / "tools"))
import gate  # noqa: E402

# A hosted runner has three cores: a check that is silent for longer than its bar on the owner's Mac is not hung yet.
QUIET_FACTOR = 3


def plan(table):
    asked = os.environ.get("CHECKS_INPUT", "").strip()
    if not asked:
        m = re.search(r"\[checks(?::([^\]]*))?\]", os.environ.get("COMMIT_MESSAGE", ""))
        asked = (m.group(1) or "all").strip() if m else "none"
    every = list(table["checks"])
    if asked == "none":
        ids = []
    elif asked == "all":
        ids = every
    else:
        ids = [i.strip() for i in asked.split(",") if i.strip()]
        unknown = [i for i in ids if i not in every]
        if unknown:
            sys.exit(f"no such check: {', '.join(unknown)} (there are: {', '.join(every)})")
    print("checks=" + json.dumps(ids))


def run(table, check_id):
    entries = gate.checks_of(table, [check_id])
    if not entries:
        sys.exit(f"no such check: {check_id}")
    for e in entries:
        e["quiet"] = e.get("quiet", 600) * QUIET_FACTOR
    start = time.time()
    status = gate.run_checks(entries, "full", False)
    gate.verdict(f"full, {check_id} alone", status, start)
    sys.exit(status)


if __name__ == "__main__":
    components = gate.load("gate_components.json")
    if sys.argv[1:] == ["plan"]:
        plan(components)
    elif len(sys.argv) == 3 and sys.argv[1] == "run":
        run(components, sys.argv[2])
    else:
        sys.exit(__doc__)
