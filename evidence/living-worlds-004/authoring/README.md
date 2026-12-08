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

## Integrated qualification

`integrated-context.json` binds the later receipts to the application tree shared with integration commit `15d94ea`. This includes numerical cache and recycling changes, incremental initial reconstruction, hidden living publication, the parent's shared-control replay guards and the renderer changes available at that checkpoint.

The integrated native timeline probe again passed **30/30 checks**, with 64 dispatched input events and a 245-tick take. Actual viewport authoring, both file dialogs, cancellation, cross-scene import and all three final signatures succeeded. `native-timeline-integrated.png` was visually inspected; it shows the ordinary panel's verified result and the living/field structure. The screenshot is hosted software Vulkan and carries no physical-device performance conclusion.

`binary64-integrated.json` contains the expanded **167/167** suite, including terminal control changes with no subsequent tick and zero-tick recordings. Its all-twenty-scene matrix again found 559 decimal-only discrepancies among 4,000 scalars, zero exact-sidecar discrepancies, and matching reconstruction plus equal future evolution for every scene.

`portable-reference-linux.json` is the origin-platform control for the committed fixed reference in `tests/fixtures/`: **10/10** compatibility/lifecycle checks and numerical comparison **MATCH** in all three domains. It does not stand in for the Windows execution. The Windows witness must replay these unchanged bytes and report its own comparison, while the mandatory same-platform suite continues to require exact results.

## Maximum-file import responsiveness

The retained `import-envelope-adverse` probe, log, receipt and context demonstrate a second issue at predecessor `f965611`: a valid 20,000-event, 14,760,126-byte file blocked the actual production import callback for **7.29 seconds** before replay advanced an event. The prepare, public import and replay entry paths each repeated the full validator. A 4,096-character incompatible engine field also expanded the error label to about 1,649 pixels. Malformed and oversized rejection already retained the current scene, authored state, numerical state, previous tape and pause state.

The correction checks the file once in a managed background worker, then consumes its private result on the main thread. Public dictionary mutation APIs still validate fully. One worker is retained through cancellation until safely joined; scene replacement discards stale results and shutdown joins outstanding work. Error text is bounded, and the file reader cannot allocate beyond the admitted size if the file grows while being read.

`async-import-lifecycle.json` records **31/31 checks**. The maximum-file production request returned in 1,191 microseconds and cancellation released ownership in 7 microseconds on that execution. Shutdown waited about 1.80 seconds for its deliberately outstanding worker, which is retained as a limitation. These figures describe the observed ownership behavior; the validation work still takes time in the background.

`native-async-import.json` records **22/22 checks** with 43 real input events. File-dialog entry exposed **Cancel import** while the original world remained visible. The native click cancelled the maximum-file request without replacing its world or tape. A second attempt presented fourteen frames while checking the file, then entered the normal replay path; that synthetic envelope was deliberately cancelled without a numerical verification claim. The long engine error occupied 103 characters and about 89 pixels in the rail. The retained screenshot was visually inspected. Canonical scene construction remains synchronous and is identified separately in the receipt.

The exact timeline regression still passed **167/167 checks** after this change. `async-import-context.json` identifies the source and explicitly distinguishes these panel/runtime proofs from the parent's subsequent main-wide import control guard integration and from Windows package qualification.

## Main integration and authoring status

`authoring-status-context.json` identifies the subsequent Main guard integration and two concrete UI corrections. The integrated shared-control suite passed **47/47** and native import passed **22/22**, including an initially running transport and visible frames during file validation.

The inactive-source adverse receipt shows a live import whose Cancel button inherited a hidden parent row. Keeping that row visible while busy corrected the defect. The native probe then passed **22/22** while starting in `source.scientific`, with Phenomena inactive: real F8/file-dialog input exposed cancellation, retained the original composition, and successfully retried into the target world. The expanded lifecycle suite passed **37/37**, including the original-source case and a locally recorded genuine reference.

The stale-verification adverse receipt shows a verified 30-tick take advanced through Main's ordinary Step action to tick 31. Its actual digests no longer matched, but the old panel still claimed that all three matched at 31 ticks. The correction marks accepted subsequent ticks or interventions as continued evolution. The panel identifies the changed current world while retaining the original tape and its recorded count. **33/33** checks cover Main Step, normal transport resume, viewport painting, legacy interventions, unchanged exported tape, paused/presentation-only inspection and five replay recoveries.

The ordinary native recording/file-import probe still passed **30/30** after this status correction, with 64 input events and a verified 248-tick take. Its retained screenshot shows the recorded tick count. The twenty-scene **167/167** regression still proves exact reconstruction and equal future evolution; its receipt now records the original `match` separately from the correct `continued` status after the future inputs. No numerical algorithm, tape format or Linux-origin expected fixture was changed.

## Retained-take Replay preparation

`replay-check-context.json` identifies the managed Replay correction at `d9d4044`, the exact application tree, scripts and artifact hashes. The integration owner's preceding adverse witness measured 1.531 seconds of synchronous full validation before the public Replay entry applied any samples or events. The panel now gives an isolated copy to the existing managed validation worker before the live world resets. Public dictionary import and synchronous `replay_timeline()` still validate their inputs fully.

The new lifecycle suite passed **27/27** checks: one worker across file import and retained Replay, mutable-caller isolation, early cancellation, completed-but-unconsumed cancellation, scene invalidation, shutdown, exact reconstruction and preservation of camera, graph and transport settings. The maximum envelope's request took 88,138 microseconds, including an 86,761-microsecond synchronous deep copy; cancellation released ownership in 26 microseconds. These figures are observations on this shared host, not a universal latency bound.

