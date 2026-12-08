# Repeatable qualification-wiring contracts

This tooling was prepared on a separate branch from the running third Windows candidate, `d8d3121ee43718cf8e37bf9fae913415b863872e`. It changes no application or numerical code.

`a4431c3` adds the standard-library contributor checker, eight regression cases and usage/scope documentation. `0052580` adds two early checked Windows stages, retaining their ordinary logs and `qualification-wiring.json` before runtime preparation. The same source relationships pass both before and after that CI hook.

| Receipt | Observation |
| --- | --- |
| `current.json` | Frozen candidate declarations pass: 43 ordinary source and extracted contracts, 44 preflight entries, 64 actual extracted dispatches and bootstrap entries, 72 staged GDScript sources, 46 required custody identities. |
| `context.json` | Actual copied-source mutations remove the new PNG custody entry or its extracted dispatch. Each fails with the intended specific diagnostic. Source tree and exact tool/input hashes are retained. |
| `tests.log`, `ci-tests.log` | All eight test cases pass. They cover the unchanged source, those two omissions, a missing external-driver bootstrap identity, missing relative helper, staging collision, removed preflight entry and unsupported dynamic dispatch. |
| `with-ci.json`, `ci-check.log` | The same relationships pass after wiring the early CI stages. |
| `ci-parse.log` | The modified harness parses through the real PowerShell AST parser on this Linux host. This is a syntax result, not native Windows execution. |

The checker derives the actual staged scripts and preflight inputs from Python AST, then compares dispatch, allowlist and independent custody sets. It preserves separate fixed-tape, renderer-local and helper scopes. Eighteen inherited core/UI identities retain their previous narrower custody scope through an explicit finite exception set; renderer-local scripts are recognized from the packager's actual source paths. New dispatched identities are not silently exempted.

The first attempt to invoke `pwsh` through PATH returned command-not-found; the successful AST parse used the already installed `/tmp/xeno-owner-tools/pwsh` directly. That setup correction did not change the source or the checker. The two new CI stages still require their own Windows execution after integration. These receipts establish static consistency and real mutation rejection, not package execution, graphics, owner performance or physical-device acceptance.
