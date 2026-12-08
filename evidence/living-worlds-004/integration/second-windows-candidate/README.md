# Second Windows candidate — stopped at stock PowerShell contracts

[Run 47983212265](https://github.com/techrote/Xenovection/actions/runs/47983212265) tested source `287868fa40e9d316786301b00ba9c5feedf8b818`, tree `202e5a54a5e682e15517072ea42d20caa1668c96`. Runtime preparation and launcher-generation contracts passed. The next gate invoked `powershell.exe -NoProfile` and failed: all five complete fixture suites reached receipt hashing but could not resolve `Get-FileHash`. The test then aborted at its own hash call.

The raw Windows log, qualification receipt and every fixture status are retained byte-for-byte, including the fresh run identities and original error. `context.json` gives their hashes and the independently verified 32,794-byte artifact SHA-256. No application package was produced; the later source, extracted executable, graphical, soak and owner workload stages did not execute. This run remains **FAIL**, even after a correction is made.

The helper had passed 44 contracts under Linux PowerShell 7.5.2. That result did not establish the actual stock Windows environment. The new gate prevented an unverified compatibility claim from passing into a completed evaluator. The gate and its workloads are retained for the corrected candidate.
