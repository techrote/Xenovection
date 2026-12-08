#!/usr/bin/env python3
"""Read exact committed gate sources; this does not execute or qualify an app."""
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
    parser.add_argument('--source-sha', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    root = args.checkout.resolve()
    source = args.source_sha
    files = {}
    checks = []

    def git(*words):
        return subprocess.check_output(['git', '-C', str(root), *words])

    def read(name):
        if name not in files:
            files[name] = git('show', source + ':' + name)
        return files[name].decode('utf-8')

    def check(condition, description):
        checks.append({'passed': bool(condition), 'description': description})

    def constant(name, variable):
        tree = ast.parse(read(name))
        return next(ast.literal_eval(node.value) for node in tree.body
                    if isinstance(node, ast.Assign) and any(
                        isinstance(target, ast.Name) and target.id == variable for target in node.targets))

    check(git('rev-parse', source + '^{commit}').decode().strip() == source, 'Source is one exact committed revision')
    windows = read('tools/windows_evaluator.ps1')
    package = read('tools/package_evaluator.py')
    bootstrap = read('app/qualification_bootstrap.gd')
    source_block = windows.split('$Tests = [ordered]@{', 1)[1].split('\n    }', 1)[0]
    source_scripts = {Path(name).name for name in re.findall(r"'([^']+\.gd)'", source_block)}
    extracted_block = windows.split('foreach ($Script in @(', 1)[1].split(')) {', 1)[0]
    extracted = set(re.findall(r"'([^']+\.gd)'", extracted_block))
    allowed = set(re.findall(r'"([^"/]+\.gd)"', bootstrap.split('const ALLOWED_SCRIPTS := [', 1)[1].split(']', 1)[0]))
    staged = [Path(name).name for name in git('ls-tree', '-r', '--name-only', source, 'tests').decode().splitlines()
              if name.endswith('.gd') and name.count('/') == 1] + ['verify_filaments.gd', 'verify_optical.gd']
    required = constant('tools/verify_phenomena_package.py', 'REQUIRED_QUALIFICATION')
    check(source_scripts <= extracted, 'Every ordinary source contract is also dispatched from the extracted application')
    check(extracted <= allowed, 'Extracted contracts are explicitly allowlisted')
    check(allowed <= set(staged), 'Every allowlisted script has staged source')
    check(len(staged) == len(set(staged)), 'Staged GDScript basenames do not collide')
    screenshot = 'test_screenshot_write.gd'
    for label, group in [('source loop', source_scripts), ('extracted loop', extracted), ('bootstrap', allowed), ('staging', staged), ('independent custody requirement', required)]:
        check(screenshot in group, 'PNG writer contract participates in ' + label)
    check("'../tests/test_screenshot_write.gd'" in package, 'PNG contract participates in ordinary package preflight')
    graphical = 'gui_help_screenshot_probe.gd'
    for label, group in [('bootstrap', allowed), ('staging', staged), ('independent custody requirement', required)]:
        check(graphical in group, 'Native Help/F12 probe participates in ' + label)
    help_probe = read('tests/gui_help_screenshot_probe.gd')
    check('extends "gui_scene_browser_probe.gd"' in help_probe and 'gui_scene_browser_probe.gd' in staged,
          'Native probe inherited helper is staged under its unchanged relative name')
    check('help_screenshot = 17' in windows and "'help_screenshot'" in windows,
          'Native graphical loop explicitly requires the 17-check Help/F12 receipt')
    check(len(re.findall(r'\bcheck\(', help_probe)) + len(re.findall(r'await capture\(', help_probe)) == 17,
          'Native Help/F12 minimum includes its 15 direct checks and two inherited capture checks')
    check('XENOVECTION_QUALIFICATION_SCRIPT_STARTED ' in windows and 'requests.size() != 1' in bootstrap
          and 'filename)' in bootstrap and '"res://qualification/" + filename' in bootstrap,
          'Release dispatch requires the exact selected script and observes a startup marker')
    for filename in ['tests/test_screenshot_write.gd', 'tests/test_screenshot_write_limit.py', 'tests/gui_scene_browser_keyboard_probe.gd']:
        read(filename)
    environment = read('tests/test_windows_powershell_environment.ps1')
    check("$Node.Name -eq 'Invoke-Checked'" in environment and 'Definitions[0].Extent.Text' in environment,
          'Owner environment regression executes the production launcher extracted by the PowerShell AST')
    check("[System.IO.Path]::GetFileName($Executable) -ieq 'powershell.exe'" in windows
          and "$Start.Environment.Remove('PSModulePath')" in windows,
          'Evaluator correction removes only stock-shell child module inheritance')
    check('$OwnerEnvironmentReceipt.checks -lt 11' in windows and '-not $OwnerEnvironmentReceipt.native_windows_powershell' in windows
          and "$OwnerEnvironmentReceipt.stock_shell.powershell.StartsWith('5.1.')" in windows,
          'Windows gate requires 11 checks and actual stock 5.1 rather than the Linux observer')
    check('launcher_source_sha256' in environment and 'Child PATH and unrelated session state remain inherited' in environment
          and 'Vulkan selection and renderer-thread settings remain inherited' in environment,
          'Environment receipt binds launcher bytes and preserves unrelated launch conditions')
    check("'set \"PSModulePath=\"'" in package and '"@echo off", "setlocal"' in package,
          'Generated owner CMD wrappers limit module clearing to their local environment')
    owner_test = read('tests/test_owner_profile_packaging.py')
    check('skipUnless(os.name == "nt"' in owner_test and 'cmd.exe' in owner_test and '5.1.' in owner_test,
          'Generated CMD control is native Windows-only and requires stock 5.1')
    check('$OwnerContractReceipt.checks -lt 44' in windows and 'owner_native_profile' in windows
          and '$OwnerNativeReceipt.jobs[0].measurement.samples -ne 600' in windows,
          'Existing owner failure contracts and real 600-frame extracted path remain required')
    drivers = constant('tools/package_evaluator.py', 'QUALIFICATION_DRIVERS')
    check('test_authored_save_limits.py' in drivers and {'test_authored_save_limits.gd', 'test_authored_save_limits.py'} <= required,
          'Authored-save external driver and embedded helper retain mandatory custody')
    check("'--application', $Application" in windows and "'--source-sha', $SourceSha" in windows
          and '$Qualification.authored_save_contracts.checks -lt 189' in windows,
          'Extracted authored-save driver retains exact source identification and its 189-check gate')
    origin = json.loads(read('tests/fixtures/living-worlds-004-linux.origin.json'))
    fixture = read('tests/fixtures/living-worlds-004-linux.json').encode()
    check(hashlib.sha256(fixture).hexdigest() == origin['fixture_sha256'] and len(fixture) == origin['fixture_bytes'],
          'Fixed Linux-origin numerical fixture remains byte-identical to its provenance')
    donor = read('app/ecology/world.gd').encode()
    check(donor == git('show', '2797cd50aedac390d70367c62e477795d587cc51:app/ecology/world.gd'),
          'Protected numerical donor remains byte-identical to the starting head')
    for name in ['README.md', 'packaging/START-HERE.txt', 'docs/phenomena/LIVING-WORLDS-004.md',
                 'evidence/living-worlds-004/owner-profiles/powershell-module-path/README.md', '.github/workflows/evaluator.yml']:
        read(name)
    record = read('docs/phenomena/LIVING-WORLDS-004.md')
    check('47983212265' in record and 'A fresh actual Windows run is required' in record,
          'Current record retains the failed second candidate and does not pre-qualify the corrected native launch')
    check('In the 3D instrument' in read('README.md') and 'planar ecology workspace has its own' in read('README.md'),
          'README scopes F8 to the instrument and separates planar persistence controls')
    result = {'schema': 'xenovection.third-qualification-wiring-review.v1', 'source_sha': source,
              'source_tree': git('rev-parse', source + '^{tree}').decode().strip(),
              'checks': len(checks), 'passed': sum(row['passed'] for row in checks), 'assertions': checks,
              'ordinary_source_contracts': len(source_scripts), 'ordinary_extracted_contracts': len(extracted),
              'bootstrap_allowlist': len(allowed), 'staged_gdscript_count': len(staged),
              'source_sha256': {name: hashlib.sha256(data).hexdigest() for name, data in files.items()},
              'scope': 'Read-only exact-commit source/structure review, including manual reading. No Windows result, engine rerun, native performance or owner acceptance claim.',
              'finding': 'At 51c49a4 the two new screenshot scripts were missing only from REQUIRED_QUALIFICATION; root corrected that independent custody list in 1b61af1.',
              'keyboard_followup': '3f38ca0 sends a real Up key to normalize the preserved selected result row before testing Down; it does not alter text selection or product behavior.'}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({name: result[name] for name in ['source_sha', 'checks', 'passed', 'ordinary_source_contracts', 'bootstrap_allowlist']}))
    return 0 if result['checks'] == result['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
