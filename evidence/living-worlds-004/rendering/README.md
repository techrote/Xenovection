# Living Worlds 004: native rendering development evidence

This is development evidence from the rendering worktree, **not owner acceptance,
an extracted-package qualification, or a TITAN RTX performance claim**. The
application remains Draft/HOLD. The integration branch must qualify its own final
source and extracted package separately.

## Environment and source identity

The host executed Godot `4.7.2.stable.official.ed1daf0bf`, native X11, Vulkan
1.4.305, Forward+, using Mesa **llvmpipe (LLVM 19.1.7, 256 bits)**. This is a real
native graphics path on a software device. The initial attempt lacked a Vulkan
ICD and fell back to OpenGL; that attempt was not treated as Forward+
qualification. The working ICD came from Debian's `mesa-vulkan-drivers`
`25.0.7-2+deb13u1`, extracted without replacing the system libraries.

Development checkpoints:

| Change | Rendering commit | Witness |
|---|---|---|
| Exact CPU field geometry cache | `9406098` | 101 checks, 19,008 exact sample pairs |
| Optical nodal texture addressing | `f7b6c67` | 60 native checks, 3,233 sampler points |
| Literal habitat scalar views | `8524094` | Initial 13 headless / 38 native checks |
| Deterministic pressure blend order | `fcee22f` | 3 headless / 15 native checks |
| Profile-only terrain edge feather | `10c2e06` | 15 headless / 52 native checks |
| Complete governed transparent stack | `17486ed` | 11 headless / 84 native checks |

The habitat API came from the simulation lane's `ce9ca86` (locally cherry-picked
as `0c31773`). The profile-only edge-feather binding came from `d539740` (locally
`7296752`). These equivalent cherry-picks must not be applied twice. Later
habitat checks here include the edge-feather prototype and therefore are
explicitly distinguished from the initial habitat checkpoint.

## Exact field sampling cache

`tests/test_field_sampling.gd` retains the analytical reference equations from
`2797cd50aedac390d70367c62e477795d587cc51`. Four field families, three seeds, eight
clock boundaries and 198 positions produce **19,008 pressure/velocity pairs with
zero differences**. Direct public clock/seed restoration invalidates the cache.
The four-second pressure-to-optical trajectory remains byte-identical.

The cache stores seven coherent centers keyed by the exact clock and seed. It
does not quantize time or change the analytical model. The preliminary timing
run in [field-cache-checks.log](field-cache-checks.log) alternates reference and
candidate for seven trials per family, each with 3,168 sample pairs. Reference /
cached median microseconds were 15,444 / 7,754; 7,062 / 6,087; 41,317 / 35,366; and
8,745 / 7,566. Other development work shared the CPU, so these local measurements
are supportive mechanism evidence, not a controlled whole-application speed
claim.

## Optical node coordinates match the numerical grid

The optical history stores endpoint nodes: position `x / (N - 1)`. A normalized
GPU texture coordinate addresses texel centers with a different convention.
`nodal_grid.gdshaderinc` maps the finite domain to the actual texel centers,
including clamped edges. Film displacement, film shading and volume history use
the same mapping. The living habitat's cell-centered grid retains its existing
addressing unchanged.

A native HDR viewport compares actual texture samples with the CPU bilinear
sampler across 3,233 points, including outside-domain coordinates. Maximum
history error is **0.000486688** and maximum signed-pressure error is
**0.000975930**, consistent with RGBH readback precision. The retained old-UV
adverse control reaches **0.0818610** maximum error. The existing optical
coupling, opaque-depth and camera-return checks also pass. See
[optical-graphics.json](optical-graphics.json) and
[optical-contracts.log](optical-contracts.log).

The initial harness expected RGBAH specifically, but the native opaque HDR
viewport returns RGBH. Numerical checks already passed; the harness was corrected
to accept either legitimate half-float format. No image was synthesized or
substituted for this witness.

## Literal habitat inspection

Material, Resource, Signal, Deposits and Scars use the existing terrain mesh,
shader and RGBA simulation texture. The four diagnostics share a normalized
dark-blue / cyan / amber scale. They bypass artistic film amount, the shared
optical transform and terrain edge feather. Canopies retain their own materials.

