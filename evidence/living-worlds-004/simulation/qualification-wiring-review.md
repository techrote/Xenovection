# Independent save-gate and numerical-provenance review

Reviewed candidate **`287868fa40e9d316786301b00ba9c5feedf8b818`**, tree **`202e5a54a5e682e15517072ea42d20caa1668c96`**, while its second Windows campaign was running. This checkpoint is a read-only source review. It does not report the candidate's eventual Windows result.

The structural check passed **27/27 assertions**. All 17 inspected files matched their committed candidate bytes; hashes and individual assertions are in `qualification-wiring-review.json`. The 42 ordinary Windows source contracts are also present in the extracted-executable loop. All 62 allowlisted bootstrap scripts have staged source, and the 67 staged GDScript files have no basename collision. The separate cross-platform witness and Python drivers are outside that ordinary 42-script loop.

## Authored-save path

| Boundary | Observed wiring |
| --- | --- |
| Source contracts | `windows_evaluator.ps1` invokes the committed Python driver with `--normal-only --engine <verified editor>`. The package builder's ordinary preflight also invokes this normal mode. |
| Script staging | `package_evaluator.py` copies every `tests/*.gd` file to `app/qualification/` before import/export, recording its original source path and SHA-256. The save helper has no external sibling-script dependency. |
| Bootstrap | `test_authored_save_limits.gd` is explicitly allowlisted. The dispatcher accepts one exact filename, requires the qualification manifest and resource, and installs the SceneTree script on the application's tree. It does not accept an arbitrary path. |
| External driver | The exact Python file is included at `qualification/test_authored_save_limits.py` and recorded in `qualification/SOURCE.json`. The complete payload checksum manifest also covers that file. |
| Archive verification | `verify_phenomena_package.py` requires custody entries for both `.gd` and `.py`, checks the external Python bytes against their custody hash, and verifies exact coverage of all payload files by the ZIP checksum manifest. |
| Extracted execution | Windows runs the **packaged Python copy** with `--application <extracted application> --source-sha <candidate>`. This mode supplies `-- --qualification-script=test_authored_save_limits.gd`; it does not rely on the release template's ignored editor-only `--script` option. |
| Source identity | The preparation child instantiates production Main and must report the expected packaged source SHA in its actual `XENOVECTION_READY` line. Windows separately compares build source/tree identity and every custody source hash to the committed checkout. |
| Result gate | All three child processes must succeed without assertion failures or engine/parse/leak diagnostics. The outer extracted gate reads the saved report, requires `PASS`, and requires at least 189 checks. Missing child receipts or an unexpected startup identity cannot pass. |

The three normal-mode children comprise fixture preparation and two successive save attempts. Preparation builds 15 genuine fixtures: an actual Main composition, a validated live patch, six valid patches at exact serialized sizes, and seven locally executed timelines. The **189 normal checks** cover complete byte identity, public recall or schema validation, current/backup preservation, readable JSON and clean staging. They do not depend on Linux-generated expected numerical digests.

The **645-check POSIX matrix** is a separate retained experiment. Its child-only file-size limits are not silently applied or claimed on Windows. Distinct-version backup rotation is covered separately by the verified-export suite; the save-boundary matrix intentionally starts current and backup with the same complete fixture bytes.

In an extracted package, the Python driver's optional source-file hash list can be empty because editable `app/` and `tests/` trees are absent. That list is not the packaged source proof: packaged-driver custody, the full payload manifest, expected Main startup identity, and the Windows checkout comparison supply the relevant evidence. The independent archive verifier checks integrity and declared identity; it does not decompile the packed GDScript or substitute for executing the extracted tests.

## Numerical statements checked

The current Living Worlds and timeline documentation keeps these distinctions explicit:

- The protected donor `app/ecology/world.gd` is byte-identical to starting head `2797cd50`; the adapter and flux optimizations claim exact numerical comparisons, with CPU timing separated from GPU or application frame rate.
- Recycling reports actual Float32 resource acceptance, saturation and writeback rounding without changing the physical trajectory. It does not describe the entire ecology as a closed conserved system.
- Timeline v2 binds recipe, model and engine metadata and carries exact binary64 replay inputs. Eligibility is distinct from the final comparison of all three continuation signatures.
- The fixed Linux-origin tape is shipped unchanged. Its committed SHA-256 and byte count match the provenance record. Source and extracted compatibility are gates, while their actual `MATCH` or `MISMATCH` is reported separately. A single cross-platform match is not a universal arithmetic guarantee.
- Maximum synthetic file/replay envelopes exercise validation, cancellation and bounded work without claiming that their supplied numerical result was executed.
- Six milliseconds is a reconstruction budget target after indivisible work. Private copying, catalogue setup, authored reset, large-result disposal and shutdown joining retain their documented synchronous costs.
- Composition recall restores authored starting conditions; the timeline reconstructs elapsed numerical evolution. Device PCM and rendered frames are outside the tape.
- The first successor Windows run remains explicitly **failed**, despite its passing numerical and package stages. Those results stay bound to its older exact source. The current candidate still requires a fresh complete campaign.
- Extinction, missing germination and unresolved native process-memory retention remain disclosed. The headless ownership review does not identify an allocator/driver cause or establish an unlimited-session plateau. Physical owner graphics/audio acceptance remains pending.

No wiring or numerical-provenance defect was found in this review, and no product or qualification policy was changed.

## Reproduction and pending artifact review

`qualification_wiring_review.py` performs only read-only source/structure checks. Run it with a checkout at the candidate above:

```text
python qualification_wiring_review.py --checkout <candidate-checkout> --candidate 287868fa40e9d316786301b00ba9c5feedf8b818 --output <review.json>
```

When the Windows artifact is available, inspect its actual packaged-driver hashes, all three child dispatch/startup logs, fixture and per-attempt byte receipts, extracted normal-mode result, fixed-fixture comparison and complete qualification disposition. This source review does not pre-approve those future artifacts.
