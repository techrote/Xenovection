# Xenovection

**A native-GPU playground for procedural visual synthesis, dense spatial information and direct, game-like interaction.**

Xenovection is an **independent visual instrument and experimental art engine**, not an LLM model editor and not an ANN-specific visualiser. It must be impressive and useful with synthetic, recorded or arbitrary live data, or with no data connected. Its founding visual vocabulary includes ultra-fine filaments, oscillating fields, animated environment illumination, continuous colour LUTs, reflectance/refraction, mesh displacement, translucent membranes and volumetric phenomena. The implemented subset is identified below.

**Primary design stance:** keep the extremely thin line-and-filigree representation intact. Add rich surfaces, materials and volumes as separate opt-in layers; do not substitute shiny opaque shapes for the successful fine-line experiment. Make the whole environment directly manipulable. Modulation is a first-class compositional instrument, not an afterthought.

The implementation uses **Godot 4.7.2 / native Vulkan Forward+**. The founding architecture remains below; the integrated application is in [`app/`](app/). XenoField and PlasmaTerm informed the visual direction, while the current shaders and runtime are independent implementations.

## Current development candidate

The `renaissance/living-worlds-004` branch, reviewed in [draft PR #22](https://github.com/techrote/Xenovection/pull/22), continues the cumulative [living-worlds predecessor](https://github.com/techrote/Xenovection/pull/21). Its 45 scenes include the original source instrument, procedural matter and optical studies, integrated compositions, and 20 field/living phenomena. The eight newest worlds add seasonal supply, conservative transport, finite dormancy, recycling and optional ecological audio. Their populations may flourish or become empty; survival is not forced.

![Pressure Garden and Spectral Reefs rendered by the native application](evidence/living-worlds-004/rendering/hosted-compositing-montage.png)

Pressure Garden and Spectral Reefs in the native application. These retained development captures use Forward+ on llvmpipe software Vulkan; their [rendering record](evidence/living-worlds-004/rendering/README.md) includes the exact visibility-return and occlusion checks.

Press **B** for a searchable catalogue with categories and saved favourites, or **F1** for the in-app controls guide. In the 3D instrument, **F8** exposes living habitat views, authored interventions, independent domain freezes, graphics controls and numerical timelines. A timeline preserves exact binary64 inputs; replay reconstructs its numerical result and reports whether the recorded continuation signatures match. The result stays paused. A later live tick or accepted intervention clears the current-world verification label while retaining the original take for export or another replay. Timelines do not record camera motion, synthesis graph history or audio-device output. The separate planar ecology workspace has its own configuration and observation controls, described in its F1 guide. See [the current implementation and qualification record](docs/phenomena/LIVING-WORLDS-004.md) and [timeline format and controls](docs/phenomena/TIMELINES.md).

This is a **Draft/HOLD development candidate**. Accepted `main` and earlier donor branches retain their own scope. The [predecessor Windows run](https://github.com/techrote/Xenovection/actions/runs/47436067406) passed all 142 stages; that result belongs to predecessor commit `2797cd50aedac390d70367c62e477795d587cc51`, not to subsequent changes. Exact candidate qualification is tracked in the current implementation record.

## Run Xenovection

The Windows evaluator is built by [Windows evaluator CI](https://github.com/techrote/Xenovection/actions/workflows/evaluator.yml). Download the artifact for the source revision you want, extract its inner `Xenovection-LIVING-WORLDS-RENAISSANCE-004-Windows-<revision>.zip`, then run **Launch-Xenovection.cmd**. **Launch-Living-Worlds.cmd** opens Luminous Estuary · Succession; **Launch-Original-Instrument.cmd** opens the inherited source instrument. The engine and local content are included. Each package carries `BUILD.json`, payload hashes, source-matched qualification scripts and owner profiling launchers. See [`START-HERE.txt`](packaging/START-HERE.txt) for the tour and controls.

To run from source with Godot **4.7.2**:

```sh
godot --path app --editor --import
godot --path app --rendering-method forward_plus --rendering-driver vulkan
```

**Draft/HOLD.** Hosted software Vulkan qualification and the owner's TITAN RTX qualification are separate. A headless test does not establish visual correctness or physical-GPU performance.

### Inherited source presets

| Preset | What to explore |
| --- | --- |
| 1 · Convergence | Exact fine connections surrounding a materialised source region |
| 2 · Counterflow loom | Reversible luminous phase, pinned waves, torsion and opposing secondary fibres |
| 3 · Spectral knot | Moving analytical environment reflected by a selected optical proxy |
| 4 · Weather membrane | Independent normal, reflection-domain and geometric deformation; optional translucency |
| 5 · Scientific / no FX | Straight primary connections, exact IDs and coefficients, decorative passes disabled |
| 6 · Dense interference | 46,080 source edges; the Source tab also offers an 81,920-edge stress specimen |
| 7 · Vortex atlas | 4,608 spatial samples and 6,144 exact streamline/coupling edges from an analytical synthetic field |

Orbit with **MMB**, pan with **Shift+MMB**, zoom with the wheel, or hold **RMB** to fly with **WASD/QE**. Click a source item or drag a through-depth region, then choose **Knot / Ribbon / Membrane / Filaments**. **Esc** ends active camera, painting and selection gestures. **F** focuses selection, **I** isolates, **G** toggles scientific mode, **Space** pauses, **V** reverses, **R** resets. **F5/F6** save/recall a source-bound authored composition; numerical histories restart on recall. **F10** writes measured frame statistics. The Clocks tab separates filament, sky, normal, displacement and palette time.

### Runtime boundaries

Persistent MultiMesh buffers hold exact primary edges separately from decorative fibres. Shader animation does not rebuild strands on the CPU each frame. Analytical optical illumination avoids per-frame cubemap rebuilds. Optical meshes rebuild only when their composition changes. Bounded source snapshots, selection history, replay and performance buffers keep transient visual state separate from immutable source values.

The recovered synthetic specimen has **288 nodes, 11,520 coefficients and 48 inputs**. All 11,568 stored numeric values are checked bit-for-bit against the original JSON. A proxy keeps its complete exact source membership, even when its visible ribbon sample is bounded. The inspector and exports distinguish source values, derived quantities and artistic effects. No model loading, weight surgery or undocumented external transport is implemented.

The inherited source optical material uses an analytical reflected-direction field and a roughness approximation. Translucency uses alpha blending. The phenomenon workspace adds persistent optical histories, RGB thin-film coloration and bounded fixed/adaptive volume sampling with opaque-depth clipping. These are artistic approximations; they are not calibrated spectral transport, ray tracing or a reciprocal fluid solver. The founding vision below remains broader than the implemented subset.

### Compact qualification

```sh
python experiments/found-001/source/tests/verify_specimen.py
godot --headless --path app --script ../tests/test_core.gd
godot --headless --path app --script ../tests/test_integration.gd
python tests/verify_source_exact.py --godot godot
```

The historical numerical verifier requires NumPy. The renderer folders contain focused invariant checks; `tests/gui_input_probe.gd` exercises real graphical input. `tools/package_evaluator.py` exports an exact clean source revision using matching official Windows templates. `tools/windows_evaluator.ps1` verifies the archive and runs the extracted Windows executable under explicitly identified software Vulkan; test graphics libraries stay outside the owner package.

[Development measurements and receipts](evidence/found-002/README.md) identify the tested revisions, density sweep, disabled-pass costs, exact numerical comparison and adversarial interaction checks. The final Actions artifact separately records the packaged Windows source SHA, native graphical captures and software-renderer qualification.

## Planar and spatial ecology (Draft/HOLD)

Open **F4 > Life > Open Ecosystem**, or run `Launch-Ecosystem.cmd`. The Life panel's six seeded ecology presets use one persistent planar numerical world with resource/signal fields, local coupling, branching, growth, trails and optional inheritance. **Show spatial ecology** presents that same world in 3D. Switching views or returning to the instrument retains its organisms and seed; it does not reload the scene. These Life presets are separate from the twenty Phenomena recipes in F8.

The planar workspace's **F5/F6** saves and recalls its authored initial configuration; the instrument's **F5/F6** saves and recalls the whole composition. Both recalls restart numerical history. See the [persistent spatial ecology contract](docs/17_SPATIAL_ECOLOGY.md) for the integration and the [historical ECOSYSTEM-001 record](docs/14_ECOSYSTEM_001.md) for the original model and experiments. Hosted Windows evidence and owner hardware measurements remain distinct; source delivery alone is not qualification.

## Founding architecture

| Record | Contents |
| --- | --- |
| [Project charter](docs/00_PROJECT_CHARTER.md) | Mission, ownership, boundaries, product principles and terminology |
| [Visual language](docs/01_VISUAL_LANGUAGE.md) | Filament, field, surface, environmental and volumetric artistic grammar |
| [Renderer and performance](docs/02_RENDERER_AND_PERFORMANCE.md) | Proposed render graph, precision, AA, budgets, instrumentation and native-GPU strategy |
| [Modulation and synthesis](docs/03_MODULATION_AND_SYNTHESIS.md) | PlasmaTerm/SkySynth, parameter bus, LUTs, reactive fields and WebSocket boundary |
| [Data taps and scientific boundary](docs/04_DATA_TAPS_AND_SCIENTIFIC_BOUNDARY.md) | Exact provenance, optional adapters, no hidden LLM dependency, read-only telemetry |
| [Visual references and evidence](docs/05_ARTISTIC_REFERENCE_AND_EVIDENCE.md) | Owner image inventory, UI settings and observation versus verified mechanism |
| [Foundry metaphor and scientific mappings](docs/06_FOUNDRY_MODEL.md) | Mechanical mental model as inspiration, not literal neural anatomy |
| [FOUND prototype record](docs/07_FOUND_PROTOTYPES.md) | FOUND-001 delivered/Windows seen, known parser issue, FOUND-002A/B/C |
| [Interaction design](docs/08_INTERACTION_AND_AUTHORING.md) | Free flight, gesture modulation, selection, drill-down and edit boundaries |
| [Roadmap](docs/09_ROADMAP.md) | Work packages, acceptance, conservative CI and non-goals |
| [Sources and reuse](docs/10_SOURCES_AND_REUSE.md) | Repositories, licensing, technical references and limitations |
| [Architecture decisions](docs/11_ARCHITECTURE_DECISIONS.md) | Accepted boundaries and unresolved design choices |
| [Implementation brief](docs/12_IMPLEMENTATION_BRIEF.md) | Source-exact engineering handoff and acceptance requirements |

## Explicit separation

- **Xenovection** owns appearance, procedural synthesis, rendering, camera/interaction, compositing, display-space and spatial selection.
- **[RustySpork Neurotzacken](https://github.com/techrote/rustyspork-neurotzacken)** owns weights, model loading, activation probes, numerical interventions, checkpoint edits, pruning, reblitteration, evaluation and results. A future source adapter may expose taps and accept *verified* selections, but Xenovection cannot directly mutate a model.
- **[CyberSand](https://github.com/techrote/cybersand)** may optionally reuse independent filaments, atmospheric backgrounds or overlays; no code is to be inserted into CyberSand as a side effect of this programme.
- **XenoField and PlasmaTerm** are references/donors, not dependencies to vendor wholesale without interface and licence review.

## Founding state, 23 November 2026

The repository began with research and design documentation. FOUND-001 was a standalone Godot ZIP with owner-provided Windows screenshots. Those documents preserve the founding intent; current implementation and qualification are identified separately above.

## Tracking

- [Merged founding PR #1](https://github.com/techrote/Xenovection/pull/1) — the accepted FOUND-002 architecture and implementation lineage.
- [Living-worlds predecessor PR #21](https://github.com/techrote/Xenovection/pull/21) — cumulative 45-scene donor for the current isolated successor. Its own qualification is revision-specific.
- [Programme / custody #2](https://github.com/techrote/Xenovection/issues/2) and [original Godot source recovery #3](https://github.com/techrote/Xenovection/issues/3).
- [FOUND-002A kinetic filaments #4](https://github.com/techrote/Xenovection/issues/4), [FOUND-002B reflective/weather lab #5](https://github.com/techrote/Xenovection/issues/5), [FOUND-002C hybrid composition #6](https://github.com/techrote/Xenovection/issues/6).
- [Modulation bus #7](https://github.com/techrote/Xenovection/issues/7) and [optional data taps #8](https://github.com/techrote/Xenovection/issues/8).

**Custody:** the exact historical fixed ZIP has been recovered and preserved unmodified under [`experiments/found-001/`](experiments/found-001/). Its archive and specimen hashes match issue #3. The [custody receipt](experiments/found-001/CUSTODY.md) distinguishes this baseline from the successor implementation.

## FOUND-003 procedural laboratory (Draft/HOLD)

Six additional procedural presets, generated-region editing and a geometric strand-to-film domain are described in [the FOUND-003 controls and limitations](docs/13_FOUND_003_MATTER.md). The candidate package name is `Xenovection-FOUND-003-Windows-<revision>.zip`. Qualification and owner physical acceptance are pending; original FOUND-002 evidence above retains its exact scope.

## Earlier candidate records

The records below retain their original source revisions, package identities and acceptance scope. Use the current development and run sections above for this branch.

## Historical MAINLINE-MERGEDOWN-002 — cumulative candidate / Draft/HOLD

[PR #20](https://github.com/techrote/Xenovection/pull/20) is the proposed
single cumulative admission vehicle. Accepted main remains FOUND-002 until
explicit physical owner acceptance and authorised promotion. All six
unaccepted constituent/intermediate heads (#11, #12, #15, #16, #18, #19)
are preserved in its ancestry; do not replay their overlapping changes.

The previously qualified exact application
[4b2097b594a1](https://github.com/techrote/Xenovection/commit/4b2097b594a16f7506094ddc60c70e84f4325444)
passed 133/133 hosted Windows stages. The independently downloaded
[Windows evaluator](https://github.com/techrote/Xenovection/actions/runs/46776387141/artifacts/15559826146)
contains 37 scenes and 24 patches; all 108 payload hashes and 104 capture
hashes were recomputed. Extract the inner ZIP and run Launch-Xenovection.cmd.
This is software-device qualification, not TITAN RTX acceptance.

The successor adds unassisted paired-seed numerical recovery coverage,
per-sample bank accounting in the application soak and matched physical
volume profiling. Exact source [7590d71ec3f9](https://github.com/techrote/Xenovection/commit/7590d71ec3f97a28fe8ef773ded1a83a507dc6d3)
passed **133/133 fresh hosted Windows stages** on 2 December 2026.
[Download the independently verified cumulative evaluator](https://github.com/techrote/Xenovection/actions/runs/46980094561/artifacts/15663356615)
and extract the inner ZIP. All 109 payload and 104 capture hashes match.
The new 116 living assertions passed in source and extracted execution.
See [final delivery closure](evidence/mainline-mergedown-002/DELIVERY.md)
and [historical recovery record](evidence/mainline-mergedown-002/REPORT.md).
Physical owner acceptance remains pending.
The six planned additional compositions remain successor work, not a reason
to replay the already integrated lineage.

## Historical PHENOMENA-RENAISSANCE-001 — Draft/HOLD

This branch adds **twelve coupled phenomena** to the inherited 25-scene
instrument: coherent vortices and weather, persistent living landscapes,
evolving spectral matter, bounded atmosphere and two LAB experiments.
Start with **Launch-Phenomena.cmd** in the Windows evaluator, or run
Godot 4.7.2 with `--path app -- --preset=phenomena.vortex_lattice`.
Press **F8** for the gallery and direct spatial tools; **F7** opens its existing
typed synthesis patch and XY performance controls.

The [20-minute owner tour](packaging/START-HERE.txt) prioritises seeing and
disturbing the scenes. [Implementation, dispositions and source boundaries](docs/phenomena/README.md)
describe the coupling, bounded GPU presentation and honest temporal behaviour.
The evaluator archive is
`Xenovection-PHENOMENA-RENAISSANCE-001-Windows-<revision>.zip`.
[Draft PR #19](https://github.com/techrote/Xenovection/pull/19) is stacked on
the unaccepted unified candidate in PR #18; accepted main remains FOUND-002.
The exact application [`ab7cc9df4a93`](https://github.com/techrote/Xenovection/commit/ab7cc9df4a9349252b798e9b726e081acdc32f28)
passed **132/132 hosted Windows qualification stages**; independent inspection
verified all **106 payload hashes**. [Download the qualified Windows evaluator](https://github.com/techrote/Xenovection/actions/runs/46557504481/artifacts/15447832891),
then extract its inner `Xenovection-PHENOMENA-RENAISSANCE-001-Windows-ab7cc9df4a93.zip`.
The [final report](docs/phenomena/REPORT.md) and [native captures and receipts](evidence/phenomena-renaissance-001/windows-attempt-3/)
record exact source identity, scene curation, measured software costs and limits.
Owner Windows 11 / TITAN RTX visual, interaction and performance acceptance
remains **pending**; no mainline merge or promotion is implied.

## Historical SYNTH-002 — modular visual instrument (Draft/HOLD)

Press **F7** to open the Synth rail. Recall an example, choose **Perform** for XY and macros or **Patch** to wire sources and destinations. The seven original presets remain available. See [SYNTH-002 controls and contract](docs/13_SYNTH_002_INSTRUMENT.md). The branch evaluator archive is named `Xenovection-SYNTH-002-Windows-<revision>.zip`; extract the complete folder and run `Launch-Xenovection.cmd`. Qualification and physical TITAN RTX acceptance are separate.
