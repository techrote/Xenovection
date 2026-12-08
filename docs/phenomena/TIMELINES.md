# Recording and sharing numerical evolution

The Phenomena panel's **Numerical timeline** section records the actual inputs to the field, living and optical simulation domains. It can reconstruct an elapsed numerical result in a fresh application session, including interventions performed partway through the run. The imported result is verified against the three recorded state digests and held paused.

This complements composition saves. **F5/F6** stores authored initial conditions, the camera and synthesis configuration; a **timeline** stores the ordered numerical inputs needed to reproduce one evolution. A timeline does not record the camera, synthesis graph, device audio output or every rendered frame. It does not import arbitrary recipes or executable resources.

## Record a take

1. Choose a phenomenon and make any initial strokes, planting or resource edits.
2. Select **Record/reset**. The application restarts the authored initial conditions, begins recording and resumes the shared transport. The reset is deliberate: the starting state must be reproducible.
3. Perform with the macros, domain clocks, independent freezes and supported tools. Accepted strokes and real shared ticks are recorded in order, including the effective macro values and the actual time advance for each domain.
4. Select **Stop recording**, then **Replay** to verify the take. The result reports either matching numerical digests or a specific failure. Initial authored strokes and recorded events are reconstructed in small batches, with separate progress for initial samples. **Cancel replay** retains the actual partial state, labels it as partial, and keeps the original tape available for another attempt.
5. Use **Export timeline…** to choose a JSON file. Replacing an existing file preserves its previous contents as `.bak`. Export before changing scenes or restarting if the take needs to be retained.

Recording is available for all twenty phenomenon scenes, including inherited field-only scenes. Ecological audio remains a separate, optional control for the eight living-world profiles.

## Import and replay

Choose **Import timeline…** from the Phenomena panel. The complete file is checked before the current composition changes. A compatible tape opens its catalogue composition and reconstructs the recorded evolution. Malformed or incompatible files leave the current world and existing tape intact and show the reason for rejection. A structurally valid tape can still finish with a numerical mismatch; that reconstructed state is held paused and explicitly labelled unverified.

Version 2 binds a tape to the catalogue recipe's full-precision fingerprint, the Godot version and engine commit hash, and an explicit numerical-model version. It verifies every event's type, finite parameter bounds, clock deltas, enable/freeze state, authoring limits, stroke order and final gesture list. JSON numbers are normalized back to the same typed parameter dictionaries used during live stepping.

Godot's decimal JSON parser can change a binary64 value by one unit in the last place, even when full-precision output is enabled. The tape therefore carries a bounded little-endian hexadecimal sidecar for every replay-affecting macro, clock delta, gesture strength and coordinate. The reader validates its exact length, numeric bounds and agreement with the readable fields; it uses no broad approximate-equality tolerance. The final numerical signatures include exact clock remainders, parameters, effective source configuration and causal observation state as well as the existing domain histories. Equal current cell values alone cannot hide a different continuation.

The event budget is **20,000** and the file budget is **16 MiB**. Up to 2,048 samples in the initial authored strokes share the same replay budget of four items per frame, with a six-millisecond CPU target after each indivisible item. File validation and catalogue-scene setup remain synchronous bounded work; the frame target is not a hard real-time promise. A recording that reaches the event cap is marked truncated and cannot claim a verified final state. Legacy v1 exports remain evidence files; they lack the portable binding and stroke identity information required by the new importer. Record a new take to use v2 import.

A matching fingerprint makes a tape eligible for replay; the final digest comparison still determines whether the numerical reconstruction matched. Portability means file compatibility with explicit result verification. Even the same engine version and source hash do not guarantee identical transcendental arithmetic across operating systems and CPUs. Different engine builds, future numerical-model revisions or a changed recipe are refused. Physical device audio and pixel-identical rendering across hardware are outside the numerical replay contract.

## Audio lifecycle

Ecological PCM is generated only when the living domain actually advances on an eligible tick. Global pause, a paused or zero/reversed living clock, a frozen or disabled living domain, forced single stepping and replay stop the pending audio queue. Resuming starts a fresh observation baseline so events accumulated while muted do not become a false onset burst. Oscillator phase is retained across pause; scene changes and explicit audio toggles reset the model. Device skips accumulate across playback restarts, and the audio path reads population and birth/death counters directly instead of recomputing the full diagnostic metrics every block.

## Qualification

`tests/test_phenomena_timeline.gd` executes fresh-runtime JSON/file round trips, all three numerical digest comparisons, cancellation and replay recovery, malformed/adversarial rejection without mutation, bounded file handling, atomic-save backup behavior and the audio lifecycle controls. Its twenty-scene matrix randomizes all 52 binary64 mantissa bits for macros, clock rates and intervention strengths, compares actual file round trips bit for bit, and advances both original and reconstructed worlds with equal future inputs. A separate maximum-format witness validates 20,000 events and 2,048 authored samples without claiming that its synthetic expected digest was executed. The existing application and authored-stroke suites remain separate regressions.

`tests/gui_timeline_probe.gd` exercises the ordinary F8 controls, recording an actual viewport stroke, saving through the file dialog, cancelling a replay, switching composition and importing the tape through the file dialog. Graphical and physical audio/device conclusions still require their own identified execution evidence.

`tests/test_timeline_cross_platform.gd` replays a fixed, identified Linux-origin file from `tests/fixtures/`. It reports the actual **MATCH** or **MISMATCH** result separately from its compatibility and lifecycle checks. Qualification never regenerates this reference on the platform being evaluated. This provides a concrete cross-OS witness while retaining the mandatory exact same-platform roundtrip matrix; one matching take cannot establish universal arithmetic identity across all scenes or processors.