The native probe passed **15/15** checks with **25 dispatched input events**. Actual Replay exposed **Cancel check** before resetting the world; the pointer cancellation retained the displayed world and original tape. Retry presented fifteen frames during the 1.716-second validation, then entered bounded reconstruction with **Cancel replay**. The maximum synthetic envelope was cancelled without claiming a verified numerical result. A separate genuine local 30-tick take then reconstructed and verified successfully.

The native private copy took **300,461 microseconds**, longer than the headless observation. Copying, canonical scene setup and shutdown joining remain synchronous bounded operations; this change makes validation cancellable after copying and does not establish a hard frame budget. The raw native `entry_input_usec` field measures input dispatch alone and is not used as a request-latency result. The software Vulkan screenshot was visually inspected: it shows the verified recorded count and ordinary Replay control. Its briefly stale reconstruction toast was reported as a separate Main UI issue.

Shared-control integration passed **48/48**, including the actual import-time viewport-paint busy message. Existing status handling passed **33/33**, file import lifecycle **37/37**, and the exact twenty-scene numerical/file matrix **167/167**. The F8 panel now also discloses that Phenomena histories cap mapped positive clock rates at 4×, hold at zero or reverse, and advance a forward tick through Step; that existing numerical policy was not changed.

## Publishing restored initial authoring state

The separate `authored-restore-adverse` probe constructs a valid 64-stroke, 2,048-sample initial history and invokes the actual public Record/reset entry. At the preceding application tree it took **5.305 seconds** and caused **2,049 texture and instance uploads**. Each intermediate sample was published even though the synchronous call could not present an intermediate frame.

The focused correction at `c7717a2` temporarily defers living publication around the existing ordered restore loop. Final visibility restores exactly one latest texture and instance publication; a hidden domain retains its pending state until revealed. No intervention, causal observation or numerical clock is skipped.

`authored-restore-publication.json` records **22/22** checks against a control that still publishes each sample. The full numerical continuation, raw state-image bytes and every active MultiMesh transform and custom value match, including equal subsequent ticks. Mixed and legacy operations, tier restoration, hidden reveal and inherited field-only compositions are covered. The visible maximum history now causes **two uploads**—initial configuration and final restored state—and Record/reset took **1.325 seconds** in this execution. That remaining numerical rebuild is still synchronous and uncancellable; the timings are shared-host observations, not a hard latency guarantee or a normalized benchmark.

The existing authored-stroke suite passed **112/112**, including undo, redo, scene recall, long stroke splitting, rejected gestures, population limits and maximum authored history. The context file binds both adverse and corrected observations to their source trees and artifact hashes. This change does not introduce a new recording scheduler or alter the separate incremental timeline reconstruction path.

The subsequent maximum-history native review passed **11/11** with **26 input events**. Actual Record/reset returned after 1.615 seconds, all 2,048 initial samples remained in the take, and Stop sealed 26 recorded ticks after a 9.2-millisecond callback. Replay exposed the separate initial-sample progress and Cancel held sample eight while preserving the original tape. That deliberately cancelled state is not presented as verified. The same raw receipt retains a distinct feedback defect: Ctrl+Z with zero undo entries changed no numerical state, but Main still displayed an authored-edit success message. That observation precedes its separate feedback correction.

## Truthful action feedback and keyboard access

`control-feedback-browser-context.json` binds the following source changes, raw receipts and visually inspected captures. The edit-feedback suite passed **18/18** after Undo began reporting whether it actually changed authoring. Main now distinguishes a full recalled history with no undo entries from a full live history whose Undo can free a slot. The suggested fresh-history route is an explicit scene choice in Browse; a failed intervention or unavailable Undo keeps all existing strokes. Production browser selection and actual viewport painting prove both suggested recovery routes work.

The inherited Main completion correction and the subsequent panel Cancel correction passed **41/41** status checks and **15/15** native checks with 24 input events. The three retained terminal captures show a genuine verified 30-tick result, a deliberately mismatched result explicitly unverified, and a cancelled partial state. Each top toast agrees with the F8 state. Actual Ctrl+Z on a replayed history reports that no undo is available while preserving the verified numerical result.

The first minimum-width catalogue probe passed 30 of 31 checks because it incorrectly expected End to select the last item of Godot's native category menu. The retained failure is a **test-design limitation**, not a category-picker defect. The corrected Down-arrow sequence passed all 31 browser checks. A separate complete Help focus cycle revealed a real issue: eight Tab/Page Down pairs all focused Close, both scroll controls had focus mode zero, and the guide remained at scroll zero despite offscreen content.

Help now opens with its reading area focused and supports arrows, Page Up/Down and Home/End. Tab cycles between reading and Close; Escape keeps its existing return behavior. The first implementation's wrapping key hint grew the popup during its initial zero-width layout, and the native regression caught the oversized guide with three failed assertions. That intermediate image and receipt are retained. The final short, unwrapped hint keeps the popup bounded.

The final native keyboard suite passed **38/38** with **146 input events** at a physical **1000×650** window. Search, result arrows, category selection, favourites, opening, safe empty results and Escape work without resetting the scene during inspection. Page Down and End reach scroll position 196, Page Up and Home return to zero, and the two-control Help focus cycle works. The final catalogue and bottom-of-guide screenshots were visually inspected; the guide's final content and keyboard hint remain within the popup. These are hosted software Vulkan interaction results, with no owner physical-GPU performance claim.
