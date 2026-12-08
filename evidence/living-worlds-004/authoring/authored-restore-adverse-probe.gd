extends SceneTree
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var runtime = Runtime.new()
	root.add_child(runtime)
	var recipe: Dictionary = Timeline.recipe_for("estuary_succession")
	runtime.configure(recipe)
	var authored: Dictionary = runtime.authored_snapshot()
	for stroke in range(Runtime.MAX_GESTURES):
		var points: Array = []
		for sample in range(Runtime.MAX_STROKE_POINTS):
			points.append([float(sample) * 0.2 - 3.0, float(stroke % 16) * 0.3 - 2.3, 0.0])
		authored.gestures.append({"tool": "disturb", "point": points[0], "points": points, "strength": 0.7})
	var valid: bool = Runtime.valid_snapshot(authored, recipe.id)
	var started := Time.get_ticks_usec()
	runtime.restore_authored(authored, {"phenomena": recipe})
	var restore_usec := Time.get_ticks_usec() - started
	var original: Array = runtime.timeline_digest()
	started = Time.get_ticks_usec()
	var recording: bool = runtime.begin_timeline()
	var record_reset_usec := Time.get_ticks_usec() - started
	print("RECORD_RESET_ENVELOPE_RESULT ", JSON.stringify({"valid_snapshot": valid,
		"samples": runtime.authored_point_count(), "restore_usec": restore_usec,
		"record_reset_usec": record_reset_usec, "recording_started": recording,
		"restored_state_equal": original == runtime.timeline_digest(),
		"texture_uploads": runtime.living.texture_uploads, "instance_uploads": runtime.living.instance_uploads,
		"scope": "Actual valid maximum authored initial state and public Record/reset entry; shared-host descriptive observation, no GPU timing claim."}))
	runtime.free()
	quit()
