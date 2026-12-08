#!/usr/bin/env python3
"""Exercise the Linux graphical launcher with real Xorg and bounded dummy trees.

No Godot, Vulkan workload, application simulation, or performance comparison
runs here. Detached descendants inherit the launcher's output pipes deliberately.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = r'''import json, os, signal, subprocess, sys, time
from pathlib import Path
folder, role, mode = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
folder.mkdir(parents=True, exist_ok=True)

def identity(pid):
    try:
        stat = Path('/proc/%s/stat' % pid).read_text().rsplit(')', 1)[1].split()
        return {'pid': pid, 'start_ticks': stat[19], 'session': os.getsid(pid),
                'executable': os.readlink('/proc/%s/exe' % pid)}
    except (FileNotFoundError, ProcessLookupError):
        return {'pid': pid, 'start_ticks': None, 'session': None}

record = identity(os.getpid())
record.update(role=role, parent=os.getppid(), display=os.environ.get('DISPLAY'), sigchld=int(signal.getsignal(signal.SIGCHLD)))
(folder / (role + '.pid.json')).write_text(json.dumps(record))
if role == 'engine':
    siblings = []
    for path in Path('/proc').iterdir():
        if not path.name.isdecimal():
            continue
        try:
            stat = (path / 'stat').read_text().rsplit(')', 1)[1].split()
            if int(stat[1]) == os.getppid():
                siblings.append(identity(int(path.name)))
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            pass
    (folder / 'launcher-children.json').write_text(json.dumps(siblings))

def spawn(child_role):
    subprocess.Popen([sys.executable, __file__, str(folder), child_role, mode], start_new_session=True)
    deadline = time.monotonic() + 3
    while not (folder / (child_role + '.pid.json')).exists() and time.monotonic() < deadline:
        time.sleep(.01)

if role == 'engine':
    if mode in ('exit-0', 'exit-7', 'ignored-sigchld-exit-7'):
        raise SystemExit(int(mode[-1]))
    if mode != 'direct-timeout':
        spawn('branch' if mode == 'nested-timeout' else 'leaf')
    if mode == 'exit-with-child':
        raise SystemExit(0)
elif role == 'branch':
    spawn('leaf')
if (mode == 'resistant-timeout' and role == 'leaf') or (mode == 'resistant-engine-timeout' and role == 'engine'):
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
limit = 60 if role == 'sentinel' else 20
deadline = time.monotonic() + limit
index = 0
with (folder / (role + '.heartbeat')).open('a', buffering=1) as heartbeat:
    while time.monotonic() < deadline:
        heartbeat.write(str(index) + '\n')
        index += 1
        time.sleep(.03)
'''


def same_process(record: dict) -> bool:
    """A PID alone is insufficient: never signal a recycled, unrelated process."""
    try:
        stat = Path(f"/proc/{record['pid']}/stat").read_text().rsplit(")", 1)[1].split()
        return stat[19] == record.get("start_ticks")
    except FileNotFoundError:
        return False


def read_records(folder: Path) -> list[dict]:
    result = []
    for path in folder.glob("*.pid.json"):
        try:
            result.append(json.loads(path.read_text()))
        except (OSError, json.JSONDecodeError):
            pass
    children = folder / "launcher-children.json"
    if children.exists():
        result.extend(json.loads(children.read_text()))
    return result


def stop_fixture_records(records: list[dict]) -> None:
    for record in records:
        if same_process(record):
            try:
                os.kill(record["pid"], signal.SIGKILL)
            except ProcessLookupError:
                pass


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--launcher", type=Path, default=ROOT / "tools/run_graphical.py")
    parser.add_argument("--receipt", type=Path)
    args = parser.parse_args()
    checks = 0
    failures: list[str] = []
    cases: list[dict] = []
    skipped: list[str] = []

    def check(condition: bool, message: str) -> None:
        nonlocal checks
        checks += 1
        if not condition:
            failures.append(message)
        print(("PASS " if condition else "FAIL ") + message, flush=True)

    if sys.platform != "linux" or not shutil.which("Xorg"):
        skipped.append("Requires Linux /proc and installed Xorg with its dummy driver")
    else:
        with tempfile.TemporaryDirectory(prefix="xeno-graphical-lifetime-") as temporary:
            directory = Path(temporary)
            fixture = directory / "engine.py"
            fixture.write_text(FIXTURE)
            sentinel_folder = directory / "unrelated-sibling"
            sentinel = subprocess.Popen([sys.executable, str(fixture), str(sentinel_folder), "sentinel", "sentinel"],
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            try:
                for name, expected, cancellation in (
                    ("exit-0", 0, None), ("exit-7", 7, None),
                    ("ignored-sigchld-exit-7", 7, None),
                    ("direct-timeout", 124, None), ("private-timeout", 124, None),
                    ("nested-timeout", 124, None), ("resistant-timeout", 124, None),
                    ("resistant-engine-timeout", 124, None),
                    ("exit-with-child", 0, None),
                    ("interrupt", 130, signal.SIGINT), ("terminate", 143, signal.SIGTERM),
                ):
                    folder = directory / name
                    folder.mkdir()
                    command = [sys.executable, str(args.launcher), "--engine", sys.executable,
                               "--timeout", "10" if cancellation else "1", "--",
                               str(fixture), str(folder), "engine", name]
                    started = time.monotonic()
                    # Exercise inheritance through exec in this child only;
                    # the test runner and unrelated sentinel stay unchanged.
                    inherited_ignore = name == "ignored-sigchld-exit-7"
                    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                               text=True, start_new_session=True,
                                               preexec_fn=(lambda: signal.signal(signal.SIGCHLD, signal.SIG_IGN)) if inherited_ignore else None)
                    outer_timeout = False
                    try:
                        if cancellation:
                            deadline = time.monotonic() + 5
                            while not (folder / "leaf.heartbeat").exists() and process.poll() is None and time.monotonic() < deadline:
                                time.sleep(.01)
                            process.send_signal(cancellation)
                        stdout, stderr = process.communicate(timeout=9)
                    except subprocess.TimeoutExpired:
                        outer_timeout = True
                        process.kill()
                        stop_fixture_records(read_records(folder))
                        stdout, stderr = process.communicate(timeout=3)
                    elapsed = time.monotonic() - started
                    records = read_records(folder)
                    heartbeats = {path.name: path.read_bytes() for path in folder.glob("*.heartbeat")}
                    time.sleep(.15)
                    continuing = [path.name for path in folder.glob("*.heartbeat") if path.read_bytes() != heartbeats.get(path.name)]
                    remaining = [record for record in records if same_process(record)]
                    cases.append({"case": name, "exit_code": process.returncode, "expected_exit": expected,
                                  "inherited_sigchld_ignored": inherited_ignore,
                                  "elapsed_seconds": elapsed, "outer_timeout": outer_timeout,
                                  "stdout": stdout, "stderr": stderr, "observed_processes": records,
                                  "remaining_processes": remaining, "continuing_heartbeats": continuing})
                    try:
                        check(not outer_timeout, name + ": launcher closes inherited pipes within its cleanup bound")
                        check(process.returncode == expected, name + ": truthful exit status")
                        check(any(item.get("role") == "engine" and item.get("display") for item in records), name + ": dummy engine starts on its display")
                        check(any(Path(item.get("executable", "")).name == "Xorg" for item in records), name + ": native Xorg process is directly observed")
                        check(not remaining, name + ": observed engine, Xorg and descendant PIDs are gone and reaped")
                        check(not continuing, name + ": no heartbeat advances after the launcher exits")
                        if inherited_ignore:
                            check(any(item.get("role") == "engine" and item.get("sigchld") == int(signal.SIG_DFL) for item in records),
                                  name + ": inherited ignored SIGCHLD is normalized before spawning")
                        if name not in ("exit-0", "exit-7", "ignored-sigchld-exit-7", "direct-timeout"):
                            leaf = next((item for item in records if item.get("role") == "leaf"), {})
                            check(bool(leaf) and leaf.get("session") == leaf.get("pid"), name + ": leaf actually starts in a private session")
                        if name == "nested-timeout":
                            check(any(item.get("role") == "branch" for item in records), name + ": intermediate detached branch exists")
                    finally:
                        stop_fixture_records(records)

                before = (sentinel_folder / "sentinel.heartbeat").read_bytes()
                time.sleep(.15)
                check(sentinel.poll() is None and (sentinel_folder / "sentinel.heartbeat").read_bytes() != before,
                      "Unrelated sibling using the same Python fixture remains running through every cleanup")
            finally:
                sentinel.terminate()
                sentinel.wait(timeout=3)

    receipt = {"schema": "xenovection.graphical-lifetime-contracts.v1", "checks": checks,
               "failures": failures, "skipped": skipped, "cases": cases,
               "launcher_sha256": hashlib.sha256(args.launcher.read_bytes()).hexdigest(),
               "graphical_application_run": False,
               "scope": "Real Xorg plus bounded dummy processes; process ownership and cleanup only, with no Godot or Vulkan workload"}
    if args.receipt:
        args.receipt.parent.mkdir(parents=True, exist_ok=True)
        args.receipt.write_text(json.dumps(receipt, indent=2) + "\n")
    print("GRAPHICAL_LIFETIME_CONTRACTS " + json.dumps(receipt), flush=True)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
