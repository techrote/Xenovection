extends SceneTree
## Session-local inspection must display the actual scalar fields and never
## feed back into their simulation. Native checks exercise real rendered pixels.
const Living = preload("res://phenomena/living_landscape.gd")
var checks := 0
var failures: Array[String] = []
var capture_directory := "user://living-habitat"

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _run() -> void:
	var specimen_hash := FileAccess.get_sha256("res://data/synthetic_foundry.json")
	var living := Living.new()
	root.add_child(living)
	var config := {"mode": "glass_mycelium", "seed": 19473, "warmup_ticks": 0, "film": 0.4}
	check(living.configure(config), "Living habitat fixture configures through the public domain API")
	check(living.habitat_view == 0, "Authored material remains the default habitat view")
	check(float(living._film_material.get_shader_parameter("terrain_edge_feather")) == 0.0,
		"Inherited living recipes retain their original unfeathered material boundary")
	living.configure({"mode": "colony_front", "world_profile": "reef", "seed": 19473, "warmup_ticks": 0})
	var canopy_feather: Variant = living._canopy_material.get_shader_parameter("terrain_edge_feather")
	check(is_equal_approx(float(living._film_material.get_shader_parameter("terrain_edge_feather")), 0.035)
		and (canopy_feather == null or float(canopy_feather) == 0.0),
		"New profiles feather only the persistent terrain, leaving organism canopies unchanged")
	living.configure(config)
	var digest: String = living.state_digest()
	var authored: Dictionary = living.authored_snapshot()
	var material: ShaderMaterial = living._film_material
	var mesh: Mesh = living._terrain.mesh
	var texture: ImageTexture = living._state_texture
	var builds: int = living.geometry_builds
	var uploads: int = living.texture_uploads
	for mode in range(5):
		living.set_habitat_view(mode)
		check(living.habitat_view == mode and int(material.get_shader_parameter("habitat_view")) == mode,
			"Habitat mode %d reaches the persistent terrain shader" % mode)
	check(living.state_digest() == digest and living.authored_snapshot() == authored,
		"Habitat inspection changes neither numerical history nor the authored recipe")
	check(living._terrain.mesh == mesh and living._state_texture == texture and living._film_material == material
		and living.geometry_builds == builds and living.texture_uploads == uploads,
		"Switching diagnostics reuses the existing mesh material and state texture without uploads")
	living.set_habitat_view(99)
	check(living.habitat_view == 4, "Out-of-range habitat requests clamp to the finite channel catalogue")
	living.set_habitat_view(-1)
	check(living.habitat_view == 0, "Negative habitat requests restore authored materials")
	living.set_habitat_view(3)
	living.configure(config)
	check(living.habitat_view == 0 and int(living._film_material.get_shader_parameter("habitat_view")) == 0,
		"A new scene clears the session-local diagnostic view")
	var graphics := OS.get_cmdline_user_args().has("--habitat-graphics")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--habitat-capture-dir="):
			capture_directory = argument.trim_prefix("--habitat-capture-dir=")
	var receipt: Dictionary = {}
	if graphics:
		check(DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus",
			"Habitat graphical witness runs actual native Forward+ rendering")
		if DisplayServer.get_name() != "headless":
			receipt = await _run_graphics(living)
	check(specimen_hash == FileAccess.get_sha256("res://data/synthetic_foundry.json"),
		"Habitat inspection and interventions preserve the immutable source specimen")
	living.free()
	print("LIVING_HABITAT_RESULT ", JSON.stringify({"checks": checks, "failures": failures,
		"graphical_qualification": graphics and DisplayServer.get_name() != "headless", "graphics": receipt}))
	quit(0 if failures.is_empty() else 1)

