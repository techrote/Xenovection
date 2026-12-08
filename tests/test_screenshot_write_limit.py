#!/usr/bin/env python3
"""Observe PNG short writes under a limit owned only by each Godot child."""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", default="godot")
    parser.add_argument("--output", type=Path, default=Path("build/screenshot-write-limit"))
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    root = Path(__file__).resolve().parents[1]
    if os.name != "posix":
        print(json.dumps({"status": "UNAVAILABLE", "scope": "Use the portable GDScript contract; this fault limit is POSIX-only."}))
        return 2
    import resource
    import signal
    rows = []
    for limit in [0, 4096]:
        with tempfile.TemporaryDirectory(prefix="xenovection-png-") as temporary:
            command = [args.engine, "--headless", "--path", str(root / "app"),
                       "--log-file", str(Path(temporary) / "engine.log"), "--script",
                       "../tests/test_screenshot_write.gd", "--", "--output=" + str(Path(temporary) / "images")]
            if limit:
                command.append("--expect-write-limit")
            def constrain() -> None:
                resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))
                signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
            process = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                     text=True, encoding="utf-8", errors="replace", timeout=60,
                                     preexec_fn=constrain if limit else None)
            (output / f"limit-{limit}.log").write_text(process.stdout)
            marker = "SCREENSHOT_WRITE_RESULT "
            reports = [json.loads(line[len(marker):]) for line in process.stdout.splitlines() if line.startswith(marker)]
            result = reports[-1] if reports else {"status": "FAIL", "failures": ["No child receipt"]}
            result.update({"limit_bytes": limit, "exit_code": process.returncode})
            rows.append(result)
    passed = all(row["exit_code"] == 0 and row["status"] == "PASS" for row in rows)
    report = {"schema": "xenovection.screenshot-write-limit.v1", "status": "PASS" if passed else "FAIL",
              "checks": sum(row.get("checks", 0) for row in rows), "runs": rows,
              "scope": "Real PNG bytes, ordinary writes and POSIX child-process file-size fault; no host-wide limit or physical disk claim."}
    (output / "result.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report))
    return 0 if passed else 1

if __name__ == "__main__":
    raise SystemExit(main())
