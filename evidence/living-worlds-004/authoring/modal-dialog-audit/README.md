# Modal keyboard and file-dialog review

This independent audit runs the frozen application at `40b646b0b298086b8e6dd568b7c45a669130cb2f`. Its application tree, `7a38b3f4d99182c15adfe1d95efc7a3afd27132d`, also matches the application tree of second Windows candidate `287868fa40e9d316786301b00ba9c5feedf8b818`. These are separate local source executions, not a substitute for that candidate's Windows or extracted-package qualification. No application code changed.

## Exact state under native modal input

`native-modal.json` records **15/15 assertions and 228 dispatched native input events**. Seven production focus contexts were exercised: catalogue search, catalogue result list, Help reading area, timeline import filename, composition save filename, source import filename and Synth import filename.

Each context receives fifteen keys, including separate Space/Space and V/V presses, reset, scientific mode, focus, isolation, scene selection, next scene, F5/F6, workspace shortcuts and Undo. After **every key**, the test compares the original full clock values, all three numerical continuation signatures, authored state, camera pose, source identity, graph, selection and isolated saved-file bytes. Thus two leaked toggles cannot cancel one another and conceal intervening numerical evolution. None of the seven contexts changed those values.

Escape closes each modal, followed by eight presented frames. Each file dialog emits exactly one cancellation and zero file-selection callbacks. No late selection, numerical change or saved-file change was observed. A positive control without any modal demonstrates that the input path is live: two Space presses return the pause flag to true while world ticks advance from 8 to 13 and then 17, with changed world signatures and clock times.

The instrument's scheduler still counts presentation-time boundaries while the world is paused. Requiring that counter to remain fixed would misclassify its existing scheduling policy; the actual transport clock values and numerical world state are checked independently. Setup and focus selection are programmatic, while all tested keys traverse `Input.parse_input_event` and production popup handling. The native execution uses hosted Linux Mesa llvmpipe software Vulkan and Dummy audio, with a requested and reported 1000×650 native window. There is no physical-device performance claim.

## Save and import status

`callback-status.json` records **14/14 checks** through actual Main and panel save/import callbacks, using isolated user directories. Successful timeline export records its actual saved path. A refused subsequent save preserves the existing file, previous path, numerical take and world, and displays the failure. Composition and Synth saves similarly report write success or failure without changing the world. Missing composition, Synth, source and timeline imports retain the current state; the timeline case completes its real managed validation job and reports refusal.

The retained `callback-fixture-adverse` receipt contains thirteen successful checks and one fixture failure. The first test constructed a new extended-catalogue patch with only its numerical index, omitting the required stable scene identity. Production Blank already supplies that identity. Correcting the fixture to use the same stable identity as the product resolves the assertion; this is not an application defect.

## Deliberately injected late signals

The callback audit separately emits `file_selected` manually after emitting cancellation. The connected handler accepts that artificial event and writes the take. A second deliberately injected old export after direct `apply_preset` correctly retains the new world and writes no file, but has an empty refusal detail because the new scene has no complete take.

These observations identify the callback boundary's assumptions. They **do not reproduce native file selection after cancellation**: the native probe observed none, and the modal keyboard controls did not permit the intervening scene change. No product change was made for a hypothetical engine callback race. The artificial cases are labelled separately in the receipt and are not presented as failed native lifecycle checks.

`context.json` records exact artifact and probe hashes, the source/application identities, isolated-directory commands and scope. The two scripts remain exploratory audit probes rather than newly imposed package gates.
