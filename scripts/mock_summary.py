"""Whitelist Terraform's unit test result fields for an uploadable artifact."""
import json
from pathlib import Path
import re
import sys

allowed = re.compile(r"[a-z][a-z0-9_]*", re.ASCII)


def report(log):
    runs = []
    summary = None
    for line in log.read_text(encoding="utf-8").splitlines():
        row = json.loads(line)
        if row.get("type") == "test_run":
            run = row.get("test_run", {})
            name = run.get("run")
            if run.get("progress") == "complete" and isinstance(name, str) and allowed.fullmatch(name):
                runs.append({"name": name, "status": run.get("status", "unknown")})
        if row.get("type") == "test_summary":
            totals = row.get("test_summary", {})
            summary = {
                name: totals[name]
                for name in ("passed", "failed", "errored", "skipped")
                if type(totals.get(name)) is int
            }
    return {"authority": "AWS provider schema with plan-mode mocks; no AWS API or backend calls",
            "runs": runs, "summary": summary}


if __name__ == "__main__":
    result = report(Path(sys.argv[1]))
    print(json.dumps(result, indent=2))
    if not result["summary"] or result["summary"].get("passed", 0) < 6:
        sys.exit(1)
