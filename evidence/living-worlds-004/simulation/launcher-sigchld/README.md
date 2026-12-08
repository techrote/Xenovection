# Preserve child exit status under inherited SIGCHLD ignore

An independent review of the Linux graphical launcher reproduced a false-success result when its parent had ignored `SIGCHLD`. A real isolated Xorg process and a Python engine fixture that exited 7 returned 7 normally, but the same command returned 0 when the launcher inherited `SIGCHLD=SIG_IGN`. `initial-review.json` retains both observations against `f9a319f939d6e8584a8374672735aa0d96512363`. No Godot process or rendering workload ran in that probe.

Ignoring this signal survives `exec` and allows child statuses to be discarded. That invalidates both truthful exit reporting and the assumption that an owned, unreaped child PID remains available until cleanup. The correction restores `SIGCHLD` to its default before launching any child, leaves it default throughout all direct and adopted-child waits, and restores the previous disposition separately after cleanup. SIGINT/SIGTERM cancellation handling keeps its existing behavior.

The narrow code and regression change is commit `a86868519c975d0b34ada8344f21fe6bbd6fc263`, integrated by the parent as `6995102`. The application and numerical model are unchanged.

## Retained results

| Run | Result | Meaning |
| --- | --- | --- |
| New regression against exact pre-fix launcher from `2c4a35e` | 74/76 | The inherited-ignore case reports 0 instead of 7 and the child observes the ignored disposition. The original 69 checks still pass. |
| First corrected run | 69/76 | The new inherited-ignore case passes. Two other cases fail before their engines launch because their Xorg log files are missing. All seven resulting assertions and their raw diagnostics remain retained. |
| One corrected repeat | 76/76 | All eleven cases pass, including exact exit 7 under inherited ignore, child signal normalization, bounded cleanup, private sessions, cancellation, and an unaffected unrelated sibling. |

The two startup failures occurred in `direct-timeout` and `resistant-engine-timeout`. Both returned 1 before an engine or Xorg identity could be observed. Their stderr reports missing temporary `xorg.log` files. This evidence does not identify the cause, and no display-selection change was made. The successful repeat does not turn that earlier run into a pass.

In the successful run every observed engine, Xorg and descendant PID is gone and reaped after the launcher returns, no heartbeat advances afterward, and the unrelated sibling remains active. The scope is real Xorg with bounded Python process fixtures. These are process-lifetime checks, not a Godot, Vulkan, numerical, Windows, throughput or long-session qualification.

## Reproduction and custody

From the repository root on Linux with Xorg and its dummy driver installed:

```sh
python3 tests/test_graphical_lifetime.py --receipt build/graphical-sigchld/after.json
python3 tests/test_graphical_lifetime.py --launcher evidence/living-worlds-004/simulation/launcher-sigchld/before-run_graphical.py --receipt build/graphical-sigchld/before.json
```

The second command intentionally fails the two inherited-signal assertions. The test has an explicit platform skip; none of the retained runs skipped a check. It changes the signal disposition only in the one launcher child through `preexec_fn`; the runner and unrelated sentinel remain unchanged.

`context.json` records exact source identities, launcher/test hashes, the result of each run and reproducible commands. Raw receipt and log bytes are retained without editing. `sha256.json` binds every evidence file except the manifest itself. The fixed launcher hash in the receipts matches the committed code. The old launcher is retained to make the adverse case directly reproducible.
