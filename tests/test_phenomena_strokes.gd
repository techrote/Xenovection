extends SceneTree
## Authored stroke bounds, numerical replay and rejection without phantom undo.
## Native mouse delivery is covered by the separately executed graphical probe.
const Runtime = preload("res://phenomena/runtime.gd")
const Scenes = preload("res://phenomena/scenes.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
	print("PASS " if value else "FAIL ", label)

func make(id: String, preserve_warmup: bool = false):
	var runtime = Runtime.new()
	root.add_child(runtime)
	for preset in Scenes.all():
		if str(preset.phenomena.id) != id:
			continue
		var recipe: Dictionary = preset.phenomena.duplicate(true)
		recipe.tier = 0
		if not recipe.living.is_empty() and not preserve_warmup:
			recipe.living.warmup_ticks = 0
		if not recipe.field.is_empty():
			recipe.field.line_count = 32
		runtime.configure(recipe)
		return runtime
	check(false, "Unknown test recipe: " + id)
	return runtime

func digest(runtime) -> Array:
	return [runtime.field.state_digest() if is_instance_valid(runtime.field) else "",
		runtime.living.state_digest() if is_instance_valid(runtime.living) else "",
		runtime.optics.state_digest() if is_instance_valid(runtime.optics) else ""]

func point(index: int) -> Vector3:
	return Vector3(float(index % 29) * 0.27 - 3.5, float(int(index / 29) % 13) * 0.31 - 1.8, 0.0)

func _run() -> void:
	var runtime = make("dendritic_tide")
	var pristine := digest(runtime)
	check(runtime.begin_stroke("carve", point(0)), "Carve stroke starts at a real numerical point")
	var accepted := 1
	for index in range(1, 11):
		if runtime.extend_stroke(point(index)):
			accepted += 1
	check(accepted == 11 and runtime.authored_point_count() == 11, "All eleven moving samples are accepted")
	check(runtime.gestures.size() == 1 and runtime.history.size() == 1, "Eleven samples form one authored and undo unit")
	check(runtime.living.disturbance_count == 11 and runtime.living.authored_operations.is_empty(), "Hosted samples reach living state exactly once without nested authoring")
	check(runtime.living.sample_scar(point(10)) > 0.1, "Carve paints real persistent scars along the stroke")
	var saved: Dictionary = runtime.authored_snapshot()
	var evolved := digest(runtime)
	check(not runtime.extend_stroke(point(10)), "Stationary pointer does not consume a sample")
	check(runtime.authored_snapshot() == saved and digest(runtime) == evolved, "Stationary duplicate changes neither history nor numerical state")
	check(not runtime.extend_stroke(Vector3(INF, 0.0, 0.0)) and runtime.authored_snapshot() == saved, "Nonfinite extension is rejected without recording")
	check(runtime.end_stroke() and not runtime.is_stroke_active(), "Pointer release closes the active authored unit")
	check(not runtime.extend_stroke(point(12)), "Closed stroke cannot accept a late sample")
	runtime.undo()
	check(runtime.gestures.is_empty() and digest(runtime) == pristine, "One undo removes the complete stroke and reconstructs initial state")
	runtime.undo(true)
	check(digest(runtime) == evolved and runtime.living.disturbance_count == 11, "Redo replays each stroke point exactly once")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(saved, "", false, true))
	check(Runtime.valid_snapshot(copy, "dendritic_tide"), "Full precision JSON round trip preserves the stroke schema")
	var restored = Runtime.new()
	root.add_child(restored)
	restored.restore_authored(copy, {"phenomena": runtime.recipe})
	check(digest(restored) == evolved, "Scene recall reproduces the authored numerical intervention")
	check(restored.living.authored_operations.is_empty() and not restored.is_stroke_active(), "Recall restores no live pointer and no duplicate component log")
	restored.free()
	runtime.restart()
	check(digest(runtime) == evolved and runtime.living.disturbance_count == 11, "Restart replays authored points once rather than accumulating them")
	runtime.free()
	_long_stroke()
	_caps()
	_semantic_import()
	_colony_replay()
	_schema_limits()
	print("PHENOMENA_STROKES_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Headless bounded authoring and same-engine numerical replay; native input is separately probed."}))
	quit(0 if failures.is_empty() else 1)

