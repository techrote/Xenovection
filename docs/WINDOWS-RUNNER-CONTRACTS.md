# Windows campaign process contracts

The campaign's `Invoke-Checked` launcher gives direct-process exit and both stdout/stderr EOFs one deadline. A zero-exit wrapper whose child retains a pipe cannot become a passing stage when that pipe eventually closes. Timeout remains set after cleanup. Available bytes are retained in separate raw stream logs, alongside the established combined UTF-8 stage log and explicit process/EOF/termination fields.

The collector and BOM decoder are reused through `packaging/Profile-Owner.ps1 -FunctionsOnly`; loading those functions starts no owner workload. The harness keeps its PowerShell 7 `ProcessStartInfo.ArgumentList` and clears `PSModulePath` only for a stock Windows PowerShell child. A still-live process can be terminated with a bounded wait. An exited wrapper's PID is never used for a later tree-kill request, and descendant cleanup is not claimed as verified.

## Focused checks

`tests/test_windows_evaluator_process.ps1` extracts the actual production launcher with the PowerShell AST and exercises bounded real Python children: successful and nonzero exits, exact arguments, concurrent large output, held stdout/stderr, early pipe closure, separate engine diagnostics, and BOM-marked UTF-8/16/32 failures. Expected negative diagnostics remain in their raw logs; they do not contaminate the successful outer contract's stdout. The existing `tests/test_windows_powershell_environment.ps1` independently checks selective environment inheritance and, on Windows, the actual stock PowerShell 5.1 child.

```powershell
pwsh -NoProfile -File tests/test_windows_evaluator_process.ps1 -OutputDirectory build/runner-process
pwsh -NoProfile -File tests/test_windows_powershell_environment.ps1 -OutputDirectory build/runner-environment
```

Full future Windows campaigns require at least 56 process checks and the existing 11 native environment checks. A separate ten-minute `runner-contracts` job runs only for a push on `renaissance/living-worlds-004` whose commit message contains `[runner-contracts]`. It uses checkout and Python setup, then runs these two focused suites under PowerShell 7. It performs no engine download, package export, Godot execution or application soak. Only its source-bound receipts and logs are uploaded. Ordinary documentation checkpoints do not opt into that job; existing full-campaign/PR rules retain their separate scope.

Linux results prove the observed local process and environment behavior only. Native Windows receipts must identify the exact source/tree, application tree and helper hash, all 56 process checks and the real 11-check stock-shell result. Passing this tooling job does not qualify an application, device audio, graphics, numerical simulation or owner hardware. A source-only runner follow-up can therefore be reviewed independently of an earlier frozen application campaign.

## Hosted audio selection

The full campaign's extracted owner profile explicitly passes `-DummyAudio` to
the packaged helper. This selects Godot's native dummy audio driver before the
user-argument separator and records the request and exact launch arguments.
Hosted Windows previously emitted WASAPI initialization errors before falling
back to that driver. Those errors remain fatal; they are not filtered out.
Ordinary owner `.cmd` launchers omit the switch and retain their host-selected
audio backend. The short runner-contracts job executes no Godot or audio device.
