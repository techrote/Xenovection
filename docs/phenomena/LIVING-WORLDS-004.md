# LIVING-WORLDS-RENAISSANCE-004

Draft/HOLD development successor of `renaissance/living-worlds-003` at `2797cd50aedac390d70367c62e477795d587cc51`. Accepted main and the existing donor branches are unchanged. This increment keeps all 45 scene identities, 32 indexed patches, the original source instrument and the immutable historical specimen.

## Explore and inspect

**B** opens a catalogue of all scenes. Search matches titles, descriptions, stable identities and capability tags; category and favourites filters can be combined. Selecting a row only previews its description. Enter, double-click or Open starts the selected composition. Favourites are stored by stable identity, so catalogue ordering cannot silently redirect them. Escape closes the overlay. The catalogue and **F1** controls guide are also reachable from clean view and the planar ecology workspace.

The header now clips long descriptions and the scene picker to keep its controls reachable at the supported minimum window size. The catalogue uses an opaque themed overlay, a keyboard-first search field and a safe empty-result state. Native input tests cover actual typing, pointer selection, persistence, Escape, clean view and the minimum width.

In **F8**, Habitat view selects Material, Resource, Signal, Deposits or Scars. The latter four display the actual normalized living fields on the existing surface. They do not create another rendering pass, texture or simulation. Resource edits affect the Resource view; scars appear at the actual authored cut. Returning to Material restores the original material image. The display selection is session-local and resets when a scene is reconstructed.

`Launch-Living-Worlds.cmd` opens Luminous Estuary · Succession. Existing launchers and original scenes remain available.

## Preserve and reconstruct numerical history

All 20 phenomenon scenes now support the numerical timeline, including those without the optional audio profile. Record/reset reconstructs authored initial conditions, then records actual effective macros, domain deltas, enable/freeze/reverse flags and accepted gesture samples in order. Stop seals the take. Named export and import use file dialogs, bounded validation and an atomic file replacement with a previous-file backup.

The v2 file binds the canonical recipe, numerical model version and pinned engine identity. Its readable decimal inputs are accompanied by a bounded, fixed-order little-endian binary64 sidecar. This is necessary because the pinned engine's decimal JSON round trip can change a numerical input by one bit. The decoder validates both forms, exact scalar count, finite values and bounds before live mutation. It accepts no executable paths, arbitrary recipes or serialized engine Objects. Earlier v1 evidence exports are not elapsed-state imports.

Replay processes bounded batches under a per-frame CPU budget, including the initial authored stroke samples. The former synchronous setup for 2,048 samples caused a multi-second stall before ordinary event playback began. Initial reconstruction is now cancellable and reports its progress. World-mutating controls are held until reconstruction finishes or is cancelled; refused edits restore the actual slider, XY and clock values. Completion compares three signatures covering field, living and optical state, fractional clock remainders, effective numerical configuration and observation caches. The result is held paused and the UI refreshes immediately. Cancellation retains a partial state and labels it as such. A digest mismatch is displayed as unverified reconstruction.

The format is limited to 20,000 events and 16 MiB. Truncation cannot be presented as successful replay. Numerical history is distinct from F5/F6 composition recall: F5/F6 restores authored initial conditions, while a compatible timeline reconstructs elapsed recorded evolution. Camera movement, modulation graph history and device PCM output are outside the tape. Matching engine/model metadata permits reconstruction; the final signatures establish whether the numerical result actually matches on the current build and platform.

File parsing and full validation now run in a single bounded background job using copied plain data. The main thread keeps drawing and accepts Cancel import; cancellation retains the previous world, tape and pause state. Shared clocks and world-changing controls stay held while validation owns the request. Only a completed, still-current result can select and configure its canonical scene on the main thread. A cancelled worker finishes its current bounded validation before another import starts, and application shutdown joins it. The scene setup itself remains synchronous. In the native maximum-file witness, the former production callback blocked for 7.29 seconds; the new request returned in about 1.4 milliseconds while visible frames continued during validation. These are development observations on the shared host, not a responsiveness guarantee for every machine.

