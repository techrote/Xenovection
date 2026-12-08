# Actual-control persistence review

The reviewed scene-favourite and planar ecology interfaces preserved current work and reported real write failures. The only product correction is a checked JSON parse in `app/ecology/workspace.gd`: malformed user input now follows the existing rejection path without emitting an engine error/backtrace. `app/ecology/world.gd` is unchanged.

## Sources and results

| Receipt | Exact tested source | Result |
| --- | --- | --- |
| `before.log`, `before.json`, `before-probe.gd` | `6732679da2657edf28fe97a6b1b1cfe134e478f6` | 99/99 checks; one expected adverse engine ERROR from the one-byte malformed document `{` |
| `after.log`, `after.json`, `ui_persistence_review.gd` | `25140922c48eadcb0297c42e4ae96dc8701a7fcb` | 99/99 checks; no engine/script/parse/leak diagnostics |
| `ecology.log` | Same corrected source | Existing untouched ecology contracts: 81 PASS / 0 FAIL |
| `convergence-ecology.log` | Same corrected source | Existing convergence ecology contracts: 103/103 PASS |

The corrected source is the frozen integrated source plus the same narrow patch as specialist commit `1c4c178`. Context receipts bind the exact engine, source tree, reviewed file hashes and commands. The optional after probe accepts an explicit `--review-source` label; it does not independently prove that label, so the accompanying frozen checkout and file hashes supply source identity. The before and after probe logic is the same; the after version obtains that label from its argument instead of embedding the baseline commit.

The baseline engine diagnostic is retained. It was a logging defect, not a loss of live ecology state: all 99 baseline checks already passed. The corrected run keeps the same rejection message and the same successful-load behavior.

## Exercised interfaces

An actual `Main` instance creates the production controls and connects their production signals. The probe emits their button signals and reads visible label text and the resulting state. Automatic processing is disabled so unrelated elapsed time cannot conceal a mutation.

| Interface | Witness |
| --- | --- |
| Scene browser | Main opens the actual browser; a favourite saves by stable ID; a nonempty `.bak` directory refuses a subsequent removal. The session still removes that favourite, while both the browser and Main toast explicitly say the file could not be saved. The old document and blocking directory remain byte-for-byte intact. A fresh reader sees the previous persisted favourite. |
| Browser filtering and reload | Filtering retains the failure status. Removing the final favourite produces a disabled empty view. Malformed JSON, a non-object, wrong schema, invalid identity type and an oversized file retain session favourites and the full catalogue. These operations do not change the active source, graph, clocks or ecology. |
| Planar configuration Save | At tick 61 with two history samples, a pending seed is saved as an authored initial condition without resetting the current world. The document excludes elapsed tick, organism and history state. A real backup-path conflict returns the existing failure message, preserves the previous document and retains the pending seed and live state. |
| Planar configuration Recall | Malformed/non-object JSON, wrong schema, oversized input, invalid seed, out-of-range parameter, invalid source and invalid plant all refuse atomically. A missing file also preserves current work. A valid recall resets to the saved seed and matches a fresh independent `World.reset`, clears elapsed history and stale selection/remainder, and keeps the previous pause choice. |
| Observation Export | A successful artifact includes the current tick, history, numerical and spatial digests, solver cadences and explicit planar render scope. A nonempty directory at the destination causes `Export failed`, preserving that directory and leaving live state unchanged. The preceding valid observation is moved aside as a control before this conflict; this case does **not** claim to re-test existing-file preservation under disk exhaustion. |

The atomicity witness compares bytes of the authored configuration, effective values, RNG, organisms, current/next fields, buckets, history, counters, immutable snapshot, pending seed, selected/isolation identities, pause/enabled state, scheduler remainder, solver samples, shared source/graph and clocks. The model's expected `last_error` diagnostic is excluded. The fixed file writer already has separate normal and constrained-write tests; this review does not repeat that matrix. Failed interface writes leave no staging files.

## Scope and optional reproduction

These are Linux headless, actual-control signal checks. They are not native pointer/keyboard input, pixel validation, a throughput benchmark, a wall-time soak or a Windows result. Existing portable ecology/convergence gates remain sufficient for the narrow parser edit; this optional review is not added to the release bootstrap or extracted suite.

Use a fresh isolated data directory because the production planar buttons deliberately address their ordinary fixed `user://` filenames. The probe refuses any user directory outside this scratch prefix:

```bash
mkdir -p /tmp/xeno-persistence-ui-review/xdg
review_data=$(mktemp -d /tmp/xeno-persistence-ui-review/xdg/run-XXXXXX)
XDG_DATA_HOME="$review_data" godot --headless --path app \
  --script "$PWD/evidence/living-worlds-004/simulation/ui-persistence/ui_persistence_review.gd" \
  -- --review-source="$(git rev-parse HEAD)"
```

It emits `UI_PERSISTENCE_REVIEW_RESULT` and writes a scratch JSON result. Tests use synthetic scene state and disposable preference/configuration files. The stored `before-context.json`, `after-context.json` and `SHA256SUMS.json` distinguish historical evidence from a later rerun.
