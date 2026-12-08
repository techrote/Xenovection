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
QUALIFICATION_FIXTURES = (
    "living-worlds-004-linux.json",
    "living-worlds-004-linux.origin.json",
)


def run(command: list[str], *, cwd: Path) -> None:
    result = subprocess.run(command, cwd=cwd, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    print(result.stdout, end="")
    if result.returncode or any(token in result.stdout for token in ("SCRIPT ERROR:", "Parse Error:", "Shader compilation failed", "ERROR:", "ObjectDB instances leaked", "resources still in use", "RIDs of type")):
        raise RuntimeError(f"Command failed: {command[0]} (exit {result.returncode})")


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
                '../tests/test_phenomena_compositing.gd',
                '../tests/test_living_habitat.gd',
                '../tests/test_scene_library.gd',
                'res://rendering/filaments/verify_filaments.gd',
                'res://rendering/optical/verify_optical.gd',
            ):
                run([options.godot, "--headless", "--path", str(app), "--script", test], cwd=root)
            import sys
            run([sys.executable, str(root / "tests" / "verify_source_exact.py"), "--godot", options.godot], cwd=root)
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
    (package / "qualification/FIXTURES.json").write_text(json.dumps(fixture_hashes, indent=2) + "\n", encoding="utf-8", newline="\n")
    (package / "qualification/fixtures").mkdir()
    for name in QUALIFICATION_FIXTURES:
        shutil.copy2(root / "tests" / "fixtures" / name, package / "qualification/fixtures" / name)
    shutil.copytree(root / "docs", package / "documentation", dirs_exist_ok=True)
    launchers = {
        "Launch-Xenovection.cmd": '@echo off\r\ncd /d "%~dp0"\r\nstart "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan %*\r\n',
        "Launch-Compatibility.cmd": '@echo off\r\ncd /d "%~dp0"\r\nstart "" "Xenovection.exe" --rendering-method gl_compatibility --rendering-driver opengl3 %*\r\n',
        "Profile-This-PC.cmd": '@echo off\r\ncd /d "%~dp0"\r\n"Xenovection.console.exe" --rendering-method forward_plus --rendering-driver vulkan --disable-vsync -- --preset=hybrid --warmup=120 --profile-frames=600 --profile="%~dp0owner-performance.json"\r\necho Performance receipt: owner-performance.json\r\npause\r\n',
    }
    launchers["Launch-Ecosystem.cmd"] = '@echo off\r\ncd /d "%~dp0"\r\nstart "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --ecosystem=0\r\n'
    launchers["Profile-Ecosystem.cmd"] = '@echo off\r\ncd /d "%~dp0"\r\n"Xenovection.console.exe" --rendering-method forward_plus --rendering-driver vulkan --disable-vsync -- --ecosystem=1 --eco-frames=600 --eco-profile="%~dp0owner-ecosystem-performance.json"\r\necho Performance receipt: owner-ecosystem-performance.json\r\npause\r\n'
    launchers["Launch-Integrated.cmd"] = '@echo off\r\ncd /d "%~dp0"\r\nstart "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --preset=composition.spectral_vortex\r\n'
    launchers["Profile-Integrated.cmd"] = '@echo off\r\ncd /d "%~dp0"\r\n"Xenovection.console.exe" --rendering-method forward_plus --rendering-driver vulkan --disable-vsync -- --preset=composition.matter_orchestra --warmup=120 --profile-frames=600 --profile="%~dp0owner-integrated-performance.json"\r\necho Performance receipt: owner-integrated-performance.json\r\npause\r\n'
    launchers["Launch-Original-Instrument.cmd"] = launchers["Launch-Xenovection.cmd"]
    launchers["Launch-Phenomena.cmd"] = '@echo off\r\ncd /d "%~dp0"\r\nstart "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --preset=phenomena.vortex_lattice\r\n'
    launchers["Launch-Living-Worlds.cmd"] = '@echo off\r\ncd /d "%~dp0"\r\nstart "" "Xenovection.exe" --rendering-method forward_plus --rendering-driver vulkan -- --preset=phenomena.estuary_succession\r\n'
    launchers["Launch-Xenovection.cmd"] = launchers["Launch-Phenomena.cmd"]
    profile_lines = ['@echo off', 'cd /d "%~dp0"', 'if not exist owner-phenomena mkdir owner-phenomena']
    for scene, tier in (("luminous_estuary", 1), ("fog_skeleton", 0), ("fog_skeleton", 1), ("fog_skeleton", 2)):
        profile_lines.append(f'"Xenovection.console.exe" --rendering-method forward_plus --rendering-driver vulkan --disable-vsync -- --preset=phenomena.{scene} --tier={tier} --warmup=120 --profile-frames=600 --profile="%~dp0owner-phenomena/{scene}-tier{tier}.json"')
    profile_lines += ['echo Retain the owner-phenomena folder with your visual notes.', 'pause']
    launchers["Profile-Phenomena.cmd"] = '\r\n'.join(profile_lines) + '\r\n'
    # Match the hosted Fog Skeleton fixed/adaptive experiment on the owner GPU.
    # Keep scene/field tier, frozen ticks, warmup and measurement length constant.
    # Refuse to overwrite previous measurements or accept stale/missing receipts.
    volume_lines = ['@echo off', 'cd /d "%~dp0"',
                    'if exist "owner-volume-comparison" goto existing',
                    'mkdir "owner-volume-comparison"', 'if errorlevel 1 goto failed']
    for name, budget, extra in (
        ("disabled", 0, "--no-volume"), ("fixed16", 0, ""),
        ("fixed28", 1, ""), ("fixed40", 2, ""), ("adaptive28", 1, "--adaptive-volume"),
    ):
        receipt = f'owner-volume-comparison/{name}.json'
        engine_log = f'owner-volume-comparison/{name}-engine.log'
        volume_lines += [
            f'echo Profiling {name}',
            f'"Xenovection.console.exe" --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 --disable-vsync --log-file "%~dp0{engine_log}" -- --preset=phenomena.fog_skeleton --clean --tier=1 --volume-tier={budget} --phenomena-prewarm=120 --hold-phenomena --warmup=120 --profile-frames=600 --profile="%~dp0{receipt}" {extra}',
            'if errorlevel 1 goto failed', f'if not exist "{receipt}" goto failed',
        ]
    volume_lines += ['echo Retain all receipts and engine logs in owner-volume-comparison.',
                     'pause', 'exit /b 0', ':existing',
                     'echo Rename the existing owner-volume-comparison folder before rerunning.',
                     'pause', 'exit /b 1', ':failed',
                     'echo Profiling stopped. Retain partial receipts and logs; do not treat them as a complete comparison.',
                     'pause', 'exit /b 1']
    launchers["Profile-Volumes.cmd"] = '\r\n'.join(volume_lines) + '\r\n'
    for filename, content in launchers.items():
        (package / filename).write_bytes(content.encode("utf-8"))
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
