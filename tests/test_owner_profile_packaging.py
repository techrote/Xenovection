#!/usr/bin/env python3
"""Check generated owner entry points without exporting or changing the source."""
from __future__ import annotations

import importlib.util
import json
import os
import shutil
import subprocess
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
            self.assertIn('set "PSModulePath="', text)
            self.assertLess(text.index('setlocal'), text.index('set "PSModulePath="'))
            self.assertLess(text.index('set "PSModulePath="'), text.index('powershell.exe'))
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

    @unittest.skipUnless(os.name == "nt", "Actual CMD/stock PowerShell launch requires Windows")
    def test_generated_cmd_resets_inherited_powershell7_module_path(self) -> None:
        shell = shutil.which("pwsh")
        if not shell:
            self.skipTest("The cross-edition launch control requires a PowerShell7 parent installation")
        core_modules = str(Path(shell).parent / "Modules")
        self.assertTrue(Path(core_modules).is_dir())
        original_module_path = os.environ.get("PSModulePath")
        with tempfile.TemporaryDirectory(prefix="xeno-owner-cmd-") as temporary:
            package = Path(temporary) / "package with spaces"
            package.mkdir()
            PACKAGER.write_launchers(ROOT, package)
            (package / "hash-input.txt").write_bytes(b"abc")
            # Only this disposable fixture replaces the helper with an observer;
            # the exact generated CMD is executed by the real stock shell.
            (package / "Profile-Owner.ps1").write_text(r'''param([string]$Suite)
$ErrorActionPreference = 'Stop'
$Observed = [ordered]@{ powershell = $PSVersionTable.PSVersion.ToString(); module_path = $env:PSModulePath
    sentinel = $env:XENOVECTION_MODULE_BOUNDARY_SENTINEL; suite = $Suite; hash = $null; error = $null }
$Result = 0
try { $Observed.hash = (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot 'hash-input.txt') -Algorithm SHA256).Hash.ToLowerInvariant() }
catch { $Observed.error = $_.Exception.Message; $Result = 1 }
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'module-boundary.json'), ($Observed | ConvertTo-Json -Depth 4))
exit $Result
''', encoding="utf-8")
            environment = {key: value for key, value in os.environ.items() if key.upper() != "PSMODULEPATH"}
            environment["PSMODULEPATH"] = core_modules + os.pathsep + (original_module_path or "")
            environment["XENOVECTION_NO_PAUSE"] = "1"
            environment["XENOVECTION_MODULE_BOUNDARY_SENTINEL"] = "preserved-session-environment"
            process = subprocess.run(["cmd.exe", "/d", "/c", "Profile-This-PC.cmd"], cwd=package,
                                     env=environment, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30)
            self.assertEqual(process.returncode, 0, process.stdout + process.stderr)
            observed = json.loads((package / "module-boundary.json").read_text(encoding="utf-8-sig"))
            self.assertTrue(observed["powershell"].startswith("5.1."), observed)
            self.assertEqual(observed["hash"], "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
            self.assertEqual(observed["suite"], "This-PC")
            self.assertEqual(observed["sentinel"], "preserved-session-environment")
            self.assertIsNone(observed["error"])
            self.assertNotIn(core_modules.lower(), observed["module_path"].lower())
        self.assertEqual(os.environ.get("PSModulePath"), original_module_path)


if __name__ == '__main__':
    unittest.main()
