#!/usr/bin/env python3
"""Run a real X11 Godot render with an isolated software-display lifetime.

Xorg and Godot are children of this one process, also suitable for environments
with separate network namespaces per command. Linux subreaper supervision also
cleans up wrapper-launched children in private sessions before returning. This
requires Linux /proc and Xorg's dummy driver. This is graphical execution, not
Godot's dummy --headless driver. Mesa software timings are not target-GPU claims.
"""
from __future__ import annotations
import argparse
import ctypes
import os
from pathlib import Path
import random
import signal
import socket
import subprocess
import sys
import tempfile
import time


class LaunchCancelled(Exception):
    def __init__(self, signum: int) -> None:
        self.signum = signum


def _cancel(signum: int, _frame: object) -> None:
    raise LaunchCancelled(signum)


def _enable_subreaper() -> None:
    """Keep orphaned descendants ours even if a wrapper starts a new session."""
    if sys.platform != "linux" or not Path("/proc/self/stat").is_file():
        raise RuntimeError("Graphical launcher requires Linux /proc child supervision")
    libc = ctypes.CDLL(None, use_errno=True)
    libc.prctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong]
    libc.prctl.restype = ctypes.c_int
    # PR_SET_CHILD_SUBREAPER: only descendants of this process are adopted.
    if libc.prctl(36, 1, 0, 0, 0) != 0:
        error = ctypes.get_errno()
        raise OSError(error, "Cannot supervise graphical descendants: " + os.strerror(error))


def _stop_direct_child(child: subprocess.Popen | None) -> None:
    """Let Popen collect its own status before reaping any adopted children."""
    if child is None or child.poll() is not None:
        return
    child.terminate()
    try:
        child.wait(timeout=1)
    except subprocess.TimeoutExpired:
        child.kill()
        child.wait(timeout=2)


def _children() -> list[int]:
    # /proc/PID/task/PID/children is optional in some Linux environments. PPID
    # from proc stat is available there too, and still selects our children only.
    children = []
    for path in Path("/proc").iterdir():
        if not path.name.isdecimal():
            continue
        try:
            fields = (path / "stat").read_text().rsplit(")", 1)[1].split()
            if int(fields[1]) == os.getpid():
                children.append(int(path.name))
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            pass
    return children


