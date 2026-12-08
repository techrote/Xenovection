extends SceneTree
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var runtime = Runtime.new()
	root.add_child(runtime)
	runtime.configure(Timeline.recipe_for("estuary_succession"))
	runtime.begin_timeline()
	runtime.stop_timeline()
	var tape: Dictionary = runtime.timeline_data.duplicate(true)
	var gestures: Array = []
	for stroke in range(64):
		var points: Array = []
		for sample in range(32):
			points.append([float(sample) * 0.2 - 3.0, float(stroke % 16) * 0.3 - 2.3, 0.0])
		gestures.append({"tool": "disturb", "point": points[0], "points": points, "strength": 0.7})
	tape.initial.gestures = gestures.duplicate(true)
	tape.final.gestures = gestures.duplicate(true)
	var validated: Dictionary = Timeline.validate(tape, runtime.recipe, Runtime.valid_snapshot)
	var imported: bool = runtime.import_prepared_timeline(tape)
	var started := Time.get_ticks_usec()
	var replayed: bool = runtime.replay_timeline()
	var elapsed := Time.get_ticks_usec() - started
	print("REPLAY_SETUP_PROBE ", JSON.stringify({"validated": validated.ok, "imported": imported,
		"replay_started": replayed, "initial_samples": 2048, "setup_usec": elapsed,
		"texture_uploads": runtime.living.texture_uploads, "instance_uploads": runtime.living.instance_uploads,
		"scope": "Well-formed adversarial tape setup; final digest intentionally not claimed matching"}))
	runtime.free()
	quit()
