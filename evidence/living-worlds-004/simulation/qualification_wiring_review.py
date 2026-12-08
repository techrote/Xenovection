#!/usr/bin/env python3
"""Read-only structural review of a frozen qualification candidate; no engine run."""
from pathlib import Path
import argparse
import ast
import hashlib
import json
import re
import subprocess


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument('--checkout', type=Path, required=True)
    parser.add_argument('--candidate', required=True)
    parser.add_argument('--output', type=Path, required=True)
    options = parser.parse_args()
    root = options.checkout.resolve()
    sha = options.candidate
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
    if head != sha:
        raise ValueError('Use a checkout at the exact reviewed candidate')
    files = [
        '.github/workflows/evaluator.yml', 'app/qualification_bootstrap.gd', 'app/export_presets.cfg',
        'tools/package_evaluator.py', 'tools/windows_evaluator.ps1', 'tools/verify_phenomena_package.py',
        'tools/prepare_runtime.py', 'tests/test_authored_save_limits.py', 'tests/test_authored_save_limits.gd',
        'tests/test_verified_exports.gd', 'tests/test_timeline_cross_platform.gd',
        'tests/fixtures/living-worlds-004-linux.json', 'tests/fixtures/living-worlds-004-linux.origin.json',
        'docs/phenomena/LIVING-WORLDS-004.md', 'docs/phenomena/TIMELINES.md',
        'app/ecology/world.gd', 'app/phenomena/timeline_store.gd',
    ]
    checks = []

    def check(value, description):
        checks.append({'passed': bool(value), 'description': description})

    content = {name: (root / name).read_bytes() for name in files}
    for name, data in content.items():
        committed = subprocess.check_output(['git', 'show', sha + ':' + name], cwd=root)
        check(data == committed, 'Working file equals reviewed candidate: ' + name)
    powershell = content['tools/windows_evaluator.ps1'].decode()
    source = powershell.split('$Tests = [ordered]@{', 1)[1].split('\n    }', 1)[0]
    source_scripts = {Path(x).name for x in re.findall(r"'([^']+\.gd)'", source)}
    extracted = powershell.split('foreach ($Script in @(', 1)[1].split(')) {', 1)[0]
    extracted_scripts = set(re.findall(r"'([^']+\.gd)'", extracted))
    bootstrap = content['app/qualification_bootstrap.gd'].decode()
    allowed = set(re.findall(r'"([^"/]+\.gd)"', bootstrap.split('const ALLOWED_SCRIPTS := [', 1)[1].split(']', 1)[0]))
    staged = [x.name for x in (root / 'tests').glob('*.gd')] + ['verify_filaments.gd', 'verify_optical.gd']
    check(len(staged) == len(set(staged)), 'Qualification staging has no colliding script basenames')
    check(source_scripts <= extracted_scripts, 'Every ordinary Windows source contract is also in the extracted contract loop')
    check(extracted_scripts <= allowed, 'Every extracted contract loop entry is explicitly bootstrap allowlisted')
    check(allowed <= set(staged), 'Every bootstrap allowlisted script has an exact staged source')
    check('test_authored_save_limits.gd' in allowed and 'test_authored_save_limits.gd' in staged,
          'Authored-save child helper is both staged and explicitly allowlisted')

    def constant(filename, name):
        tree = ast.parse(content[filename])
        return next(ast.literal_eval(node.value) for node in tree.body
                    if isinstance(node, ast.Assign)
                    and any(isinstance(target, ast.Name) and target.id == name for target in node.targets))

    drivers = constant('tools/package_evaluator.py', 'QUALIFICATION_DRIVERS')
    required = constant('tools/verify_phenomena_package.py', 'REQUIRED_QUALIFICATION')
    check('test_authored_save_limits.py' in drivers,
          'Python authored-save driver is included in the package and source-custody manifest')
    check({'test_authored_save_limits.gd', 'test_authored_save_limits.py'} <= required,
          'Independent archive inspection requires both authored-save helper and driver custody')
    origin = json.loads(content['tests/fixtures/living-worlds-004-linux.origin.json'])
    check(hashlib.sha256(content['tests/fixtures/living-worlds-004-linux.json']).hexdigest() == origin['fixture_sha256'],
          'Fixed Linux-origin timeline bytes match the committed provenance SHA256')
    check(len(content['tests/fixtures/living-worlds-004-linux.json']) == origin['fixture_bytes'],
          'Fixed Linux-origin timeline length matches its provenance')
    baseline = subprocess.check_output([
        'git', 'show', '2797cd50aedac390d70367c62e477795d587cc51:app/ecology/world.gd'], cwd=root)
    check(content['app/ecology/world.gd'] == baseline,
          'Protected donor world is byte-identical to starting Living Worlds head')
    result = {
        'schema': 'xenovection.qualification-wiring-review.v1', 'candidate_source': sha,
        'candidate_tree': subprocess.check_output(['git', 'rev-parse', sha + '^{tree}'], cwd=root, text=True).strip(),
        'method': 'Read-only source review and structural consistency checks; no engine matrix rerun and no current Windows execution result claimed.',
        'checks': len(checks), 'passed': sum(x['passed'] for x in checks), 'assertions': checks,
        'ordinary_windows_source_contracts': sorted(source_scripts),
        'ordinary_windows_extracted_contracts': sorted(extracted_scripts),
        'bootstrap_allowlist_count': len(allowed), 'staged_script_count': len(staged),
        'qualification_drivers': drivers,
        'source_sha256': {key: hashlib.sha256(value).hexdigest() for key, value in content.items()},
        'pending': 'Inspect the actual new extracted package, child logs, source/extracted save receipts and fixed-fixture numerical comparison when this Windows campaign completes.',
    }
    options.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in ['candidate_source', 'candidate_tree', 'checks', 'passed']}, indent=2))
    return 0 if result['passed'] == result['checks'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
