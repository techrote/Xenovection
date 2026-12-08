extends SceneTree
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var tests := ProjectSettings.globalize_path("res://").path_join("../tests").simplify_path()
	var fixture_support = load(tests.path_join("timeline_fixture_support.gd"))
	var base: Dictionary = Runtime.prepare_timeline_file(tests.path_join("fixtures/living-worlds-004-linux.json")).data
	var maximum: Dictionary = fixture_support.maximum(base)
	var target = Runtime.new()
	root.add_child(target)
	target.configure(Timeline.recipe_for(str(base.initial.recipe_id)))
	# Shape-only fixture: the maximum recorded inputs are not actually executed.
	# This measures public-entry work, never a verified numerical trajectory.
	target.timeline_data = maximum.duplicate(true)
	for key in ["final", "digest", "ticks", "f64_le"]: target.timeline_data.erase(key)
	target.gestures = maximum.final.gestures.duplicate(true)
	target.ticks = int(maximum.ticks)
	target.timeline_recording = true
	var started := Time.get_ticks_usec()
	var stopped: bool = target.stop_timeline()
	var stop_usec := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	var replaying: bool = target.replay_timeline()
	var replay_entry_usec := Time.get_ticks_usec() - started
	var replay_events_applied: int = target.timeline_cursor
	var replay_initial_applied: int = target.timeline_initial_cursor
	target.cancel_timeline()
	var path := "user://independent-timeline-entry-review.json"
	started = Time.get_ticks_usec()
	var saved: bool = target.export_timeline(path)
	var export_usec := Time.get_ticks_usec() - started
	var bytes := FileAccess.get_file_as_bytes(path).size() if saved else 0
	print("TIMELINE_ENTRANCE_REVIEW_RESULT ", JSON.stringify({"events": maximum.events.size(),
		"stopped": stopped, "stop_usec": stop_usec, "replaying": replaying,
		"replay_entry_usec": replay_entry_usec, "replay_events_applied_at_entry": replay_events_applied,
		"replay_initial_applied_at_entry": replay_initial_applied,
		"saved": saved, "export_usec": export_usec, "bytes": bytes,
		"error": target.timeline_error,
		"scope": "Public Runtime entry operations on a valid maximum-shape synthetic tape, whose numerical trajectory was not executed. Headless shared-host synchronous duration, not device FPS or verified replay evidence."}))
	target.free()
	for suffix in ["", ".tmp", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	quit(0 if stopped and replaying and saved else 1)
