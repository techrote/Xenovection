#!/usr/bin/env python3
"""Retain genuine authored documents across bounded child-process I/O faults."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", default="godot")
    parser.add_argument("--application", type=Path, help="Use an extracted executable through its allowlisted qualification bootstrap")
    parser.add_argument("--source-sha", help="Require the actual Main startup to identify this packaged source commit")
    parser.add_argument("--output", type=Path, default=Path("build/authored-save-limits"))
    parser.add_argument("--normal-only", action="store_true", help="Run portable fixture and repeated-save checks without POSIX fault injection")
    options = parser.parse_args()
    if not options.normal_only and os.name != "posix":
        print(json.dumps({"status": "UNAVAILABLE", "scope": "POSIX per-process file-size fault injection is unavailable; ordinary authored save contracts remain separate."}))
        return 2
    if not options.normal_only:
        import resource
        import signal

    repository = Path(__file__).resolve().parents[1]
    output = options.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    fixture_root = output / "fixtures"
    fixture_root.mkdir(exist_ok=True)
    script = repository / "tests" / "test_authored_save_limits.gd"
    marker = "AUTHORED_SAVE_LIMIT_RESULT "
    error_markers = ("SCRIPT ERROR:", "ERROR:", "Parse Error:", "ObjectDB instances leaked",
                     "resources still in use", "RIDs of type")
    rows: list[dict] = []

    def source() -> dict:
        components = ["app/core/synth_graph.gd", "app/convergence/composition_store.gd",
                      "app/phenomena/timeline_store.gd", "app/core/verified_file.gd",
                      "tests/test_authored_save_limits.gd", "tests/test_authored_save_limits.py"]
        try:
            head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repository,
                                           text=True, stderr=subprocess.DEVNULL).strip()
        except (OSError, subprocess.CalledProcessError):
            head = "unavailable-in-extracted-package"
        return {"head": head,
                "sha256": {name: hashlib.sha256((repository / name).read_bytes()).hexdigest()
                           for name in components if (repository / name).exists()}}

    before_source = source()

    def run(label: str, destination: Path, limit: int, prepare: bool = False) -> dict:
        destination.mkdir(parents=True, exist_ok=True)
        command = ([str(options.application.resolve())] if options.application else
                   [options.engine, "--path", str(repository / "app")])
        command += ["--headless", "--audio-driver", "Dummy", "--log-file", str(output / (label + ".engine.log"))]
        if options.application:
            # Release templates ignore --script. The packaged bootstrap must
            # explicitly allowlist this exact helper and custody must include it.
            command += ["--", "--qualification-script=test_authored_save_limits.gd"]
        else:
            command += ["--script", str(script), "--"]
        command += ["--output=" + str(destination), "--fixtures=" + str(fixture_root), "--limit=" + str(limit)]
        if prepare:
            command.append("--prepare")

        def constrain() -> None:
            resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))
            signal.signal(signal.SIGXFSZ, signal.SIG_IGN)

        process = subprocess.run(command, cwd=repository, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 text=True, encoding="utf-8", errors="replace", timeout=120,
                                 preexec_fn=constrain if limit else None)
        (output / (label + ".log")).write_text(process.stdout, encoding="utf-8")
        results = [line[len(marker):] for line in process.stdout.splitlines() if line.startswith(marker)]
        result = json.loads(results[-1]) if results else {"checks": 0, "failures": ["Child produced no receipt"]}
        diagnostics = [line for line in process.stdout.splitlines() if any(token in line for token in error_markers)]
        source_matches = True
        if prepare and options.source_sha:
            startup_marker = "XENOVECTION_READY "
            startups = [json.loads(line[len(startup_marker):]) for line in process.stdout.splitlines()
                        if line.startswith(startup_marker)]
            source_matches = bool(startups and startups[-1].get("build", {}).get("source_sha") == options.source_sha)
        result.update({"label": label, "exit_code": process.returncode, "engine_diagnostics": diagnostics,
                       "expected_source_matches": source_matches})
        rows.append(result)
        print(json.dumps({"label": label, "exit_code": process.returncode, "checks": result.get("checks", 0),
                          "failures": len(result.get("failures", [])), "engine_diagnostics": len(diagnostics),
                          "expected_source_matches": source_matches}), flush=True)
        return result

    prepared = run("prepare", fixture_root, 0, True)
    if prepared["exit_code"] != 0 or prepared.get("failures") or prepared.get("engine_diagnostics") or not prepared["expected_source_matches"]:
        return 1
    fixtures = json.loads((fixture_root / "fixtures.json").read_text(encoding="utf-8"))
    limits = [0] if options.normal_only else [0, 4095, 4096, 4097]
    for limit in limits:
        label = "unconstrained" if not limit else "limit-" + str(limit)
        live = output / label / "live"
        live.mkdir(parents=True, exist_ok=True)
        for fixture in fixtures:
            original = fixture_root / fixture["file"]
            shutil.copyfile(original, live / fixture["file"])
            shutil.copyfile(original, live / (fixture["file"] + ".bak"))
        for attempt in [1, 2]:
            run(label + "-attempt-" + str(attempt), live, limit)
            retained = output / label / ("attempt-" + str(attempt))
            retained.mkdir(parents=True, exist_ok=True)
            for path in live.iterdir():
                if path.is_file():
                    shutil.copyfile(path, retained / path.name)
    after_source = source()
    passed = all(row["exit_code"] == 0 and not row.get("failures") and not row.get("engine_diagnostics")
                 and row["expected_source_matches"] for row in rows) and before_source == after_source
    report = {"schema": "xenovection.authored-save-limits.v1", "status": "PASS" if passed else "FAIL",
              "engine": prepared.get("engine", "unavailable"),
              "execution": "extracted executable" if options.application else "source editor",
              "expected_source": options.source_sha,
              "before_source": before_source, "after_source": after_source,
              "checks": sum(row.get("checks", 0) for row in rows),
              "failed_assertions": sum(len(row.get("failures", [])) for row in rows),
              "fixtures": fixtures, "runs": rows, "tested_limits": limits,
              "scope": "Genuine Main composition, validated live/exact-size authored graphs and executed 0/4/5/6/8/12/16-tick timelines. Each production writer runs twice with an existing complete file and backup. The tested_limits list distinguishes portable unconstrained checks from explicit POSIX child-process fault injection. Exact fixture/input bytes and per-attempt current/backup artifacts are retained.",
              "limitations": ["Fault caps apply only to the test children, never the driver or user process.",
                              "Repeated baseline failures can include consequences of the first damaged file; they are not independent defects.",
                              "This tests reported I/O failures and complete-file/backup preservation, not hardware crash durability or atomic replacement of two directory entries."]}
    (output / "authored-save-limits.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"status": report["status"], "checks": report["checks"],
                      "failed_assertions": report["failed_assertions"], "fixtures": len(fixtures),
                      "receipt": str(output / "authored-save-limits.json")}))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