The latest [habitat witness](habitat-graphics.json) passes **15 headless / 52
native checks**. Returning to Material recovers the exact frozen image. Changing
resource alters 45,974 pixels in Resource and zero pixels in the three negative
control channels. A real hosted cut changes 23,668 Scar pixels, with exactly zero
distant mean error. State digests, authored snapshots, retained objects and the
immutable specimen hash remain unchanged by view switching. Film zero and
artistic optical mix one leave diagnostic pixels unchanged.

![Actual resource and scar channels before and after local numerical interventions](habitat-montage.png)

## A transparent-order bug found by the rejected GPU experiment

A proposed extension uploaded seven CPU centers as shader uniforms to avoid
repeating trigonometry per vertex. The candidate's numerical state matched, but
CPU-to-GPU rounding moved a few very thin raster edges. The initial four-family
comparison passed its stated float-projection tolerance.

A paired timing run unexpectedly produced a much larger Pressure Membrane
image difference. This was traced to an **existing equal-depth transparent sort
tie**, not to center displacement: the membrane and filaments have identical
custom bounds and both previously used render priority zero. Visibility history
could swap their blend order. The first image is byte-identical to explicitly
drawing the membrane before lines; the adverse image is byte-identical to
explicitly drawing it after lines. [Order attribution](uniform-experiment/order-attribution.json)
retains the hashes of these exact matches.

The retained fix gives the pressure membrane priority -1, between the atmosphere
at -10 and filaments at zero. Three native parent/child visibility round trips
now return exact pixels. Forcing the adverse order changes **135,126 pixels**;
restoring the governed order restores the image exactly. Numerical state and
topology do not change. See [field-compositing.json](field-compositing.json).

![Governed pressure blend order and the adverse surface-on-top control](pressure-compositing-montage.png)

Terrain-removal controls later exposed the same class of tie across the complete
composition. Giving terrain priority -2 alone reduced the discrepancy but left
5,781 changed pixels in other overlapping layers. The retained solution governs
the entire artistic stack:

| Layer | Priority |
|---|---:|
| Bounded atmosphere | -10 |
| Persistent terrain | -2 |
| Pressure surface | -1 |
| Standalone optical film | 0 |
| Living canopies | 1 |
| Field filaments | 2 |
| Living filaments and stems | 3 |

Shared-material stems and optical films receive tiny instance sorting offsets
to break residual ties. Optical film bounds conservatively include their old
bounds while placing the sorting center at each authored Z layer. The two films
still share one mesh and one material. This is an explicit artistic compositing
convention, not a claim of sorted multi-hit transparent transport.

The permanent `test_phenomena_compositing.gd` witness passes **11 headless / 84
native checks** at source checkpoint `17486ed`. It hosts inherited Pressure
Garden with the supported two-film option enabled, and Spectral Reefs, through
the real application. Removing every tested layer changes more than 1,000
pixels; the weakest removal control changes 14,679 pixels. All eleven visibility
returns, the opposite-camera optical returns, camera restoration, Material
restoration and whole-domain returns have **zero maximum image error**. All
1,600 sampled opaque foreground pixels remain exact in both compositions. State
digests, authored recipes, meshes, material identities and texture uploads are
unchanged. See [hosted-compositing.json](hosted-compositing.json) and its
[source/capture manifest](hosted-compositing-source.json). The isolated pressure
witness reran **15/15** with an identical numeric receipt, and the existing
optical suite reran **60/60** after the complete ordering change. The latter
retains its exact coupling-zero and opaque-depth negative controls, native nodal
sampling errors and camera-return result; see [optical-final-order.log](optical-final-order.log).

![Two complete hosted compositions covered by exact native round-trip checks](hosted-compositing-montage.png)

The broader GPU uniform optimization was **not retained**. Five alternating
trials per family, ten warm-up frames and forty measured frames per version used
a frozen 1000 × 650 viewport with VSync disabled and no other team engine runs.
Median-of-trial native render p50 values were:

