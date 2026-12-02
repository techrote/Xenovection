# Interrupted native GUI qualification

**Neither archived attempt is a complete GUI PASS.** The current probe contains 98 checks for actual native pointer/keyboard authoring, multi-sample stroke undo/redo, macros, freeze/isolate, tier changes, pause/step/reset, authored recall, navigation and source preservation. Windows qualification must establish the complete result.

| Attempt | Start path | Last observed progress | Outcome | Highest sampled process high-water reading |
|---|---|---|---|---:|
| `failed-startup-dcb89dea` | Default legacy Hybrid | No application-ready marker; no GUI checks executed | External SIGKILL; runner exit 247 | 443784 KiB |
| `failed-owner-start-5af99dfe` | Explicit `--preset=phenomena.vortex_lattice`, matching the new owner launcher | Application ready; five checks passed; native gallery popup opened before switching to Pressure Garden | External SIGKILL; runner exit 247 | 801392 KiB |

## Evidence distinction

The second launch was a different startup path, not a source revision experiment. Commit `5af99dfea20927fa0345d5fb43c3f3283533a97d` is an evidence-only successor of `dcb89dea4db486947c83a2e6c4e30f909f33c3a9`; their `app` Git trees are identical. The second run also verifies unchanged app/test file hashes from start to interruption. Each attempt has its own raw log, memory trace, full source hashes and machine-readable receipt with the exact command.

Both runs used native Vulkan Forward+ with llvmpipe, Dummy audio and `LP_NUM_THREADS=4`. `--fixed-fps 60` stabilized simulation deltas for the input witness; neither run is a frame-time performance measurement. No failed assertion or Godot shader/script error preceded these interruptions. No completion receipt or final GUI screenshot was produced, and partial checks are not counted as full qualification.

The half-second sampler records process memory and host-wide available memory. Short-lived allocations between samples may be absent. The external kill cause is not established; these observations do not prove an application memory leak or a failure on owner hardware. These are infrastructure interruptions retained separately from the successful standalone field rendering evidence.

## Files

- [Default-start receipt](failed-startup-dcb89dea-receipt.json), [log](failed-startup-dcb89dea.log), [memory](failed-startup-dcb89dea-memory.jsonl), [source hashes](failed-startup-dcb89dea-source.json).
- [Owner-start receipt](failed-owner-start-5af99dfe-receipt.json), [log](failed-owner-start-5af99dfe.log), [memory](failed-owner-start-5af99dfe-memory.jsonl), [source hashes](failed-owner-start-5af99dfe-source.json).

Cloud software rendering and injected native application input do not establish physical TITAN RTX performance, monitor appearance, owner aesthetics or interaction feel.
