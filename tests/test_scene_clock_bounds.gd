extends SceneTree
## A composition written by the running instrument must accept every clock
## value the same public transport can produce, including long reverse takes.
const Main = preload("res://main.gd")
const Validation = preload("res://core/scene_validation.gd")
const Filaments = preload("res://rendering/filaments/filament_renderer.gd")
const Optical = preload("res://rendering/optical/optical_layer.gd")
const Bus = preload("res://core/modulation_bus.gd")
const LIVE_LIMIT := 1.0e9 # Existing live transport limit, independent test oracle.
var checks := 0
var failures: Array = []
var receipts: Array = []
var application


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func validate(scene: Dictionary) -> Dictionary:
	return Validation.validate(scene, application.dataset, application.bus.targets,
		Filaments.DEFAULTS, Optical.DEFAULTS)


func save_and_recall(label: String) -> Dictionary:
	var path := "user://clock-boundary-" + label + ".json"
	var expected: Dictionary = application.bus.clocks.duplicate(true)
	var source_revision: String = application.dataset.manifest.revision
	application.save_scene(path)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(not saved.is_empty() and saved.schema == "xenovection.scene.v2", "Real Main writes the composition envelope: " + label)
	check(validate(saved).ok, "Every supported live time validates after actual JSON save: " + label)
	application.bus.seek(0.0)
	var recalled: bool = application.load_scene(path)
	check(recalled, "Real Main recalls its own supported clock state: " + label)
	check(application.bus.clocks == expected, "Recall preserves all five exact clock times, rates and pauses: " + label)
	check(application.dataset.manifest.revision == source_revision, "Clock recall preserves scientific source identity: " + label)
	receipts.append({"case": label, "saved_times": saved.clocks, "recall_ok": recalled,
		"clock_state_preserved": application.bus.clocks == expected})
	return saved


func _invalid_recall(saved: Dictionary, value: Variant, label: String) -> void:
	var invalid := saved.duplicate(true)
	invalid.clocks.filament.time = value
	check(not validate(invalid).ok, "Unsupported saved clock is refused: " + label)
	# Nonfinite values are tested directly above; valid JSON can also carry a
	# finite out-of-bound value or a wrong type and must refuse before mutation.
	if (value is float and not is_finite(value)): return
	var path := "user://clock-boundary-refused.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(invalid, "\t", false, true))
	file.close()
	var before: Dictionary = application.bus.snapshot()
	var camera: Transform3D = application.camera.global_transform
	var selection: Dictionary = application.selection.get_reference()
	check(not application.load_scene(path), "Real loader refuses an unsupported clock: " + label)
	check(application.bus.snapshot() == before and application.camera.global_transform == camera
		and application.selection.get_reference() == selection,
		"Rejected clock cannot partially mutate bus, camera or selection: " + label)


func _run() -> void:
	application = Main.new()
	root.add_child(application)
	application.set_process(false)
	check(application._ready_done, "Actual application reaches ready state")
	var saved: Dictionary = {}
	for direction in [1.0, -1.0]:
		application.bus.paused = false
		for name in Bus.CLOCK_NAMES:
			application.bus.set_clock(name, {"rate": 8.0 * direction, "paused": false})
		# Public seek plus one accepted step crosses the former 24-hour limit.
		# At 8x this represents just over three wall-clock hours; no soak timing
		# or rendering performance is inferred from this accelerated fixture.
		application.bus.seek(10800.0)
		application.bus.advance_clocks(0.25)
		check(application.bus.get_clocks().filament == direction * 86402.0,
			"Accepted public transport crosses the saved 24-hour boundary")
		saved = save_and_recall("forward" if direction > 0.0 else "reverse")
		# Put the fixture immediately below the pre-existing live saturation
		# bound, then use the actual clock step to reach that bound.
		for name in Bus.CLOCK_NAMES:
			application.bus.clocks[name].time = direction * (LIVE_LIMIT - 1.0)
		application.bus.advance_clocks(0.25)
		check(application.bus.get_clocks().filament == direction * LIVE_LIMIT,
			"Live advancement still saturates at its existing finite bound")
		saved = save_and_recall("maximum" if direction > 0.0 else "minimum")
	for entry in [[LIVE_LIMIT + 0.25, "above maximum"], [-LIVE_LIMIT - 0.25, "below minimum"],
		[1.0e308, "huge finite"], [NAN, "NaN"], [INF, "positive infinity"], [-INF, "negative infinity"],
		["86402", "string"], [true, "boolean"], [null, "null"]]:
		_invalid_recall(saved, entry[0], str(entry[1]))
	print("SCENE_CLOCK_BOUNDS_RESULT ", JSON.stringify({"checks": checks, "failures": failures,
		"receipts": receipts, "scope": "Actual Main JSON save/recall and atomic invalid-time rejection; accelerated boundary fixtures, not a duration soak or throughput claim."}))
	application.free()
	quit(0 if failures.is_empty() else 1)