func _long_stroke() -> void:
	var runtime = make("dendritic_tide")
	check(runtime.begin_stroke("disturb", point(0)), "Long disturbance stroke starts")
	var accepted := 1
	for index in range(1, 101):
		if runtime.extend_stroke(point(index)):
			accepted += 1
	check(accepted == 101 and runtime.authored_point_count() == 101, "Continuous painting exceeds the previous 64-sample limit")
	check(runtime.gestures.size() == 4, "A long stroke splits into four bounded undo chunks")
	var lengths: Array = []
	for gesture in runtime.gestures:
		lengths.append(gesture.points.size())
	check(lengths == [32, 32, 32, 5], "Chunk boundary does not repeat the previous endpoint")
	check(runtime.living.disturbance_count == 101 and runtime.living.authored_operations.is_empty(), "All 101 samples affect living state without exhausting standalone history")
	var evolved := digest(runtime)
	runtime.end_stroke()
	runtime.undo()
	check(runtime.authored_point_count() == 96 and runtime.living.disturbance_count == 96, "Undo removes only the final five-point chunk")
	runtime.undo(true)
	check(runtime.authored_point_count() == 101 and digest(runtime) == evolved, "Redo restores the exact long-stroke intervention")
	check(runtime.perform("disturb", Vector3(0.0, 1.0, 0.0)), "Legacy atomic perform remains available alongside strokes")
	check(not runtime.gestures.back().has("points") and runtime.living.authored_operations.size() == 1, "Legacy single-point record retains its existing shape")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(runtime.authored_snapshot(), "", false, true))
	check(Runtime.valid_snapshot(copy, "dendritic_tide"), "Mixed legacy and stroke records remain schema compatible")
	evolved = digest(runtime)
	runtime.restart()
	check(digest(runtime) == evolved and runtime.living.authored_operations.size() == 1, "Mixed replay avoids duplicating hosted living history")
	receipts.append({"long_stroke_points": 101, "chunks": 4, "living_standalone_operations": 1})
	runtime.free()

func _caps() -> void:
	var runtime = make("dendritic_tide")
	check(runtime.begin_stroke("resource", point(0)), "Resource stroke starts inside the unchanged donor source budget")
	var accepted := 1
	for index in range(1, 12):
		if runtime.extend_stroke(point(index)):
			accepted += 1
	check(accepted == 12 and runtime.living.world.config.sources.size() == 16, "Four authored sources leave exactly twelve additional source slots")
	var saved: Dictionary = runtime.authored_snapshot()
	check(not runtime.extend_stroke(point(13)) and runtime.authored_snapshot() == saved, "Exhausted donor source slots reject an extension without a phantom point")
	var history_count: int = runtime.history.size()
	check(not runtime.begin_stroke("resource", point(14)), "Exhausted donor source slots reject a new stroke")
	check(runtime.authored_snapshot() == saved and runtime.history.size() == history_count, "Failed stroke start records no history or undo item")
	check(not runtime.perform("resource", point(15)) and runtime.authored_snapshot() == saved, "Atomic no-op fix rejects exhausted legacy resource operations")
	runtime.free()
	runtime = make("dendritic_tide")
	check(runtime.begin_stroke("plant", point(0)), "Planting begins inside the unchanged donor plant budget")
	accepted = 1
	for index in range(1, 17):
		if runtime.extend_stroke(point(index)):
			accepted += 1
	check(accepted == 17 and runtime.living.world.config.plants.size() == 32, "Fifteen seeded plants leave exactly seventeen authored planting slots")
	saved = runtime.authored_snapshot()
	check(not runtime.extend_stroke(point(18)) and runtime.authored_snapshot() == saved, "Plant capacity rejects a sample without recording it")
	check(not runtime.perform("plant", point(19)) and runtime.authored_snapshot() == saved, "Atomic planting preserves honest donor capacity rejection")
	runtime.free()
	runtime = make("vortex_lattice")
	check(not runtime.begin_stroke("plant", Vector3.ZERO), "A scene without a living domain rejects planting")
	check(runtime.gestures.is_empty() and runtime.history.is_empty(), "Missing-domain rejection adds no authored history")
	check(not runtime.begin_stroke("navigate", Vector3.ZERO), "Navigation is never recorded as a paint stroke")
	check(not runtime.begin_stroke("disturb", Vector3.ZERO, NAN), "Nonfinite strength is rejected before authoring")
	runtime.free()

