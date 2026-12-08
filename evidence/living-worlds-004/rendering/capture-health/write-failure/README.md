# Audit receipt write failure

The frozen cumulative source `40b646b` had a second, separate audit-output defect:
a child-only POSIX `RLIMIT_FSIZE=256` truncated the emitted JSON to256 bytes, yet
the script printed `status: PASS` and exited0. Existing prior receipt bytes were
overwritten. The healthy input PNG was unchanged. The [actual reproduction](before.json)
and [process log](before.log) remain here. The Windows harness's subsequent JSON
parse would reject this corrupted receipt, so this defect did not establish a
qualification bypass; the directly invoked audit stage nevertheless reported
false success.

The narrow correction routes only `verify_captures.gd` output through the
existing `res://core/verified_file.gd` boundary. A failed write now produces
`status: FAIL`, includes the persistence error and exits1. The complete preceding
receipt remains intact, and the incomplete sibling staging file is removed.
No image policy, native renderer, runtime allocator or other diagnostic writer
changed.

The [regression](contracts.json) executes the actual headless CLI with real PNG
fixtures. It passes **21 checks on Linux**, including normal verified replacement,
an occupied destination, the actual file-size write fault, preserved old bytes,
no stale staging file and a correctly persisted negative image audit. The
faulted process now exits1 with `status: FAIL`; it reports the write error and
preserves the complete previous receipt.

```sh
python tests/test_capture_audit_write.py --godot GODOT \
  --receipt OUTPUT/capture-audit-write-contracts.json
```

On Windows, the three portable scenarios execute **15 checks**; the POSIX-only
fault is explicitly listed in `skipped`. This does not substitute a simulated
Windows disk-full claim. The exact helper and script hashes are in
[source.json](source.json). The helper was not modified by this correction.
