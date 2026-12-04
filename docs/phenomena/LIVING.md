# Living landscapes

**Disposition: Draft/HOLD for owner Windows 11 / TITAN RTX evaluation.** These are synthetic ecological and morphogenetic phenomena. The numerical world is planar; elevation, films, spectral response and lighting are artistic mappings. Hosted rendering and numerical contracts do not establish owner GPU performance, monitor appearance or interaction feel.

## Four behaviours

These are four behaviour modes and authored compositions built on one unchanged donor ecology solver. Different layouts, parameters, weather transport and optical layers produce different phenomena; they are not four independent numerical solvers.

| Scene | What evolves | Useful intervention |
| --- | --- | --- |
| Dendritic Tide | Resource-fed branching spreads across a landscape, retreats during resource scarcity, and grows again. Deposited matter outlives individual branches. | Plant a new tip, carve across the branching front, and watch surviving structures redirect growth. |
| Glass Mycelium | Branching and mobile organisms share resource and signalling fields. Persistent deposition thickens the surrounding optical material. | Add a resource source near a sparse region; compare low and high COUPLING while weather transports the actual numerical fields. |
| Colony Front | Competing populations reproduce, inherit traits, build territories and leave lineage-aligned translucent lamellae. | Place resources beyond the leading edge, then disturb or carve a corridor through the territory. |
| Signal Prairie · LAB | Excitable organisms propagate local activation followed by a refractory period. Fine stems reveal the excitation and recovery front. | Disturb a small region repeatedly, then allow recovery before striking again. |

Dendritic Tide and Colony Front are **PROMOTE**. Glass Mycelium is **CANDIDATE**: its mobile trails are distinct, but the perforated film dominates its silhouette and resembles Spectral Reef. Signal Prairie is **GALLERY / LAB**: its excitable mechanism is implemented, while its final artistic acceptance remains with the owner. The related Spectral Reef and Luminous Estuary compositions also remain **CANDIDATE**. These are curation decisions within a Draft/HOLD evaluator, not owner acceptance. Early round colony canopies were replaced by narrower, lineage-aligned lamellae because they obscured the fine structural vocabulary.

## Protected donor and new adapter

The living adapter uses the implemented ECOSYSTEM-001 world at `app/ecology/world.gd`. The donor file was compared with the protected PR #16 source and preserved unchanged. Its SHA-256 is:

`d090c6bbf18819d686e937cb252101ccc30f5e4aaa7cb60fdec622b0cb28fda4`

The donor supplies resource and signalling grids, competition, motion, alignment, phase coupling, inherited traits, branching, trails, membrane growth and excitation. `app/phenomena/living_landscape.gd` adds authored landscape layouts, explicit weather transport, persistent deposition/scars, seasonal resource forcing and bounded GPU presentation. It does not rewrite the donor solver or modify exact source specimens.

The adapter advances at 30 Hz. Every sixth tick, 64 analytical weather samples define a coarse velocity map; 1,024 bilinear backtraces transport the donor's resource and signal fields. Moving organisms also receive bounded weather drift. This coupling changes simulation inputs and organism positions, rather than only swaying rendered geometry. Structural deposition remains attached to the landscape.

A slow synthetic season changes resource supply. This introduces growth, scarcity and regrowth from surviving organisms within the bounded donor model; it does not introduce autonomous recovery after complete extinction. A local 60-second development run observed 1,967 branch segments at 15 seconds, 720 at 40 seconds and 1,845 at 55 seconds; deposition remained approximately 0.149 at the retreat trough. The final `ab7` Windows source and extracted-package living suites each passed 72 checks and repeated those segment counts at ticks 450, 1,200 and 1,650 in their controlled Dendritic Tide fixture. This is also an exact-source numerical witness of regrowth from surviving organisms; it does not imply biological calibration, GPU performance or autonomous recovery in the separate 600-second Estuary soak.

The life-to-optics interface is read-only:

- `coupling_observation(true)` includes growth, excitation, deposition and resource observations, plus a bounded spatial `sample_deposition` callable.
- Optical thickness and response can therefore follow actual persistent living history.
- The optical component does not mutate the donor world through this interface.

## Persistent structure and rendering budget

Two 32-by-32 fields retain deposition and scars. Growth and excitation deposit material; MEMORY and DECAY govern persistence. Carving reduces local resources and deposited matter, lowers nearby organism energy, removes actual branch segments intersecting the cut radius, and reduces nearby membrane structures. Surviving tips remain available for recovery. This is whole-segment removal with bounded tip repair, not arbitrary mesh surgery.

