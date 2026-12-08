# Portable numerical reference

`living-worlds-004-linux.json` is an ordinary, strictly validated version 2 timeline recorded on Linux with the integrated Living Worlds 004 numerical implementation. It contains 32 events, 30 numerical ticks, two initial carve samples and 456 exact binary64 values. The separate origin record identifies the source application tree, engine, generator and exact file SHA256.

`tests/test_timeline_cross_platform.gd` imports this fixed file and reports **MATCH** or **MISMATCH** for its three final signatures. The origin file is never regenerated during qualification. Valid file handling and a completed replay are mandatory; the cross-platform numerical comparison is an observation reported separately. The ordinary `test_phenomena_timeline.gd` suite still requires exact same-platform round trips and equal continuation across all twenty phenomena.

Run the witness from a source checkout:

```sh
godot --headless --path app --script ../tests/test_timeline_cross_platform.gd -- --output-prefix=/tmp/timeline-reference
```

The packaged qualification runner stages both JSON files in `res://qualification/fixtures/`, beside the exact copied test script. The test locates the fixture relative to itself, so the same script runs from source and the extracted evaluator. Its log line begins `PHENOMENA_CROSS_PLATFORM_WITNESS`; the optional output prefix also creates a JSON receipt.

The reference generator requires an explicit new output path and refuses to overwrite an existing file:

```sh
godot --headless --path app --script ../tools/generate_timeline_reference.gd -- --output=/tmp/new-reference.json
```

Generate a new baseline only as an identified model-version change with fresh provenance. Replacing the Linux-origin expected result with a platform's locally regenerated result would erase the independent comparison. A mismatch in this witness does not make a replay appear verified in the application: the normal UI holds that result paused and labels the failed numerical verification.
