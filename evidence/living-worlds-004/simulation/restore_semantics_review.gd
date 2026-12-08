extends SceneTree
## Independent causal/visibility review of synchronous authored publication batching.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func make(recipe: Dictionary):
	var target = Runtime.new()
	root.add_child(target)
	target.configure(recipe)
	return target

func direct_restore(target, authored: Dictionary) -> void:
	target._restore_domain_settings(authored)
	target.gestures = authored.gestures.duplicate(true)
	for gesture in target.gestures: target._apply_gesture(gesture)
	target._refresh_visibility()

func mixed_gestures() -> Array:
	return [
		{"tool": "disturb", "point": [-9.0, -6.0, 0.0], "points": [[-9.0, -6.0, 0.0], [-3.0, 1.0, 0.0], [9.0, 6.0, 0.0]], "strength": 2.0},
		{"tool": "carve", "point": [1.0, -1.0, 0.0], "points": [[1.0, -1.0, 0.0], [-0.5, 0.75, 0.0]], "strength": 0.7},
		{"tool": "plant", "point": [0.0, 0.0, 0.0], "points": [[0.0, 0.0, 0.0], [1.25, 0.625, 0.0]], "strength": 0.0},
		{"tool": "resource", "point": [2.0, -1.0, 0.0], "strength": 0.5},
		{"tool": "vortex", "point": [-1.0, 1.0, 0.0], "strength": 1.25},
		{"tool": "disturb", "point": [0.5, 0.25, 0.0], "strength": 0.0}
	]

func _run() -> void:
	var ids := ["estuary_succession", "membrane_cathedral", "spectral_reefs", "dormant_basin",
		"vortex_orchard", "breathing_expanse", "lantern_marsh", "scar_archipelago"]
	var modes := ["visible", "disabled", "isolated-field", "frozen", "isolated-living"]
	for index in range(ids.size()):
		var recipe: Dictionary = Timeline.recipe_for(ids[index])
		var reference = make(recipe)
		var candidate = make(recipe)
		var authored: Dictionary = reference.authored_snapshot()
		authored.tier = index % 3
		authored.gestures = mixed_gestures()
		var mode: String = modes[index % modes.size()]
		authored.enabled.living = mode != "disabled"
		authored.frozen.living = mode == "frozen"
		authored.isolated = mode.begins_with("isolated")
		authored.selected = "living" if mode == "isolated-living" else "field"
		var label: String = ids[index] + " / " + mode
		check(Runtime.valid_snapshot(authored, ids[index]), "Edge coordinates, zero/maximum strengths and mixed legacy/hosted samples validate: " + label)
		direct_restore(reference, authored)
		candidate.restore_authored(authored, {"phenomena": recipe})
		check(reference.authored_snapshot() == candidate.authored_snapshot(), "Authored ordering and flags match the per-sample control: " + label)
		check(reference.timeline_digest() == candidate.timeline_digest(), "Full numerical continuation matches after restore: " + label)
		check(var_to_bytes(reference.living._observation) == var_to_bytes(candidate.living._observation),
			"Causal living observation cache remains exact after ordered interventions: " + label)
		var shown: bool = authored.enabled.living and (not authored.isolated or authored.selected == "living")
		check(candidate.living.presentation_enabled == shown and candidate.living.visible == shown
			and bool(candidate.living.metrics().publication_pending) == not shown,
			"Final publication ownership follows actual visibility, including disabled/frozen settings: " + label)
		if shown:
			check(reference.living._state_image.get_data() == candidate.living._state_image.get_data(),
				"The first visible state texture matches the direct control exactly: " + label)
		var bus = Bus.new()
		candidate.register_targets(bus)
		bus.clocks.displacement.rate = 0.75
		bus.clocks.normal.rate = 1.25
		for tick in range(5):
			reference.step({}, bus)
			candidate.step({}, bus)
		check(reference.timeline_digest() == candidate.timeline_digest(), "Future coupled ticks preserve continuation with the restored visibility/freeze choices: " + label)
		var before_reveal: int = candidate.living.texture_uploads
		for target in [reference, candidate]:
			target.enabled.living = true
			target.frozen.living = false
			target.set_isolated(false)
		check(candidate.living.presentation_enabled and not candidate.living.metrics().publication_pending,
			"Reveal or re-enable resolves all pending living publication: " + label)
		if not shown:
			check(candidate.living.texture_uploads == before_reveal + 1,
				"A previously hidden or disabled restore flushes exactly once on reveal: " + label)
		check(reference.living._state_image.get_data() == candidate.living._state_image.get_data(),
			"Revealed current state texture remains byte-identical: " + label)
		for target in [reference, candidate]: target.set_audio_enabled(true)
		for tick in range(6):
			reference.step({}, bus)
			candidate.step({}, bus)
		check(reference.timeline_digest() == candidate.timeline_digest(), "Resumed coupled numerical futures remain exact: " + label)
		check(candidate.audio_blocks == 6 and reference.audio_blocks == 6
			and var_to_bytes(candidate.audio_queue) == var_to_bytes(reference.audio_queue),
			"Six actual generated PCM blocks retain exact causal equivalence after restore: " + label)
		receipts.append({"id": ids[index], "mode": mode, "tier": authored.tier,
			"points": candidate.authored_point_count(), "audio_blocks": candidate.audio_blocks,
			"final_digest": candidate.timeline_digest()})
		reference.free()
		candidate.free()
	var empty = make(Timeline.recipe_for("estuary_succession"))
	var empty_snapshot: Dictionary = empty.authored_snapshot()
	var before: Array = empty.timeline_digest()
	empty.restart()
	check(empty.timeline_digest() == before and empty.authored_snapshot() == empty_snapshot
		and empty.living.texture_uploads == 1 and not empty.living.metrics().publication_pending,
		"Empty authored restart does not manufacture a redundant final state upload")
	empty.configure({})
	var inactive: Dictionary = empty.authored_snapshot()
	empty.restore_authored(inactive, {})
	check(not empty.active and not is_instance_valid(empty.living) and empty.authored_snapshot() == inactive,
		"Inactive authored restore requires no living publication owner")
	empty.free()
	print("RESTORE_SEMANTICS_REVIEW_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Independent causal observation, numerical continuation, raw texture and generated PCM equivalence across all eight profiles and visibility/freeze edges. Same-engine bounded headless evidence; no output-device, GPU or throughput claim."}))
	quit(0 if failures.is_empty() else 1)