Retained-take Replay now uses the same managed validation job before resetting numerical domains. Cancel check preserves the live world, camera, graph, original tape and transport state. A bounded private copy is still made synchronously: the native maximum-envelope witness observed about 300 milliseconds for that copy. Completion replaces the reconstruction prompt with an explicit verified or unmatched result. Resuming, stepping or intervening clears the current-world verification label while retaining the original recorded take. The older Life controls and spatial Plant route now obey the same numerical ownership guard as the main controls. Inspection and camera movement remain available.

Record/reset still reconstructs authored initial conditions synchronously. The restore now defers living texture and instance publication until the final state, reducing a maximum 2,048-sample witness from 2,049 uploads to two. Full numerical continuation, texture bytes and active instance buffers match. The observed reset fell from about 5.305 to 1.325 seconds on this host, so large histories still have a visible synchronous cost.

See [TIMELINES.md](TIMELINES.md) for the format and controls. Native tests use real recording, drawing, file dialogs, replay, cancellation and different-scene import. The random binary64 matrix covers all 20 scene types and continued evolution after replay.

## Numerical and rendering corrections

The original `ecology/world.gd` remains byte-for-byte unchanged. A scene-owned adapter caches static source footprints and ordered neighborhood offsets. Neighbor traversal retains the original bucket order and 32-candidate cap, including dense coincident organisms and boundary positions. Conservative transport reuses cached face topology and scratch storage while retaining the original arithmetic order. Exact reference comparisons cover scalar arrays, transport ledgers and donor world states.

Recycling accounting now records the resource increment actually written to Float32 storage. Saturation loss and signed/absolute writeback rounding are separate. The physical resource/deposit update is unchanged; the corrected ledger no longer silently loses its rounding term. This remains an open ecological system: conservative transport, sources/sinks, diffusion, uptake, germination and deposit recycling have distinct accounting scopes.

Coherent analytical field centers are cached on the CPU without changing sampled pressure or velocity. The optical film and volume now map their 24×24 endpoint-node textures consistently with the CPU finite history grid. The previous cell-center interpretation introduced a coordinate bias. Native readback witnesses compare the corrected GPU sampling with the CPU nodal interpolation, including boundaries and out-of-bounds clamping. Existing depth clipping, coupling-off and camera-return checks remain.

The transparent stack now follows a governed artistic order: atmosphere, persistent terrain, pressure surface, standalone optical films, living canopies, field filaments and living filaments. Equal bounds and equal priority previously allowed visibility changes to reverse the surface/filament order. Shared-material instances retain their shared objects and receive deterministic tie breakers. Native visibility and camera round trips now recover the same pixels, while opaque foreground geometry still occludes the entire stack. This is an artistic compositing convention, not physically sorted multi-hit transparency. An explicit adverse surface-on-top control demonstrates the fine-detail obscuration being prevented.

The eight latest profiles receive a restrained opacity feather over the outer 3.5% of the terrain domain. The interior image and all four literal diagnostic views remain unchanged. Numerical boundary conditions, deposited material and extinction behaviour are untouched. Inherited recipes retain zero feather.

Hidden living domains continue their numerical evolution and causal observations while deferring texture and instance publication. Reveal flushes the latest complete state once, including a reveal between ordinary publication boundaries. Default visible cadence is retained. Both a standalone landscape witness and actual runtime isolation checks compare full continuation, texture bytes and active instance buffers.

Audio remains opt-in for the eight living-world profiles. The application already muted playback for paused, stopped and reversed displacement clocks. Runtime gating now also avoids unnecessary PCM generation and stale queued samples when that numerical domain cannot advance. The generator reads the required counters directly rather than constructing a full world metrics dictionary for each block. Sound does not write ecological state.

Saved-scene clock validation and recall now use the same ±1,000,000,000 time bound as live clock advancement. Previously, the live bus could pass ±86,400 while F5 still wrote a file that F6 refused. The threshold is reachable just after three hours at the supported 8× rate. Actual Main save/load boundary probes reproduce the old refusal and verify forward/reverse recall, saturation and atomic rejection of invalid files. These are accelerated boundary tests, not claims of a three-hour wall-clock soak.

