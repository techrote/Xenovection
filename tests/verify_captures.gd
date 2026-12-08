extends SceneTree
## The default audit rejects every uniform frame. An explicit option enables
## four fully validated opaque-depth negative controls from the hosted witness.
const Audit = preload("capture_audit.gd")
const VerifiedFile = preload("res://core/verified_file.gd")
var directory := ""
var output := ""
var opaque_controls := false

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-directory="):
			directory = argument.trim_prefix("--capture-directory=")
		elif argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
		elif argument == "--opaque-compositing-controls":
			opaque_controls = true
	_run.call_deferred()

func _run() -> void:
	var build: Dictionary = {}
	if FileAccess.file_exists("res://build_info.json"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://build_info.json"))
		if parsed is Dictionary: build = parsed
	var receipt: Dictionary = Audit.new().audit(directory, opaque_controls, build)
	var failures: Array = receipt.failures
	if output.is_empty():
		failures.append("Output receipt path is required")
	else:
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		receipt.status = "PASS" if failures.is_empty() else "FAIL"
		var error := VerifiedFile.write(output, JSON.stringify(receipt, "\t").to_utf8_buffer())
		if error != OK:
			failures.append("Cannot write image-audit receipt: " + output + " (" + error_string(error) + ")")
	receipt.status = "PASS" if failures.is_empty() else "FAIL"
	print("XENOVECTION_CAPTURE_AUDIT ", JSON.stringify({"status":receipt.status,
		"captures_checked":receipt.captures_checked, "failures":failures, "receipt":output,
		"visual_review_required":true}))
	quit(0 if failures.is_empty() else 1)
