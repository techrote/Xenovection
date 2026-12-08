# Source, scene and editing ownership review

This independent headless review passed **3,092/3,092 checks**, including **2,178 obsolete-object release observations**, against cumulative source `40b646b0b298086b8e6dd568b7c45a669130cb2f`. The source commit and all 156 application-file SHA-256 hashes were unchanged before and after execution. Godot was `4.7.2.stable.official.ed1daf0bf`. The process exited successfully with no engine, parse or resource-leak diagnostic.

## What was exercised

The probe instantiated the production Main and visited all **45 catalogue scenes**. Each active Phenomena scene took three forced numerical steps so its instance-owned caches were exercised. Before replacing a scene, the probe retained only weak references to its old Synth graph and ecological-audio model, Field node/materials/meshes, Living node/world/RNG/flux/images/textures/materials/MultiMeshes/meshes, and Optical Environment node/images/textures/materials/meshes. It waited two process boundaries after each transition for queued UI destruction. Every tested obsolete object was released. It also checked final Main destruction and its persistent RefCounted service objects.

At every transition, Source, Main, Optical and Selection shared the current immutable source. Filament held its intentionally separate but equal current snapshot. All lookup and geometry-source cardinalities matched the current dataset, and the synthetic sample replay remained bounded and matched to that source. The one intentional static verified historical snapshot stayed at **288 nodes and 11,520 edges**. Scene timing histories remained within their existing bounds.

An additional **160 actual Selection edits** filled the **48-entry** undo history. Complete Undo and Redo transferred those entries without growing their combined count; a divergent edit disposed of the redo branch; replacing the source revision cleared obsolete membership and history.

The production Synth panel accepted **72 edits** with changing source and route IDs. Old graphs and old performance-control nodes were released after replacement, while the bus retained exactly one current Synth source and route. Its **32-entry** edit history remained bounded through complete Undo and Redo. **2,500 subsequent graph advances** overwrote the intended **1,024-entry** timing ring and retained only current node state.

## Interpretation and limits

No tested simulation/source/editing ownership defect was found, so this checkpoint changes no product code. The raw object, node, resource and static-memory counters are retained for context. They are engine observations, not process RSS or driver residency measurements. The counted weak-reference release observations include repeat categories across transitions; they are not a count of unique application object types.

This is one bounded catalogue sweep and editing exercise, not a multi-hour application soak. It does not measure GPU execution or resolve the separate native full-catalogue RSS growth retained in `../owner-profiles/lifecycle-controls/`. Preloaded shared scripts/shaders and the verified historical source are intentional shared resources and were not treated as obsolete per-scene objects. Camera, numerical stepping and renderer semantics were not modified.

## Files and reproduction

- `resource_ownership_review.gd`: executable probe, preloading the application under the supplied `--path`.
- `resource-ownership-review.log`: complete raw process output, including every scene receipt and the final result.
- `resource-ownership-review.json`: parsed final result.
- `resource-ownership-context.json`: exact command, source identity, unchanged file hashes and diagnostic audit.
- `resource-ownership-SHA256SUMS.json`: hashes for this bounded evidence set.

Run from a source checkout with the exact Godot version above, supplying absolute paths:

```text
godot --headless --audio-driver Dummy --path <checkout>/app --script <checkout>/evidence/living-worlds-004/simulation/resource_ownership_review.gd
```

This independent review is evidence, not a new routine qualification gate or a native performance claim.
