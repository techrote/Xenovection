extends SceneTree
## Real PNG encoding and production screenshot writes, including a process-only
## short-write control applied by test_screenshot_write_limit.py on POSIX.
const Main = preload("res://main.gd")
var checks := 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ", label)

func _initialize() -> void:
	var limited := OS.get_cmdline_user_args().has("--expect-write-limit")
	var directory := "user://screenshot-write-%d" % OS.get_process_id()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): directory = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var rng := RandomNumberGenerator.new()
	rng.seed = 19473004
	var bytes := PackedByteArray()
	bytes.resize(64 * 64 * 3)
	for index in range(bytes.size()): bytes[index] = rng.randi_range(0, 255)
	var picture := Image.create_from_data(64, 64, false, Image.FORMAT_RGB8, bytes)
	var encoded: PackedByteArray = picture.save_png_to_buffer()
	check(encoded.size() > 4096 and picture.get_data() == bytes, "PNG buffer encoding exceeds the fault limit without mutating its source image")
	var decoded := Image.new()
	var decode_error := decoded.load_png_from_buffer(encoded)
	decoded.convert(Image.FORMAT_RGB8)
	check(decode_error == OK and decoded.get_size() == picture.get_size() and decoded.get_data() == bytes,
		"Encoded screenshot buffer decodes to every original pixel")
	var previous := Image.create(2, 2, false, Image.FORMAT_RGB8)
	previous.fill(Color(0.2, 0.4, 0.6))
	var previous_bytes := previous.save_png_to_buffer()
	var target := directory.path_join("verified.png")
	check(Main._write_screenshot(target, previous) == OK and FileAccess.get_file_as_bytes(target) == previous_bytes,
		"Production screenshot writer starts with a complete existing PNG")
	var observations: Array = []
	for attempt in range(2):
		var error: Error = Main._write_screenshot(target, picture)
		var actual := FileAccess.get_file_as_bytes(target)
		if limited:
			check(error != OK and actual == previous_bytes, "Constrained screenshot write reports failure and preserves the complete prior PNG: %d" % attempt)
		else:
			check(error == OK and actual == encoded, "Complete screenshot replacement writes exactly the encoded PNG: %d" % attempt)
		observations.append({"attempt": attempt, "error": error, "bytes": actual.size(), "preserved_prior": actual == previous_bytes})
	var retained := FileAccess.get_file_as_bytes(target)
	check(Main._write_screenshot(directory.path_join("missing-parent/capture.png"), picture) != OK
		and FileAccess.get_file_as_bytes(target) == retained, "Missing-directory screenshot refuses without touching the previous output")
	check(Main._write_screenshot(target, Image.new()) == ERR_INVALID_DATA and FileAccess.get_file_as_bytes(target) == retained,
		"Empty image refuses before replacing an existing screenshot")
	check(Main._write_screenshot(target, null) == ERR_INVALID_DATA and FileAccess.get_file_as_bytes(target) == retained,
		"Missing image refuses before replacing an existing screenshot")
	var staging := 0
	for name in DirAccess.get_files_at(directory):
		if name.contains(".part-"): staging += 1
	check(staging == 0, "Both successful and refused screenshot writes clean staging files")
	# This observes the original native API directly; it is never the product
	# path and is not used to infer correctness of the verified replacement.
	var native_path := directory.path_join("native-control.png")
	previous.save_png(native_path)
	var native_error: Error = picture.save_png(native_path)
	var native_bytes := FileAccess.get_file_as_bytes(native_path)
	var receipt := {"suite": "screenshot-write-contract", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "failures": failures, "write_limit_expected": limited, "png_bytes": encoded.size(),
		"native_control": {"error": native_error, "bytes": native_bytes.size(), "complete": native_bytes == encoded,
			"ok_with_incomplete_bytes": native_error == OK and native_bytes != encoded}, "writes": observations,
		"scope": "Actual PNG buffer decode and production verified writer; native direct-write negative control is reported separately."}
	print("SCREENSHOT_WRITE_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
