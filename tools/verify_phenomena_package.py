#!/usr/bin/env python3
"""Inspect a PHENOMENA evaluator ZIP without extracting or executing its contents.

This independent standard-library verifier checks archive integrity and declared
identity. Rendering, packed-script execution and owner acceptance are separate.
"""
from __future__ import annotations
import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path
import re
import stat
import struct
import unicodedata
import zipfile

SPECIMEN = "745d47fa3ebd6a91ce1c9bd11181688ce4237199bbbce11e2e330dc76d78947c"
MISSION = "LIVING-WORLDS-RENAISSANCE-004"
HEX40 = re.compile(r"[0-9a-f]{40}")
HEX64 = re.compile(r"[0-9a-f]{64}")
RESERVED = {"CON", "PRN", "AUX", "NUL"} | {
    p + str(n) for p in ("COM", "LPT") for n in range(1, 10)
}
PHENOMENA = {"phenomena." + name for name in (
    "vortex_lattice", "atmospheric_river", "pressure_garden", "dendritic_tide",
    "glass_mycelium", "signal_prairie", "colony_front", "spectral_reef",
    "optical_bloom", "fog_skeleton", "defect_loom", "luminous_estuary",
    "estuary_succession", "membrane_cathedral", "spectral_reefs", "dormant_basin", "vortex_orchard", "breathing_expanse", "lantern_marsh", "scar_archipelago",
)}
REQUIRED_QUALIFICATION = {
    "test_phenomena_fields.gd", "test_phenomena_life.gd", "test_phenomena_optics.gd",
    "test_phenomena.gd", "test_phenomena_strokes.gd", "gui_phenomena_probe.gd",
    "soak_phenomena.gd", "test_field_sampling.gd", "test_conservative_flux.gd", "test_cached_world.gd",
    "test_living_recycling.gd", "test_living_publication.gd", "test_field_compositing.gd",
    "test_replay_controls.gd", "test_phenomena_timeline_setup.gd", "test_phenomena_visibility.gd",
    "test_phenomena_timeline.gd", "test_living_habitat.gd",
    "test_scene_library.gd", "gui_scene_browser_probe.gd", "gui_timeline_probe.gd",
    "test_timeline_cross_platform.gd", "test_scene_clock_bounds.gd", "test_phenomena_compositing.gd",
    "test_particle_time_accounting.gd", "test_source_exact_encoding.gd", "test_timeline_import.gd", "gui_timeline_import_probe.gd",
    "test_frame_recorder.gd",
    "test_import_world_hold.gd",
    "test_timeline_verification.gd", "test_verified_exports.gd", "test_authored_save_limits.gd", "test_authored_save_limits.py", "test_capture_audit.gd", "capture_audit.gd",
    "test_screenshot_write.gd", "gui_help_screenshot_probe.gd", "gui_pointer_cancel_probe.gd",
    "test_timeline_replay_check.gd", "gui_timeline_replay_check_probe.gd", "test_timeline_life_controls.gd", "test_authored_restore_publication.gd",
    "test_phenomena_edit_feedback.gd", "gui_timeline_status_probe.gd", "gui_timeline_record_reset_probe.gd", "gui_scene_browser_keyboard_probe.gd",
}
REQUIRED_FIXTURES = {
    "living-worlds-004-linux.json", "living-worlds-004-linux.origin.json",
}

class VerificationError(ValueError):
    pass

def require(condition: bool, description: str) -> None:
    if not condition:
        raise VerificationError(description)

def safe_relative(name: str) -> str:
    require(isinstance(name, str) and bool(name), "Empty or non-string path")
    require("\\" not in name and not name.startswith("/"), f"Unsafe path: {name!r}")
    parts = name.split("/")
    require(all(part not in ("", ".", "..") for part in parts), f"Unsafe path: {name!r}")
    for part in parts:
        require(not part.endswith((".", " ")), f"Windows-ambiguous path: {name!r}")
        require(not any(ord(c) < 32 or ord(c) == 127 or c in '<>:"|?*' for c in part),
                f"Invalid Windows path: {name!r}")
        require(part.split(".", 1)[0].upper() not in RESERVED, f"Device path: {name!r}")
    return name

def canonical(name: str) -> str:
    return unicodedata.normalize("NFC", name).casefold()

def no_duplicate_keys(pairs: list[tuple[str, object]]) -> dict:
    result = {}
    for key, value in pairs:
        require(key not in result, f"Duplicate JSON key: {key!r}")
        result[key] = value
    return result

