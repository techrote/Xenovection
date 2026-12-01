# Optical matter and bounded atmosphere

PHENOMENA-RENAISSANCE-001 remains **Draft/HOLD**. This subsystem creates synthetic artistic phenomena. It does not implement calibrated optics, biological prediction, or arbitrary transparent multi-hit refraction. Cloud Vulkan establishes a rendering path and software-device observations; it cannot establish TITAN RTX performance, monitor appearance, or owner aesthetic acceptance.

## Architecture and composition

The optical environment is one Node3D in the shared XY landscape with Z depth. Its persistent 24 by 24 deposition grid advances at 10 Hz, with two fixed-size float buffers and at most three catch-up steps per call. The principal runtime supplies the existing shared 30 Hz numerical boundary. Twelve transient signed disturbances are the maximum; expired disturbances are removed.

Each grid update samples the actual field velocity and pressure. A bounded backward advection step transports existing deposits; pressure and living deposition add material; memory and decay control its persistence. Living deposition is a spatial callable from the living landscape, not merely a shared global colour. The field map sends sampled XY velocity and pressure to the film and atmosphere shaders. Setting COUPLING to zero stops new field/life forcing. It does not erase previously accumulated optical history: that state remains subject to the configured MEMORY and DECAY. The optical subsystem's own authored disturbances continue to act.

Two transparent film instances share one immutable 64 by 40 parameter mesh and one ShaderMaterial. Their three forms are:

- **Optical Bloom:** opening and folding radial lamellae, with propagating thickness structure.
- **Spectral Reef:** an extended corrugated membrane that reveals growth and pressure across a landscape.
- **Defect Loom:** an experimental interference sheet with a double-winding angular phase, fine moving fringes, and locally deposited optical memory.

Geometry and accumulated state drive the colour. The film carries forward OPTICAL-003's artistic wavelength response, Fresnel treatment and analytical environment refraction. Surface normal, changing thickness and viewing angle affect the result. Refraction bends the analytical illumination direction; it does not claim to refract arbitrary transparent scene geometry.

The atmosphere is a single bounded box proxy. A fragment ray intersects its bounds, clips to opaque scene depth, and integrates an elliptical density field with a hard sample ceiling. The circulation-derived structure follows sampled field velocity; persistent optical deposits and living observations alter scattering density. Layers, filaments and growth remain visible through restrained default opacity. No screen-colour copy is requested; the volume declares a depth-texture dependency.

Source: [optical_environment.gd](../../app/phenomena/optical_environment.gd), [film shader](../../app/phenomena/optical_film.gdshader), and [volume shader](../../app/phenomena/optical_volume.gdshader).

## Budgets and controls

| Presentation tier | Maximum volume samples per fragment | Maximum film layers |
| --- | ---: | ---: |
| PERFORMANCE | 16 | 1 |
| FULL | 28 | 2 |
| EXCESS | 40 | 2 |

All tiers preserve the same numerical history. The volume-off control removes its draw immediately and preserves deposits. Ordinary evolution updates textures and uniforms; it does not reconstruct mesh topology. Film count, grid dimensions, disturbance population and raymarch loop bounds remain fixed. Metrics report geometry builds, texture uploads and bytes, fixed and dropped steps, volume samples, layer count, and depth/screen dependencies.

Public integration calls are configure(config), advance(dt, parameters, field, living_observation), disturb(local_position, strength), reset(seed), set_tier(tier), set_volume_enabled(enabled), metrics(), and state_digest(). Config keys include film, form, layers, volume, volume_mode, opacity, volume_gain, seed and tier. FLOW changes transport; MEMORY and DECAY shape retention; COUPLING connects actual field/life state; DENSITY controls atmosphere; REFRACTION, TENSION, STORM and TEMPERATURE modify optical presentation.

A zero delta leaves deposition and upload counts unchanged. The standalone component can reverse its analytical phase while freezing irreversible history. The composition runtime freezes all three new domains (Field, Living and Optical) when their mapped clocks are negative; it does not pretend to reverse accumulated living or optical history. Scene recall restores authored initial conditions and gestures, then restarts the numerical history; it is not a save of every transient GPU/CPU state.

Nonfinite gestures and external deposition observations are rejected before reaching the history. Shader guards define phase at the angular origin and keep ray-box denominators nonzero.

## Qualification and evidence status

The retained source test is [test_phenomena_optics.gd](../../tests/test_phenomena_optics.gd). Its structural checks cover deterministic boundaries, bounded histories, spatial deposits and carving, persistent resource identities, pause/reverse semantics, tiers, configuration-only visibility, coupling, finite observations and a 60 simulated second component soak.