def _reap_descendants() -> int:
    """Terminate and reap only our remaining children, including new orphans.

    Direct Popen children have already been waited for. Child PIDs cannot be
    recycled before our waitpid, so these signals cannot hit an unrelated PID.
    A private-session grandchild becomes visible here after its parent exits.
    """
    started = time.monotonic()
    signalled: set[int] = set()
    reaped = 0
    while True:
        while True:
            try:
                pid, _status = os.waitpid(-1, os.WNOHANG)
            except ChildProcessError:
                return reaped
            if pid == 0:
                break
            reaped += 1
        elapsed = time.monotonic() - started
        if elapsed >= 4:
            raise RuntimeError("Graphical descendant cleanup exceeded its four-second limit")
        signum = signal.SIGTERM if elapsed < 1 else signal.SIGKILL
        for pid in _children():
            if signum == signal.SIGTERM and pid in signalled:
                continue
            try:
                os.kill(pid, signum)
                signalled.add(pid)
            except ProcessLookupError:
                pass
        time.sleep(.02)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", default="godot")
    parser.add_argument("--icd", type=Path)
    parser.add_argument("--library-path", type=Path)
    parser.add_argument("--timeout", type=int, default=600)
    parser.add_argument("--log", type=Path)
    parser.add_argument("args", nargs=argparse.REMAINDER)
    options = parser.parse_args()
    arguments = options.args[1:] if options.args[:1] == ["--"] else options.args
    if options.timeout <= 0:
        parser.error("--timeout must be positive")
    try:
        _enable_subreaper()
    except (OSError, RuntimeError) as error:
        print(str(error), file=sys.stderr)
        return 1
    # An ignored SIGCHLD survives exec and lets the kernel discard child exit
    # statuses. Keep every direct/adopted child waitable until cleanup ends.
    previous_sigchld = signal.signal(signal.SIGCHLD, signal.SIG_DFL)
    previous_handlers = {signum: signal.signal(signum, _cancel) for signum in (signal.SIGINT, signal.SIGTERM)}
    with tempfile.TemporaryDirectory(prefix="xenovection-display-") as temp:
        folder = Path(temp)
        config = folder / "xorg.conf"
        config.write_text('''Section "ServerFlags"
 Option "AutoAddDevices" "false"
 Option "AutoEnableDevices" "false"
 Option "DontVTSwitch" "true"
EndSection
Section "Device"
 Identifier "Dummy"
 Driver "dummy"
 VideoRam 256000
EndSection
Section "Monitor"
 Identifier "Monitor"
 HorizSync 5.0-1000.0
 VertRefresh 5.0-200.0
EndSection
Section "Screen"
 Identifier "Screen"
 Device "Dummy"
 Monitor "Monitor"
 DefaultDepth 24
 SubSection "Display"
  Depth 24
  Virtual 2048 1536
 EndSubSection
EndSection
''')
        display = random.randrange(210, 480)
        xlog = options.log or folder / "xorg.log"
        xlog.parent.mkdir(parents=True, exist_ok=True)
        server = None
        engine = None
        result = 1
        try:
            server = subprocess.Popen(["Xorg", f":{display}", "-config", str(config),
                                       "-noreset", "-nolisten", "local", "-nolisten", "unix",
                                       "-listen", "tcp", "-ac", "-logfile", str(xlog)],
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                      start_new_session=True)
            for _ in range(100):
                if server.poll() is not None:
                    raise RuntimeError(f"Xorg exited {server.returncode}: {xlog.read_text()[-5000:]}")
                try:
                    with socket.create_connection(("127.0.0.1", 6000 + display), timeout=.1):
                        break
                except OSError:
                    time.sleep(.1)
            else:
                raise RuntimeError("Xorg did not open its local display")
            environment = os.environ.copy()
            environment["DISPLAY"] = f"127.0.0.1:{display}"
            environment["LIBGL_ALWAYS_SOFTWARE"] = "1"
            environment["LP_NUM_THREADS"] = "4"
            if options.icd:
                environment["VK_ICD_FILENAMES"] = str(options.icd.resolve())
            if options.library_path:
                environment["LD_LIBRARY_PATH"] = str(options.library_path.resolve()) + os.pathsep + environment.get("LD_LIBRARY_PATH", "")
            engine = subprocess.Popen([options.engine, *arguments], env=environment, start_new_session=True)
            try:
                result = engine.wait(timeout=options.timeout)
                if result < 0:
                    result = 128 - result
            except subprocess.TimeoutExpired:
                print(f"Graphical engine exceeded its {options.timeout}-second timeout", file=sys.stderr)
                result = 124
        except LaunchCancelled as error:
            print(f"Graphical launch cancelled by signal {error.signum}", file=sys.stderr)
            result = 128 + error.signum
        except (OSError, RuntimeError) as error:
            print(str(error), file=sys.stderr)
            result = 1
        finally:
            # Finish bounded cleanup if a second cancellation arrives.
            for signum in previous_handlers:
                signal.signal(signum, signal.SIG_IGN)
            cleanup_errors = []
            for child in (engine, server):
                try:
                    _stop_direct_child(child)
                except (OSError, subprocess.TimeoutExpired) as error:
                    cleanup_errors.append(str(error))
            try:
                reaped = _reap_descendants()
                if reaped:
                    print(f"Cleaned up {reaped} remaining graphical descendant(s)", file=sys.stderr)
            except (OSError, RuntimeError) as error:
                cleanup_errors.append(str(error))
            # Restore separately: cancellation signals are ignored during
            # cleanup, but SIGCHLD must stay default until every wait is done.
            signal.signal(signal.SIGCHLD, previous_sigchld)
            for signum, handler in previous_handlers.items():
                signal.signal(signum, handler)
            if cleanup_errors:
                print("Graphical cleanup failed: " + "; ".join(cleanup_errors), file=sys.stderr)
                result = 1
        return result


if __name__ == "__main__":
    raise SystemExit(main())
