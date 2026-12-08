# Performance receipt integrity and owner runner evidence

This checkpoint makes a failed profile visibly fail, records the presentation conditions actually observed by the engine, and gives every owner run a fresh evidence directory. It does not establish TITAN RTX performance or owner visual acceptance. Native observations below use Linux Vulkan 1.4.305 Forward+ on llvmpipe (LLVM 19.1.7, 256 bits), with four software-renderer threads.

## Changes and concrete findings

The earlier automated Main path printed `XENOVECTION_PROFILE_SAVED` and exited zero when the requested parent directory did not exist. The retained [prior log](prior-false-save-success.log) shows that false success marker. Root corrected Main's save-result handling separately; the ecology workspace already propagated the recorder's return code.

The recorder previously returned `OK` immediately after its buffered `store_string` call. It now writes to a unique sibling file, flushes and checks the stream, closes it, independently verifies the bytes, and renames the completed file to the destination. A failed replacement preserves the earlier complete receipt and removes its staging file. This is checked I/O behavior, not a claim about filesystem survival under power loss.

The [prior native presentation audit](prior-presentation-audit.json) directly changed 3D scale from 1 to 0.5 and VSync from disabled to enabled. Both earlier receipts reported the same output dimensions and omitted those settings. The retained probe records the source-file hashes it used.

The new recorder observes logical canvas coordinates, native window size, final viewport image dimensions, 3D scale, scaling/antialiasing modes and the engine's current VSync state. Its bounded history records setting changes inside the retained timing window. A change after the last sampled frame is also exposed. Image readback occurs when saving, outside the measured frame samples.

VSync is explicitly scoped to `DisplayServer.window_get_vsync_mode`; it cannot establish compositor or driver frame pacing. A development field that inferred the original `--disable-vsync` request from `OS.get_cmdline_args()` was removed in `0453a8e`: the engine consumes this switch, so its absence there cannot show that it was never requested. Owner status receipts retain the actual launch argument list instead.

All five owner entry points now use the packaged `Profile-Owner.ps1` through stock `powershell.exe`. They preserve the prior workloads and sample lengths, create unique `run-*` subdirectories, retain stdout/stderr/engine logs and receipts, and save a `status.json` even when a job fails. They validate process completion, JSON/build identity, workload, 600 measured samples and consistent presentation settings. A mismatched volume job stops the comparison while retaining partial evidence. The requested window resolution is distinguished from the observed image resolution.

## Checked contracts

| Witness | Result | Scope |
| --- | --- | --- |
| [Recorder headless](frame-recorder-headless.json) | 12/12 | Complete writes, replacement, missing parent, occupied destination, preservation, cleanup, bounded settings history, withheld native claims |
| [Recorder native](frame-recorder-native.json) | 21/21 | Direct API observations, actual image readback, stretch and changed scale/VSync |
| [Owner PowerShell contracts](owner-profile-contracts.json) | 44/44 | Freshness/failure/condition validation with synthetic receipts and real child-process I/O, quoting, errors, exits and timeout |
| Python packaging tests | 3/3 | Stable launch entry points, exact copied helper, CRLF wrappers and propagated exit codes |
| [Production Fog Skeleton receipt](native-volume-receipt.json) | Validator accepted 600 samples | Actual Main receipt, field tier 1, frozen 120 ticks, disabled volume |
| [Production ecology receipt](native-ecology-receipt.json) | Validator accepted 600 samples | Actual ecology caller, preset 1, wall-clock profile |

The native recorder witness uses a 640×480 window, a 320×240 logical canvas, and 3D scales 1 and 0.5. Both output images are 640×480, making the omitted-scale problem observable. The two production application probes request a 640×360 window and observe a **576×360 viewport image**, with the project's 1440×900 logical canvas preserving its aspect ratio. These production probes test receipt compatibility; their reduced resolution and the shared development host do not match the owner performance workload and are not used for speed comparisons.

The first native recorder test reported two failed dimension assertions because JSON parsing converts numeric arrays to floating-point variants while direct API dimensions were integer variants. Its [raw receipt](frame-recorder-initial-test-failure.json) is retained. The observed values agreed; the assertions were corrected to compare explicit pixel coordinates, then the native witness passed all 21 checks.

