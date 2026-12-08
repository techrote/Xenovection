# One deadline for owner process exit and output collection

The owner helper now requires both its process exit and stdout/stderr EOF before
the same deadline. A wrapper that exits zero while a descendant holds an output
pipe cannot make the helper wait indefinitely or report a complete measurement.
Available output is retained byte for byte, including a partial final line.

Use code commits `b7627c602c1b61678f35675f2e30d7725bcc5904` and
`6171534da37bdecfcb4db337a23da54b0520c532` together. The second restores the
original BOM-aware diagnostic decoding after the new bounded byte collection.
No application code or owner workload changes are included. The complete
`Get-OwnerProfileJobs` function is byte-identical to the frozen candidate;
`context.json` records its hash.

## Reproduced failure and correction

At frozen source `d8d3121ee43718cf8e37bf9fae913415b863872e`, a real zero-exit
Python wrapper started a bounded child that held stdout for five seconds.
`Invoke-OwnerProcess` was called with a one-second timeout. It returned after
5.065 seconds with `exit_code=0`, `timeout=false`, and `engine_error=false`.
The original helper waited for process exit first, then awaited both output
tasks without a deadline. This is a local PowerShell 7.5.2 reproducer, not an
observation of the actual Windows Godot console wrapper.

The unchanged dummy wrapper was rerun through the corrected deadline helper.
It returned with `timeout=true`, `process_exited=true`, and both output pipes
explicitly incomplete. The helper took 1.140 seconds; the standalone PowerShell
host, including startup and disposal, returned in 1.877 seconds. Its already
available stdout was retained. The probe script deliberately exits zero after
recording the result; the production suite rejects that incomplete result.
No descendant-cleanup claim is made. These elapsed values check the configured
deadline, not rendering performance.

An initial probe setup mistakenly named a nonexistent Python executable. That
setup error is retained separately and is not a product failure or part of the
five-second observation.

## Bounded collection and honest state

The helper polls asynchronous byte reads for both streams while observing the
process. A single stopwatch covers process exit and pipe drain, so the pipe
deadline is never restarted after the wrapper exits. Reads are consumed only
when their tasks have completed. The
[byte-array ReadAsync API](https://learn.microsoft.com/en-us/dotnet/api/system.io.stream.readasync?view=netframework-4.8.1)
is available in .NET Framework and returns the available bytes without requiring
a complete line or EOF. No background PowerShell callbacks or PowerShell 7-only
process APIs are used.

On failure, available bytes are collected during a short bounded cleanup phase
and saved as raw stdout/stderr files. If the immediate Windows process is still
alive, the helper may attempt its existing PID-specific tree termination, now
with bounded waits. An already-exited wrapper's PID is never reused for that
operation. Receipts distinguish process exit, each pipe's EOF, combined pipe
completion, stream errors, and whether tree termination was attempted.
`descendant_cleanup_verified` remains false: attempting a command or closing a
pipe does not establish that every descendant has exited.

The suite rejects an incomplete process or pipe result even if its exit code
is zero. The original five suites, presets, tiers, prewarm conditions and
600-frame requests remain unchanged.

## BOM regression caught during review

The first byte-collection implementation decoded bytes with the reader's
initial encoding directly. Independent review identified that this bypassed
the old reader's BOM detection. Four real children emitting `SCRIPT ERROR` as
UTF-16 LE/BE and UTF-32 LE/BE all reproduced the missed diagnostic: exit zero
and `engine_error=false`. Those adverse receipts and original bytes are retained
under the `bom-before` names.

The correction decodes each already-captured finite byte array through a
BOM-detecting StreamReader over MemoryStream, retaining the original default
encoding when no BOM is present. It cannot wait on a live pipe. All four
unchanged reproducers then reported `engine_error=true`, and the retained bytes
were unchanged. The final permanent suite also covers UTF-8 BOMs. Raw `.bin`
files are intentionally byte-exact diagnostic evidence.

## Qualification

The production helper and permanent contracts pass **71/71** on local
PowerShell 7.5.2, with no failures. The same script remains the actual stock
Windows PowerShell 5.1 gate:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/test_owner_profiles.ps1 -OutputDirectory OUTPUT
```

The new real-process cases cover a child holding only stdout, only stderr, or
both after a delayed wrapper exit. They return in 1.104–1.112 seconds for the
one-second deadline, preserve both unterminated output strings, and report
incomplete pipes without a tree-kill or cleanup claim. A 256 KiB payload on
each stream plus Unicode tails is retained exactly. A process that closes its
pipes but remains alive still times out. Existing normal-exit, exit-7, engine
error, timeout, quoting, receipt freshness and workload checks remain active.

Actual stock Windows 5.1 confirmation is **pending the next full Windows
campaign** at this checkpoint. The local .NET implementation is not substituted
for that gate. `contracts.json` and the raw log preserve all 71 outcomes;
`final-output-hashes.json` records actual output file lengths and hashes without
duplicating the large payloads in git. The parent evidence manifest binds these
retained files.