The optional native extension uses --optical-graphics and --optical-capture-dir=PATH. It captures four field-disturbance/coupling controls, opaque-depth off/on controls, and all three film forms. It compares actual rendered pixels as well as numerical digests. The coupled case must change a substantial region; the zero-coupling negative control must remain identical; the foreground opaque sphere must retain all 1,600 sampled pixels.

The recovered [development evidence](../../evidence/phenomena-renaissance-001/optics/README.md) retains **31 structural checks and an earlier 46-check native Vulkan run**, using Godot 4.7.2, Forward+ and llvmpipe. Its native receipt reports 199,376 changed pixels after a coupled disturbance, zero changed pixels in the zero-coupling negative control, and zero opaque-foreground difference. The native run predates the final finite-observation and shader-origin guards; the retained 31-check structural follow-up includes them. A later 47-check native run was observed before the executor interruption, but its raw files were not retained and are not qualification evidence.

All 20 retained artifact hashes were checked against the original [archival receipt](../../evidence/phenomena-renaissance-001/optics/provisional-source-and-artifact-receipt.json) after recovery and matched. The receipt distinguishes source bytes at archival from earlier measurements and explicitly sets exact_head_qualification to false. Living and runtime integration subsequently changed. These records remain provisional development evidence. The separate corrected Windows campaign below repeats the committed probe and preserves its own source identity and captures; it does not relabel the earlier Linux observations.

An import failure was also investigated before executor loss. Fresh baseline and fresh current-source copies imported successfully; the original path later imported successfully after graphical processes stopped and generated cache state was cleared. A separate native run had reported a corrupt shader-cache read following process termination. This implicates local cache/process state without proving a specific engine defect. No error suppression or relaxed package gate was introduced. These diagnostic logs were also transient and are not claimed as archived evidence.

## Corrected Windows candidate: exact evidence