| Budget | Bound or cadence |
| --- | --- |
| Numerical world | 30 Hz, at most 8 catch-up steps per call |
| Population | 192 organisms |
| Donor branching | 80 segments and 12 tips per branching organism |
| Donor trails | 28 samples per organism |
| Weather transport | 5 Hz; 64 field samples and 1,024 backtraces |
| State texture and instance refresh | 10 Hz during progression; accepted direct interventions refresh immediately |
| Rendered branch/trail pool | 4,096 segments |
| Rendered stems and canopies | 192 instances each |
| Persistent state texture | RGBA float32, 32 by 32, 16,384 bytes |
| Shared mesh construction | Three immutable shared meshes per component lifetime |
| Living presentation | Three passes, plus one when canopies are visible |
| Screen/depth copies in living component | None |

The renderer uses persistent MultiMesh instances and shader deformation. Unchanged transforms and per-instance custom data are cached to avoid repeated API writes. Metrics count transform writes, custom-data writes, texture uploads and submitted payload bytes. These counters describe application work; they are not driver telemetry or measured PCIe traffic.

The bounded CPU donor solver and deposition update remain on the CPU. Geometry deformation, fine fibres, film response and per-fragment material work execute in shaders. PERFORMANCE reduces visible segment density and canopy presentation; FULL and EXCESS preserve the same numerical caps. Changing a presentation tier does not reset the world, consume random numbers or change equal-tick simulation results.

When simulated branches exceed the 4,096 rendered-segment pool, later segments can be omitted from presentation while numerical state remains intact. This tradeoff is explicit and measurable in the component's metrics.

## Macros and spatial controls

GROWTH controls donor growth. DENSITY affects resource supply and presentation. FLOW and COUPLING regulate actual environmental transport; STORM affects weather excitation and display deformation. MEMORY and DECAY control the duration of deposition and scars. TEMPERATURE changes the bounded mutation/trait context. TENSION changes structural and membrane presentation.

Interactions use the shared XY landscape plane, with Z used for visual depth. Camera rays resolve into this common plane before an operation is submitted. Plant creates donor organisms, Resource adds donor sources, Disturb perturbs signalling and excitable organisms, and Carve alters persistent living structure. Direct operations preserve the donor's existing population, source and plant limits.

All modes begin with four resource sources, leaving twelve additional source slots within the donor's limit of sixteen. Recipes using the dendritic mode, including Dendritic Tide and Spectral Reef, also begin with fifteen explicitly planted organisms, leaving seventeen additional authored plant slots within the donor's limit of thirty-two. Other modes start without authored plant entries. The population limit can reject a plant sooner. Rejected operations return false and are not recorded as successful authored work.

Global pause and subsystem freeze preserve living history. Reverse freezes irreversible living state; it does not fabricate a backward simulation. Restart, recall and undo reconstruct the authored initial conditions and interventions. They do not restore an elapsed simulation checkpoint.

**Restart evolution retains authoring; R clears it.** Restart evolution reconstructs the seeded starting world and replays every retained gesture, keeping the current camera, macro/clock settings, tier and subsystem settings. It clears the undo/redo stack but does not free filled plant or resource authoring budgets. R reapplies the current preset, clears interventions and undo/redo, and restores preset camera, macro and clock defaults. Save with F5 first to retain authored work. F6 recalls saved authored conditions and gestures with a fresh undo/redo stack, not an elapsed-state checkpoint.

This distinction was verified directly in `app/main.gd`: `KEY_R` invokes `handle_action("reset")`, which calls `apply_preset(preset_index)`; that path resets the camera and shared registry and configures the preset again. The separate `phenomena_restart` action calls the runtime's authored replay path. The exploration camera has no competing R binding.

Plant and resource authoring entries remain consumed even after their organisms die. Undo a recent accepted chunk to reclaim its slots, or use R for a clean preset. Plant can reseed a completely empty colony; adding resources alone cannot create organisms. No automatic immigration or spontaneous reseeding process is implemented. Resume forward clocks after reverse to continue evolution.

## Bounded paint strokes and replay

The shared runtime provides `begin_stroke(tool, point, strength)`, `extend_stroke(point)` and `end_stroke()`. Each stroke chunk contains at most thirty-two accepted points and forms one undo unit. A longer drag starts a new chunk at the next accepted point without replaying the previous endpoint. Sixty-four chunks retain up to 2,048 samples; the undo stack retains the most recent twenty-four chunks. A stationary pointer does not consume additional points.

