#!/usr/bin/env python3
"""Export a self-contained Windows evaluator with exact source/build identity.

Use an official Godot 4.7.2 editor and verified matching export templates.
This script never downloads an unpinned runtime or includes host user data.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

GODOT_VERSION = "4.7.2.stable"
QUALIFICATION_DRIVERS = ("test_authored_save_limits.py",)
QUALIFICATION_FIXTURES = (
    "living-worlds-004-linux.json",
    "living-worlds-004-linux.origin.json",
)


def run(command: list[str], *, cwd: Path) -> None:
    result = subprocess.run(command, cwd=cwd, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    print(result.stdout, end="")
    if result.returncode or any(token in result.stdout for token in ("SCRIPT ERROR:", "Parse Error:", "Shader compilation failed", "ERROR:", "ObjectDB instances leaked", "resources still in use", "RIDs of type")):
        raise RuntimeError(f"Command failed: {command[0]} (exit {result.returncode})")


def evaluator_launchers() -> dict[str, str]:
    """Keep entry points stable while routing profiles through fresh checked runs."""
    commands = {
        "Launch-Original-Instrument.cmd": 'start "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan %*',
        "Launch-Compatibility.cmd": 'start "" "Xenovection.exe" --rendering-method gl_compatibility --rendering-driver opengl3 %*',
        "Launch-Ecosystem.cmd": 'start "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --ecosystem=0',
        "Launch-Integrated.cmd": 'start "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --preset=composition.spectral_vortex',
        "Launch-Phenomena.cmd": 'start "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --preset=phenomena.vortex_lattice',
        "Launch-Living-Worlds.cmd": 'start "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --preset=phenomena.estuary_succession',
    }
    commands["Launch-Xenovection.cmd"] = commands["Launch-Phenomena.cmd"]
    launchers = {name: '@echo off\r\ncd /d "%~dp0"\r\n' + command + '\r\n' for name, command in commands.items()}
    for suite in ("This-PC", "Ecosystem", "Integrated", "Phenomena", "Volumes"):
        launchers[f"Profile-{suite}.cmd"] = "\r\n".join((
            "@echo off", "setlocal", 'cd /d "%~dp0"',
            'rem Rebuild stock Windows PowerShell module paths for this child only.',
            'set "PSModulePath="',
            f'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Profile-Owner.ps1" -Suite "{suite}"',
            'set "profile_exit=%errorlevel%"',
            'if not defined XENOVECTION_NO_PAUSE pause',
            'exit /b %profile_exit%', "",
        ))
    return launchers


def write_launchers(root: Path, package: Path) -> None:
    shutil.copy2(root / "packaging" / "Profile-Owner.ps1", package / "Profile-Owner.ps1")
    for filename, content in evaluator_launchers().items():
        (package / filename).write_bytes(content.encode("utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--templates", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=Path("build"))
    parser.add_argument("--source-sha")
    parser.add_argument("--skip-tests", action="store_true")
    options = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    app = root / "app"
    actual_sha = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    sha = options.source_sha or actual_sha
    if sha != actual_sha:
        raise RuntimeError("Requested source SHA does not equal the checked-out commit")
    tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=root, text=True).strip()
    dirty = bool(subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=root, text=True).strip())
    if dirty:
        raise RuntimeError("Refusing to label a modified tracked working tree with a committed source SHA")
    untracked = subprocess.check_output(["git", "ls-files", "--others", "--exclude-standard", "app", "tools", "tests", "packaging"], cwd=root, text=True).strip()
    if untracked:
        raise RuntimeError("Refusing to package uncommitted source files: " + untracked)
    actual_engine = subprocess.check_output([options.godot, "--version"], text=True).strip()
    if not actual_engine.startswith(GODOT_VERSION + "."):
        raise RuntimeError("Expected pinned Godot " + GODOT_VERSION + ", got " + actual_engine)
    output = options.output.resolve()
    package = output / "Xenovection-Windows"
    if package.exists():
        shutil.rmtree(package)
    package.mkdir(parents=True, exist_ok=True)
    build = {"schema": "xenovection.build.v1", "source_sha": sha, "tree_sha": tree,
             "repository": "https://github.com/techrote/Xenovection", "godot": actual_engine,
             "status": "Draft/HOLD", "mission": "LIVING-WORLDS-RENAISSANCE-004", "primary_renderer": "Vulkan Forward+",
             "specimen_sha256": "745d47fa3ebd6a91ce1c9bd11181688ce4237199bbbce11e2e330dc76d78947c"}
    (app / "build_info.json").write_text(json.dumps(build, indent=2) + "\n", encoding="utf-8", newline="\n")
    # These are exact copies of committed tests, included as runtime resources
    # so the independently extracted executable can run the same assertions.
    qualification = app / "qualification"
    if qualification.exists():
        raise RuntimeError("Refusing to overwrite an existing qualification staging directory")
    # Custom templates keep the package reproducible without a machine-wide install.
    export_file = app / "export_presets.cfg"
    original = export_file.read_bytes()
    configuration = original.decode()
    templates = options.templates.resolve()
    for kind in ("debug", "release"):
        template = templates / f"windows_{kind}_x86_64.exe"
        if not template.is_file():
            raise FileNotFoundError(template)
        configuration = configuration.replace(f'custom_template/{kind}=""', f'custom_template/{kind}="{template.as_posix()}"')
    qualification.mkdir()
    script_hashes = {}
    fixture_hashes = {}
    try:
        scripts = sorted((root / "tests").glob("*.gd")) + [
            app / "rendering/filaments/verify_filaments.gd",
            app / "rendering/optical/verify_optical.gd",
        ]
        for script in scripts:
            shutil.copy2(script, qualification / script.name)
            script_hashes[script.name] = {
                "source_path": script.relative_to(root).as_posix(),
                "sha256": hashlib.file_digest(script.open("rb"), "sha256").hexdigest(),
            }
        for name in QUALIFICATION_DRIVERS:
            driver = root / "tests" / name
            script_hashes[name] = {"source_path": driver.relative_to(root).as_posix(),
                                   "sha256": hashlib.sha256(driver.read_bytes()).hexdigest()}
        (qualification / "SOURCE.json").write_text(json.dumps(script_hashes, indent=2) + "\n", encoding="utf-8", newline="\n")
        (qualification / "fixtures").mkdir()
        for name in QUALIFICATION_FIXTURES:
            fixture = root / "tests" / "fixtures" / name
            shutil.copy2(fixture, qualification / "fixtures" / name)
            fixture_hashes[name] = {
                "source_path": fixture.relative_to(root).as_posix(),
                "sha256": hashlib.sha256(fixture.read_bytes()).hexdigest(),
                "bytes": fixture.stat().st_size,
            }
        (qualification / "FIXTURES.json").write_text(json.dumps(fixture_hashes, indent=2) + "\n", encoding="utf-8", newline="\n")
        export_file.write_text(configuration, encoding="utf-8", newline="\n")
        run([options.godot, "--headless", "--path", str(app), "--editor", "--import"], cwd=root)
        if not options.skip_tests:
            for test in (
                '../tests/test_core.gd',
                '../tests/test_integration.gd',
                '../tests/test_matter.gd',
                '../tests/test_synth.gd',
                '../tests/test_ecology.gd',
                '../tests/test_compositions.gd',
                '../tests/test_matter_optics.gd',
                '../tests/test_convergence_ecology.gd',
                '../tests/test_convergence.gd',
                '../tests/test_phenomena_fields.gd',
                '../tests/test_phenomena_life.gd',
                '../tests/test_phenomena_optics.gd',
                '../tests/test_phenomena.gd',
                '../tests/test_phenomena_strokes.gd',
                '../tests/test_field_sampling.gd',
                '../tests/test_conservative_flux.gd',
                '../tests/test_cached_world.gd',
                '../tests/test_living_recycling.gd',
                '../tests/test_living_publication.gd',
                '../tests/test_field_compositing.gd',
                '../tests/test_replay_controls.gd',
                '../tests/test_phenomena_timeline_setup.gd',
                '../tests/test_phenomena_visibility.gd',
                '../tests/test_phenomena_timeline.gd',
                '../tests/test_timeline_cross_platform.gd',
                '../tests/test_scene_clock_bounds.gd',
                '../tests/test_particle_time_accounting.gd',
                '../tests/test_source_exact_encoding.gd',
                '../tests/test_timeline_import.gd',
                '../tests/test_frame_recorder.gd',
                '../tests/test_import_world_hold.gd',
                '../tests/test_timeline_verification.gd',
                '../tests/test_verified_exports.gd',
                '../tests/test_screenshot_write.gd',
                '../tests/test_timeline_replay_check.gd',
                '../tests/test_timeline_life_controls.gd',
                '../tests/test_authored_restore_publication.gd',
                '../tests/test_phenomena_edit_feedback.gd',
                '../tests/test_capture_audit.gd',
                '../tests/test_phenomena_compositing.gd',
                '../tests/test_living_habitat.gd',
                '../tests/test_scene_library.gd',
                'res://rendering/filaments/verify_filaments.gd',
                'res://rendering/optical/verify_optical.gd',
            ):
                run([options.godot, "--headless", "--path", str(app), "--script", test], cwd=root)
            import sys
            run([sys.executable, str(root / "tests" / "verify_source_exact.py"), "--godot", options.godot], cwd=root)
            run([sys.executable, str(root / "tests" / "test_profile_cli.py"), "--engine", options.godot,
                 "--output", str(output / "profile-cli-contracts")], cwd=root)
            run([sys.executable, str(root / "tests" / "test_owner_profile_packaging.py")], cwd=root)
            run([sys.executable, str(root / "tests" / "test_capture_audit_write.py"), "--godot", options.godot,
                 "--receipt", str(output / "capture-audit-write-contracts.json")], cwd=root)
            run([sys.executable, str(root / "tests" / "test_authored_save_limits.py"), "--normal-only",
                 "--engine", options.godot, "--output", str(output / "authored-save-contracts")], cwd=root)
        run([options.godot, "--headless", "--path", str(app), "--script", str(root / "tools/export_examples.gd"), "--", "--output-directory=" + str(package / "samples")], cwd=root)
        run([options.godot, "--headless", "--path", str(app), "--export-release", "Windows Desktop", str(package / "Xenovection.exe")], cwd=root)
    finally:
        export_file.write_bytes(original)
        shutil.rmtree(qualification)
    for filename in ("Xenovection.exe", "Xenovection.console.exe", "Xenovection.pck"):
        if not (package / filename).is_file():
            raise RuntimeError("Missing required evaluator file: " + filename)
    (package / "BUILD.json").write_text(json.dumps(build, indent=2) + "\n", encoding="utf-8", newline="\n")
    shutil.copy2(root / "packaging" / "START-HERE.txt", package / "START-HERE.txt")
    shutil.copytree(root / "packaging" / "licenses", package / "licenses", dirs_exist_ok=True)
    (package / "data").mkdir()
    shutil.copy2(app / "data/synthetic_foundry.json", package / "data/synthetic_foundry.json")
    (package / "qualification").mkdir()
    (package / "qualification/SOURCE.json").write_text(json.dumps(script_hashes, indent=2) + "\n", encoding="utf-8", newline="\n")
    for name in QUALIFICATION_DRIVERS:
        shutil.copy2(root / "tests" / name, package / "qualification" / name)
    (package / "qualification/FIXTURES.json").write_text(json.dumps(fixture_hashes, indent=2) + "\n", encoding="utf-8", newline="\n")
    (package / "qualification/fixtures").mkdir()
    for name in QUALIFICATION_FIXTURES:
        shutil.copy2(root / "tests" / "fixtures" / name, package / "qualification/fixtures" / name)
    shutil.copytree(root / "docs", package / "documentation", dirs_exist_ok=True)
    write_launchers(root, package)
    hashes = {}
    for path in sorted(package.rglob("*")):
        if path.is_file() and path.name != "SHA256SUMS.json":
            hashes[path.relative_to(package).as_posix()] = hashlib.file_digest(path.open("rb"), "sha256").hexdigest()
    (package / "SHA256SUMS.json").write_text(json.dumps(hashes, indent=2) + "\n", encoding="utf-8", newline="\n")
    archive = output / f"Xenovection-LIVING-WORLDS-RENAISSANCE-004-Windows-{sha[:12]}.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as target:
        for path in sorted(package.rglob("*")):
            if path.is_file():
                target.write(path, "Xenovection/" + path.relative_to(package).as_posix())
    receipt = {"archive": archive.name, "bytes": archive.stat().st_size,
               "sha256": hashlib.file_digest(archive.open("rb"), "sha256").hexdigest(), "build": build,
               "payload_files": len(hashes)}
    (output / "package-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(json.dumps(receipt, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
