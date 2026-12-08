#!/usr/bin/env python3
"""Exercise the real image-audit CLI and receipt replacement boundary.

The POSIX fault is child-only, ignores SIGXFSZ, and limits file writes to256
bytes. No runtime, rendering condition or system-wide filesystem setting changes.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import signal
import struct
import subprocess
import tempfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
MARKER = "XENOVECTION_CAPTURE_AUDIT "


def png_fixture(path: Path, healthy: bool = True) -> None:
    """An actual decodable64×64 RGB PNG, generated with the standard library."""
    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    rows = b"".join(b"\x00" + b"\x00\x00\x00" * 32 + (b"\x50\xA0\xD0" if healthy else b"\x00\x00\x00") * 32 for _ in range(64))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 64, 64, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--receipt", type=Path)
    args = parser.parse_args()
    checks = 0
    failures: list[str] = []
    records: list[dict] = []
    skipped: list[str] = []

    def check(condition: bool, message: str) -> None:
        nonlocal checks
        checks += 1
        if not condition:
            failures.append(message)
        print(("PASS " if condition else "FAIL ") + message)

    with tempfile.TemporaryDirectory(prefix="xeno-audit-write-") as temporary:
        directory = Path(temporary)
        images = directory / "images"
        images.mkdir()
        image = images / "healthy.png"
        png_fixture(image)
        initial_hash = hashlib.file_digest(image.open("rb"), "sha256").hexdigest()
        output = directory / "audit.json"
        prior = b'{"prior":"complete receipt"}\n'

        def invoke(name: str, destination: Path, limited: bool = False) -> dict:
            command = [args.godot, "--headless", "--path", str(ROOT / "app"), "--script", str(ROOT / "tests/verify_captures.gd"),
                       "--", "--capture-directory=" + str(images), "--output=" + str(destination)]
            options: dict = {}
            if limited:
                import resource

                def apply_limit() -> None:
                    resource.setrlimit(resource.RLIMIT_FSIZE, (256, 256))
                    signal.signal(signal.SIGXFSZ, signal.SIG_IGN)

                options["preexec_fn"] = apply_limit
            process = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30, **options)
            markers = [line[len(MARKER):] for line in process.stdout.splitlines() if line.startswith(MARKER)]
            marker = json.loads(markers[-1]) if markers else {}
            record = {"case": name, "exit_code": process.returncode, "marker": marker,
                      "stdout": process.stdout, "stderr": process.stderr, "child_file_limit_bytes": 256 if limited else None}
            records.append(record)
            check(len(markers) == 1, name + ": one truthful completion marker")
            check(not any(token in process.stdout + process.stderr for token in ("SCRIPT ERROR:", "Parse Error:", "ERROR:", "ObjectDB instances leaked")),
                  name + ": no unexpected engine diagnostics")
            return record

        output.write_bytes(prior)
        result = invoke("complete replacement", output)
        check(result["exit_code"] == 0 and result["marker"].get("status") == "PASS", "Complete replacement reports success")
        saved = json.loads(output.read_text())
        check(saved["status"] == "PASS" and saved["captures_checked"] == 1 and saved["failures"] == [], "Complete replacement contains a valid passing audit")
        check(output.read_bytes() != prior and not list(directory.glob("xenovection.part-*")), "Complete replacement leaves no staging file")

        occupied = directory / "occupied.json"
        occupied.mkdir()
        sentinel = occupied / "keep.txt"
        sentinel.write_bytes(prior)
        result = invoke("occupied destination", occupied)
        check(result["exit_code"] != 0 and result["marker"].get("status") == "FAIL", "Occupied destination reports failed audit persistence")
        check(any("Cannot write image-audit receipt" in item for item in result["marker"].get("failures", [])), "Occupied destination identifies the write error")
        check(sentinel.read_bytes() == prior and not list(directory.glob("xenovection.part-*")), "Failed replacement preserves destination and removes staging")

        if os.name == "posix":
            output.write_bytes(prior)
            result = invoke("file-size failure", output, limited=True)
            check(result["exit_code"] != 0 and result["marker"].get("status") == "FAIL", "Short write reports nonzero exit and failed status")
            check(any("Cannot write image-audit receipt" in item for item in result["marker"].get("failures", [])), "Short write identifies the persistence error")
            check(output.read_bytes() == prior, "Short write preserves the complete prior receipt bytes")
            check(not list(directory.glob("xenovection.part-*")), "Short write removes its incomplete staging file")
        else:
            skipped.append("POSIX child-only RLIMIT_FSIZE injection is unavailable on this platform")

        check(hashlib.file_digest(image.open("rb"), "sha256").hexdigest() == initial_hash, "Persistence probes preserve the input PNG")
        png_fixture(image, healthy=False)
        result = invoke("unhealthy image", output)
        check(result["exit_code"] != 0 and result["marker"].get("status") == "FAIL", "A complete negative image audit still fails its content gate")
        saved = json.loads(output.read_text())
        check(saved["status"] == "FAIL" and saved["failures"], "A successfully written negative audit retains its actual failures")

    receipt = {"schema": "xenovection.capture-audit-write-contracts.v1", "checks": checks, "failures": failures,
               "skipped": skipped, "cases": records, "graphical_qualification": False,
               "scope": "Production audit CLI with real PNG fixtures and child-only file-size fault injection; no rendering performance claim"}
    if args.receipt:
        args.receipt.parent.mkdir(parents=True, exist_ok=True)
        args.receipt.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print("CAPTURE_AUDIT_WRITE_CONTRACTS " + json.dumps(receipt))
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