| Family | Original shader, ms | Shared centers, ms |
|---|---:|---:|
| Vortex Lattice | 33.027 | 28.020 |
| Atmospheric River | 29.467 | 28.360 |
| Pressure Membrane | 38.779 | 40.808 |
| Defect Loom | 33.849 | 33.842 |

The benefit was not general, paired tails were noisy, and the static rendering
measurement excludes extra CPU upload cost. The final shaders retain their
original analytical center equations. The candidate patch, exact test harness,
all raw trials, initial visual result and failed timing-run result remain in
[uniform-experiment](uniform-experiment/). The original paired visual failure is
not relabeled as a passing qualification.

## Late-world exploration and terrain boundary prototype

[late-worlds.json](late-worlds.json) and the montage below show all eight new
worlds after **90 simulated seconds**, 2,700 fixed 1/30-second application ticks,
with no intervention. This is not ninety wall-clock seconds of real-time
performance. Source files changed while this exploratory process was running;
the images therefore are not an exact-head qualification.

All outcomes were retained. Dormant Basin reached zero living organisms, zero
dormant propagules and zero living segments; only its pressure field remains.
The other images reveal both strong fine structures and conspicuous rectangular
terrain boundaries. Extinction was not replaced with an artificial survivor.

![All eight late worlds, including the extinct Dormant Basin](late-worlds-montage.png)

A separate four-profile capture compares terrain present, removed and feathered
at the same frozen numerical state. The prototype fades only the outer 3.5% of
the normalized terrain domain for the eight new profiles. It changes opacity
after artistic optical shading, not geometry, numerical deposition, resources,
scars or their boundary conditions. Inherited recipes default to zero feather.

The native controlled fixture changes **35,819 boundary pixels**, with **zero
maximum interior error**. All four diagnostic channels remain pixel-identical
when the feather is toggled. This deliberately retains the broad accumulated
mineral material in late Reefs and Archipelago; it only softens the visible cut
edge. The [matched four-world comparison](terrain-feather.json) also preserves
exact pixels in the central 400 × 240 crop of each 1280 × 800 image. Source
hashes, numerical digests and authored recipes remain unchanged throughout those
runs.

The initial capture sequence hid the terrain for a removal control before
turning on feather. Reinsertion exposed additional existing transparent-order
ties in the full composition, so its initial before/after pair was confounded.
Those [adverse round-trip measurements](terrain-visibility-adverse.json) are
retained. The montage below instead pairs the later zero-feather image with the
feathered image; those two views share the same visibility history and differ
only in the presentation uniform. [Image hashes](terrain-source-image-hashes.json)
and the [capture script](terrain-feather-capture.gd.txt) preserve this provenance.

![Matched terrain opacity boundaries in four late worlds](terrain-feather-montage.png)

## Reproduction

Headless contracts:

```sh
godot --headless --path app --script ../tests/test_field_sampling.gd
godot --headless --path app --script ../tests/test_field_compositing.gd
godot --headless --path app --script ../tests/test_living_habitat.gd
godot --headless --path app --script ../tests/test_phenomena_compositing.gd
```

Native controls use `tools/run_graphical.py` with a valid Vulkan ICD and the
matching library directory, then Godot `--path app --rendering-method
forward_plus --rendering-driver vulkan --audio-driver Dummy` and the test script.
Pass `--field-compositing-graphics`, `--habitat-graphics`, or the existing optical
graphics flag after Godot's `--` argument boundary. The complete hosted witness
uses `--compositing-graphics --compositing-output=OUTPUT_DIRECTORY` and writes
`phenomena-compositing.json`. A headless success is never
reported as graphical qualification. These checks do not establish owner-GPU
throughput, physical monitor appearance or long-duration driver stability.

## Capture health and opaque negative controls

The first Windows candidate's final audit incorrectly rejected four intentionally
uniform full-frame depth controls. Its failure remains recorded. The new
[source-bound expectation and adverse PNG contracts](capture-health/README.md)
accept only those four fully validated controls, while ordinary red/black frames
still fail. The new local native witness passes84/84 and its complete40-image
audit passes with exactly four declared expectations.