func _schema_limits() -> void:
	var runtime = make("vortex_lattice")
	check(runtime.begin_stroke("vortex", point(0)), "Bounded maximum-size field stroke starts")
	var accepted := 1
	for index in range(1, Runtime.MAX_GESTURES * Runtime.MAX_STROKE_POINTS):
		if runtime.extend_stroke(point(index)):
			accepted += 1
	check(accepted == 2048 and runtime.gestures.size() == 64 and runtime.authored_point_count() == 2048, "Sixty-four chunks retain up to 2048 moving samples")
	var saved: Dictionary = runtime.authored_snapshot()
	check(not runtime.extend_stroke(Vector3(8.8, 5.8, 0.0)) and runtime.authored_snapshot() == saved, "Full authored budget rejects the next sample without mutation")
	var encoded := JSON.stringify(saved, "", false, true)
	check(encoded.to_utf8_buffer().size() < 4 * 1024 * 1024, "Maximum-size authored snapshot stays below four MiB")
	check(Runtime.valid_snapshot(saved, "vortex_lattice"), "Maximum-size stroke snapshot passes bounded validation")
	var invalid: Dictionary = saved.duplicate(true)
	invalid.gestures[0].points.append([0.0, 0.0, 0.0])
	check(not Runtime.valid_snapshot(invalid, "vortex_lattice"), "Thirty-three points in one chunk are rejected")
	invalid = saved.duplicate(true)
	invalid.gestures[0].points = []
	check(not Runtime.valid_snapshot(invalid, "vortex_lattice"), "Empty point list cannot masquerade as a stroke")
	invalid = saved.duplicate(true)
	invalid.gestures[0].points[0] = [1.0, 1.0, 0.0]
	check(not Runtime.valid_snapshot(invalid, "vortex_lattice"), "Stroke first point must match the legacy point field")
	for malformed in [[0.0, 0.0, 1.0], [NAN, 0.0, 0.0], ["x", 0.0, 0.0], [0.0, 7.0, 0.0], [0.0, 0.0]]:
		invalid = saved.duplicate(true)
		invalid.gestures[0].points[1] = malformed
		check(not Runtime.valid_snapshot(invalid, "vortex_lattice"), "Every stroke sample obeys finite planar coordinate bounds: " + str(malformed))
	receipts.append({"maximum_points": accepted, "snapshot_bytes": encoded.to_utf8_buffer().size(),
		"history_entries": runtime.history.size()})
	runtime.free()

func imported_gesture(operation: String, sample_count: int = 0) -> Dictionary:
	var gesture := {"tool": operation, "point": [0.0, 0.0, 0.0], "strength": 0.8}
	if sample_count > 0:
		var samples: Array = []
		for index in range(sample_count):
			samples.append([float(index) * 0.1, 0.0, 0.0])
		gesture.points = samples
	return gesture

