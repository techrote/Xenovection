#!/usr/bin/env python3
"""Exercise the artifact reader against retained real receipts, without Godot."""
from pathlib import Path
from types import SimpleNamespace
import argparse
import hashlib
import json
import tempfile
import zipfile

from review_artifact import Review


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument('--checkout', type=Path, required=True)
    parser.add_argument('--source-sha', required=True)
    parser.add_argument('--tree-sha', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    archive = args.checkout / 'evidence/living-worlds-004/simulation/authored-save-fault/portable-normal.zip'
    runs = []
    with tempfile.TemporaryDirectory(prefix='xeno-artifact-reader-controls-') as temporary:
        root = Path(temporary)
        destination = root / 'source-authored-save-contracts'
        with zipfile.ZipFile(archive) as source:
            for entry in source.infolist():
                path = Path(entry.filename)
                if path.is_absolute() or '..' in path.parts:
                    raise ValueError('Unexpected control archive path')
            source.extractall(destination)
        options = SimpleNamespace(checkout=args.checkout, source_sha=args.source_sha, tree_sha=args.tree_sha,
                                  reference_commit=None, artifact_directory=root, outer_archive=None)
        for label in ['complete-retained-files', 'one-altered-current-file']:
            if label == 'one-altered-current-file':
                changed = destination / 'unconstrained/attempt-2/patch_4096.json'
                raw = changed.read_bytes()
                changed.write_bytes(raw[:-1] + bytes([raw[-1] ^ 1]))
            review = Review(options)
            review.evidence = root
            review.section(label, lambda: review.authored_saves('source'))
            failures = [row for row in review.assertions if not row['passed']]
            runs.append({'case': label, 'checks': len(review.assertions),
                         'passed': len(review.assertions) - len(failures), 'failures': failures})
    expected_rejection = runs[1]['failures']
    passed = not runs[0]['failures'] and len(expected_rejection) == 1 and expected_rejection[0]['description'] == (
        'source actual current/backup bytes and receipt agree: patch_4096 attempt 2')
    result = {'schema': 'xenovection.artifact-reader-controls.v1', 'status': 'PASS' if passed else 'FAIL',
              'control_archive_sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
              'runs': runs, 'executed_payload': False,
              'scope': 'Actual previously retained Linux normal-save receipt/file matrix; one byte is altered only in a disposable extracted copy. This verifies the reader accepts complete bytes and rejects disagreement with truthful-looking receipts. It is not a Windows or new simulation result.'}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result))
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
