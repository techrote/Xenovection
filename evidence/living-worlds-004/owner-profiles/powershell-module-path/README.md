# Stock PowerShell module-path boundary

The second Windows candidate `287868fa40e9d316786301b00ba9c5feedf8b818` failed its
stock PowerShell 5.1 owner-profile contract stage. Every valid fixture reached the
receipt-hashing step, then reported that `Get-FileHash` was unavailable. The test
also stopped when it attempted that command to compare the preceding receipt.
The [original Windows logs and statuses](../../integration/second-windows-candidate/README.md)
remain failed evidence. No native owner-profile workload ran in that campaign.

The evaluator used `.NET ProcessStartInfo` from its PowerShell 7 parent, inheriting
the parent's module paths. [Microsoft's module-path documentation](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psmodulepath?view=powershell-7.4)
explains that inherited PowerShell 7 module directories can make stock 5.1 resolve
`Microsoft.PowerShell.Utility` to an incompatible version, breaking automatic
loading of commands such as `Get-FileHash`. Its recommended process-boundary
remedy removes `PSModulePath` from the child environment so stock PowerShell
constructs its own defaults. The
[PowerShell source](https://github.com/PowerShell/PowerShell/blob/v7.5.2/src/System.Management.Automation/engine/NativeCommandProcessor.cs)
performs a Windows-specific module-path adjustment in its native-command path;
the evaluator's direct `.NET` launch bypassed that path. The failed artifact did
not record its actual module-path string, so those implementation facts and the
matching native failure establish the diagnosis; the next Windows regression
will directly observe the corrected path and command availability.

## Corrections

Root commit `6732679` removes only `PSModulePath` from `ProcessStartInfo.Environment`
when the launched executable basename is `powershell.exe`. It does not replace
the complete environment or alter the parent process. Vulkan selection, PATH,
renderer threads and all other inherited conditions remain available.

Commit `2d9b935` also places `set "PSModulePath="` inside the existing `setlocal`
of every generated owner CMD launcher. This handles an owner starting the CMD
from a PowerShell 7 session: the intermediate CMD would otherwise forward its
inherited paths to stock PowerShell. Follow-up `f0f617b` makes the Windows test
inject exactly one case-insensitive environment entry instead of potentially
creating differently cased duplicates in a Python dictionary.

The owner helper itself, receipt hash requirement, workload arguments, frame
counts and stock 5.1 requirement remain unchanged. Replacing the hash command or
weakening receipt validation was unnecessary.

## Observed regressions

The new `test_windows_powershell_environment.ps1` extracts `Invoke-Checked` with
the PowerShell AST, then executes that exact function with real child processes.
It does not infer behavior from a source-string match. The corrected function
passes **11/11** local checks. Running the same contract against the exact second
candidate's function yields the expected **one failed removal assertion**, with
all other checks completing; the [adverse receipt](prior-launcher-adverse.json)
and log remain beside the [corrected result](current-launcher.json).

This host is Linux, so its executable named `powershell.exe` is explicitly a
small environment observer, **not Windows PowerShell**. Its receipt records
`native_windows_powershell: false`. It proves that the actual evaluator function
selectively removes the variable, preserves unrelated conditions, leaves other
executables' environments intact and does not mutate its parent. It cannot
qualify native 5.1 behavior.

On Windows, the same test executes the real `powershell.exe`, requires version 5.1,
checks that the inherited PowerShell 7/marker paths are absent and computes the
known SHA-256 of `abc` with stock `Get-FileHash`. The qualification harness must
require `native_windows_powershell: true` before treating that path as confirmed.

The Python packaging test has an additional Windows-only control. It writes the
actual generated CMD into a disposable directory containing spaces, supplies a
small observer at the helper path, deliberately injects PowerShell 7's module
directory, and invokes the CMD with a real `cmd.exe`. It requires stock 5.1,
working SHA-256, preserved unrelated session state and an unchanged parent
environment. The generated CMD itself is not mocked. Linux observes **three
portable tests passing and one explicitly skipped Windows test**.

The complete existing owner-profile contracts still pass **44/44** under local
PowerShell 7.5.2. Those results are a regression check, not a substitute for the
native stock 5.1 gate that caught the defect.

```text
pwsh -NoProfile -File tests/test_windows_powershell_environment.ps1 -OutputDirectory DIR
python tests/test_owner_profile_packaging.py
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/test_owner_profiles.ps1 -OutputDirectory DIR
```

The new environment receipt is `powershell-environment-contracts.json`, with
`checks: 11`, empty failures, exact launcher-source hash and separate stock-shell
and ordinary-child observations. The Windows campaign retains the genuine
failure and runs these controls before proceeding to the unchanged owner suite.