A stroke record retains the legacy first `point` field and adds a bounded `points` array. Validation requires the first array element to equal `point`; every sample must be finite and within the shared planar bounds. Existing single-point records remain valid. Failed starts, failed extensions and exhausted source/plant slots add no authored sample or undo entry.

The runtime is the sole authoring owner for these multi-point strokes. It replays each sample through the living component's `apply_hosted_operation` path, which updates numerical state without duplicating the sample in the component's separate sixty-four-operation standalone log. Legacy atomic `perform` calls retain their existing single-point record format and standalone component behaviour. A standalone living snapshot is not a substitute for the containing runtime snapshot when hosted strokes are in use.

Undo removes the last bounded chunk and restarts from the retained authored history. Redo and scene recall replay each point exactly once. This is deterministic authored reconstruction on the same engine, not cross-platform bitwise reproducibility or rewind of the elapsed ecology.

## Qualification and limits

Historical recovery evidence: Godot 4.7.2 on Linux passed all 72 living contracts and the then-current 54 stroke contracts against the recovered source, both with exit code zero. The maximum 2,048-point authored snapshot measured 93,872 UTF-8 bytes. Raw logs and receipts with SHA-256 hashes of those tested source files are retained under `evidence/phenomena-renaissance-001/living/` as `recovered-life-contracts.*` and `stroke-contracts.*`. They remain source-bound headless numerical/authoring results; the later 112-check `ab7` receipt is described separately below.

`tests/test_phenomena_strokes.gd` covers bounded chunking, real persistent scar effects, undo/redo/recall/restart, mixed legacy records, 101-point living interventions beyond the previous 64-sample limit, source/plant no-op rejection, a 2,048-point maximum snapshot below four MiB, and malformed point rejection. It is a headless numerical and authoring test. Native held-drag delivery belongs to the separate graphical input probe.

### Native Windows baseline and visual curation

