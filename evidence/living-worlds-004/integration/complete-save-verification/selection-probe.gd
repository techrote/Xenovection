extends SceneTree
const Store = preload("res://convergence/composition_store.gd")
const Graph = preload("res://core/synth_graph.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var previous := "{\"previous_complete_artifact\":true}"
	var next := {"large_fixture": "x".repeat(8192)}
	var receipts: Array = []
	for label in ["composition", "patch", "timeline"]:
		var path: String = folder.path_join(label + ".json")
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(previous)
		file.close()
		var outcome: Variant
		if label == "composition": outcome = Store.write(path, next)
		elif label == "patch": outcome = Graph.write_patch(path, next)
		else: outcome = Timeline.write(path, next)
		receipts.append({"writer": label, "result": outcome, "previous_preserved": FileAccess.get_file_as_string(path) == previous,
			"temporary_exists": FileAccess.file_exists(path + ".tmp")})
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	var path: String = folder.path_join("selection.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(previous)
	file.close()
	app._save_json(path, next)
	receipts.append({"writer": "Main selection export", "toast": app.ui.toast_label.text,
		"previous_preserved": FileAccess.get_file_as_string(path) == previous,
		"actual_bytes": FileAccess.get_file_as_bytes(path).size(),
		"valid_json": JSON.parse_string(FileAccess.get_file_as_string(path)) is Dictionary})
	app.free()
	await process_frame
	await process_frame
	print("SAVE_REVIEW ", JSON.stringify(receipts))
	quit(0)
