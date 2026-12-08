# Fields: implementation, budgets and limits

**Qualified application:** `ab7cc9df4a9349252b798e9b726e081acdc32f28`, tree `e682a5e7e7ae546b9d0576f8ac1ff5cee5d1cb18`, [Windows run 46557504481](https://github.com/techrote/Xenovection/actions/runs/46557504481). The [run2 review](../../evidence/phenomena-renaissance-001/fields/windows-run2-review.md) remains a separate `b891be6c46e4fc9376d96b12980b8566c0fa0dc5` baseline. FOUND-002 remains the accepted foundation; this renaissance is **Draft/HOLD**, without mainline merge or owner acceptance.

## Four governed field families

[FieldDynamics](../../app/phenomena/field_dynamics.gd) supplies four synthetic weather families:

- **Vortex Lattice:** four alternating-polarity cores orbit and change separation. Helices and connecting strands share their centers.
- **Atmospheric River:** five depth-separated stream bundles carry travelling intensity pulses through a slower moving front.
- **Pressure Membrane:** three moving pressure centers and local disturbance waves deform an elliptical drum; fine stress threads retain its structure.
- **Defect Loom:** two moving phase defects distort a continuous sheet. CHAOS changes bounded defect separation, motion and front spacing in both the sampled field and shader.

The [filament shader](../../app/phenomena/field_filaments.gdshader) evaluates authored curve templates on retained topology. These are **not numerically integrated streamlines**. CPU velocity and GPU geometry share centers, clocks, pressure and interventions. No fluid solver, conservation, true vortex merger or turbulence simulation is claimed.

## Time, memory and direct intervention

The [runtime](../../app/phenomena/runtime.gd) calls domains on the existing shared 30 Hz boundary. Field evolution and transport have separate phase accumulators; transport advances by `dt × (0.2 + FLOW × 1.6)`. Finite positive deltas cap at 0.25 seconds; FLOW ranges 0–2, other macros 0–1. Independent field, living and optical clocks support global pause and domain freezes. Under normal transport, nonpositive mapped clock rates freeze every new domain, including analytical fields; reverse does not unwind history.

**Phenomena history playback is capped at 4×.** Field uses the filament clock, living uses displacement, and optical history uses normal. Requests from 4× through 8× produce the same 4× history pace; the common clocks and synthesis retain their selected rates. This existing numerical policy is unchanged. The [actual Main rate witness](../../evidence/living-worlds-004/simulation/phenomena-rate-scope.json) records the separate clock and history increments, including slower and reversed rates.

At most **eight field impulses** coexist; a ninth evicts the oldest. Their positions clamp to ±(9, 6, 5), strengths to ±2. Velocity queries clamp positions to ±(18, 12, 10) and return vectors of length at most 4; sampled pressure clamps to ±3. Amplitude decays exponentially with rate `0.045 + (1 − MEMORY) × 0.65 + DECAY × 0.25`. Faded leading impulses are removed below magnitude 0.002. This transient memory does not grow geometry.

[Spatial input](../../app/main.gd) intersects the camera ray with the Z=0 authoring plane inside X±9, Y±6. Held strokes sample distinct positions no faster than once per 100 ms. Each 32-point chunk is one undo unit; the runtime retains at most 64 gestures and 24 undo snapshots. Crossing UI suspends sampling. Mouse release, focus loss and Escape end capture.

Disturb sends a shared impulse to available domains. Vortex increases field strength by 1.4 and sends a smaller optical disturbance; it does not create an additional persistent solver core. Plant/Feed affect living state. Carve damages living structure and sends negative optical/field disturbances. Undo, recall and restart reconstruct authored operations from initial conditions; they do not restore an arbitrary numerical checkpoint.

## Retained GPU geometry

Two ArrayMeshes are retained: the strand ribbons and pressure grid. The grid remains allocated when hidden. Shader animation, macros and impulses do not rebuild either mesh. A tier change may rebuild geometry while preserving clocks and impulses; applying a recipe resets initial state. Perspective-aware extrusion and fractional pixel coverage preserve thin lines. DENSITY selects a distributed subset without changing retained topology.

[Authored recipes](../../app/phenomena/scenes.gd) pin strand counts across tiers:

| Scene | Strands | Scene | Strands |
|---|---:|---|---:|
| Vortex Lattice | 144 | Atmospheric River | 112 |
| Pressure Garden | 92 | Dendritic Tide | 48 |
| Glass Mycelium | 48 | Signal Prairie | 60 |
| Colony Front | 32 | Spectral Reef | 48 |
| Optical Bloom | 72 | Fog Skeleton | 72 |
| Defect Loom | 144 | Luminous Estuary | 128 |

| Tier | Segments/strand | Pressure grid subdivisions | Retained vertices across recipes |
|---|---:|---:|---:|
| PERFORMANCE | 64 | 40 | 5,841–20,401 |
| FULL | 96 | 64 | 10,433–32,161 |
| EXCESS | 128 | 88 | 16,177–45,073 |

For N strands, S segments and R grid subdivisions, retained vertices are `2N(S+1)+(R+1)²`; triangles are `2NS+2R²`. Generic defaults 88/160/280 apply only without a configured count; the cap is 320. Field presentation uses one draw, or two for the pressure surface, with no field-owned screen/depth copy.

## Coupling and volume correspondence

Living samples field velocity and pressure. Optical history advects using these velocities on a 24×24 grid at 10 Hz, with bounded catch-up. Its 3D density envelope remains analytical. A circulation-like positional cross product used by one volume mode is **not measured vorticity**, and fog does not exactly trace the displayed strands. Isolation changes presentation. Wind freeze retains a stationary field as downstream input; disabling the field removes that input.

## Final visual review and measured cost

Final originals used **1000×625 pixels**, Windows llvmpipe LLVM 23.1.6 on AMD EPYC 7763, four threads, Vulkan Forward+, and 90 measured frames per scene. VSync fell back from Disabled to Enabled. Captures precede measurement. Run2 used EPYC 9V45; these are not controlled application-speed comparisons.

| Scene | Review disposition | Wall p50/p95/p99, ms | 3D draws |
|---|---|---|---:|
| Vortex Lattice | PROMOTE | 164.445 / 170.673 / 171.317 | 2 |
| Atmospheric River | CANDIDATE | 80.109 / 81.212 / 84.466 | 2 |
| Pressure Garden | PROMOTE | 122.908 / 153.432 / 156.627 | 7 |
| Defect Loom | GALLERY / LAB | 53.898 / 55.103 / 56.468 | 2 |
| Fog Skeleton | CANDIDATE | 119.725 / 125.962 / 126.595 | 2 |

Vortex centers and bridges remain legible; Pressure Garden separates pressure and living threads. Atmospheric River's filaments merge into five bright bands: retain transport, but consider standalone detail unfinished. Defect Loom adds perceptual variety; Fog needs owner curation.

The extracted native field witness passed **58/58**, and actual-input qualification passed **102/102** with 203 events, including held-stroke Escape cancellation. All five fields built geometry once; field update p95 is 41–52 microseconds. At identical field state and 120 phenomena steps, Fog's disabled/16/28/40-step volume medians were 23.981/79.329/114.398/149.226 ms. FULL therefore added about 90.4 ms in this software control. The ray budget bounds substantial software-rendering cost. These short-window software timings and screenshots do not establish TITAN RTX throughput, monitor appearance or interaction feel.

