# Authored save boundary review

The original Synth and numerical timeline writers could report success for a
truncated buffered write. A second save attempt could then replace the remaining
complete `.bak` with the truncated current file. This is a real I/O failure
witness using genuine application documents, not a malformed-input test.

The shared verified writer correction is
`a72b80760db63e6c3cf2cb1e17b8f56494f29526`. The permanent regression is
`tests/test_authored_save_limits.py` with its GDScript helper, committed as
`ba9cd0bdf3444d49bdff9c4e8936ca517329fe4c`.

## Observed boundary

Every fixture is first written without a size limit. The driver then constrains
only separate child processes and attempts the same save twice. Both the current
file and its existing backup begin as complete, valid authored documents.

| Child file-size cap | Original false-success cases | Verified writer |
| --- | --- | --- |
| No cap | None | All complete saves and backups pass |
| 4,095 bytes | None; failed saves leave `.tmp` files | Correct refusal and cleanup |
| 4,096 bytes | Live 4,448-byte patch; exact 4,097- and 8,191-byte patches; actual 5-, 6- and 8-tick timelines | Correct refusal; current file and backup remain complete |
| 4,097 bytes | The same cases except the now-admitted 4,097-byte patch | Correct refusal or successful complete write at the boundary |

The matrix includes exact 4,095/4,096/4,097- and 8,191/8,192/8,193-byte graphs.
These graphs use valid bounded manual components and component identifiers to
reach the requested length; they contain no opaque padding or unknown fields.
Timeline fixtures contain genuinely executed 0/4/5/6/8/12/16-tick histories, and
the composition fixture comes through actual Main save and recall.

The controlled original-component run has **83 failed assertions out of 645**.
Those assertions include cumulative consequences of a first damaged save and
staging cleanup; they are not 83 independent defects. The corrected run passes
**645/645**, and the portable unconstrained mode passes **189/189**. All 15
fixture hashes are identical between the controlled before and corrected runs.
Final child logs contain no engine, parse or resource-leak diagnostics.

## Retained evidence

`summary.json` gives source bindings and the compact result. Each ZIP contains
the complete fixture JSON, exact in-memory scalar inputs, raw logs, complete
per-attempt current/backup/staging artifacts, and its own `SHA256SUMS.json`.
The controlled before, verified after and portable archives also contain the
identical final helper source files.

- `discovery-*` retains the first observed genuine-document failure. Its parser
  errors are the original probe deliberately inspecting truncated JSON.
- `discovery-fixtures/` contains regenerated documents whose SHA-256 values
  exactly match the original discovery log: composition 15,448 bytes, live patch
  4,448 bytes and eight-tick timeline 6,039 bytes.
- `initial-before.zip` and `initial-after.zip` retain the first complete matrix
  runs, before the final driver acquired portable/extracted entry options and
  explicit child-log diagnostics.
- `controlled-before.zip` restores only the three original writer components
  on the final test tree. It supplies a controlled component comparison, not a
  historical exact-head application qualification.
- `verified-after.zip` binds the correction and final helper contents. Those
  helper contents were committed after execution without further changes.
- `portable-normal.zip` records the separate unconstrained 189-check entrypoint.

Readable sibling JSON files retain each complete report, including serialization
lengths, reported return values, current/backup hashes, parser error codes and
messages, staging names, engine identity and exact source content hashes.

## Reproduction and package integration

Portable source qualification:

```text
python tests/test_authored_save_limits.py --normal-only --engine <godot> --output <receipt-directory>
```

Explicit POSIX child-process fault injection:

```text
python tests/test_authored_save_limits.py --engine <godot> --output <receipt-directory>
```

Extracted executable qualification:

```text
python tests/test_authored_save_limits.py --normal-only --application <Xenovection.console.exe> --source-sha <commit> --output <receipt-directory>
```

The extracted executable's bootstrap must allowlist the exact filename
`test_authored_save_limits.gd`. Custody must include both that helper and
`test_authored_save_limits.py`; no other external helper is loaded. The driver
uses `--qualification-script=test_authored_save_limits.gd` after `--` for a
release executable. It does not rely on release templates honoring `--script`.
The optional source binding checks the actual Main startup's packaged source
identity. Missing Git metadata in an extracted package is supported explicitly.

## Scope

All documents are generated synthetic application fixtures. The per-process
file limit applies only to test children. This establishes correct reported
I/O outcomes, complete current/backup preservation on handled failure, and
staging cleanup. It does not establish storage-hardware crash durability or an
atomic transaction across both filenames. The matrix's existing current and
backup contents are identical; separate ordinary backup-rotation contracts
cover replacing one authored version with another. Actual Windows execution
of the extracted entrypoint remains a separate qualification result.
