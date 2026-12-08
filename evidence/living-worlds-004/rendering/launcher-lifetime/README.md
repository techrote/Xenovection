# Graphical launcher owns its complete process lifetime

The Linux development launcher previously waited for its immediate `--engine`
process only. A wrapper could start a child in a private session, time out, and
leave that child running after `run_graphical.py` had exited. The retained native
memory monitors use that private-session pattern, so a process-group-only fix
would not cover their children.

The original bounded dummy reproducer started no Godot or Vulkan workload.
After a one-second wrapper timeout, the launcher exited 1, but its child's
heartbeat advanced from 18 to 24 during the following 300 milliseconds. The
probe explicitly stopped its own child afterward. The original receipt, log,
launcher and helper sources are retained here. This is a reproduced process
lifetime defect; it does not identify the cause of any earlier RSS growth or
unexplained SIGKILL.

## Correction and scope

Code commit `f9a319f939d6e8584a8374672735aa0d96512363` makes the launcher a Linux
child subreaper before it starts Xorg or the engine. It waits for its direct
children through their `Popen` objects, then terminates and reaps any adopted
descendants, including nested private sessions. Selection uses parentage from
`/proc/PID/stat`; there are no process-name searches or broad kill operations.
Only the launcher's own descendants can be adopted by this process.

Cleanup allows a short TERM grace, escalates to KILL if necessary, and fails
explicitly if its bounded wait cannot finish. Ordinary engine exit codes are
preserved. A timeout exits 124, handled SIGINT exits 130, and handled SIGTERM
exits 143. A wrapper that exits normally while leaving a child still has that
child cleaned up before the launcher returns.

This is a Linux development-tool change. It requires `/proc`, Linux child
subreaper support, and Xorg with its dummy driver; it does not change the
application, packaged owner launchers, or frozen Windows candidate. A supervisor
that itself receives SIGKILL cannot run cleanup. The Linux API's adoption and
wait semantics are documented in the
[primary manual](https://man7.org/linux/man-pages/man2/PR_SET_CHILD_SUBREAPER.2const.html).

## Observed results

The unchanged original wrapper and private-session child were rerun against the
corrected launcher. It exited 124, the heartbeat remained 18 across the same
300-millisecond observation, and the child PID was absent. The before and after
receipts preserve their actual launcher hashes; elapsed seconds are operational
observations, not a performance comparison.

The permanent regression exercises real Xorg plus bounded Python process trees:

```sh
python tests/test_graphical_lifetime.py --receipt build/graphical-lifetime/contracts.json
```

It passes **69/69** checks across ten cases: normal exits 0 and 7, a direct
timeout, detached and nested descendant timeouts, TERM-resistant direct and
descendant processes, successful wrapper exit with a lingering child, and
SIGINT/SIGTERM cancellation. Every case directly observes the Xorg executable
and the dummy engine. All observed child PIDs are gone and reaped afterward,
no heartbeat advances after return, and inherited output pipes close within
the test's outer bound. An unrelated sibling using the same Python fixture
continues running through every cleanup. The test has an explicit platform
skip when Linux or Xorg is unavailable; this retained run skipped nothing.

The first prototype refused to start because this environment omits the
optional `/proc/PID/task/PID/children` file. Its failed receipt and log are
retained. The correction reads the parent PID from the available process stat
files; kernel subreaper adoption remains the mechanism that owns orphans.

A separate short native smoke ran the existing frame-recorder graphical
contract against frozen application source `d8d3121ee43718cf8e37bf9fae913415b863872e`
through the new launcher. It exited 0 with **21/21** checks, native Forward+
Vulkan on llvmpipe, and direct 640 × 480 image readback at both render scales.
The two requested VSync settings were observed as 0 and 1. This proves the new
supervisor also launches and returns from a real native engine process; it is
not a fresh full-application or target-hardware performance qualification.

`context.json` records the exact source identities, commands, hashes and scope.
`sha256.json` binds the retained evidence files. Raw logs and receipts retain
their original bytes.
