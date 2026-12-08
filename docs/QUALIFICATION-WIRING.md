# Qualification wiring check

Process deadline and native stock-shell checks have a separate [Windows runner contract scope](WINDOWS-RUNNER-CONTRACTS.md); their opt-in job does not export or qualify an application.

Before exporting or changing a qualification script, run:

```text
python tools/check_qualification_wiring.py
python tests/test_qualification_wiring.py
```

Both commands use the Python standard library. They run without Godot, export templates, PowerShell, a network connection or git history. The checker reads the current checkout and exits nonzero on inconsistent declarations. `--root PATH` selects another checkout, and `--output PATH` retains a JSON receipt with the actual source hashes and compared sets.

This check catches drift across the packager, Windows source tests, extracted dispatches, application bootstrap and independent archive verifier. It was added after the screenshot tests had been staged and executed correctly but were accidentally omitted from the verifier's mandatory custody list.

## Relationships checked

| Relationship | Requirement |
| --- | --- |
| Ordinary source contracts | Each remains in package preflight and the ordinary extracted-executable loop. Both executions refer to the same original staged file. |
| Extracted dispatch | Literal standalone calls, loop-generated GUI calls and helpers dispatched by external Python drivers must be explicitly bootstrap allowlisted and staged. |
| New required custody | Dispatched scripts outside the explicitly retained legacy scope, plus external drivers, must appear in the archive verifier's required custody set. |
| Packaged source | Every declared staged file must exist; flattened script basenames may not collide. The actual packager glob and renderer-local additions determine staging. |
| Inherited helpers | Relative GDScript parents and helpers must remain available under their packaged names. They do not need to become executable bootstrap entries. |

The scopes intentionally differ. The fixed cross-platform timeline is a separate Windows stage and an editor preflight entry. Filament and optical verifier scripts live under `app/rendering/`. The authored-save Python driver starts its embedded helper independently of the ordinary GDScript loop. `capture_audit.gd` is a required library helper, not a `SceneTree` entrypoint. Those distinctions remain unchanged.

The independent phenomenon archive verifier also historically has a narrower mandatory custody list than the complete inherited application suite. The checker records that finite legacy exception set explicitly; it does not turn every original core/UI helper into a newly mandatory archive contract. New dispatch identities are outside those exceptions and therefore require custody. Adding a new legacy exception is a policy change that needs a reason in its review.

## Declaration changes and evidence

The Python files are parsed with `ast`. The PowerShell and GDScript declarations use a small set of literal forms already present in the project. The checker reads those forms as data and never executes the scripts. An unrecognized dynamic dispatch or staging expression fails explicitly; update the parser and its focused tests if a future harness deliberately changes its declaration format. It is not a general PowerShell parser.

The regression tests copy the relevant real checkout files into disposable directories. They prove that removing a new screenshot custody entry or its extracted dispatch is rejected, along with a missing external-driver bootstrap entry, lost relative helper, staging collision and removed preflight entry. An unsupported dynamic dispatch also fails closed. The unchanged source passes while retaining its separate cross-platform and renderer scopes.

The Windows evaluator runs both commands through its existing checked subprocess boundary before runtime preparation. It retains `qualification-wiring.json` and the two stage logs in the ordinary evidence directory; either failure stops qualification before runtime preparation or export.

This is a static consistency check. It does not replace source tests, actual extracted execution, payload checksums, independent archive inspection, native graphics/input evidence or owner hardware acceptance. The equivalent contributor commands with a retained receipt are:

```text
python tools/check_qualification_wiring.py --output build/qualification-wiring.json
python tests/test_qualification_wiring.py
```