Procedural particle receipts now account for both time rejected by the admission clamp and time discarded by the bounded catch-up loop. Requested, admitted, simulated, pending and discarded seconds have explicit scopes. The former dropped-step counter covered only the catch-up stage and understated loss at high clock rates or after stalls. Frozen-reference tests preserve the existing stepping policy and particle bytes while checking the complete time balance.

Scientific source imports now require an exact eight-byte hexadecimal binary64 encoding. A leading numeric sign previously passed the engine's numeric-hex predicate, failed byte decoding and was incorrectly accepted as fallback zero. Malformed encodings are now refused before mutation, while supported finite values, uppercase digits and signed zero keep their original bits. Independent historical-source verification still matches all 11,568 values.

## Checked exports and owner measurements

Scientific source, sample replay and performance receipts now use a shared checked file writer. It writes a sibling staging file, flushes it, verifies its exact bytes and only then replaces the target. A reproduced disk-write limit formerly returned success after truncating an existing source export; the corrected path reports failure, preserves the previous target exactly and removes the incomplete stage. A short staging basename preserves valid long output names. This protects against observed write failures; it is not a power-loss durability guarantee.

Performance receipts distinguish logical canvas size, native window dimensions and actual image dimensions. They record render scale, anti-aliasing and effective VSync directly, track presentation changes inside the retained sample window, and identify whether a measurement stayed consistent. Requested settings are retained separately by the owner launcher.

All owner profile launchers now use one stock Windows PowerShell 5.1-compatible helper. Every invocation creates a fresh timestamped folder and retains a run status, exact requests, receipts and logs, including partial failures. It validates source and tree identity, 600 samples, native Vulkan and stable presentation. The frozen volume comparison also checks equal numerical state and camera. The original workloads and requested settings are unchanged. Windows qualification exercises both the failure-path contracts and the real extracted 600-frame This-PC path. Physical owner performance and visual acceptance remain separate.

## Measurements and evidence scope

Local differential tests run with Godot `4.7.2.stable.official.ed1daf0bf`. Native graphics use Forward+ on Mesa llvmpipe software Vulkan. These checks establish numerical parity, rendered effects and UI operation on the reported software device. They do not establish physical TITAN RTX frame rates, monitor appearance, auditory quality or owner acceptance.

| Witness | Observed result and limit |
| --- | --- |
| Conservative flux | 2,311 checks over 1,024 sweeps with exact scalar/ledger parity. The initial isolated sweep median fell from 1,744.0 to 1,086.35 microseconds on the shared CPU. |
| Cached donor evolution | 3,843 checks after ordered-neighbor integration, including dense and boundary cases. Paired dense full-step medians fell from 3,580 to 2,772 microseconds at 144 organisms and from 4,306.5 to 3,586 at 192. This is CPU stepping, not application FPS. |
| Field sampling | 19,008 pressure/velocity pairs match the reference exactly; coupled optical numerical history is unchanged. |
| Optical nodal sampling | Maximum scalar interpolation discrepancy fell from about 0.081861 to 0.000487 in 3,233 GPU readback samples; readback precision still limits the comparison. |
| Recycling | 203 focused assertions pass, including cases that failed under the old accounting. Resource and deposit trajectories are unchanged. |
| Portable timeline | All 20 scene types reconstruct and continue identically in the local random-input file matrix. Of 4,000 tested scalars, decimal JSON alone changed 559; the sidecar changed zero. A maximum-envelope file remained below 16 MiB. |
| Historical specimen | Independent comparison checks all 11,568 stored binary64 values against the recovered historical archive. |
| Hidden publication | 299 standalone and 15 integrated assertions verify identical evolution, zero bulk uploads while hidden and one complete reveal flush. This is a work-count result, not a GPU frame-rate measurement. |
| Complete compositing | 84 native checks cover two hosted compositions, eleven nonzero layer-removal controls, exact visibility/camera/diagnostic returns and opaque foreground occlusion. |
| Long-session scene recall | 46 actual Main assertions pass after correcting 12 failing forward/reverse boundary and saturation cases. |
| Background timeline import | 37 lifecycle assertions and 22 native input checks cover maximum files, cancellation, stale results, scene setup and bounded error display. The integrated Main mutation/control suite passes 48 checks; 62 further checks cover the held Matter clock and 103 cover Life controls. |
| Retained Replay preparation | 27 managed-lifecycle checks and 15 native pointer checks cover maximum-envelope validation, cancellation and a genuine locally recorded replay. The bounded copy and disposal of large results can still delay the main thread. |
| Verified result status | 41 actual Main checks cover resume, Step, viewport and legacy interventions, unchanged tape export, verified recovery and an explicitly unmatched completion. |
| Authored reset publication | 22 maximum-history and fallback checks retain exact continuation and presentation with two uploads; the original 112 stroke checks still pass. |
| Checked output files | 27 normal Linux checks and 20 POSIX write-limit checks cover exact replacement and failure preservation. The native filename boundary may reject the longest filename on another platform. |
| Owner profiling | Three launcher-generation checks and 44 helper contracts pass locally. The stock PowerShell and real extracted native workload are required Windows gates. |
| Particle time balance | 453 checks pass against the frozen numerical trajectory, including 49 cases that failed under the former accounting. |
| Exact source byte validation | 136 checks cover malformed node/edge payloads, atomic real-file refusal and valid bit-preserving round trips; the original 71 core checks still pass. |

