# Authoring and portable timeline evidence

These are identified source-execution witnesses during Living Worlds 004 development. They are not a substitute for qualification of the final integrated Windows package or physical owner hardware.

## Demonstrated defect and correction

The first native timeline probe passed 28 of 30 checks: real recording controls, viewport input, both file dialogs and cancellation worked, but a 254-tick take reconstructed a different numerical digest after JSON import. The raw adverse receipt and its source context are retained. Full-precision decimal output alone was insufficient because Godot's JSON parser changed some binary64 inputs.

The exact-input correction stores a bounded little-endian binary64 sidecar and validates its relationship to the readable numbers before use. It also strengthens the three final signatures to include fractional clock remainders, effective source configuration and causal observation state. The subsequent **native probe passed 30/30 checks**, with 64 dispatched input events and a 246-tick take imported through the ordinary file dialog. All three strengthened signatures matched. The two takes have different lengths because real graphical input and live clock cadence determine their duration; this is a functional correction witness, not a matched performance comparison.

The screenshot was visually inspected: the ordinary Phenomena rail exposes recording, replay and import/export controls; it reports a verified numerical result and the saved file path. The thin field lines and living structure remain visible. Its low frame rate is explicitly hosted software Vulkan, not an owner GPU measurement.

## Independent numerical and file checks

`binary64-file-matrix.json` records **155/155 checks**. Across all twenty phenomena, 4,000 random binary64 replay scalars passed through actual file writes and reads. The decimal-only control changed 559 scalar bit patterns; the exact sidecar changed none. Every scene reproduced its final numerical signatures and continued identically for seven further ticks under equal inputs. Malformed inputs, contradictory binary sidecars, invalid ordering, cancellation, atomic save backup behavior and ineligible audio clock states were independently checked.

The maximum-format witness contains 20,000 events and 2,048 authored samples in 11,851,902 bytes. Its recorded validation time is descriptive for that execution; its synthetic expected digest was deliberately not presented as an executed numerical result. The native and matrix contexts name the precise authoring/application revisions and distinguish them from later cumulative changes.

Cross-platform file compatibility still requires explicit final-state verification. No Linux-versus-Windows arithmetic identity or physical audio playback claim is made by these local receipts.
