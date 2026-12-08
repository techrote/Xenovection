#!/usr/bin/env python3
"""Read a downloaded Windows campaign; never execute the packaged application.

The exact candidate's archive verifier is loaded from trusted local git source.
This complements that verifier with source-custody and retained-receipt checks.
"""
from __future__ import annotations

import argparse
import ast
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import zipfile


SPECIMEN = '745d47fa3ebd6a91ce1c9bd11181688ce4237199bbbce11e2e330dc76d78947c'
HISTORICAL_ARCHIVE = 'ebb3df3a271cdd2e3294d812392e4e5d03d666761d1f5ee8d5b5c90f3954d362'
ENGINE = '4.7.2+ed1daf0bf001b61586d9930840f2f1394092c079'
ENGINE_ERROR = re.compile(r'(?m)(SCRIPT ERROR:|Parse Error:|Shader compilation failed|^ERROR:|ObjectDB instances leaked|resources still in use|RIDs of type)')


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_sha(path: Path) -> str:
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def decode(raw: bytes):
    def pairs(rows):
        result = {}
        for name, value in rows:
            if name in result:
                raise ValueError('Duplicate JSON key: ' + name)
            result[name] = value
        return result

    def invalid(value):
        raise ValueError('Non-finite JSON constant: ' + value)

    return json.loads(raw.decode('utf-8-sig'), object_pairs_hook=pairs, parse_constant=invalid)


