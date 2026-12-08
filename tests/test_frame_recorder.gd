extends SceneTree
## Save failures cannot advertise success or destroy prior receipts. Native
## presentation metadata is observed directly and distinguishes mixed windows.
const Recorder = preload("res://diagnostics/frame_recorder.gd")
var checks := 0
var failures: Array[String] = []
var output_directory := "user://frame-recorder-contracts"

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _read(path: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

func _run() -> void:
	var graphics := OS.get_cmdline_user_args().has("--recorder-graphics")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--recorder-output="):
			output_directory = argument.trim_prefix("--recorder-output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_directory))
	var recorder := Recorder.new()
	recorder.setup(root)
	root.scaling_3d_scale = 1.0
	recorder.sample(0)
	var first := recorder.snapshot()
	check(first.measurement_presentation.consistent and first.measurement_presentation.current_matches_last_sample,
		"One observed presentation setting describes the measured sample")
	root.scaling_3d_scale = 0.5
	check(not recorder.snapshot().measurement_presentation.current_matches_last_sample,
		"A setting changed after the latest sample is not mislabeled as that sample's presentation")
	recorder.sample(0)
	var mixed := recorder.snapshot()
	check(not mixed.measurement_presentation.consistent and mixed.measurement_presentation.segments.size() == 2
		and mixed.measurement_presentation.segments[0].settings.render_scale_3d == 1.0
		and mixed.measurement_presentation.segments[1].settings.render_scale_3d == 0.5,
		"A rolling window spanning two render scales retains both conditions")
	for i in range(Recorder.WINDOW): recorder.sample(0)
	var settled := recorder.snapshot()
	check(settled.samples == Recorder.WINDOW and settled.measurement_presentation.consistent
		and settled.measurement_presentation.segments.size() == 1
		and settled.measurement_presentation.segments[0].first_sample == 0,
		"Expired presentation segments leave the bounded timing window with its retained condition")
	recorder.reset()
	check(recorder.snapshot().measurement_presentation.segments.is_empty(), "Reset clears timing and presentation histories together")
	recorder.sample(0)
	var valid_path := output_directory.path_join("replaceable.json")
	check(recorder.save(valid_path, {"marker": "first"}) == OK and _read(valid_path).get("marker") == "first",
		"A complete receipt is written and independently readable")
	check(recorder.save(valid_path, {"marker": "second"}) == OK and _read(valid_path).get("marker") == "second",
		"Replacing an existing receipt succeeds through the same staged write path")
	var before_hash := FileAccess.get_sha256(valid_path)
	var missing := output_directory.path_join("missing-%d/receipt.json" % Time.get_ticks_usec())
	check(recorder.save(missing) != OK and not FileAccess.file_exists(missing),
		"A missing destination directory returns an error and creates no purported receipt")
	var occupied := output_directory.path_join("occupied-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(occupied))
	var marker := FileAccess.open(occupied.path_join("keep.txt"), FileAccess.WRITE)
	marker.store_string("preserve this existing destination")
	marker.close()
	check(recorder.save(occupied) != OK and FileAccess.get_file_as_string(occupied.path_join("keep.txt")) == "preserve this existing destination",
		"A failed replacement preserves the existing destination and reports its error")
	check(FileAccess.get_sha256(valid_path) == before_hash,
		"Failed saves cannot modify an earlier complete performance receipt")
	var staged := 0
	for name in DirAccess.get_files_at(output_directory):
		if name.contains(".part-"): staged += 1
	check(staged == 0, "Completed and failed save attempts leave no staging receipt behind")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(occupied.path_join("keep.txt")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(occupied))
	var observations: Array = []
	if graphics:
		check(DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus",
			"Presentation receipt witness uses actual native Forward+ rendering")
		if DisplayServer.get_name() != "headless": observations = await _graphics(recorder)
	else:
		check(not _read(valid_path).presentation.available and not _read(valid_path).presentation.output_image_readback,
			"Headless receipts explicitly withhold native presentation and image claims")
	var receipt := {"checks": checks, "failures": failures, "graphical_qualification": graphics and DisplayServer.get_name() != "headless",
		"observations": observations, "scope": "Receipt I/O and direct presentation-setting contracts; test sample values are not a throughput benchmark"}
	var file := FileAccess.open(output_directory.path_join("frame-recorder-contracts.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t"))
	print("FRAME_RECORDER_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)

func _graphics(recorder) -> Array:
	root.size = Vector2i(640, 480)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(320, 240)
	var original_vsync := DisplayServer.window_get_vsync_mode()
	var observations: Array = []
	recorder.reset()
	for config in [[1.0, DisplayServer.VSYNC_DISABLED], [0.5, DisplayServer.VSYNC_ENABLED]]:
		root.scaling_3d_scale = config[0]
		DisplayServer.window_set_vsync_mode(config[1])
		for i in range(5):
			await process_frame
			await RenderingServer.frame_post_draw
			recorder.sample(0)
		var actual_image := root.get_texture().get_image()
		var observed := {"scale": root.scaling_3d_scale, "vsync": DisplayServer.window_get_vsync_mode(),
			"window_pixels": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
			"output_pixels": [actual_image.get_width(), actual_image.get_height()],
			"logical_canvas": [root.get_visible_rect().size.x, root.get_visible_rect().size.y]}
		var path := output_directory.path_join("native-%d.json" % observations.size())
		check(recorder.save(path, {"render_target_pixels": [1, 1]}) == OK, "Native settings receipt is saved")
		var saved := _read(path)
		var presentation: Dictionary = saved.presentation
		check(presentation.available and presentation.output_image_readback
			and presentation.render_scale_3d == observed.scale and presentation.vsync_mode == observed.vsync,
			"Saved scale and effective VSync equal direct native API observations")
		check(Vector2i(presentation.window_pixels[0], presentation.window_pixels[1]) == Vector2i(observed.window_pixels[0], observed.window_pixels[1])
			and Vector2i(presentation.output_image_pixels[0], presentation.output_image_pixels[1]) == Vector2i(observed.output_pixels[0], observed.output_pixels[1])
			and presentation.logical_canvas == observed.logical_canvas
			and Vector2i(saved.render_target_pixels[0], saved.render_target_pixels[1]) == Vector2i(observed.output_pixels[0], observed.output_pixels[1]),
			"Saved physical output dimensions come from actual image readback and cannot be replaced by caller metadata")
		observations.append({"observed": observed, "saved": presentation, "measurement": saved.measurement_presentation,
			"device": saved.platform.device, "renderer": saved.platform.rendering_method})
	check(observations[0].observed.output_pixels == observations[1].observed.output_pixels
		and observations[0].saved.render_scale_3d != observations[1].saved.render_scale_3d,
		"Identical final image dimensions no longer conceal different internal 3D scale settings")
	check(not observations[1].measurement.consistent and observations[1].measurement.segments.size() == 2,
		"Native mixed-presentation samples remain explicitly marked in the saved receipt")
	check(observations[0].observed.output_pixels != observations[0].observed.logical_canvas,
		"Native witness distinguishes stretched logical canvas coordinates from output pixels")
	DisplayServer.window_set_vsync_mode(original_vsync)
	return observations
