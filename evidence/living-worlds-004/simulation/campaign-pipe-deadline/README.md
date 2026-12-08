# Campaign stage deadline: separate inherited-pipe limitation

A bounded read-only review of fourth candidate `f8716fdd3359ad7c4e848e69ff1cf3e06884cbe4` found that the Windows campaign's own `Invoke-Checked` function retains the older output-wait pattern. It waits for the direct process within `TimeoutSeconds`, then waits for stdout and stderr tasks without a remaining deadline. This is distinct from the corrected packaged owner-profile helper.

The probe parses the exact harness with the PowerShell AST and executes only its unchanged `Invoke-Checked` function. A Python wrapper starts a child that inherits both output pipes and exits immediately with code 0. The child writes a message, waits three seconds, writes a completion message and exits normally. The requested stage timeout is one second.

## Actual observation

On Linux PowerShell 7.5.2, the call returned after **3.1094974 seconds**, recorded **3.076 seconds** for the stage, and emitted **PASS**, `exit_code=0`, `timeout=false`. It did not throw. The complete raw output contains both child messages. The harness hash is `be8f0cebbbbeddc41488196fa7549728d917661f6c6f19b55283b1c25b11adc2`, matching the frozen source exactly.

This establishes a per-stage deadline/accounting limitation under inherited pipes. It does not establish that Godot has exhibited this condition, a native Windows failure, an invalid numerical result, or a failure of the ongoing campaign. The existing workflow-level timeout is a separate bound. The frozen candidate and production application are unchanged by this evidence-only review.

The fixture's child self-terminates after its three-second wait. No indefinite process, stress workload, numerical simulation or graphical engine is used. `probe.ps1` extracts the actual function rather than copying a simplified approximation. `result.json` and the stage log retain the original bytes; `context.json` records the exact source and invocation. The result is deliberately retained as an open tooling limitation, without a speculative patch or a claim that the earlier owner-helper correction covered the campaign harness too.

## Reproduction

```text
pwsh -NoProfile -File probe.ps1 -Source <frozen-checkout>/tools/windows_evaluator.ps1 -Fixture <absolute-path>/engine.py -Python <python3> -OutputDirectory <new-directory>
```

Use the frozen source shown above to reproduce the retained behavior. Later harness changes require their own source hash and outcome. `SHA256SUMS.json` binds the files in this directory.
