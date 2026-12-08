#!/usr/bin/env python3
"""Check generated owner entry points without exporting or changing the source."""
from __future__ import annotations

import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("package_evaluator", ROOT / "tools/package_evaluator.py")
assert SPEC and SPEC.loader
PACKAGER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGER)


class OwnerProfilePackaging(unittest.TestCase):
    def test_entry_points_and_stock_powershell(self) -> None:
        scripts = PACKAGER.evaluator_launchers()
        self.assertEqual(set(scripts), {
            "Launch-Xenovection.cmd", "Launch-Original-Instrument.cmd", "Launch-Compatibility.cmd",
            "Launch-Ecosystem.cmd", "Launch-Integrated.cmd", "Launch-Phenomena.cmd", "Launch-Living-Worlds.cmd",
            "Profile-This-PC.cmd", "Profile-Ecosystem.cmd", "Profile-Integrated.cmd",
            "Profile-Phenomena.cmd", "Profile-Volumes.cmd",
        })
        for suite in ("This-PC", "Ecosystem", "Integrated", "Phenomena", "Volumes"):
            text = scripts[f"Profile-{suite}.cmd"]
            self.assertIn('powershell.exe -NoProfile -ExecutionPolicy Bypass', text)
            self.assertIn(f'-File "%~dp0Profile-Owner.ps1" -Suite "{suite}"', text)
            self.assertLess(text.index('set "profile_exit=%errorlevel%"'), text.index('pause'))
            self.assertTrue(text.endswith('exit /b %profile_exit%\r\n'))
            self.assertNotIn('Performance receipt:', text)
            self.assertNotIn('owner-performance.json', text)
            self.assertNotIn('pwsh', text)

    def test_existing_launch_actions_remain(self) -> None:
        scripts = PACKAGER.evaluator_launchers()
        self.assertEqual(scripts['Launch-Xenovection.cmd'], scripts['Launch-Phenomena.cmd'])
        self.assertIn('--preset=phenomena.vortex_lattice', scripts['Launch-Phenomena.cmd'])
        self.assertIn('--preset=phenomena.estuary_succession', scripts['Launch-Living-Worlds.cmd'])
        self.assertIn('--preset=composition.spectral_vortex', scripts['Launch-Integrated.cmd'])
        self.assertIn('--ecosystem=0', scripts['Launch-Ecosystem.cmd'])
        self.assertIn('gl_compatibility --rendering-driver opengl3 %*', scripts['Launch-Compatibility.cmd'])
        self.assertIn('--rendering-driver vulkan %*', scripts['Launch-Original-Instrument.cmd'])

    def test_package_copies_exact_helper_and_crlf_wrappers(self) -> None:
        with tempfile.TemporaryDirectory(prefix='xeno-launchers-') as temporary:
            package = Path(temporary)
            PACKAGER.write_launchers(ROOT, package)
            self.assertEqual((package / 'Profile-Owner.ps1').read_bytes(), (ROOT / 'packaging/Profile-Owner.ps1').read_bytes())
            for name, expected in PACKAGER.evaluator_launchers().items():
                actual = (package / name).read_bytes()
                self.assertEqual(actual, expected.encode('utf-8'))
                self.assertNotIn(b'\n', actual.replace(b'\r\n', b''))


if __name__ == '__main__':
    unittest.main()