def finite_json(value: object) -> bool:
    if isinstance(value, float):
        return math.isfinite(value)
    if isinstance(value, list):
        return all(finite_json(item) for item in value)
    if isinstance(value, dict):
        return all(finite_json(item) for item in value.values())
    return True

def reject_constant(value: str) -> None:
    raise VerificationError("Non-finite JSON constant: " + value)

def read_json(archive: zipfile.ZipFile, entries: dict, name: str) -> tuple[object, bytes]:
    require(name in entries, "Missing required JSON: " + name)
    require(entries[name].file_size <= 16 * 1024 * 1024, "JSON exceeds budget: " + name)
    raw = archive.read(entries[name])
    value = json.loads(raw.decode("utf-8"), object_pairs_hook=no_duplicate_keys,
                       parse_constant=reject_constant)
    require(finite_json(value), "Non-finite JSON numeric value: " + name)
    return value, raw

def stream_sha256(stream) -> str:
    digest = hashlib.sha256()
    while block := stream.read(1024 * 1024):
        digest.update(block)
    return digest.hexdigest()

def inspect_pe(archive: zipfile.ZipFile, entry: zipfile.ZipInfo) -> dict:
    with archive.open(entry) as stream:
        dos = stream.read(64)
        require(len(dos) == 64 and dos[:2] == b"MZ", "Missing MZ header: " + entry.filename)
        offset = struct.unpack_from("<I", dos, 0x3C)[0]
        require(64 <= offset <= min(entry.file_size - 26, 16 * 1024 * 1024),
                "Invalid PE offset: " + entry.filename)
        stream.seek(offset)
        header = stream.read(26)
        require(len(header) == 26 and header[:4] == b"PE\0\0", "Missing PE signature")
        machine, sections, _, _, _, size, flags = struct.unpack_from("<HHIIIHH", header, 4)
        magic = struct.unpack_from("<H", header, 24)[0]
        require(machine == 0x8664 and magic == 0x20B, "Executable is not AMD64 PE32+")
        require(1 <= sections <= 96 and size >= 112 and offset + 24 + size <= entry.file_size,
                "Invalid PE headers: " + entry.filename)
        require(bool(flags & 0x0002) and not bool(flags & 0x2000), "PE is not an executable image")
    return {"machine": "AMD64", "optional_header": "PE32+", "sections": sections,
            "bytes": entry.file_size}

def inspect_examples(archive: zipfile.ZipFile, entries: dict) -> dict:
    index, _ = read_json(archive, entries, "samples/INDEX.json")
    require(isinstance(index, dict) and index.get("schema") == "xenovection.examples.v1",
            "Incorrect example index schema")
    scenes, patches = index.get("scenes"), index.get("patches")
    require(isinstance(scenes, list) and len(scenes) == 45, "Expected exactly 45 scenes")
    require(isinstance(patches, list) and len(patches) == 32, "Expected exactly 32 patches")
    scene_ids, scene_paths, patch_ids, patch_paths = set(), set(), set(), set()
    for row in scenes:
        require(isinstance(row, dict), "Malformed scene index row")
        identity, relative = row.get("id"), row.get("scene")
        require(isinstance(identity, str) and identity not in scene_ids, "Duplicate/invalid scene identity")
        relative = safe_relative(relative)
        require(relative.startswith("scenes/") and relative.endswith(".json"), "Invalid scene path")
        name = "samples/" + relative
        require(name not in scene_paths, "Duplicate scene file path")
        scene, _ = read_json(archive, entries, name)
        require(isinstance(scene, dict) and scene.get("schema") == "xenovection.scene.v2"
                and scene.get("preset_id") == identity, "Scene identity mismatch: " + identity)
        if identity in PHENOMENA:
            state = scene.get("phenomena")
            require(isinstance(state, dict) and state.get("schema") == "xenovection.phenomena.v1"
                    and state.get("active") is True
                    and state.get("recipe_id") == identity.removeprefix("phenomena."),
                    "Missing/mismatched phenomenon state: " + identity)
        scene_ids.add(identity)
        scene_paths.add(name)
    require({s for s in scene_ids if s.startswith("phenomena.")} == PHENOMENA,
            "The 20 required phenomenon scene identities do not match")
    for row in patches:
        require(isinstance(row, dict), "Malformed patch index row")
        identity, relative, preset_id = row.get("id"), row.get("patch"), row.get("preset_id")
        require(isinstance(identity, str) and identity not in patch_ids, "Duplicate/invalid patch identity")
        require(isinstance(preset_id, str) and preset_id in scene_ids, "Patch references an absent scene")
        relative = safe_relative(relative)
        require(relative.startswith("patches/") and relative.endswith(".json"), "Invalid patch path")
        name = "samples/" + relative
        require(name not in patch_paths, "Duplicate patch file path")
        patch, _ = read_json(archive, entries, name)
        require(isinstance(patch, dict) and patch.get("schema") == "xenovection.patch.v1"
                and patch.get("preset_id") == preset_id, "Patch identity mismatch: " + identity)
        patch_ids.add(identity)
        patch_paths.add(name)
    require({"patch." + s for s in PHENOMENA}.issubset(patch_ids), "Missing phenomenon synthesis patches")
    require({n for n in entries if n.startswith("samples/scenes/")} == scene_paths,
            "Scene directory has missing or unindexed files")
    require({n for n in entries if n.startswith("samples/patches/")} == patch_paths,
            "Patch directory has missing or unindexed files")
    return {"scenes": len(scenes), "patches": len(patches), "phenomena": sorted(PHENOMENA)}

