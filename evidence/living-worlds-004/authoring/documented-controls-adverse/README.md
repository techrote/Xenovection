# Observed Help scope and screenshot-feedback discrepancies

This native, read-only audit uses the frozen `40b646b` application tree, which also underlies second Windows candidate `287868fa`. The application remains unchanged. Its receipt reports **OBSERVED**, with eight successful reproduction checks and sixteen input events; these counts establish the probe's observations rather than product acceptance.

## Screenshot feedback

Actual F12 writes a screenshot successfully, but the visible message contains only the basename. The in-app guide says that the application shows the output's location; the actual directory is not shown by this action, unlike F10's performance export.

The probe then temporarily renames only its isolated XDG user-data directory and presses actual F12 again. The engine reports `result=7` and cannot save the PNG because its parent directory is absent. The visible toast still says that the preceding screenshot was saved. Restoring the isolated directory retains the original successful capture. This is a concrete save-failure feedback path, not a claim that screenshots fail during normal writable-directory operation.

The raw log deliberately contains the expected engine PNG-write error. No existing user directory, repository file or authored document was moved. The source, isolation command and receipt hashes are retained in `context.json`.

## Planar workspace guidance

F1 opens the same guide in planar Ecology. Its text advertises F5/F6 composition persistence and F8/F12 instrument actions without a planar-workspace qualification. The visually inspected `planar-help.png` shows that guide over the planar workspace.

Actual planar F5 writes `ecosystem-configuration.json` and creates no `scene.json`; its local message correctly calls this an initial configuration. Actual F8 leaves the instrument rail unavailable. After Escape returns to the instrument, F8 works normally. Inspection of the existing handlers also confirms that planar R restarts the current ecology configuration and planar F10 exports ecology observations.

The observed discrepancy is the unqualified shared guide, not a newly failed planar save or a need to change those established controls. These findings are retained for a later small feedback/guidance correction while the candidate stays frozen.
