#!/usr/bin/env python3
"""Apply a real per-process write limit to production GDScript export calls.

The POSIX resource limit belongs only to the child and is never installed on the
test driver or host. Ordinary cross-platform export contracts run separately.
"""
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
    parser.add_argument("--output", type=Path, default=Path("build/export-write-limit"))
    options = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    output = options.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if os.name != "posix":
        print(json.dumps({"status": "UNAVAILABLE", "scope": "POSIX per-process file-size fault injection is unavailable on this platform; ordinary export contracts remain mandatory."}))
        return 2
    import resource
    import signal

    def constrain_child() -> None:
        resource.setrlimit(resource.RLIMIT_FSIZE, (4096, 4096))
        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)

    with tempfile.TemporaryDirectory(prefix="xenovection-export-limit-") as temporary:
        folder = Path(temporary)
        command = [options.engine, "--headless", "--path", str(root / "app"),
                   "--log-file", str(folder / "engine.log"), "--script", "../tests/test_verified_exports.gd",
                   "--", "--expect-write-limit", "--export-output=" + str(folder / "artifacts")]
        process = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 text=True, encoding="utf-8", errors="replace", timeout=90,
                                 preexec_fn=constrain_child)
        (output / "constrained-exports.log").write_text(process.stdout, encoding="utf-8")
        marker = "VERIFIED_EXPORTS_RESULT "
        rows = [line[len(marker):] for line in process.stdout.splitlines() if line.startswith(marker)]
        result = json.loads(rows[-1]) if rows else {"failures": ["Child produced no export contract receipt"]}
        passed = (process.returncode == 0 and rows and result.get("write_limit_expected") is True
                  and result.get("checks", 0) >= 27 and not result.get("failures"))
        report = {"schema": "xenovection.export-write-limit.v1", "status": "PASS" if passed else "FAIL",
                  "limit_bytes": 4096, "exit_code": process.returncode, "contracts": result,
                  "scope": "Real per-process POSIX file-write limit; earlier artifacts must survive failed source, sample, performance and actual Main Selection exports."}
        (output / "export-write-limit.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(report))
        return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