func _semantic_import() -> void:
	var runtime = make("dendritic_tide")
	var original: Dictionary = runtime.authored_snapshot()
	runtime.free()
	# These are independent catalogue expectations, including the second recipe
	# that uses the seeded dendritic mode and all five recipes without life.
	var plant_budgets := {"pressure_garden": 32, "dendritic_tide": 17,
		"glass_mycelium": 32, "signal_prairie": 32, "colony_front": 32,
		"spectral_reef": 17, "luminous_estuary": 32}
	for id in plant_budgets:
		var candidate: Dictionary = original.duplicate(true)
		candidate.recipe_id = id
		candidate.gestures = [imported_gesture("plant", int(plant_budgets[id]))]
		check(Runtime.valid_snapshot(candidate, id), "Imported plant points fit the actual seeded budget: " + id)
		candidate.gestures.append(imported_gesture("plant"))
		check(not Runtime.valid_snapshot(candidate, id), "One excess legacy plant is rejected before recall: " + id)
		candidate.gestures = [imported_gesture("resource", 12)]
		check(Runtime.valid_snapshot(candidate, id), "Twelve imported source points fit the four-source initial recipe: " + id)
		candidate.gestures.append(imported_gesture("resource"))
		check(not Runtime.valid_snapshot(candidate, id), "A thirteenth imported source is rejected before recall: " + id)
	var mixed: Dictionary = original.duplicate(true)
	mixed.gestures = [imported_gesture("plant", 16), imported_gesture("plant")]
	check(Runtime.valid_snapshot(mixed, "dendritic_tide"), "Mixed stroke and legacy planting counts seventeen samples exactly once")
	mixed.gestures.append(imported_gesture("plant"))
	check(not Runtime.valid_snapshot(mixed, "dendritic_tide"), "Mixed planting cannot exceed the seeded seventeen-slot budget")
	mixed.gestures = [imported_gesture("resource", 11), imported_gesture("resource")]
	check(Runtime.valid_snapshot(mixed, "dendritic_tide"), "Mixed stroke and legacy resources count twelve samples exactly once")
	mixed.gestures.append(imported_gesture("resource"))
	check(not Runtime.valid_snapshot(mixed, "dendritic_tide"), "Mixed resource records cannot exceed the source budget")
	var field_only := ["vortex_lattice", "atmospheric_river", "optical_bloom", "fog_skeleton", "defect_loom"]
	for id in field_only:
		var candidate: Dictionary = original.duplicate(true)
		candidate.recipe_id = id
		candidate.gestures = [imported_gesture("plant")]
		check(not Runtime.valid_snapshot(candidate, id), "Imported planting requires a living domain: " + id)
		candidate.gestures = [imported_gesture("resource", 1)]
		check(not Runtime.valid_snapshot(candidate, id), "Imported resources require a living domain: " + id)
		candidate.gestures = [imported_gesture("disturb"), imported_gesture("vortex"), imported_gesture("carve")]
		check(Runtime.valid_snapshot(candidate, id), "Existing field tools remain applicable without a living domain: " + id)
	var inactive: Dictionary = original.duplicate(true)
	inactive.active = false
	inactive.recipe_id = ""
	inactive.gestures = []
	check(Runtime.valid_snapshot(inactive), "Inactive empty phenomenon remains compatible")
	inactive.gestures = [imported_gesture("disturb")]
	check(not Runtime.valid_snapshot(inactive), "Inactive phenomenon cannot import unapplied authored gestures")
	receipts.append({"imported_living_recipes": plant_budgets.size(),
		"imported_field_only_recipes": field_only.size(), "resources_available_after_seed": 12})

func _colony_replay() -> void:
	# Preserve the shipping recipe's seed and 240-tick warm-up. This closes the
	# population-cap question that zero-warm-up authoring tests cannot answer.
	var runtime = make("colony_front", true)
	var initial_population: int = runtime.living.world.organisms.size()
	check(int(runtime.recipe.seed) == 21099 and runtime.living._numerical_ticks == 240,
		"Colony replay test uses the actual seeded and prewarmed shipping recipe")
	check(runtime.living.world.config.plants.is_empty(),
		"Colony starting population does not consume authored plant entries")
	check(initial_population + 32 <= 192,
		"Colony authored start has population headroom for every allowed plant")
	var accepted := 0
	if runtime.begin_stroke("plant", point(0)):
		accepted += 1
	for index in range(1, 32):
		if runtime.extend_stroke(point(index)):
			accepted += 1
	runtime.end_stroke()
	check(accepted == 32 and runtime.living.world.organisms.size() == initial_population + 32,
		"All thirty-two live plants fit the actual prewarmed Colony population")
	check(runtime.living.world.config.plants.size() == 32 and runtime.living.authored_operations.is_empty(),
		"Colony planting fills donor slots without a duplicate standalone log")
	var before: Array = digest(runtime)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(runtime.authored_snapshot(), "", false, true))
	check(Runtime.valid_snapshot(saved, "colony_front"),
		"Complete live-authored Colony plant history passes semantic validation")
	runtime.restart()
	check(digest(runtime) == before and runtime.living.world.organisms.size() == initial_population + 32,
		"Restart replays every allowed plant against the seeded Colony population")
	var restored = Runtime.new()
	root.add_child(restored)
	restored.restore_authored(saved, {"phenomena": runtime.recipe})
	check(digest(restored) == before and restored.living.world.config.plants.size() == 32,
		"JSON recall applies every Colony plant without silently dropping operations")
	check(restored.living.authored_operations.is_empty() and not restored.is_stroke_active(),
		"Full Colony recall retains neither nested authoring nor a live pointer")
	receipts.append({"colony_replay": {"seed": runtime.recipe.seed, "warmup_ticks": 240,
		"initial_population": initial_population, "accepted_plants": accepted,
		"population_after_replay": restored.living.world.organisms.size()}})
	restored.free()
	runtime.free()