def verify(path: Path, source_sha: str | None, tree_sha: str | None) -> dict:
    for label, expected in (("source", source_sha), ("tree", tree_sha)):
        require(expected is None or HEX40.fullmatch(expected) is not None,
                "Expected " + label + " SHA must contain 40 lowercase hexadecimal characters")
    with path.open("rb") as stream:
        archive_digest = stream_sha256(stream)
    with zipfile.ZipFile(path, "r") as archive:
        infos = archive.infolist()
        require(len(infos) <= 10000, "Too many ZIP entries")
        require(sum(e.file_size for e in infos) <= 2 * 1024 * 1024 * 1024, "ZIP exceeds 2 GiB expanded budget")
        entries, seen, file_names, directory_names = {}, set(), set(), set()
        for entry in infos:
            name = safe_relative(entry.filename[:-1] if entry.is_dir() else entry.filename)
            require(name == "Xenovection" or name.startswith("Xenovection/"),
                    "Archive must have one Xenovection/ root")
            key = canonical(name)
            require(key not in seen, "Duplicate/case-colliding ZIP path: " + name)
            seen.add(key)
            require(not entry.flag_bits & 1, "Encrypted ZIP entries are not supported")
            kind = stat.S_IFMT(entry.external_attr >> 16)
            require(kind in (0, stat.S_IFREG, stat.S_IFDIR), "Symlink or special ZIP entry")
            require(kind != stat.S_IFDIR or entry.is_dir(), "Directory mode/file name mismatch")
            require(not entry.is_dir() or kind != stat.S_IFREG, "File mode/directory name mismatch")
            if entry.is_dir():
                directory_names.add(key)
                continue
            require(name != "Xenovection", "Archive root is a file")
            file_names.add(key)
            relative = name[len("Xenovection/"):]
            require(not relative.casefold().endswith(".dll"), "Unexpected DLL: " + relative)
            entries[relative] = entry
        for name in file_names | directory_names:
            parts = name.split("/")
            for count in range(1, len(parts)):
                require("/".join(parts[:count]) not in file_names, "A file shadows an archive directory")
        required = {
            "BUILD.json", "SHA256SUMS.json", "Xenovection.exe", "Xenovection.console.exe",
            "Xenovection.pck", "data/synthetic_foundry.json", "qualification/SOURCE.json", "qualification/FIXTURES.json", "samples/INDEX.json",
            "Profile-Owner.ps1", "Profile-This-PC.cmd", "Profile-Ecosystem.cmd", "Profile-Integrated.cmd",
            "Profile-Phenomena.cmd", "Profile-Volumes.cmd", "Launch-Living-Worlds.cmd",
        }
        require(required.issubset(entries),
                "Missing evaluator files: " + ", ".join(sorted(required - entries.keys())))
        manifest, raw_manifest = read_json(archive, entries, "SHA256SUMS.json")
        require(isinstance(manifest, dict), "SHA256SUMS.json must map payload paths to SHA-256 hashes")
        require(set(manifest) == set(entries) - {"SHA256SUMS.json"}, "Checksums do not cover exactly all payload files")
        for name, expected in manifest.items():
            safe_relative(name)
            require(isinstance(expected, str) and HEX64.fullmatch(expected) is not None,
                    "Invalid SHA-256 declaration for " + name)
            with archive.open(entries[name]) as stream:
                actual = stream_sha256(stream)
            require(actual == expected, "Payload checksum mismatch: " + name)
        build, _ = read_json(archive, entries, "BUILD.json")
        require(isinstance(build, dict) and build.get("schema") == "xenovection.build.v1",
                "Incorrect build metadata schema")
        require(build.get("mission") == MISSION and build.get("status") == "Draft/HOLD",
                "Incorrect mission or non-HOLD disposition")
        for label, expected in (("source_sha", source_sha), ("tree_sha", tree_sha)):
            actual = build.get(label)
            require(isinstance(actual, str) and HEX40.fullmatch(actual) is not None, "Invalid build " + label)
            require(expected is None or actual == expected, "Build " + label + " differs from requested identity")
        require(isinstance(build.get("godot"), str) and build["godot"].startswith("4.7.2.stable."),
                "Build does not declare pinned Godot 4.7.2")
        require(build.get("specimen_sha256") == SPECIMEN
                and manifest["data/synthetic_foundry.json"] == SPECIMEN,
                "Protected specimen does not have its exact accepted bytes")
        executables = {name: inspect_pe(archive, entries[name])
                       for name in ("Xenovection.exe", "Xenovection.console.exe")}
        with archive.open(entries["Xenovection.pck"]) as stream:
            header = stream.read(20)
        require(len(header) == 20 and header[:4] == b"GDPC", "Invalid Godot PCK signature")
        pack_format, major, minor, patch = struct.unpack_from("<IIII", header, 4)
        require((major, minor, patch) == (4, 7, 2), "PCK engine identity is not 4.7.2")
        examples = inspect_examples(archive, entries)
        custody, _ = read_json(archive, entries, "qualification/SOURCE.json")
        require(isinstance(custody, dict) and REQUIRED_QUALIFICATION.issubset(custody),
                "Source custody is missing required phenomenon tests/probes")
        for name, identity in custody.items():
            safe_relative(name)
            require("/" not in name and isinstance(identity, dict), "Malformed qualification custody entry")
            safe_relative(identity.get("source_path"))
            require(isinstance(identity.get("sha256"), str) and HEX64.fullmatch(identity["sha256"]) is not None,
                    "Invalid qualification source hash")
            if name in REQUIRED_QUALIFICATION:
                require(identity["source_path"] == "tests/" + name, "Incorrect test source path: " + name)
            if name.endswith(".py"):
                driver_path = "qualification/" + name
                require(driver_path in entries, "Missing external qualification driver: " + name)
                require(hashlib.sha256(archive.read(entries[driver_path])).hexdigest() == identity["sha256"],
                        "External qualification driver differs from its source custody: " + name)
        fixtures, _ = read_json(archive, entries, "qualification/FIXTURES.json")
        require(isinstance(fixtures, dict) and set(fixtures) == REQUIRED_FIXTURES,
                "Qualification data fixtures do not match the declared bounded set")
        for name, identity in fixtures.items():
            safe_relative(name)
            require(isinstance(identity, dict) and identity.get("source_path") == "tests/fixtures/" + name,
                    "Incorrect qualification fixture source path: " + name)
            payload_name = "qualification/fixtures/" + name
            _, raw = read_json(archive, entries, payload_name)
            require(identity.get("bytes") == len(raw) and identity.get("sha256") == manifest[payload_name],
                    "Qualification fixture custody/hash mismatch: " + name)
        return {
            "status": "PASS", "archive": str(path.resolve()), "archive_bytes": path.stat().st_size,
            "archive_sha256": archive_digest, "build": build, "payload_files": len(manifest),
            "uncompressed_bytes": sum(e.file_size for e in infos),
            "manifest_sha256": hashlib.sha256(raw_manifest).hexdigest(), "executables": executables,
            "pck": {"format": pack_format, "engine_version": [major, minor, patch]},
            "examples": examples, "qualification_custody_entries": len(custody),
            "qualification_fixture_entries": len(fixtures),
            "required_qualification": sorted(REQUIRED_QUALIFICATION),
            "executed_payload": False, "physical_owner_acceptance": False,
            "scope": "Archive integrity and declared identity; packed scripts, rendering and owner performance are separate gates.",
        }

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--source-sha")
    parser.add_argument("--tree-sha")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.resolve() == args.archive.resolve():
        parser.error("--output must not overwrite the archive")
    receipt = {
        "schema": "xenovection.phenomena.archive-verification.v1",
        "verified_at_utc": datetime.now(timezone.utc).isoformat(),
        "archive": str(args.archive.resolve()),
    }
    try:
        receipt.update(verify(args.archive, args.source_sha, args.tree_sha))
    except (VerificationError, ValueError, OSError, zipfile.BadZipFile, struct.error) as error:
        receipt.update({"status": "FAIL", "error": str(error), "executed_payload": False,
                        "physical_owner_acceptance": False})
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2, sort_keys=True))
    return 0 if receipt["status"] == "PASS" else 1

if __name__ == "__main__":
    raise SystemExit(main())