class Review:
    def __init__(self, args):
        self.args = args
        self.root = args.checkout.resolve()
        self.directory = args.artifact_directory.resolve()
        self.reference = args.reference_commit or args.source_sha
        self.assertions = []
        self.files = {}
        self.source_files = {}
        self.observations = {}
        self.qualification = {}
        self.evidence = None
        self.package = None
        self.expected_tree = args.tree_sha

    def check(self, value, description, **details):
        self.assertions.append({'passed': bool(value), 'description': description, **details})

    def section(self, name, function):
        try:
            function()
        except (OSError, ValueError, KeyError, TypeError, IndexError, StopIteration,
                subprocess.CalledProcessError, zipfile.BadZipFile) as error:
            self.check(False, name + ' could not complete', error=str(error))

    def git(self, *words):
        return subprocess.check_output(['git', '-C', str(self.root), *words], stderr=subprocess.PIPE)

    def source(self, name):
        data = self.git('show', self.reference + ':' + name)
        self.source_files[name] = sha(data)
        return data

    def constant(self, filename, name):
        return next(ast.literal_eval(node.value) for node in ast.parse(self.source(filename)).body
                    if isinstance(node, ast.Assign) and any(
                        isinstance(target, ast.Name) and target.id == name for target in node.targets))

    def read(self, path):
        data = path.read_bytes()
        try:
            label = path.relative_to(self.directory).as_posix()
        except ValueError:
            label = str(path)
        self.files[label] = {'bytes': len(data), 'sha256': sha(data)}
        return data

    def json(self, path):
        return decode(self.read(path))

    def unique(self, name):
        paths = [path for path in self.directory.rglob(name) if path.is_file()]
        if len(paths) != 1:
            raise ValueError('Expected exactly one ' + name + '; found ' + str(len(paths)))
        return paths[0]

    def marker(self, path, prefix):
        text = self.read(path).decode('utf-8-sig')
        rows = [decode(line[len(prefix):].encode()) for line in text.splitlines() if line.startswith(prefix)]
        if len(rows) != 1:
            raise ValueError('Expected one ' + prefix.strip() + ' in ' + path.name)
        return rows[0], text

    def source_identity(self):
        if not re.fullmatch('[0-9a-f]{40}', self.args.source_sha):
            raise ValueError('An exact 40-character published source SHA is required')
        self.reference = self.git('rev-parse', self.reference + '^{commit}').decode().strip()
        tree = self.git('rev-parse', self.reference + '^{tree}').decode().strip()
        self.check(tree == self.expected_tree, 'Local byte-reference tree equals the exact published tree',
                   local_reference=self.reference, local_tree=tree, expected_tree=self.expected_tree)
        donor = self.source('app/ecology/world.gd')
        self.check(donor == self.git('show', '2797cd50aedac390d70367c62e477795d587cc51:app/ecology/world.gd'),
                   'Protected ecology donor is unchanged in the reference source')
        self.check(sha(self.source('app/data/synthetic_foundry.json')) == SPECIMEN,
                   'Reference source contains the unchanged historical specimen')
        self.check(sha(self.source('experiments/found-001/FRANKENFIELD-FOUND-001-Godot47-FIXED.zip')) == HISTORICAL_ARCHIVE,
                   'Historical recovered archive retains its accepted bytes')

    def campaign(self):
        path = self.unique('qualification.json')
        self.evidence = path.parent
        self.qualification = self.json(path)
        value = self.qualification
        self.check(value.get('schema') == 'xenovection.windows-qualification.v1', 'Qualification receipt has the expected schema')
        self.check(value.get('source_sha') == self.args.source_sha, 'Windows campaign identifies the exact requested source')
        self.check(value.get('source_tree') == self.expected_tree, 'Completed campaign identifies the exact requested tree')
        self.check(value.get('physical_gpu_qualified') is False, 'Hosted campaign does not claim physical-owner GPU qualification')
        rows = value.get('steps', [])
        self.check(isinstance(rows, list) and len({row['name'] for row in rows}) == len(rows), 'Campaign stage names are unique')
        self.observations['campaign'] = {'reported_status': value.get('status'), 'stages': len(rows),
            'passing_stages': sum(row.get('status') == 'PASS' for row in rows),
            'failed_stages': [row.get('name') for row in rows if row.get('status') != 'PASS'],
            'failure': value.get('failure'), 'scope': value.get('scope')}
        self.check(value.get('status') == 'PASS', 'Whole Windows campaign actually passed; historical failures are never relabelled')
        for row in rows:
            log = row.get('log', '')
            if not isinstance(log, str) or Path(log).name != log:
                raise ValueError('Invalid stage log basename')
            text = self.read(self.evidence / log).decode('utf-8-sig')
            self.check(row.get('status') == 'PASS' and row.get('exit_code') == 0
                       and not row.get('timeout') and not row.get('engine_error_detected')
                       and not ENGINE_ERROR.search(text), 'Retained stage log agrees with success: ' + row['name'])
        names = {row['name'] for row in rows}
        expected = {'historical-numerical', 'source-authored-save-contracts', 'extracted-authored-save-contracts',
            'source-binary64-exactness', 'extracted-source-binary64-exactness',
            'source-timeline-platform-witness', 'extracted-timeline-platform-witness',
            'screenshot-write-contracts', 'extracted-test_screenshot_write', 'extracted-graphical-help_screenshot',
            'owner-profile-launcher-contracts', 'owner-powershell-environment-contracts',
            'owner-profile-stock-powershell-contracts', 'extracted-owner-this-pc-profile',
            'extracted-full-resource-soak', 'extracted-phenomena-ten-minute-soak',
            'extracted-living-world-unassisted-soak', 'graphical-capture-health'}
        self.check(expected <= names, 'All required numerical/save/new-environment stages actually ran', missing=sorted(expected - names))

    def archive(self):
        receipt = self.json(self.unique('package-receipt.json'))
        filename = receipt['archive']
        if not isinstance(filename, str) or Path(filename).name != filename:
            raise ValueError('Invalid package filename')
        self.package = self.unique(filename)
        archive_identity = {'name': filename, 'bytes': self.package.stat().st_size, 'sha256': file_sha(self.package)}
        self.observations['downloaded_evaluator_archive'] = archive_identity
        self.check(archive_identity['bytes'] == receipt['bytes'] and archive_identity['sha256'] == receipt['sha256'],
                   'Downloaded evaluator ZIP matches its emitted byte count and SHA-256')
        namespace = {'__name__': 'candidate_archive_verifier'}
        code = self.source('tools/verify_phenomena_package.py')
        exec(compile(code, 'candidate:tools/verify_phenomena_package.py', 'exec'), namespace)
        inspected = namespace['verify'](self.package, self.args.source_sha, self.expected_tree)
        self.observations['independent_archive'] = inspected
        self.check(inspected.get('status') == 'PASS', 'Exact candidate archive verifier accepts all payload bytes and declared identity')
        build = inspected['build']
        self.check(receipt['build'] == build and self.qualification.get('embedded_build') == build,
                   'Package, archive and executed campaign agree on complete build identity')
        with zipfile.ZipFile(self.package) as archive:
            custody = decode(archive.read('Xenovection/qualification/SOURCE.json'))
            source_paths = self.git('ls-tree', '-r', '--name-only', self.reference, 'tests').decode().splitlines()
            expected = {Path(name).name: name for name in source_paths if name.endswith('.gd') and name.count('/') == 1}
            expected.update({'verify_filaments.gd': 'app/rendering/filaments/verify_filaments.gd',
                             'verify_optical.gd': 'app/rendering/optical/verify_optical.gd'})
            drivers = self.constant('tools/package_evaluator.py', 'QUALIFICATION_DRIVERS')
            expected.update({name: 'tests/' + name for name in drivers})
            self.check(set(custody) == set(expected), 'Every staged qualification source and external driver is present exactly once')
            for name, path in expected.items():
                identity = custody.get(name, {})
                self.check(identity.get('source_path') == path and identity.get('sha256') == sha(self.source(path)),
                           'Qualification custody equals committed source: ' + name)
            self.check(self.qualification.get('script_custody') == custody, 'Runtime campaign retained the same qualification custody manifest')
            external = {}
            for name in drivers:
                raw = archive.read('Xenovection/qualification/' + name)
                digest = sha(raw)
                self.check(digest == custody[name]['sha256'] == sha(self.source('tests/' + name)),
                           'External packaged driver is the exact committed file: ' + name)
                external[name] = digest
            self.observations['external_driver_sha256'] = external
            self.check(archive.read('Xenovection/Profile-Owner.ps1') == self.source('packaging/Profile-Owner.ps1'),
                       'Packaged owner helper is the exact committed helper')
            self.check(sha(archive.read('Xenovection/data/synthetic_foundry.json')) == SPECIMEN,
                       'Packaged scientific specimen has its accepted exact bytes')
            fixture_custody = decode(archive.read('Xenovection/qualification/FIXTURES.json'))
            for name in ['living-worlds-004-linux.json', 'living-worlds-004-linux.origin.json']:
                raw = archive.read('Xenovection/qualification/fixtures/' + name)
                declared = fixture_custody[name]
                self.check(raw == self.source('tests/fixtures/' + name) and declared['sha256'] == sha(raw)
                           and declared['bytes'] == len(raw), 'Packaged fixed numerical fixture is unchanged: ' + name)
            self.check(self.qualification.get('fixture_custody') == fixture_custody,
                       'Campaign fixture custody agrees with the verified archive')

    def numerical(self):
        raw = self.source('app/data/synthetic_foundry.json')
        specimen = decode(raw)
        values = specimen['input'] + [value for matrix in specimen['weights'] for row in matrix for value in row]
        expected = struct.pack('<' + str(len(values)) + 'd', *values)
        observations = {}
        for prefix in ['source', 'extracted-source']:
            value = self.json(self.evidence / (prefix + '-binary64-exactness.json'))
            self.check(value.get('status') == 'PASS' and value.get('specimen_sha256') == SPECIMEN
                       and value.get('checked_binary64_values') == 11568 and value.get('byte_count') == len(expected)
                       and value.get('mismatched_values') == 0 and value.get('first_mismatched_indices') == []
                       and value.get('expected_binary_sha256') == sha(expected) == value.get('godot_binary_sha256'),
                       'Actual historical binary64 receipt matches independent reference: ' + prefix)
            observations[prefix] = value
        self.check(self.read(self.evidence / 'extracted-source-f64.bin') == expected,
                   'Retained extracted binary64 stream matches all 11,568 historical values byte-for-byte')
        fixture = decode(self.source('tests/fixtures/living-worlds-004-linux.json'))
        fixture_hash = self.source_files['tests/fixtures/living-worlds-004-linux.json']
        origin = decode(self.source('tests/fixtures/living-worlds-004-linux.origin.json'))
        comparisons = {}
        for prefix in ['source', 'extracted']:
            value = self.json(self.evidence / (prefix + '-timeline-platform.json'))
            actual, declared = value.get('actual_digests', []), value.get('expected_digests', [])
            equal = [a == b for a, b in zip(actual, declared)]
            comparison = 'MATCH' if len(equal) == 3 and all(equal) else 'MISMATCH'
            self.check(value.get('compatibility_status') == 'PASS' and value.get('checks', 0) >= 10
                       and value.get('failures') == [] and value.get('platform') == 'Windows'
                       and value.get('engine') == ENGINE and value.get('fixture_sha256') == fixture_hash
                       and value.get('origin') == origin and value.get('events') == 32 and value.get('ticks') == 30,
                       'Actual fixed-tape compatibility receipt is complete: ' + prefix)
            self.check(len(actual) == 3 and declared == fixture['digest'] and value.get('equal_domains') == equal
                       and value.get('comparison') == comparison,
                       'Fixed-tape MATCH/MISMATCH agrees with all actual and expected signatures: ' + prefix)
            comparisons[prefix] = {'comparison': comparison, 'actual_digests': actual,
                                   'expected_digests': declared, 'equal_domains': equal}
        self.check(comparisons['source']['actual_digests'] == comparisons['extracted']['actual_digests'],
                   'Source and extracted Windows execution produce the same continuation signatures')
        self.observations['numerical'] = {'binary64_values': len(values), 'expected_binary_sha256': sha(expected),
            'fixed_fixture_sha256': fixture_hash, 'comparisons': comparisons,
            'scope': 'Cross-platform MATCH is observed separately from compatibility; a genuine MISMATCH is not hidden or promoted to MATCH.'}

    def authored_saves(self, prefix):
        directory = self.evidence / (prefix + '-authored-save-contracts')
        report = self.json(directory / 'authored-save-limits.json')
        self.check(report.get('status') == 'PASS' and report.get('checks') == 189
                   and report.get('failed_assertions') == 0 and report.get('tested_limits') == [0]
                   and report.get('before_source') == report.get('after_source'),
                   prefix + ' authored-save receipt has all 189 normal checks and stable source')
        self.check(report.get('engine') == ENGINE and report.get('execution') == ('extracted executable' if prefix == 'extracted' else 'source editor'),
                   prefix + ' save receipt identifies the actual execution mode and pinned engine')
        if prefix == 'extracted':
            self.check(report.get('expected_source') == self.args.source_sha, 'Extracted save driver required the actual candidate startup identity')
        for name, digest in report.get('before_source', {}).get('sha256', {}).items():
            self.check(digest == sha(self.source(name)), prefix + ' save driver source hash equals candidate: ' + name)
        fixtures = self.json(directory / 'fixtures/fixtures.json')
        expected_names = {'composition_live', 'patch_live'} | {'patch_' + str(n) for n in [4095, 4096, 4097, 8191, 8192, 8193]} | {'timeline_%02d' % n for n in [0, 4, 5, 6, 8, 12, 16]}
        self.check(len(fixtures) == 15 and {f['name'] for f in fixtures} == expected_names and fixtures == report['fixtures'],
                   prefix + ' report and retained fixture manifest identify all 15 genuine cases')
        originals = {}
        for item in fixtures:
            filename = item['file']
            if filename != item['name'] + '.json':
                raise ValueError('Unexpected authored fixture basename')
            original = self.read(directory / 'fixtures' / filename)
            self.check(sha(original) == item['sha256'] and len(original) == item['serialization_bytes']
                       and item.get('valid') is True and item.get('parser', {}).get('error') == 0
                       and isinstance(decode(original), dict), prefix + ' complete fixture bytes: ' + item['name'])
            originals[item['name']] = original
            self.read(directory / 'fixtures' / item['input'])
        rows = report['runs']
        labels = ['prepare', 'unconstrained-attempt-1', 'unconstrained-attempt-2']
        self.check([row.get('label') for row in rows] == labels and [row.get('checks') for row in rows] == [37, 76, 76],
                   prefix + ' driver retains preparation and both successive normal saves')
        for row in rows:
            label = row['label']
            observed, text = self.marker(directory / (label + '.log'), 'AUTHORED_SAVE_LIMIT_RESULT ')
            self.check(row.get('exit_code') == 0 and row.get('engine_diagnostics') == []
                       and row.get('expected_source_matches') is True and row.get('failures') == []
                       and not ENGINE_ERROR.search(text) and all(row.get(k) == value for k, value in observed.items()),
                       prefix + ' child log independently agrees with the driver receipt: ' + label)
            if prefix == 'extracted':
                self.check(text.count('XENOVECTION_QUALIFICATION_SCRIPT_STARTED test_authored_save_limits.gd') == 1,
                           'Extracted save child dispatched the exact allowlisted helper: ' + label)
                if label == 'prepare':
                    startups = [decode(line.removeprefix('XENOVECTION_READY ').encode())
                                for line in text.splitlines() if line.startswith('XENOVECTION_READY ')]
                    self.check(len(startups) == 1 and startups[0].get('build', {}).get('source_sha') == self.args.source_sha,
                               'Actual extracted preparation Main startup reports the published candidate')
            if label == 'prepare':
                continue
            attempt = int(label[-1])
            records = row['receipts']
            self.check(len(records) == 15 and {r['name'] for r in records} == expected_names and row.get('staging') == [],
                       prefix + ' save attempt covers every fixture with clean staging: ' + str(attempt))
            for record in records:
                name = record['name']
                original = originals[name]
                digest = sha(original)
                current = self.read(directory / 'unconstrained' / ('attempt-' + str(attempt)) / (name + '.json'))
                backup = self.read(directory / 'unconstrained' / ('attempt-' + str(attempt)) / (name + '.json.bak'))
                self.check(current == backup == original and record.get('expected_success') is True
                           and record.get('reported', {}).get('ok') is True and record.get('limit_bytes') == 0
                           and all(record.get(k) == digest for k in ['before_sha256', 'backup_before_sha256', 'current_sha256', 'backup_sha256'])
                           and record.get('current_bytes') == len(current) and record.get('backup_bytes') == len(backup)
                           and record.get('current_parser', {}).get('error') == 0 and record.get('backup_parser', {}).get('error') == 0,
                           prefix + ' actual current/backup bytes and receipt agree: ' + name + ' attempt ' + str(attempt))
        self.observations[prefix + '_authored_saves'] = {'checks': report['checks'], 'fixtures': len(fixtures),
            'fixture_sha256': {item['name']: item['sha256'] for item in fixtures}, 'tested_limits': report['tested_limits'],
            'actual_retained_file_pairs_checked': 30, 'scope': 'Normal portable writes only; no Windows disk-full or POSIX fault-limit claim.'}

    def owner_and_screenshots(self):
        environment = self.json(self.evidence / 'owner-powershell-environment/powershell-environment-contracts.json')
        self.check(environment.get('checks', 0) >= 11 and environment.get('failures') == []
                   and environment.get('native_windows_powershell') is True
                   and environment.get('stock_shell', {}).get('powershell', '').startswith('5.1.')
                   and environment.get('launcher_source_sha256') == sha(self.source('tools/windows_evaluator.ps1')),
                   'Actual owner environment receipt proves stock 5.1 against the exact candidate launcher')
        self.check(environment.get('stock_shell', {}).get('hash') == hashlib.sha256(b'abc').hexdigest(),
                   'Stock Windows child actually computed the complete expected hash')
        contracts = self.json(self.evidence / 'owner-profile-contracts/owner-profile-contracts.json')
        self.check(contracts.get('checks', 0) >= 44 and contracts.get('failures') == [] and contracts.get('powershell', '').startswith('5.1.'),
                   'Owner profile failure contracts actually ran under stock Windows PowerShell')
        profile = self.qualification.get('owner_native_profile', {})
        self.check(profile.get('status') == 'PASS' and profile.get('build', {}).get('source_sha') == self.args.source_sha
                   and len(profile.get('jobs', [])) == 1 and profile['jobs'][0].get('measurement', {}).get('samples') == 600,
                   'Actual extracted owner path completed its original 600-frame workload')
        for stage in ['screenshot-write-contracts', 'extracted-test_screenshot_write']:
            value, text = self.marker(self.evidence / (stage + '.log'), 'SCREENSHOT_WRITE_RESULT ')
            self.check(value.get('status') == 'PASS' and value.get('checks') == 9 and value.get('failures') == []
                       and value.get('write_limit_expected') is False and not ENGINE_ERROR.search(text),
                       'Actual portable PNG-write receipt is complete: ' + stage)
        help_receipt = self.json(self.evidence / 'gui-help_screenshot.json')
        self.check(help_receipt.get('status') == 'PASS' and help_receipt.get('checks', 0) >= 17
                   and help_receipt.get('failures') == [] and help_receipt.get('renderer') == 'forward_plus',
                   'Extracted native Help/F12 receipt completed its full 17-check input path')
        self.observations['owner_environment'] = {'native_windows_powershell': environment.get('native_windows_powershell'),
            'stock_version': environment.get('stock_shell', {}).get('powershell'), 'checks': environment.get('checks'),
            'owner_contract_checks': contracts.get('checks'), 'physical_owner_acceptance': False}

    def run(self):
        if self.args.outer_archive:
            path = self.args.outer_archive.resolve()
            self.observations['downloaded_outer_archive'] = {'path': str(path), 'bytes': path.stat().st_size, 'sha256': file_sha(path)}
        self.section('Reference source', self.source_identity)
        self.section('Campaign', self.campaign)
        self.section('Archive custody', self.archive)
        if self.evidence is not None:
            self.section('Historical and timeline numerical receipts', self.numerical)
            for prefix in ['source', 'extracted']:
                self.section(prefix + ' authored-save receipts', lambda prefix=prefix: self.authored_saves(prefix))
            self.section('Owner and screenshot receipts', self.owner_and_screenshots)
        failures = [row for row in self.assertions if not row['passed']]
        return {'schema': 'xenovection.third-candidate-artifact-review.v1',
            'reviewed_at_utc': datetime.now(timezone.utc).isoformat(),
            'status': 'PASS' if not failures else 'FAIL', 'source_sha': self.args.source_sha,
            'tree_sha': self.expected_tree, 'local_byte_reference_commit': self.reference,
            'checks': len(self.assertions), 'passed': len(self.assertions) - len(failures),
            'failures': failures, 'assertions': self.assertions, 'observations': self.observations,
            'source_sha256': self.source_files, 'retained_file_sha256': self.files,
            'executed_payload': False, 'physical_owner_acceptance': False,
            'scope': 'Read-only inspection of actual downloaded bytes and recorded execution. The candidate archive verifier runs from trusted local source; no packaged code or simulation is run. Recorded Windows results do not imply physical owner hardware/audio acceptance.'}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--checkout', type=Path, required=True)
    parser.add_argument('--source-sha', required=True)
    parser.add_argument('--tree-sha', required=True)
    parser.add_argument('--reference-commit', help='Local commit with exactly the published tree, if its remote commit object is unavailable')
    parser.add_argument('--artifact-directory', type=Path, required=True, help='Already extracted outer Actions artifact; inner evaluator ZIP remains intact')
    parser.add_argument('--outer-archive', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    report = Review(args).run()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({name: report[name] for name in ['status', 'source_sha', 'tree_sha', 'checks', 'passed', 'executed_payload']}))
    for row in report['failures']:
        print('FAIL ' + row['description'] + (': ' + row['error'] if 'error' in row else ''))
    return 0 if report['status'] == 'PASS' else 1


if __name__ == '__main__':
    raise SystemExit(main())
