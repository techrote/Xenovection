# User documentation review of the frozen fourth application

This is a source-bound documentation review of `f8716fdd3359ad7c4e848e69ff1cf3e06884cbe4`, tree `76b4addf498dd785d175b2c6724a6210e20bff57`, application tree `be97b9099c10bc01b0212f501c6b6f28e3f1987a`. It changes documentation only. No application, qualification helper or package-generation code changed, and no new runtime test matrix was run for this editorial pass.

## Concrete corrections

| Finding | Source evidence and correction |
| --- | --- |
| README described planar Ecology as independent and said returning reloads the original scene. | [Main](../../../../app/main.gd) creates a persistent Ecology workspace, and `set_workspace` switches visibility without replacing that world. [Life controls](../../../../app/convergence/life_panel.gd) expose both planar and spatial presentations. README now describes that integration and distinguishes the six Life presets from the twenty Phenomena recipes. |
| The linked original ECOSYSTEM-001 document read as current architecture. | [Hosted versus standalone return handling](../../../../app/ecology/workspace.gd) explicitly separates a workspace switch from standalone scene reload. A historical banner preserves the original record while directing current users to the persistent integration. The founding interaction-design document is also labelled as a design target rather than an implemented-feature inventory. |
| The timeline introduction implied that importing always produces a verified result. | [Runtime reconstruction](../../../../app/phenomena/runtime.gd) compares the resulting signatures and can report `digest mismatch`. The guide now separates compatibility from numerical verification and explains each visible result. |
| Stop and later live evolution were insufficiently distinguished from the stored take. | The [panel Stop callback](../../../../app/phenomena/panel.gd) seals the take without changing transport. Runtime clears a previous match on an accepted live tick or intervention. The guides now explain both the still-running world after Stop and the retained recording after verification has become historical. |
| The cap description marked merely reaching 20,000 events as truncated. | Runtime `_timeline_event` admits the 20,000th event and marks truncation on the next attempted append. The guide now describes that exact boundary, while retaining the independent 16 MiB file limit. |
| Step and responsiveness language omitted relevant limits. | Runtime `step` skips disabled/frozen domains even for a forced tick. Authored restoration, sealing, serialization, private copying, scene setup and completed-result disposal include synchronous work. [Timeline storage](../../../../app/phenomena/timeline_store.gd), [verified writes](../../../../app/core/verified_file.gd) and Main's PNG helper establish the file/output boundary. The guides now disclose these costs without introducing a latency guarantee. |

The source also confirms the fourth candidate's common Escape release, distinct default screenshot names, full-path success/failure feedback, workspace-specific F5/F6 and F8/F12 scope, and the separation between numerical timelines and camera/graph/device-audio history. Those explanations were aligned across README, the owner guide and TIMELINES.md. Existing tests and retained native receipts remain their execution evidence; this review does not invent another run.

## Qualification and package scope

Draft/HOLD and physical owner acceptance remain unchanged. The updated owner-guide source is a post-freeze documentation change; it is not claimed to be inside already-built third- or fourth-candidate archives. A Windows campaign still needs its complete source-bound outcome, and a partial campaign with a failed stage remains failed regardless of successful UI receipts.

`context.json` records the exact reviewed source, implementation-file hashes, before/after documentation hashes and local link/diff checks. Historical records retain their original content and qualification claims beneath the new scope banners.
