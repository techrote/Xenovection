extends SceneTree
## Atomic authored restore publishes the final living state, preserving every
## ordered numerical sample. The direct control retains per-sample publication.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func make(recipe: Dictionary):
	var result = Runtime.new()
	root.add_child(result)
	result.configure(recipe)
	return result

func published_equal(a, b) -> bool:
	if a._state_image.get_data() != b._state_image.get_data(): return false
	var first: Array = [a._strands, a._stems, a._canopies]
	var second: Array = [b._strands, b._stems, b._canopies]
	for pool in range(3):
		var am: MultiMesh = first[pool].multimesh
		var bm: MultiMesh = second[pool].multimesh
		if am.visible_instance_count != bm.visible_instance_count: return false
		for index in range(am.visible_instance_count):
			if am.get_instance_transform(index) != bm.get_instance_transform(index): return false
			if am.get_instance_custom_data(index) != bm.get_instance_custom_data(index): return false
	return true

func direct_restore(target, authored: Dictionary) -> void:
	# Deliberately independent of the production _restore_settings batching.
	target._restore_domain_settings(authored)
	target.gestures = authored.gestures.duplicate(true)
	for gesture in target.gestures: target._apply_gesture(gesture)
	target._refresh_visibility()

func stroke(tool: String, count: int, row: int) -> Dictionary:
	var points: Array = []
	for index in range(count):
		points.append([float(index) * 0.2 - 3.0, float(row % 16) * 0.3 - 2.3, 0.0])
	return {"tool": tool, "point": points[0], "points": points, "strength": 0.7}

func _run() -> void:
	maximum_case()
	for id in ["dendritic_tide", "colony_front", "estuary_succession"]:
		mixed_case(id)
	field_only_case()
	print("AUTHORED_RESTORE_PUBLICATION_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Exact continuation, authored ordering, raw state-image bytes and active MultiMesh parity against per-sample publication; shared-host descriptive CPU observations, no GPU or hard-latency guarantee."}))
	quit(0 if failures.is_empty() else 1)

func maximum_case() -> void:
	var recipe: Dictionary = Timeline.recipe_for("estuary_succession")
	var reference = make(recipe)
	var candidate = make(recipe)
	var authored: Dictionary = reference.authored_snapshot()
	for row in range(Runtime.MAX_GESTURES): authored.gestures.append(stroke("disturb", Runtime.MAX_STROKE_POINTS, row))
	check(Runtime.valid_snapshot(authored, recipe.id), "The maximum 64-stroke, 2048-sample initial history is valid")
	var started := Time.get_ticks_usec()
	direct_restore(reference, authored)
	var direct_usec := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	candidate.restore_authored(authored, {"phenomena": recipe})
	var restore_usec := Time.get_ticks_usec() - started
	check(candidate.authored_point_count() == 2048 and candidate.authored_snapshot() == reference.authored_snapshot(),
		"Batched restore retains every accepted sample and authored setting")
	check(candidate.timeline_digest() == reference.timeline_digest(), "Maximum restore preserves complete numerical continuation exactly")
	check(published_equal(candidate.living, reference.living), "Final maximum-history texture bytes and every active instance match the direct control")
	check(reference.living.texture_uploads == 2049 and reference.living.instance_uploads == 2049,
		"Direct control actually publishes every initial sample")
	check(candidate.living.texture_uploads == 2 and candidate.living.instance_uploads == 2
		and candidate.living.presentation_enabled and not candidate.living.metrics().publication_pending,
		"Visible restore publishes initialization and one final complete state")
	var original: Array = candidate.timeline_digest()
	started = Time.get_ticks_usec()
	check(candidate.begin_timeline(), "Public Record/reset starts after the same complete authored reconstruction")
	var record_usec := Time.get_ticks_usec() - started
	check(candidate.timeline_digest() == original and candidate.living.texture_uploads == 2
		and candidate.living.instance_uploads == 2 and candidate.timeline_data.initial.gestures == authored.gestures,
		"Record/reset retains exact initial state and performs only the final living publication")
	candidate.stop_timeline()
	for index in range(7):
		reference.step({}, Bus.new())
		candidate.step({}, Bus.new())
	check(candidate.timeline_digest() == reference.timeline_digest() and published_equal(candidate.living, reference.living),
		"Equal future ticks retain numerical and published-state parity")
	receipts.append({"case": "maximum-authored-restore", "samples": 2048,
		"direct_restore_usec": direct_usec, "batched_restore_usec": restore_usec, "record_reset_usec": record_usec,
		"direct_initial_uploads": 2049, "batched_initial_uploads": 2,
		"scope": "Direct control excludes scene construction while public batched restore includes it; timings are descriptive, not a normalized benchmark."})
	reference.free()
	candidate.free()

func mixed_case(id: String) -> void:
	var recipe: Dictionary = Timeline.recipe_for(id)
	var reference = make(recipe)
	var candidate = make(recipe)
	var authored: Dictionary = reference.authored_snapshot()
	authored.tier = 0
	for tool in ["disturb", "vortex", "plant", "resource", "carve"]:
		authored.gestures.append(stroke(tool, 4, authored.gestures.size()))
	# Legacy single-point commands take a distinct component authoring path.
	authored.gestures.append({"tool": "disturb", "point": [0.25, -0.75, 0.0], "strength": 0.375})
	check(Runtime.valid_snapshot(authored, id), "Mixed hosted strokes and a legacy point remain valid: " + id)
	direct_restore(reference, authored)
	candidate.restore_authored(authored, {"phenomena": recipe})
	check(candidate.timeline_digest() == reference.timeline_digest() and published_equal(candidate.living, reference.living),
		"Mixed operations and tier restore retain exact final state and presentation: " + id)
	var hidden := authored.duplicate(true)
	hidden.isolated = true
	hidden.selected = "field"
	candidate.restore_authored(hidden, {"phenomena": recipe})
	var before_reveal: int = candidate.living.texture_uploads
	check(not candidate.living.presentation_enabled and candidate.living.metrics().publication_pending
		and candidate.timeline_digest() == reference.timeline_digest(),
		"Hidden authored restore defers publication while preserving all numerical interventions: " + id)
	candidate.set_isolated(false)
	check(candidate.living.texture_uploads == before_reveal + 1 and published_equal(candidate.living, reference.living),
		"Revealing the restored living domain flushes its latest complete state once: " + id)
	reference.free()
	candidate.free()

func field_only_case() -> void:
	var recipe: Dictionary = Timeline.recipe_for("vortex_lattice")
	var reference = make(recipe)
	var candidate = make(recipe)
	var authored: Dictionary = reference.authored_snapshot()
	authored.gestures = [stroke("vortex", 4, 0), stroke("disturb", 4, 1)]
	direct_restore(reference, authored)
	candidate.restore_authored(authored, {"phenomena": recipe})
	check(not is_instance_valid(candidate.living) and candidate.timeline_digest() == reference.timeline_digest(),
		"Inherited field-only scenes restore without requiring a living presentation owner")
	reference.free()
	candidate.free()
