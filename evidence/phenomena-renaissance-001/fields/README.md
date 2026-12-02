# Native field response qualification

**58/58 checks passed; Godot exited 0.** The tested production source is `dcb89dea4db486947c83a2e6c4e30f909f33c3a9`. This includes 31 structural/determinism contracts and 27 native graphical checks under Vulkan Forward+ on llvmpipe (LLVM 19.1.7). Exact source and artifact SHA-256 values are in [qualification.json](qualification.json).

## What the native checks establish

Each family starts at five seconds of explicitly advanced field time. A direct spatial disturbance changes actual rendered pixels while weather time remains frozen. Two further seconds of evolution change the image again while preserving the same filament mesh object. Defect Loom then changes CHAOS from 0.25 to 1.0 at frozen time; actual pixels change without a geometry rebuild. These are controls on rendered behavior, not assertions based only on shader creation.

The structural checks cover deterministic state across presentation tiers, persistent geometry under modulation, bounded finite coupling samples, pressure and flow injection, source limits, decay/recovery, pause/reverse handling, seed reset and a sixty-second numerical soak. Live tier changes preserve numerical history.

## Captures

All 13 native captures are retained at 1120x700. The [contact sheet](field-contact-sheet.png) is a derived overview of the evolved frame for each family.

| Family | Before disturbance | Disturbed at frozen time | Evolved two seconds |
|---|---|---|---|
| Vortex Lattice | [Before](native-final-0-before.png) | [Disturbed](native-final-0-disturbed.png) | [Evolved](native-final-0-evolved.png) |
| Atmospheric River | [Before](native-final-1-before.png) | [Disturbed](native-final-1-disturbed.png) | [Evolved](native-final-1-evolved.png) |
| Pressure Membrane | [Before](native-final-2-before.png) | [Disturbed](native-final-2-disturbed.png) | [Evolved](native-final-2-evolved.png) |
| Defect Loom | [Before](native-final-3-before.png) | [Disturbed](native-final-3-disturbed.png) | [Evolved](native-final-3-evolved.png) |

The thirteenth capture, [Defect Loom with CHAOS 1.0](native-final-3-chaos.png), compares directly with its evolved frame at the same numerical time. Vortex Lattice, Atmospheric River and Pressure Membrane retain PROMOTE disposition; Defect Loom remains GALLERY/LAB.

## Scope and reproducibility

[native-final.log](native-final.log) contains every check; [native-final.json](native-final.json) records image differences and per-family state/geometry metrics. [The memory trace](native-final-memory.jsonl) samples process RSS and host availability every 0.5 seconds; its highest sampled process high-water reading is 545044 KiB. This is process memory instrumentation, not GPU VRAM measurement or a frame-time benchmark.

The probe calls the field component directly. It does not establish actual pointer dispatch; the separate GUI witness covers that boundary. This source-only hosted software render does not establish extracted-package correctness, physical TITAN RTX performance, owner aesthetics, monitor appearance or interaction feel.

Reproduction requires the pinned native Vulkan software driver used by the repository graphical workflow:

```sh
python tools/run_graphical.py --icd /tmp/xenovection-phenomena-runtime/lvp_icd.json --library-path /tmp/xenovection-phenomena-runtime --timeout 150 -- --path app --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --script ../tests/test_phenomena_fields.gd -- --field-visual --output-prefix=/tmp/xeno-field-visual/native-final
```

The archived run additionally used a wrapper that execs the same Godot PID while a child samples memory. The runner sets `LP_NUM_THREADS=4`.