The corrected evaluator is source `ab7cc9df4a9349252b798e9b726e081acdc32f28`, tree `e682a5e7e7ae546b9d0576f8ac1ff5cee5d1cb18`. [Windows run 46557504481](https://github.com/techrote/Xenovection/actions/runs/46557504481) passed all **132 qualification stages**. The extracted native optical suite passed **47/47 checks**; the original log, causal receipt and all nine PNGs are retained in [final evidence](../../evidence/phenomena-renaissance-001/windows-attempt-3/README.md).

The field disturbance changed **199,376 pixels** in the volume-only witness. Its coupling-zero control changed **zero** pixels, and the opaque foreground comparison preserved all **1,600** sampled central pixels exactly. These comparisons support real field-to-density coupling and the tested opaque-depth behaviour. They do not validate transparent multi-hit transport or calibrated physical optics.

The complete candidate also passed **102 native GUI checks / 203 input events**, **112 source and 112 extracted stroke/replay checks**, and a **22-check cross-domain soak**. The soak delivered **18,000 phenomena steps at 30 Hz, equivalent to 72,000 shared graph ticks at 120 Hz, over 600 simulated seconds**. Its wall duration was 80.175971 seconds; it was not ten minutes of GPU uptime. Fixed resource identities, bounded state and the object tail remained stable. Exported static-allocation counters reported zero and are unavailable measurements; no zero-memory claim is made.

### Final volume cost and controls

The frozen Fog Skeleton comparison holds the global tier, camera, clocks, field digest/topology and **120 phenomena steps** fixed. Film is absent. Each case has **40 optical history steps, 23,040 field samples and 82 texture uploads**, with identical history mean/peak. Only proxy visibility and the 16/28/40 sample budget change. The FULL case reports 749 uniform writes versus 750 in the others because of the post-prewarm tier override; uniform-write counts are not an equality requirement.

| Volume | Wall p50, ms | Wall p95, ms | Wall p99, ms | Software render mean, ms | Total draws |
|---|---:|---:|---:|---:|---:|
| Disabled | 23.981 | 24.505 | 25.129 | 19.879 | 1 |
| 16 samples | 79.329 | 80.074 | 80.483 | 73.403 | 2 |
| 28 samples | 114.398 | 115.334 | 117.354 | 107.536 | 2 |
| 40 samples | 149.226 | 150.846 | 152.502 | 141.816 | 2 |

The target is **1000 × 625 actual pixels**, within a logical 1440 × 900 canvas. Each profile has 90 measured frames following 30 render warmup frames. Device: **llvmpipe (LLVM 23.1.6, 256 bits)** with four software threads on a four-logical-processor **AMD EPYC 7763** runner. Every corresponding engine log reports fallback to **VSync Enabled**. Wall samples include presentation and scheduling; the software-renderer timestamps are not TITAN RTX measurements.

The earlier Windows baseline used an EPYC 9V45 host. Its faster measurements are not a cross-candidate performance regression comparison. [Raw final profiles and logs](../../evidence/phenomena-renaissance-001/windows-attempt-3/volume/) and the [independent control audit](../../evidence/phenomena-renaissance-001/windows-attempt-3/volume-comparison.json) preserve the exact scope.

### Final native-image review

All twelve gallery originals, two contact sheets, two actual GUI views and nine optical witnesses are preserved byte-for-byte with their [image identities](../../evidence/phenomena-renaissance-001/windows-attempt-3/image-index.json). The optical specialist reviewed the final full-resolution Bloom, Reef, Estuary, Fog and Defect images directly; this is cloud-side curation, not owner acceptance.

| Scene | Disposition | Observation from the final original |
|---|---|---|
| [Optical Bloom](../../evidence/phenomena-renaissance-001/windows-attempt-3/gallery/phenomena-optical_bloom.png) | **PROMOTE** | Folded lobes form a coherent silhouette while fine internal field threads remain readable through the spectral layer. |
| [Spectral Reef](../../evidence/phenomena-renaissance-001/windows-attempt-3/gallery/phenomena-spectral_reef.png) | **CANDIDATE** | Living traces and film response coexist clearly, but the perforated rectangular film remains compositionally dominant. |
| [Luminous Estuary](../../evidence/phenomena-renaissance-001/windows-attempt-3/gallery/phenomena-luminous_estuary.png) | **CANDIDATE** | The field, living structures and optical layer visibly meet; bright transport bands dominate subtler material. Retain as a dense composition and stress scene. |
| [Defect Loom](../../evidence/phenomena-renaissance-001/windows-attempt-3/gallery/phenomena-defect_loom.png) | **GALLERY** | Fine stratified fringes and winding phase structure make a distinct perceptual experiment, without a scientific interpretation. |

Fog Skeleton keeps the filament structure visible through bounded soft condensations. The native causal witness establishes that field disturbance affects those densities; the imagery should not be described as a numerical fluid simulation.

Independent Ubuntu archival review and a separate local static inspection agreed on the unchanged inner evaluator SHA-256 `86d8d59a430fcad0789bdfb0152508e967ef683ee70b02e592dac9092afe3ef0`. Package inspection verifies custody, not aesthetic acceptance. The candidate remains **Draft/HOLD for owner Windows 11 / TITAN RTX visual, performance and interaction evaluation**.

## Preliminary software-renderer cost observations

The table below records the earlier isolated frozen-volume experiment at 1000 by 650 pixels, with 45 measured frames and four llvmpipe software threads. Its four raw JSON receipts and original probe survived and match the archival hashes in the development evidence directory. It predates the final zero-coupling fix and is retained only as historical development evidence. The latest exact-source comparison is reported above.

| Volume | Frame p50, ms | Frame p95, ms | Software GPU p50, ms | Proxy draws |
| --- | ---: | ---: | ---: | ---: |
| Disabled | 13.260 | 16.316 | 8.310 | 0 |
| 16 samples | 49.918 | 59.130 | 44.646 | 1 |
| 28 samples | 74.748 | 85.685 | 68.799 | 1 |
| 40 samples | 93.731 | 109.023 | 88.134 | 1 |

The observed cost increases justify strict budgets and an immediate volume-off comparison. These are CPU software-rasterizer measurements, not physical GPU estimates. Frame tails, screen coverage, transparent overlap and depth-copy cost must be assessed on the owner machine.

## Experimental disposition

**PROMOTE:** spatially accumulated optical matter; field-driven bounded atmosphere; Optical Bloom; explicit volume-off and bounded tiers; native coupling and opaque-depth controls.

**CANDIDATE:** Spectral Reef and Luminous Estuary remain in the evaluator for owner composition, visual-balance and performance assessment. Their reusable film mechanisms remain available.

**GALLERY:** Defect Loom's deliberately synthetic phase-fringe vocabulary. Its value is perceptual behaviour and material history, with no scientific interpretation.

**REJECT:** the initial independent global-spiral density formula. It produced a generic halo disconnected from the actual field. The retained approach samples circulation and pressure from the field component and supports a zero-coupling negative control.

No visual acceptance or mainline promotion is implied. The final evidence above identifies its exact source commit and tree, preserves package custody, and keeps Windows 11 / TITAN RTX review pending.
