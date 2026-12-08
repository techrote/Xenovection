#!/usr/bin/env python3
"""Exercise source-bound audit requirements, without an application run.

Stage/owner rows are deliberately constructed reader controls, not Windows
receipts. Wiring receipts/logs come from actual local static tests on a temporary
copy of the exact fourth source. No packaged application or Godot is launched.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace

READER = Path(__file__).resolve().parent.parent / 'third-qualification/review_artifact.py'
SPEC = importlib.util.spec_from_file_location('candidate_review', READER)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)

SOURCES = {
    'third': ('d8d3121ee43718cf8e37bf9fae913415b863872e', '4838a2557ed74f1719a860c7e3a3d2ba7b2176ed'),
    'fourth': ('f8716fdd3359ad7c4e848e69ff1cf3e06884cbe4', '76b4addf498dd785d175b2c6724a6210e20bff57'),
}
BASE_STAGES = [
    'historical-numerical', 'source-authored-save-contracts', 'extracted-authored-save-contracts',
    'source-binary64-exactness', 'extracted-source-binary64-exactness',
    'source-timeline-platform-witness', 'extracted-timeline-platform-witness',
    'screenshot-write-contracts', 'extracted-test_screenshot_write', 'extracted-graphical-help_screenshot',
    'owner-profile-launcher-contracts', 'owner-powershell-environment-contracts',
    'owner-profile-stock-powershell-contracts', 'extracted-owner-this-pc-profile',
    'extracted-full-resource-soak', 'extracted-phenomena-ten-minute-soak',
    'extracted-living-world-unassisted-soak', 'graphical-capture-health',
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--checkout', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    args.checkout = args.checkout.resolve()
    results = []

    def check(value, case, **details):
        results.append({'passed': bool(value), 'case': case, **details})

    def review(label, directory):
        source, tree = SOURCES[label]
        value = MODULE.Review(SimpleNamespace(checkout=args.checkout, source_sha=source,
            tree_sha=tree, reference_commit=None, artifact_directory=directory, outer_archive=None))
        value.evidence = directory
        return value

    def check_audit(value, case, expected_failures=0, description=None):
        failures = [row for row in value.assertions if not row['passed']]
        check(len(failures) == expected_failures
              and (description is None or any(description in row['description'] for row in failures)),
              case, assertions=len(value.assertions), rejected=failures)

    with tempfile.TemporaryDirectory(prefix='xeno-candidate-requirements-') as temporary:
        directory = Path(temporary)
        third, fourth = review('third', directory), review('fourth', directory)
        old, new = third.source_requirements(), fourth.source_requirements()
        check(old['owner_contract_minimum'] == 44 and old['pointer_cancel_minimum'] is None
              and old['wiring_stages'] == [] and old['wiring_regression_tests'] == 0,
              'Third source retains its original requirements', requirements=old)
        check(new['owner_contract_minimum'] == 71 and new['pointer_cancel_minimum'] == 47
              and new['wiring_stages'] == ['qualification-wiring-contracts', 'qualification-wiring-regressions']
              and new['wiring_regression_tests'] == 8,
              'Fourth source requires owner 71, pointer 47 and both wiring gates', requirements=new)
        for label, count, version, rejected in [
            ('third', 44, '5.1.control', 0), ('fourth', 44, '5.1.control', 1),
            ('fourth', 70, '5.1.control', 1), ('fourth', 71, '5.1.control', 0),
            ('fourth', 71, '7.5.control', 1),
        ]:
            value = review(label, directory)
            value.owner_contracts({'checks': count, 'failures': [], 'powershell': version})
            check_audit(value, f'Constructed owner row: {label}, {count} checks, {version}', rejected)

        old_rows = [{'name': name} for name in ['prepare-runtime', *BASE_STAGES]]
        new_rows = [{'name': name} for name in [*new['wiring_stages'], 'prepare-runtime',
                                              *BASE_STAGES, 'extracted-graphical-pointer_cancel']]
        for label, rows in [('third', old_rows), ('fourth', new_rows)]:
            value = review(label, directory)
            value.required_campaign_stages(rows)
            check_audit(value, label + ' complete constructed stage list accepted')
        for missing in ['extracted-graphical-pointer_cancel', *new['wiring_stages']]:
            value = review('fourth', directory)
            value.required_campaign_stages([row for row in new_rows if row['name'] != missing])
            check_audit(value, 'Missing stage rejected: ' + missing,
                        1 if missing == 'extracted-graphical-pointer_cancel' else 2, 'source-required')
        value = review('fourth', directory)
        value.required_campaign_stages([new_rows[2], *new_rows[:2], *new_rows[3:]])
        check_audit(value, 'Late wiring gates rejected', 1, 'before runtime preparation')
        for changed in [False, True]:
            value = review('fourth', directory)
            raw = value.source('packaging/Profile-Owner.ps1')
            value.owner_helper(raw[:-1] + bytes([raw[-1] ^ 1]) if changed else raw)
            check_audit(value, 'Changed owner helper rejected' if changed else 'Exact owner helper accepted', int(changed))

        # These mutations are audit-reader controls. The original native receipt
        # remains Linux/working-tree evidence; no Windows result is manufactured.
        pointer = MODULE.decode(fourth.source('evidence/living-worlds-004/authoring/pointer-cancel-correction/after.json'))
        (directory / 'gui-pointer_cancel.json').write_text(json.dumps(pointer))
        (directory / 'extracted-graphical-pointer_cancel.log').write_bytes(
            fourth.source('evidence/living-worlds-004/authoring/pointer-cancel-correction/after.log'))
        value = review('fourth', directory)
        value.pointer_receipt()
        check_audit(value, 'Actual Linux source pointer receipt cannot qualify as extracted Windows', 3)
        pointer['platform'] = 'Windows'
        pointer['build'] = {'source_sha': SOURCES['fourth'][0], 'tree_sha': SOURCES['fourth'][1]}

        def write_constructed_pointer(value):
            serialized = json.dumps(value)
            (directory / 'gui-pointer_cancel.json').write_text(serialized)
            (directory / 'extracted-graphical-pointer_cancel.log').write_text(
                'XENOVECTION_QUALIFICATION_SCRIPT_STARTED gui_pointer_cancel_probe.gd\n'
                + 'POINTER_CANCEL_GUI_RESULT ' + serialized + '\n')

        for mode in ['complete metadata control', '46-check receipt', 'retained active paint owner']:
            changed = copy.deepcopy(pointer)
            if mode == '46-check receipt':
                changed['checks'] = changed['passed'] = 46
            elif mode == 'retained active paint owner':
                changed['observations'][0]['after_motion']['painting'] = True
            write_constructed_pointer(changed)
            value = review('fourth', directory)
            value.pointer_receipt()
            check_audit(value, 'Constructed pointer reader control: ' + mode,
                        0 if mode == 'complete metadata control' else 1)

        # Reconstruct only the files used by the static checker/regression suite.
        frozen = directory / 'frozen'
        paths = fourth.git('ls-tree', '-r', '--name-only', fourth.reference, 'tests').decode().splitlines()
        paths = [name for name in paths if name.count('/') == 1 and Path(name).suffix in {'.gd', '.py'}]
        paths += ['tools/check_qualification_wiring.py', 'tools/package_evaluator.py',
                  'tools/verify_phenomena_package.py', 'tools/windows_evaluator.ps1',
                  'app/qualification_bootstrap.gd', 'app/rendering/filaments/verify_filaments.gd',
                  'app/rendering/optical/verify_optical.gd']
        for name in paths:
            target = frozen / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(fourth.source(name))
        static = subprocess.run([sys.executable, str(frozen / 'tools/check_qualification_wiring.py'),
                                 '--output', str(directory / 'qualification-wiring.json')],
                                capture_output=True, timeout=30)
        regression = subprocess.run([sys.executable, str(frozen / 'tests/test_qualification_wiring.py')],
                                    capture_output=True, timeout=30)
        (directory / 'qualification-wiring-contracts.log').write_bytes(static.stdout + static.stderr)
        (directory / 'qualification-wiring-regressions.log').write_bytes(regression.stdout + regression.stderr)
        check(static.returncode == 0 and regression.returncode == 0,
              'Actual frozen local static checker and eight regressions pass',
              static_exit=static.returncode, regression_exit=regression.returncode,
              static_output=(static.stdout + static.stderr).decode(),
              regression_output=(regression.stdout + regression.stderr).decode())
        value = review('fourth', directory)
        value.wiring_receipts()
        check_audit(value, 'Complete real local wiring receipt and logs accepted')
        path = directory / 'qualification-wiring.json'
        original = path.read_bytes()
        receipt = MODULE.decode(original)
        receipt['source_sha256']['tools/windows_evaluator.ps1'] = '0' * 64
        path.write_text(json.dumps(receipt))
        value = review('fourth', directory)
        value.wiring_receipts()
        check_audit(value, 'Wrong wiring source hash rejected', 1, 'Every wiring input hash')
        path.write_bytes(original)
        path = directory / 'qualification-wiring-regressions.log'
        original = path.read_bytes()
        if original.count(b'Ran 8 tests') != 1:
            raise ValueError('Unexpected real regression footer')
        path.write_bytes(original.replace(b'Ran 8 tests', b'Ran 7 tests'))
        value = review('fourth', directory)
        value.wiring_receipts()
        check_audit(value, 'Incomplete wiring regression count rejected', 1, 'every source-declared test')

    failures = [row for row in results if not row['passed']]
    report = {'schema': 'xenovection.candidate-requirement-controls.v1',
        'status': 'PASS' if not failures else 'FAIL', 'checks': len(results),
        'failures': failures, 'results': results,
        'sources': {name: {'sha': values[0], 'tree': values[1]} for name, values in SOURCES.items()},
        'reader_sha256': hashlib.sha256(READER.read_bytes()).hexdigest(),
        'executed_payload': False,
        'scope': 'Reader controls only. Constructed stage/owner rows and explicitly adapted pointer metadata test acceptance boundaries. The unchanged Linux pointer receipt is rejected as Windows evidence. Actual local static wiring receipts and eight regression results come from a temporary exact-source copy. No Windows, Godot, packaged application or new numerical execution.'}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({key: report[key] for key in ['status', 'checks', 'failures', 'executed_payload']}))
    return 1 if failures else 0


if __name__ == '__main__':
    raise SystemExit(main())
