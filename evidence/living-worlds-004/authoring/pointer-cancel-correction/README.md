# Escape closes all simultaneous pointer owners

The focused native regression passes **47/47 checks with 75 input events** after the correction. Against the frozen third-candidate application, the same checked behavior passed **39/47** and exited with code one. All eight failed assertions arise from Escape releasing camera navigation while leaving a simultaneous paint or source-selection owner active. The before and after receipts remain intact.

## Bounded correction

The camera still releases its pointer immediately when Escape arrives. It now leaves that key event available for Main's common release action, which closes a concurrently active paint stroke or source-selection drag. The sole product edit removes the camera's early event-consumption call and documents why Escape must continue through the normal route. There are no numerical-model, format, tool-binding or modal-policy changes.

The correction and production test are committed as `e37861ff3a4fcbc20d03e11b8ae6edd80d78f499`, based directly on third candidate `d8d3121ee43718cf8e37bf9fae913415b863872e`. Exact source/application/probe hashes are recorded in `context.json`. The after execution used the same working contents immediately before that commit, rather than an exported executable with a fabricated build identity.

## Covered input paths

- A held left-button paint stroke with ordinary Escape.
- Simultaneous left-button painting and right-button flight, then Escape.
- Simultaneous left-button painting and middle-button orbit, then Escape.
- The nearby Browse and Help opening paths with simultaneous owners.
- Explicit application-focus-out and window-focus-out notification controls.
- Simultaneous source selection and right-button flight, including delayed release after Escape.
- Ordinary camera-only Escape, repeated Escape with no active owner, and a fresh left-button press that intentionally starts another accepted stroke.

For each painting case, cancellation occurs while the left button remains held. Continued held motion after the existing sampling interval must preserve exact numerical signatures, authored history, source selection, clock values and camera pose. Subsequent button releases must retain the same state. This checks actual evolution and edits, not only final ownership booleans. The immutable scientific source is also checked.

The focus-out cases are deliberately injected **Godot lifecycle notifications**, as labelled in every receipt. They do not claim a physical operating-system alt-tab test. Pointer events, Escape, Browse and Help use native Godot event dispatch. The run uses Linux llvmpipe software Vulkan and Dummy audio; it establishes no physical-device performance result or Windows execution claim.

## Before/after receipt detail

The before run exposes both extra painting after Escape and a cancelled source selection being committed on its later release. Browse, Help, focus notifications, ordinary single-owner cancellation and fresh authoring already pass in that run.

The retained before probe captures its field named `after_motion` after delayed button releases. The production probe now records `after_motion` immediately after held motion and adds a distinct `after_release` observation. Its behavioral assertions and count are unchanged. Both exact probe versions are identified so that this small receipt correction is not mistaken for a change to the tested cancellation requirement.

The initial two-sequence adverse discovery is separately retained in `../pointer-cancel-adverse/`. These records remain distinct from the frozen third candidate's broad Windows campaign. The new `tests/gui_pointer_cancel_probe.gd` is intended for the successor's extracted native qualification.