Hosted Windows [run 46553284106](https://github.com/techrote/Xenovection/actions/runs/46553284106) completed successfully on application source `b891be6c46e4fc9376d96b12980b8566c0fa0dc5`, with all **132 qualification steps PASS**. The separate phenomena GUI probe passed **98 checks**. These counts describe different scopes. This is the completed baseline campaign, not qualification of the later corrective `ab7` source.

Both native contact sheets and the six original 1,000-by-625 living-composition captures were inspected:

| Composition | Disposition | Full-resolution finding |
| --- | --- | --- |
| Dendritic Tide | PROMOTE | Separated fine branching fronts, open negative space and restrained supporting flow give it the clearest living silhouette. |
| Colony Front | PROMOTE | Asymmetric territory, fine branches, translucent lamellae and trailing arcs provide substantial structure and depth. The dense left cluster remains visually busy. |
| Glass Mycelium | CANDIDATE | Looping mobile trails are distinct from Reef's branching front, but their repeated perforated rectangular film dominates a shared visual family. |
| Spectral Reef | CANDIDATE | Fine branching remains substantial and visible; the perforated planar film competes with it and determines much of the silhouette. |
| Signal Prairie | GALLERY / LAB | A distinct regular excitable instrument bed. Fine stems are visible, although horizontal field lines compete with their tips. Excitation and recovery require temporal evidence. |
| Luminous Estuary | CANDIDATE | Rich layering and depth, but broad bright river ribbons partly conceal the quieter living structure. |

No blank scene, missing geometry, missing pass or gross transparency failure was observed in these originals. Some fine lines show pixel-scale jaggedness at this capture resolution. The images establish neither temporal behaviour by themselves nor owner aesthetic, monitor or interaction acceptance.

### Final native Windows qualification

Hosted Windows [run 46557504481](https://github.com/techrote/Xenovection/actions/runs/46557504481) completed successfully for application `ab7cc9df4a9349252b798e9b726e081acdc32f28`, tree `e682a5e7e7ae546b9d0576f8ac1ff5cee5d1cb18`. Its qualification receipt records **132 of 132 steps PASS**. The final evidence was inspected independently of the `b891` baseline above.

- The source stroke suite passed **112/112**, and the extracted-package stroke suite separately passed **112/112**, each with no failures.
- Both printed the actual Colony Front receipt: seed 21099, 240 warm-up ticks, initial population **69**, **32 accepted plants**, and population **101 after replay**. These Windows values were read from the logs rather than inferred from Linux.
- The native phenomena GUI probe passed **102/102** across **203 input events**. Its held-stroke Escape trace ended both painting capture and the runtime stroke; the subsequent button release did not add another undo entry.
- The application soak passed **22/22** boundedness checks. Its population limitation remains material, as detailed below.

All six final living-composition PNG originals were inspected at 1,000 by 625 pixels. Their curation remains the same as the baseline table: Dendritic Tide and Colony Front PROMOTE; Glass Mycelium, Spectral Reef and Luminous Estuary CANDIDATE; Signal Prairie GALLERY / LAB. The final captures show different trail positions, film bands and excitation brightness, including more visible Prairie stems and tips, without a new rendering blocker or a reason to change those dispositions. The shared perforated-film silhouette and Estuary's dominant bright ribbons remain limitations. These stills do not establish continuous temporal behaviour or owner acceptance.

The artifact retains `windows-evidence/phenomena-strokes-contracts.log`, `extracted-test_phenomena_strokes.log`, `gui-phenomena.json`, `phenomena-soak.json` and the six `phenomena-*.png` originals. Source and extracted numerical replay checks establish same-engine reconstruction; equal population counts on Linux and Windows do not establish cross-platform bitwise state identity.

### Scripted long-run ecology limitation

The ten-simulated-minute Luminous Estuary soak exercised 45 scheduled Plant, Resource, Disturb and Carve operations through the actual application. All were accepted in the compared Linux and hosted Windows runs; both passed all 22 finite-state, capacity, shared-clock and persistent-resource checks. Bounded execution does not establish an indefinitely self-sustaining population.

| Population observation | Historical local Linux run | Hosted Windows baseline and final runs |
| --- | ---: | ---: |
| Start of measured interval | 125 | 125 |
| First sampled zero population | 440 simulated seconds | 140 simulated seconds |
| Zero-population samples among 61 observations | 11 | 31 |
| Population at 600 simulated seconds | 0 | 0 |

Times follow a ten-second application warm-up, with observations every ten simulated seconds. Later scheduled plants produced temporary recovery, rather than autonomous recolonisation. Windows living deposition fell from approximately 0.487 to 0.00584 while field and optical processes continued. The Windows trajectory was verified in both successful campaigns: baseline `b891` run 46553284106 and final `ab7` run 46557504481. Each recorded 251 births, 287 deaths and all 45 scripted gestures accepted. Evidence: each artifact's `windows-evidence/phenomena-soak.json` and the historical Linux `evidence/phenomena-renaissance-001/soak/source-soak.json`. The soak covers ten simulated minutes through the application, not ten minutes of GPU uptime.

This is a material candidate limitation for long unattended viewing of the tested Estuary composition. It does not establish fixed extinction times for other scenes, parameters or interventions. Cross-platform trajectories differ: the determinism contracts cover same-engine authored replay and equal-tick behaviour, not identical Linux/Windows lifecycles. Plant, Restart evolution and R provide distinct recovery choices; automatic recovery after complete extinction is not promised.

The system remains a planar artificial ecology with artistic height, not a volumetric biological solver. RGB spectral-film approximations are not calibrated physical optics. Transparent surfaces can exhibit sorting and overlap limitations. Cloud software-renderer timings cannot establish physical TITAN RTX cost. Owner aesthetic, navigation, monitor and performance acceptance remain pending.

### Corrected recall-capacity checkpoint

Application `ab7cc9df4a9349252b798e9b726e081acdc32f28` adds semantic checks for
imported histories: Plant and Resource require a living recipe, and every
recorded point counts against the seeded plant/source budgets. Structurally
valid files can no longer silently retain those impossible operations.

The exact-source Linux headless stroke suite passed **112/112** on Godot 4.7.2.
The shipped Colony Front seed 21099, after its unchanged 240-tick warm-up, had
69 organisms. All 32 additional authored plants were accepted; restart and JSON
recall retained all entries and the resulting population of 101. This closes
the population-headroom question for that source/platform without changing the
scene or donor solver. The final Windows source and extracted-package suites
separately passed all 112 checks and each explicitly printed the same
69-organism start, 32 accepted plants and 101 organisms after replay. Their
source-bound results are recorded in run 46557504481, separately from the
Linux receipt. Neither platform's result claims cross-platform bitwise identity.

The source-bound [receipt](../../evidence/phenomena-renaissance-001/living/ab7-stroke-contracts.json)
and [raw output](../../evidence/phenomena-renaissance-001/living/ab7-stroke-contracts.log)
record exact commit/tree and file hashes. This headless replay result does not
qualify native rendering or physical owner performance.
