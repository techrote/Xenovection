# Explicit opaque controls in the capture health audit

The first Living Worlds 004 Windows candidate **remains FAILED**. Run
`47971189215`, source `fffcda35b5495cba3eab0f45c1eca065a35fcce9`, completed 176
qualification stages before the last image audit failed. Its four failures were
the deliberately full-frame opaque foreground cards in the complete compositing
witness. The other 178 images passed the original audit.

Direct decoding of all four failed images found the same 1000 × 650 RGB image:
every pixel is `(185, 15, 6)`. Both with-phenomena and without-phenomena captures
are identical. The full-scene baselines and final returns are nonuniform and
match exactly within each scene. This is the intended opaque-depth negative
control: the card must hide every transparent phenomenon. The audit incorrectly
applied an ordinary-scene nonuniformity condition to this declared control.

The outer archive is 88,687,628 bytes, SHA-256
`c422248f42fe0c3e2662bbf1d9ffedaac64b258d71533fd7ebb9be4237d0ae6a`.
[First-candidate review](first-candidate-review.json) retains the individual
image hashes, original failure list and ZIP member timestamps. The artifact has
186 PNGs because the workflow creates four contact sheets **after** the
182-image audit, even when qualification fails. Those sheets were already in
the downloaded ZIP. A default-policy replay checks all 186 images and rejects
the same four. All original 182 file hashes, pixel hashes, dimensions and
statuses remain identical. Floating statistics serialized on Windows and Linux
can differ in their last decimal digit; no exact cross-platform scalar claim is
made.

## Bounded change

Code commit `9aeee507257956b302824a60ef41b8507565f1e0` keeps the ordinary image
policy intact. The default invocation still rejects every uniform image.
`--opaque-compositing-controls` enables a separate expected-image rule for only
these exact four paths:

- `phenomena-compositing-witness/pressure_garden-foreground-control.png`
- `phenomena-compositing-witness/pressure_garden-foreground-phenomena.png`
- `phenomena-compositing-witness/spectral_reefs-foreground-control.png`
- `phenomena-compositing-witness/spectral_reefs-foreground-phenomena.png`

Acceptance requires the new complete compositing receipt, a committed source
and tree identity matching the executing application's embedded build, native
Forward+ Vulkan qualification, all 84 checks, no failures and the required
numerical/resource/authored-state and visibility/camera/depth relations. The
receipt binds all 40 expected PNGs to decoded dimensions, file hashes and pixel
hashes; no expected image may be missing. Every unoccluded image still passes
the ordinary nonuniformity audit. Baseline/final pixels and each opaque pair
must match exactly.

Every foreground pixel is independently decoded and checked, including its
alpha. RGB8 must be within red 180–190, green 12–18 and blue 3–9, with alpha255.
The observed value on both native Linux and Windows paths is `(185,15,6)`;
these small intervals allow quantization variation. A generic red frame,
incorrect colour, transparent pixel or one corrupt pixel missed by the usual
stride samples does not pass. The receipt explicitly lists the four accepted
expectations separately from their failed ordinary-scene nonuniformity status.
No change was made to the foreground mesh, material, viewport or rendered scene.

## Verification

[The PNG fixture contracts](contracts.json) pass **31/31**, with no engine
errors. They cover ordinary healthy/red/black images, the explicit opt-in,
missing or malformed receipts, absent/mismatched source identity, failed or
headless witnesses, altered hashes, refreshed-but-unequal pairs, wrong colours,
a single corrupt or transparent off-stride pixel, missing expected images,
unhealthy unoccluded controls, failed restoration, incomplete relationships,
wrong dimensions and a similarly named file outside the exact allowed path.
Fixtures are removed afterward. Their synthetic metadata is a validator test,
not a rendering qualification.

The first contract attempt rejected its two valid fixtures because JSON arrays
contain floating-point values while the direct expected dimension/priority
arrays contained integers. [The adverse result](initial-contracts-adverse.json)
and log remain. The correction compares each numeric element without narrowing
or truncating it. Malformed JSON also uses the parser's returned error rather
than emitting an expected engine error into a passing contract log.

The [new native witness](native-compositing.json) passes **84/84** on Godot
4.7.2, Vulkan Forward+, Linux llvmpipe LLVM19.1.7. Its four foreground PNGs are
byte-identical to the first Windows candidate's controls. The actual audit
wrapper then passes **40/40**, with exactly the four expected controls listed
in [native-capture-health.json](native-capture-health.json). All source hashes
remain unchanged across the native run. The retained opaque PNG is one of the
actual images; the full native image set remained available for local audit,
while its complete manifest avoids duplicating forty full-resolution images
in source control. The Windows qualification artifact retains its originals.
These local checks do not convert the failed Windows candidate into a pass and
do not establish hardware-GPU performance.

Reproduce the fixture contract:

```sh
godot --headless --path app --script ../tests/test_capture_audit.gd -- \
  --capture-contracts-output=OUTPUT
```

For native qualification, run `test_phenomena_compositing.gd` with the existing
`--compositing-graphics` flag and output to `OUTPUT/phenomena-compositing-witness`,
then run the auditor from the same source-bound build:

```sh
godot --headless --path app --script ../tests/verify_captures.gd -- \
  --capture-directory=OUTPUT --opaque-compositing-controls \
  --output=OUTPUT/capture-health.json
```

The executing build must have its package-generated `res://build_info.json`;
a working-tree label cannot authorize this exception. The 11-check headless
compositing test remains available and explicitly has no graphical status.

## Receipt persistence

A separate [real file-size fault](write-failure/README.md) exposed false audit
success after an output short write. The wrapper now uses the existing verified
file boundary, reports a nonzero failed result and preserves the complete prior
receipt. The production CLI regression passes21 checks on POSIX, or15 portable
checks on Windows with the unavailable POSIX fault explicitly skipped.
