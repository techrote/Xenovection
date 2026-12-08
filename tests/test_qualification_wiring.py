#!/usr/bin/env python3
"""Reject real declaration drift while preserving intentionally distinct scopes."""
from pathlib import Path
import importlib.util
import shutil
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('qualification_wiring', ROOT / 'tools/check_qualification_wiring.py')
assert SPEC and SPEC.loader
WIRING = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(WIRING)


class QualificationWiring(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='xeno-wiring-contract-')
        self.root = Path(self.temporary.name)
        names = [
            'tools/package_evaluator.py', 'tools/windows_evaluator.ps1', 'tools/verify_phenomena_package.py',
            'app/qualification_bootstrap.gd', 'app/rendering/filaments/verify_filaments.gd',
            'app/rendering/optical/verify_optical.gd',
        ]
        names.extend(path.relative_to(ROOT).as_posix() for path in (ROOT / 'tests').iterdir()
                     if path.suffix in {'.gd', '.py'})
        for name in names:
            destination = self.root / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / name, destination)

    def tearDown(self):
        self.temporary.cleanup()

    def replace_once(self, name, before, after):
        path = self.root / name
        text = path.read_text(encoding='utf-8')
        self.assertEqual(text.count(before), 1, 'Mutation must target exactly one real declaration')
        path.write_text(text.replace(before, after, 1), encoding='utf-8')

    def reject(self, code, script):
        result = WIRING.audit(self.root)
        self.assertEqual(result['status'], 'FAIL', result)
        failures = [row for row in result['errors'] if row['code'] == code and script in row['scripts']]
        self.assertTrue(failures, result['errors'])
        return result

    def test_current_frozen_scope_is_coherent(self):
        result = WIRING.audit(self.root)
        self.assertEqual(result['status'], 'PASS', result['errors'])
        scopes = result['scopes']
        self.assertEqual(scopes['ordinary_source_contracts'], scopes['ordinary_extracted_contracts'])
        self.assertIn('test_timeline_cross_platform.gd', scopes['package_preflight'])
        self.assertIn('test_timeline_cross_platform.gd', scopes['all_extracted_dispatches'])
        self.assertNotIn('test_timeline_cross_platform.gd', scopes['ordinary_source_contracts'])
        self.assertEqual(scopes['renderer_local'], ['verify_filaments.gd', 'verify_optical.gd'])
        self.assertEqual(scopes['staged_sources']['verify_filaments.gd'], 'app/rendering/filaments/verify_filaments.gd')
        self.assertIn('capture_audit.gd', scopes['required_custody'])
        self.assertNotIn('capture_audit.gd', scopes['bootstrap_allowlist'])
        self.assertIn('test_authored_save_limits.gd', scopes['all_extracted_dispatches'])
        self.assertNotIn('test_authored_save_limits.gd', scopes['ordinary_extracted_contracts'])

    def test_removed_new_archive_custody_entry_is_rejected(self):
        self.replace_once('tools/verify_phenomena_package.py', '"test_screenshot_write.gd", ', '')
        self.reject('missing_required_custody', 'test_screenshot_write.gd')

    def test_missing_extracted_contract_is_rejected(self):
        self.replace_once('tools/windows_evaluator.ps1', "'test_screenshot_write.gd',", '')
        self.reject('missing_extracted_contract', 'test_screenshot_write.gd')

    def test_missing_external_driver_bootstrap_is_rejected(self):
        self.replace_once('app/qualification_bootstrap.gd', '"test_authored_save_limits.gd", ', '')
        self.reject('missing_bootstrap_dispatch', 'test_authored_save_limits.gd')

    def test_missing_relative_probe_helper_is_rejected(self):
        (self.root / 'tests/timeline_fixture_support.gd').unlink()
        self.reject('missing_relative_helper', 'gui_timeline_import_probe.gd -> timeline_fixture_support.gd')

    def test_colliding_staging_filename_is_rejected(self):
        (self.root / 'tests/verify_filaments.gd').write_text('extends SceneTree\n', encoding='utf-8')
        self.reject('staging_collision', 'verify_filaments.gd')

    def test_missing_preflight_contract_is_rejected(self):
        self.replace_once('tools/package_evaluator.py', "                '../tests/test_screenshot_write.gd',\n", '')
        self.reject('missing_preflight_contract', 'test_screenshot_write.gd')

    def test_unsupported_dynamic_dispatch_fails_closed(self):
        self.replace_once('tools/windows_evaluator.ps1', "-ScriptName 'test_timeline_cross_platform.gd'", '-ScriptName (Get-UnknownScript)')
        result = WIRING.audit(self.root)
        self.assertEqual(result['status'], 'FAIL')
        self.assertTrue(any(row['code'] == 'unreadable_declaration' for row in result['errors']))


if __name__ == '__main__':
    unittest.main()
