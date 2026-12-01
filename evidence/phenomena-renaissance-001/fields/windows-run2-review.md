# Field review — Windows qualification run 46553284106

## Evidence boundary

This review concerns source `b891be6c46e4fc9376d96b12980b8566c0fa0dc5`, tree `a24f3c628d93d60a5880da3be0e18d31724714a1`, in [successful Windows run 46553284106](https://github.com/techrote/Xenovection/actions/runs/46553284106), artifact `15445435373`. It does **not** qualify the later `ab7cc9df4a9349252b798e9b726e081acdc32f28` source.

The five original `phenomena-<id>.png` captures and matching JSON profiles were inspected. Actual render targets were **1000 × 625 pixels**, using Godot 4.7.2 Forward+ Vulkan on Windows llvmpipe LLVM 23.1.6 with four software threads. The driver reported fallback from requested VSync Disabled to Enabled. Each profile contains 90 measured frames. Captures were made at frame 45, before the 60-frame warmup ended; the measured interval therefore depicts later evolution than the still image. These are cloud rendering observations, not TITAN RTX performance or owner aesthetic acceptance.

## Visual dispositions

| Scene | Disposition | Finding from the original capture |
|---|---|---|
| Vortex Lattice | **PROMOTE** | Four coherent centers, connecting paths and separated fine trajectories remain legible. The subdued atmospheric layer preserves the filament structure. |
| Atmospheric River | **CANDIDATE** | Five coherent streams read clearly, but the 112 retained filaments merge into bright ribbon cores across much of their length. The default view has insufficient visible depth and fine detail for a flagship standalone scene. Retain its transport mechanism for compositions. |
| Pressure Garden | **PROMOTE** | The oval pressure skeleton and pink living threads remain visually distinguishable. This is the strongest field/life composition among these five captures. |
| Defect Loom | **GALLERY / LAB** | The central defect and broad spectral bands are legible across the fine sheet threads. It contributes a distinctly different perceptual experiment and merits retention without implying physical optics. |
| Fog Skeleton | **CANDIDATE** | Soft mist adds depth while the fine vortex skeleton remains visible. The density lobes should be described as a sampled-field response inside an analytical volume envelope, not exact fog streamlines. |

These decisions concern the authored compositions. Atmospheric River's downgrade does not reject the underlying transport component.

## Measured costs

Wall frame times below are milliseconds; draw counts cover the whole displayed composition.

| Scene | p50 | p95 | p99 | 3D draws |
|---|---:|---:|---:|---:|
| Vortex Lattice | 103.783 | 107.367 | 137.259 | 2 |
| Atmospheric River | 47.461 | 49.995 | 51.892 | 2 |
| Pressure Garden | 74.475 | 86.876 | 118.737 | 7 |
| Defect Loom | 29.647 | 31.760 | 32.762 | 2 |
| Fog Skeleton | 75.965 | 77.345 | 78.574 | 2 |

Every field retained its meshes with `geometry_builds = 1`, 96 segments per strand, and no field-owned screen/depth copy. Field update p95 ranged from 43 to 49 microseconds. Pressure Garden's complete application-update p95 was 16.382 ms; its wall-time tail deserves owner evaluation. Software renderer timing dominates these measurements. The 90-frame p99 is a short-window tail sample, not a long-run reliability estimate.

The Fog Skeleton volume control held full field topology, the field state digest and 120 shared ticks constant:

| Volume condition | Wall p50 (ms) | Wall p95 (ms) |
|---|---:|---:|
| Disabled | 15.007 | 15.666 |
| 16 steps | 49.699 | 51.151 |
| 28 steps | 72.772 | 74.390 |
| 40 steps | 94.344 | 95.632 |

FULL's 28-step volume added approximately **57.8 ms** to the median software wall frame in this controlled comparison. The technique has a strict work budget; it is not inexpensive. The `render_gpu` timestamps here describe llvmpipe execution, not a physical GPU.

## Reusable final-run review checklist

- Verify the final package and receipts name source `ab7cc9df4a9349252b798e9b726e081acdc32f28` and tree `e682a5e7e7ae546b9d0576f8ac1ff5cee5d1cb18`; preserve run2 as separate baseline evidence.
- Inspect all five original final PNGs, not only contact sheets. Check fine trajectories, field centers, pressure/living separation, defect continuity and mist occlusion. Evaluate Atmospheric River's standalone legibility explicitly.
- Compare appearance qualitatively across runs: wall-clock-driven capture timing can expose different phases, so exact pixel equality is not an appropriate cross-run aesthetic gate.
- Read actual render-target dimensions, device, software flag, effective VSync/fallback from the engine log, sample count, p50/p95/p99, draw counts and application-update tails. Do not extrapolate software timings to TITAN RTX.
- Confirm each field still reports one geometry build, two persistent meshes, FULL's 96 segments, and its recipe's retained strand count: Vortex 144, River 112, Pressure 92, Defect 144, Fog 72. Field-owned screen/depth copies should remain false.
- Confirm the four volume controls preserve the same field digest and 120 ticks, keep field tier 1 and film disabled, and change only volume enablement/ray budgets 0, 16, 28 and 40. Report the marginal cost as well as absolute frame times.
- Verify the exact final input receipt includes the new held-left-drag → Escape → continued held-motion regression: authoring ends before mouse-up and no additional samples, history or numerical interventions appear. Preserve all earlier input gates.
- Keep the local 58/58 native field witness scoped to its recorded `dcb89dea4db486947c83a2e6c4e30f909f33c3a9` source. Do not relabel it as a final-source rerun; cite final extracted contracts and graphical receipts separately.
- Preserve Draft/HOLD and owner Windows 11/TITAN RTX visual, interaction and performance evaluation as outstanding.
