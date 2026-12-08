extends SceneTree
## The retained pressure membrane and fine lines have identical bounds. Their
## transparent blend order must survive changes to visibility and scene state.
const Fields = preload("res://phenomena/field_dynamics.gd")
var checks := 0
var failures: Array[String] = []
var output_directory := "user://field-compositing"

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _run() -> void:
	var field := Fields.new()
	root.add_child(field)
	field.configure({"kind": 2, "seed": 1729, "line_count": 144, "tier": 1})
	for tick in range(150):
		field.advance(1.0 / 30.0, {"storm": 0.65, "tension": 0.72, "flow": 0.85, "chaos": 0.73})
		if tick == 30: field.disturb(Vector3(1.0, 0.4, 0.0), 1.75)
	check(field.membrane_material.render_priority < field.line_material.render_priority,
		"The transparent pressure surface has an explicit order behind its fine filaments")
	check(field.membrane_material.render_priority > -10,
		"Pressure geometry remains in front of the existing atmospheric volume pass")
	var numerical: String = field.state_digest()
	var builds: int = field.geometry_builds
	var mesh: Mesh = field.lines.mesh
	var graphics := OS.get_cmdline_user_args().has("--field-compositing-graphics")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--field-compositing-output="):
			output_directory = argument.trim_prefix("--field-compositing-output=")
	var receipt: Dictionary = {}
	if graphics:
		check(DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus",
			"Pressure compositing witness uses native Forward+ rendering")
		if DisplayServer.get_name() != "headless": receipt = await _graphics(field)
	check(field.state_digest() == numerical and field.geometry_builds == builds and field.lines.mesh == mesh,
		"Compositing changes retain the numerical field and existing topology")
	field.free()
	print("FIELD_COMPOSITING_RESULT ", JSON.stringify({"checks": checks, "failures": failures,
		"graphical_qualification": graphics and DisplayServer.get_name() != "headless", "graphics": receipt}))
	quit(0 if failures.is_empty() else 1)

func _graphics(field) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_directory))
	root.size = Vector2i(1000, 650)
	root.content_scale_size = Vector2i(1000, 650)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.003, 0.007, 0.014)
	root.add_child(environment)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(1.2, 1.4, 12.5)
	camera.fov = 48.0
	camera.look_at(Vector3.ZERO)
	var original := await _capture("pressure-deterministic.png")
	var restored: Array = []
	for cycle in range(3):
		field.hide()
		for i in range(3):
			await process_frame
			await RenderingServer.frame_post_draw
		# Exercise both parent visibility and transparent instance reinsertion.
		field.membrane.hide()
		field.show()
		field.membrane.show()
		var returned := await _capture("pressure-returned-%d.png" % cycle)
		var difference := _difference(original, returned)
		restored.append(difference)
		check(difference.maximum == 0.0,
			"Pressure filaments retain exact pixels after visibility round trip %d" % cycle)
	# An explicit adverse control reproduces the formerly unstable sort order.
	var original_priority: int = field.membrane_material.render_priority
	field.membrane_material.render_priority = field.line_material.render_priority + 1
	var adverse := await _capture("pressure-adverse-surface-on-top.png")
	var ordering_response := _difference(original, adverse)
	check(ordering_response.changed > 1000 and ordering_response.mean_channel_error > 0.001,
		"The adverse surface-on-top control measurably obscures fine pressure filaments")
	field.membrane_material.render_priority = original_priority
	var returned := await _capture("pressure-restored.png")
	check(_difference(original, returned).maximum == 0.0,
		"Restoring the governed blend order recovers the exact native image")
	var result := {"device": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"resolution": [1000, 650], "round_trips": restored, "adverse_order_response": ordering_response,
		"scope": "Native transparent compositing and visibility stability; not a throughput benchmark"}
	var file := FileAccess.open(output_directory.path_join("field-compositing.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	camera.free()
	environment.free()
	return result

func _capture(name: String) -> Image:
	for i in range(5):
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output_directory.path_join(name)) == OK, "Retained compositing capture: " + name)
	return image

func _difference(a: Image, b: Image) -> Dictionary:
	var total := 0.0
	var maximum := 0.0
	var changed := 0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var left := a.get_pixel(x, y)
			var right := b.get_pixel(x, y)
			var error := absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
			total += error
			maximum = maxf(maximum, error)
			if error > 0.01: changed += 1
	return {"mean_channel_error": total / float(a.get_width() * a.get_height() * 3), "maximum": maximum,
		"changed": changed, "pixels": a.get_width() * a.get_height()}
