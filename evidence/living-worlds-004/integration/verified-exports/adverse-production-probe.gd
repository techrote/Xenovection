extends SceneTree
const Source = preload("res://core/source_model.gd")
func _initialize() -> void:
	var target := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--destination="): target = arg.trim_prefix("--destination=")
	var source := Source.new()
	var loaded := source.generate_synthetic(12)
	var revision: String = source.get_dataset().manifest.revision
	var error: Error = source.export_json(target)
	print("SOURCE_EXPORT_REVIEW ", JSON.stringify({"loaded": loaded.ok, "result": error, "result_name": error_string(error), "source_unchanged": revision == source.get_dataset().manifest.revision, "bytes": FileAccess.get_file_as_bytes(target).size()}))
	quit()