Recorder source/tests were committed as `bb1f306`; the explicit VSync-scope follow-up is `0453a8e`. Runner/generation/tests are `af1f3b3`. Production receipts identify their actual development runtime commits. These development witnesses precede root's independently extracted Windows qualification. PowerShell contracts here ran on **7.5.2/Linux**; stock **5.1/Windows remains a separate required qualification**, despite the helper intentionally using only 5.1-compatible APIs.

Reproduction commands from the repository root:

```text
godot --headless --path app --script ../tests/test_frame_recorder.gd -- --recorder-output=DIR
godot --path app --rendering-method forward_plus --rendering-driver vulkan --script ../tests/test_frame_recorder.gd -- --recorder-graphics --recorder-output=DIR
python tests/test_owner_profile_packaging.py
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/test_owner_profiles.ps1 -OutputDirectory DIR
```

The native command requires a working display and Vulkan device. Local runs used `tools/run_graphical.py` with the extracted Mesa ICD and library directory. Runner tests emit `owner-profile-contracts.json`; recorder tests emit `frame-recorder-contracts.json`. Both must have empty `failures` arrays. Fixture measurement values are expressly not throughput evidence.

## Unresolved native lifecycle finding

Two earlier scene-switch investigations did **not** finish their intended four cycles over all 45 scenes. They are retained under [lifecycle-partial](lifecycle-partial/), including the probes and process sampler. The first run was observed to end with signal 9 after two full cycles. The monitored rerun flushed **124 of 180 transitions** and **169 RSS samples over 168.2 seconds**, but produced neither a final completion receipt nor the monitor's normal exit marker. The latter run was interrupted during the development session; the retained output does not establish why it ended.

At the same final scene after cycles 0 and 1, the monitored run reports exactly 2,099 nodes, 6,980 objects, 70 resources, zero orphan nodes, and 50,500,944 rendering-server video proxy bytes. Engine static allocation changes from 171,681,503 to 171,684,807 bytes, a 3,304-byte increase. In contrast, Linux process RSS rises from 1,395,492 kB around 42 seconds to 1,758,336 kB at the final sample (approximately 1,362.8 to 1,717.1 MiB). Thus flat engine counters do **not** establish flat process memory.

No application or driver leak diagnosis, host OOM diagnosis, successful long-session qualification, or cleanup claim follows from these interrupted runs. They did not record a complete source manifest at launch and are not exact-head qualification. No speculative rendering change has been made in response.

## Completed bounded lifecycle witness

A separate [bounded investigation](lifecycle-bounded/lifecycle.json) ran **two complete 45-scene cycles**, explicitly freed Main, then rendered for another ten seconds. It finished all **90 transitions**, with **zero old-node/orphan/source failures**, **normal process exit 0**, and no engine errors. The process monitor retained [263 RSS samples](lifecycle-bounded/process-rss.jsonl) over 131.75 seconds and a [normal exit receipt](lifecycle-bounded/process-exit.json). Neither its 210-second deadline nor its 2,000,000 kB investigator RSS budget was reached.

The [before](lifecycle-bounded/source-before.json) and [after](lifecycle-bounded/source-after.json) manifests establish unchanged tracked runtime bytes at rendering-lane checkpoint `b6a4b71`. This runtime predates some cumulative-root UI and simulation work and is deliberately identified separately from the earlier interrupted root-checkout runs.

| Phase | Live nodes | Objects | Engine static bytes | Nearest process RSS, kB |
| --- | ---: | ---: | ---: | ---: |
| Before scene cycles | 1,839 | 6,182 | 154,664,743 | 855,748 |
| After first cycle | 1,863 | 6,313 | 165,051,492 | 1,373,216 |
| After second cycle | 1,863 | 6,313 | 165,054,908 | 1,630,752 |
| After Main.free(), initial | 1 | 1,569 | 96,850,840 | 1,630,384 |
| After ten seconds quiescent | 1 | 1,569 | 96,851,948 | 1,619,644 |