func _run_graphics(living) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(capture_directory))
	root.size = Vector2i(800, 600)
	root.content_scale_size = Vector2i(800, 600)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12.0
	root.add_child(camera)
	camera.position = Vector3(0.0, 0.0, 14.0)
	camera.look_at(Vector3.ZERO)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.003, 0.007, 0.014)
	root.add_child(environment)
	living._strands.hide()
	living._stems.hide()
	living._canopies.hide()
	for y in range(Living.N):
		for x in range(Living.N):
			var index := y * Living.N + x
			living.world.resource[index] = 0.2 + 0.15 * float(x) / float(Living.N - 1)
			living.world.signal_field[index] = 0.1 + 0.45 * float(y) / float(Living.N - 1)
			living.deposit[index] = 0.36
			living.scars[index] = 0.0
	living._upload_state()
	var original := await _capture("material-before.png")
	var numerical: String = living.state_digest()
	living._film_material.set_shader_parameter("terrain_edge_feather", 0.035)
	var feathered := await _capture("material-edge-feather.png")
	var boundary_response := _difference(original, feathered)
	var core_error := 0.0
	var core_a: Vector2 = camera.unproject_position(living.domain_point(Vector2(0.12, 0.12)))
	var core_b: Vector2 = camera.unproject_position(living.domain_point(Vector2(0.88, 0.88)))
	for y in range(int(minf(core_a.y, core_b.y)), int(maxf(core_a.y, core_b.y))):
		for x in range(int(minf(core_a.x, core_b.x)), int(maxf(core_a.x, core_b.x))):
			var left := original.get_pixel(x, y)
			var right := feathered.get_pixel(x, y)
			core_error = maxf(core_error, absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b))
	check(boundary_response.changed > 1000 and core_error == 0.0,
		"Terrain edge feather changes the visible boundary while retaining exact interior pixels")
	living._film_material.set_shader_parameter("terrain_edge_feather", 0.0)
	var no_feather := await _capture("material-edge-returned.png")
	check(_difference(original, no_feather).maximum == 0.0,
		"Disabling terrain feather recovers the exact inherited material image")
	var baseline: Array[Image] = []
	for mode in range(1, 5):
		living.set_habitat_view(mode)
		baseline.append(await _capture("habitat-%d-before.png" % mode))
		living._film_material.set_shader_parameter("terrain_edge_feather", 0.035)
		var diagnostic_feather := await _capture("habitat-%d-edge-feather.png" % mode)
		check(_difference(baseline[mode - 1], diagnostic_feather).maximum == 0.0,
			"Artistic boundary feather cannot hide any literal diagnostic cell, channel %d" % mode)
		living._film_material.set_shader_parameter("terrain_edge_feather", 0.0)
	living.set_habitat_view(0)
	var returned := await _capture("material-returned.png")
	check(_difference(original, returned).maximum == 0.0,
		"Returning from every diagnostic channel preserves the exact frozen authored material image")
	check(living.state_digest() == numerical, "All native diagnostic channel changes preserve the numerical digest")
	living.set_habitat_view(1)
	living.config.film = 0.0
	living._apply_materials()
	living._canopies.hide()
	var no_film := await _capture("resource-without-artistic-film.png")
	check(_difference(baseline[0], no_film).maximum == 0.0,
		"Actual resource overlay remains visible and identical when artistic film amount is zero")
	living._film_material.set_shader_parameter("xeno_optical_mix", 1.0)
	var artistic_override := await _capture("resource-with-optical-mix.png")
	check(_difference(no_film, artistic_override).maximum == 0.0,
		"Artistic optical response cannot recolour the diagnostic scalar scale")
	living._film_material.set_shader_parameter("xeno_optical_mix", 0.0)
	living.config.film = 0.4
	living._apply_materials()
	living._canopies.hide()
	# Change one actual simulation channel while leaving geometry-driving deposits
	# and scars frozen. The other three views are independent negative controls.
	for y in range(Living.N):
		for x in range(Living.N):
			if x > 9 and x < 22 and y > 9 and y < 22:
				living.world.resource[y * Living.N + x] = 0.95
	living._upload_state()
	var resource_responses: Array = []
	for mode in range(1, 5):
		living.set_habitat_view(mode)
		var changed := await _capture("habitat-%d-resource-change.png" % mode)
		var response := _difference(baseline[mode - 1], changed)
		resource_responses.append(response)
		check(response.changed > 1000 if mode == 1 else response.maximum == 0.0,
			"Changing resource alters only the resource overlay, channel %d" % mode)
	living.set_habitat_view(4)
	var scars_before := await _capture("scars-before-cut.png")
	check(living.apply_hosted_operation("erase", Vector3.ZERO, 1.0), "A real authoring cut is accepted by the numerical living domain")
	living._canopies.hide()
	var scars_after := await _capture("scars-after-cut.png")
	var scar_response := _difference(scars_before, scars_after)
	var outside_error := 0.0
	var outside_samples := 0
	var center := camera.unproject_position(Vector3.ZERO)
	for y in range(scars_after.get_height()):
		for x in range(scars_after.get_width()):
			if Vector2(x, y).distance_to(center) > 180.0:
				var a := scars_before.get_pixel(x, y)
				var b := scars_after.get_pixel(x, y)
				outside_error += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
				outside_samples += 3
	outside_error /= maxi(outside_samples, 1)
	check(scar_response.changed > 250 and outside_error < 0.0001,
		"A spatial cut appears locally in the real scar overlay without painting distant habitat")
	var result := {"device": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"resource_responses": resource_responses, "scar_response": scar_response, "scar_outside_mean_error": outside_error,
		"terrain_edge_response": boundary_response, "terrain_core_max_error": core_error,
		"resolution": [scars_after.get_width(), scars_after.get_height()], "scope": "Native scalar-channel causality and presentation isolation; synthetic artistic ecology"}
	var file := FileAccess.open(capture_directory.path_join("habitat-graphics.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	camera.free()
	environment.free()
	return result

func _capture(name: String) -> Image:
	for i in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(capture_directory.path_join(name)) == OK, "Retained native habitat capture: " + name)
	return image

func _difference(a: Image, b: Image) -> Dictionary:
	var changed := 0
	var maximum := 0.0
	var total := 0.0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var left := a.get_pixel(x, y)
			var right := b.get_pixel(x, y)
			var error := absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
			total += error
			maximum = maxf(maximum, error)
			if error > 0.01: changed += 1
	return {"changed": changed, "maximum": maximum, "mean_channel_error": total / (a.get_width() * a.get_height() * 3)}