Raw local measurements and adverse/no-improvement outcomes are retained under [`evidence/living-worlds-004/`](../../evidence/living-worlds-004/). Individual receipts identify their own context; pre-commit exploratory captures do not claim exact-head package qualification. Timing samples are descriptive, not portable performance thresholds.

The predecessor [Windows run 47436067406](https://github.com/techrote/Xenovection/actions/runs/47436067406) passed 142 stages at `2797cd50aedac390d70367c62e477795d587cc51`. Its artifact was independently inspected: 126 payload hashes, 45 scenes, 32 patches, AMD64 executables and the pinned Godot PCK all matched. Its outer ZIP SHA-256 was `95ce70cd96ec531b14e3c13d047922c70e6bb802b8118968cd40dc23a4c10291`; inner evaluator SHA-256 was `622d7a9c004e5e349de502f2d079792669498814e0237cdf9a2e9427a0380b55`. That is baseline evidence, not qualification of this increment.

The successor Windows workflow retains inherited source, extracted executable, soak, capture and package gates and adds the new parity, accounting, timeline, habitat, catalogue and clock-boundary checks. A fixed Linux-origin tape is also shipped with a separate fixture-custody manifest and replayed by the Windows source and extracted executable. Its compatibility result and actual cross-platform numerical MATCH/MISMATCH are reported separately from the mandatory same-platform exact tests. Candidate execution and independently inspected artifact identity will be recorded once that campaign completes. No mainline merge or admission promotion follows automatically from hosted qualification.

## Remaining limits

Extinction and failure to germinate remain valid outcomes. An exploratory 90-second unassisted Dormant Basin trajectory reached zero active organisms, zero dormant bank and zero living geometry; it was retained without a survival or visibility workaround. Synthetic rules, artistically mapped signals and normalized habitat views are not calibrated biological measurements.

A bounded native 90-transition catalogue run completed without orphaned scene nodes or numerical/source failures, but process RSS remained elevated after the scene was released. A longer sweep crossed an explicit investigation memory budget and was terminated with that result retained. Focused headless and native comparisons are still narrowing this finding; the current evidence does not establish an unlimited-session memory plateau or identify a driver leak.

The inherited finite gesture, source, population, history and queue budgets remain. Replay cancellation is between bounded events; a single numerical step is indivisible. An imported tape must pass compatibility and numerical verification before being described as a matched history. Physical-device graphics, sustained audio playback and owner aesthetic acceptance remain separate evaluation tasks.
