#!/usr/bin/env python3
"""Exercise production profile success/failure through the actual application.

Headless frames establish command-line and file semantics only. They are never
reported as a graphics or throughput measurement. The same test accepts the
independently extracted Windows executable without an editor or script override.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", default="godot")
    parser.add_argument("--application", type=Path)
    parser.add_argument("--source-sha")
    parser.add_argument("--output", type=Path, default=Path("build/profile-cli-contracts"))
    options = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    output = options.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    command = ([str(options.application.resolve())] if options.application else
               [options.engine, "--path", str(root / "app")])
    command += ["--headless", "--audio-driver", "Dummy", "--", "--preset=hybrid",
                "--warmup=2", "--profile-frames=3"]
    checks: list[dict] = []
    processes: list[dict] = []

    def check(condition: bool, label: str) -> None:
        checks.append({"description": label, "status": "PASS" if condition else "FAIL"})

    def run(name: str, target: Path) -> subprocess.CompletedProcess:
        process = subprocess.run(command + ["--profile=" + str(target)], cwd=root,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 encoding="utf-8", errors="replace", timeout=90)
        log = output / (name + ".log")
        log.write_text(process.stdout, encoding="utf-8")
        processes.append({"case": name, "exit_code": process.returncode,
                          "log": log.name, "log_sha256": hashlib.sha256(log.read_bytes()).hexdigest()})
        return process

    with tempfile.TemporaryDirectory(prefix="xenovection-profile-cli-") as temp:
        folder = Path(temp)
        target = folder / "receipt with spaces.json"
        success = run("successful-write", target)
        check(success.returncode == 0, "A successful production profile exits zero")
        check("XENOVECTION_PROFILE_SAVED " + str(target) in success.stdout
              and "XENOVECTION_PROFILE_FAILED" not in success.stdout,
              "The success marker identifies the file actually written")
        check(not any(token in success.stdout for token in ("SCRIPT ERROR:", "ERROR:", "Parse Error:",
                  "ObjectDB instances leaked", "resources still in use", "RIDs of type")),
              "Successful profiling exits without engine errors or leaked resources")
        check(target.is_file(), "The production caller creates a readable receipt at a path containing spaces")
        receipt = json.loads(target.read_text(encoding="utf-8")) if target.is_file() else {}
        check(receipt.get("schema") == "xenovection.performance.v1"
              and receipt.get("samples") == 3 and receipt.get("total_frames") == 3,
              "The recorded window contains exactly the requested post-warmup frames")
        check(receipt.get("source_unchanged") is True,
              "Production profiling retains the scientific source")
        presentation = receipt.get("presentation", {})
        check(presentation.get("available") is False and presentation.get("output_image_readback") is False,
              "Headless command semantics make no native image or presentation claim")
        if options.source_sha:
            check(receipt.get("build", {}).get("source_sha") == options.source_sha,
                  "The extracted executable identifies the requested committed source")
        if target.is_file(): shutil.copyfile(target, output / "successful-write.json")

        missing = folder / "parent that does not exist" / "receipt.json"
        failed = run("refused-write", missing)
        check(failed.returncode != 0, "An unwritable production profile exits nonzero")
        check("XENOVECTION_PROFILE_FAILED " + str(missing) in failed.stdout,
              "The failed production write reports its path and explicit failure marker")
        check("XENOVECTION_PROFILE_SAVED" not in failed.stdout,
              "A failed write cannot advertise a saved performance receipt")
        check(not missing.exists(), "The failed destination contains no purported completed receipt")

    result = {"schema": "xenovection.profile-cli-contracts.v1",
              "status": "PASS" if all(x["status"] == "PASS" for x in checks) else "FAIL",
              "checks": len(checks), "assertions": checks, "processes": processes,
              "execution": "extracted executable" if options.application else "source editor",
              "expected_source": options.source_sha,
              "scope": "Actual application profile command, process exit and file I/O. Headless samples are not a graphics or throughput benchmark."}
    (output / "profile-cli-contracts.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result))
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