The external sample offsets, all under 0.24 seconds for these rows, are retained in the [aligned phase summary](lifecycle-bounded/phase-rss-summary.json). Linux `/proc` reports kB in KiB units. The peak sampled RSS is 1,631,376 kB, approximately **1,593.1 MiB**. Same-scene node/object/resource/video-proxy counts remain identical across cycles, and freeing Main releases its live nodes and about 68.2 MB of engine static allocations. Most process RSS remains after quiescence. These observations establish scene-node cleanup for this bounded run, but do not identify the retained allocations as an application leak, a driver leak or legitimate caching, nor explain the earlier signal-9 failure. A longer cumulative-head native session remains an unresolved qualification scope.

## Extended memory controls

The [extended investigation summary](lifecycle-controls/summary.json) retains three further processes with identical tracked application bytes at `b3242b7`. Runtime hashes were checked again after every process. None changes a production cache or allocator policy.

| Workload | Observed completion | Peak sampled RSS, kB |
| --- | --- | ---: |
| Four intended cycles over all 45 scenes | **Stopped after 95 of 180 transitions** by the explicit investigator memory budget | 2,036,324 |
| Eight Scientific/Stress pairs, headless | All eight completed; normal exit | 447,112 |
| Eight Scientific/Stress pairs, native Vulkan | All eight completed; normal exit | 1,938,288 |

The extended all-scene attempt reached its configured 2,000,000 kB monitoring budget while entering Stress in the third cycle. The monitor then sent SIGTERM, and the [exit receipt](lifecycle-controls/four-cycle-attempt/process-exit.json) explicitly records exit `-15` and `investigator_rss_budget_2000000_kB`. Sampling every half-second allows some overshoot. This attempt has no final lifecycle receipt and is **not a completion or plateau result**; unlike the earlier unexplained termination, its immediate termination reason is known.

Per-scene alignment identifies Stress as the largest repeated within-transition RSS increase in both full-scene investigations. Completed first visits show increases of 196,632–213,472 kB; second visits show 230,636–340,496 kB. These intervals include source reconstruction and four witnessed rendered frames, and sampling can miss shorter peaks. Stress regenerates a 46,080-edge synthetic source, so native rendering cannot be blamed merely from the scene name.

The focused controls therefore reconstruct Scientific and Stress eight times each. Headless RSS settles around 440,000–447,000 kB after initial allocation. Native RSS has a large initial increase, then much smaller changes: it is 1,887,124 kB at the second completed Stress visit and 1,930,760 kB at the eighth. Native engine static allocations at Stress stay around 307 MB, while process RSS remains much higher and barely falls when Main is freed. Repeating this pair alone does not reproduce the full-sweep sequence of several-hundred-MB increases per visit. These controls narrow the symptom, but do not identify the retained allocations or prove a bounded plateau for the full application.

![Independent RSS observations for complete and budget-stopped scene sweeps and focused reconstruction controls](lifecycle-controls/memory-observations.png)

The [plot generator](lifecycle-controls/plot_memory.py) reads only the retained observations. Native runs request an 800×600 window and use llvmpipe Forward+; the headless comparison has no graphical-device qualification. Different process runs and workloads are shown explicitly, with no throughput or hardware-performance comparison.

## Independent checked-writer review

Review of parent commit `1cb0113` reproduced a valid-path regression in the initial shared writer: the native file API accepted a **255-byte filename**, but appending the staging suffix made that component too long, so verified replacement returned `ERR_FILE_CANT_OPEN`. The previous bytes survived, but a valid destination could no longer be updated. The [adverse probe and log](verified-writer-review/before.log), exact reviewed writer, and review metadata are retained.

Parent correction `aac14a2` stages under a short unique sibling basename instead. The same independent probe then returns `OK` and reads the complete replacement bytes; see the [corrected log](verified-writer-review/after.log). Parent's ordinary export tests exercise the long component only when the native filesystem accepts it directly. No serialization or current-caller ownership regression was found in the rest of this review. Fault injection and source/sample exactness gates remain independently recorded by root.
