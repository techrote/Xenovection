extends SceneTree
## State/resource contracts. Native shader compilation and pictures are separate.
const Optical = preload("res://phenomena/optical_environment.gd")
var checks := 0
var failures: Array[String] = []

class FixtureField extends RefCounted:
	func sample_field(p: Vector3) -> Vector3:
		return Vector3(0.8, 0.25 * sin(p.x), 0.0)
	func sample_pressure(p: Vector3) -> float:
		return 0.35 + 0.2 * cos(p.y)

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _local_deposition(p: Vector3) -> float:
	return 1.0 if p.x > 1.0 else 0.0

func _invalid_deposition(_point: Vector3) -> float:
	return NAN

func _run() -> void:
	var field := FixtureField.new()
	var a := Optical.new()
	var b := Optical.new()
	root.add_child(a)
	root.add_child(b)
	var config := {"film": true, "form": 0, "layers": 2, "volume": true, "tier": 1, "seed": 831}
	var config_before := var_to_bytes(config)
	a.configure(config)
	b.configure(config)
	check(a.state_digest() == b.state_digest(), "Seeded optical history is reproducible")
	check(a.history.size() == 576 and a.next_history.size() == 576, "Optical history is bounded to two 24 by 24 buffers")
	check(a.films[0].mesh == a.films[1].mesh and a.films[0].material_override == a.films[1].material_override, "Optical layers share immutable mesh and material")
	check(a.metrics().raymarch_steps == 28 and a.metrics().volume_proxy_count == 1, "Full volume has one proxy and 28 samples")
	var mesh := a.films[0].mesh
	var material := a.film_material
	var history_texture := a.history_texture
	var base_builds: int = a.geometry_builds
	var parameters := {"flow": 1.0, "memory": 0.85, "coupling": 0.8, "decay": 0.2, "tier": 1}
	for i in range(180):
		a.advance(1.0 / 30.0, parameters, field, {"deposition": 0.3, "growth": 0.5})
	for i in range(360):
		b.advance(1.0 / 60.0, parameters, field, {"deposition": 0.3, "growth": 0.5})
	check(a.state_digest() == b.state_digest() and a.fixed_steps == 60, "Equal fixed boundaries give equal history across 30 and 60 Hz presentations")
	check(a.history_mean > 0.035 and a.sample_count == 60 * 576, "Field compression and life observations accumulate measured history")
	check(a.films[0].mesh == mesh and a.film_material == material and a.history_texture == history_texture, "Evolution retains mesh material and texture identities")
	check(a.geometry_builds == base_builds, "Ordinary evolution causes no topology rebuilds")
	var frozen := a.state_digest()
	var phase: float = a.phase_time
	var uploads: int = a.texture_uploads
	a.advance(0.0, parameters, field)
	check(a.state_digest() == frozen and a.texture_uploads == uploads, "Pause retains history and performs no texture upload")
	a.advance(-0.1, parameters, field)
	check(a.state_digest() == frozen and a.phase_time < phase, "Reverse changes analytic phase but honestly freezes irreversible history")
	a.reset(831)
	b.reset(831)
	a.disturb(Vector3(-2.0, 0.0, 2.0), 1.0)
	for i in range(30):
		a.advance(1.0 / 30.0, {"coupling": 0.0})
		b.advance(1.0 / 30.0, {"coupling": 0.0})
	check(a.sample_deposition(Vector3(-2.0, 0.0, 0.0)) > b.sample_deposition(Vector3(-2.0, 0.0, 0.0)) + 0.25, "Direct disturbance leaves a spatially located persistent deposit")
	check(absf(a.sample_deposition(Vector3(5.0, 0.0, 0.0)) - b.sample_deposition(Vector3(5.0, 0.0, 0.0))) < 0.001, "Distant optical history is not globally painted by a local gesture")
	a.disturb(Vector3(-2.0, 0.0, 0.0), -1.0)
	var before_erase: float = a.sample_deposition(Vector3(-2.0, 0.0, 0.0))
	for i in range(30):
		a.advance(1.0 / 30.0, {"coupling": 0.0})
	check(a.sample_deposition(Vector3(-2.0, 0.0, 0.0)) < before_erase, "Negative disturbance carves deposited optical matter")
	for i in range(50):
		a.disturb(Vector3(float(i), 90.0, 0.0), 99.0)
	check(a.disturbances.size() == Optical.MAX_SOURCES and a.disturbances.back().position.y == Optical.EXTENT.y and a.disturbances.back().strength == 1.0, "Authored disturbance count strength and coordinates are bounded")
	var count: int = a.disturbances.size()
	a.disturb(Vector3(NAN, 0.0, 0.0), 1.0)
	a.disturb(Vector3.ZERO, INF)
	check(a.disturbances.size() == count, "Nonfinite gestures cannot contaminate history")
	a.advance(0.1, {"coupling": 1.0}, null, {"sample_deposition": Callable(self, "_invalid_deposition")})
	var observations_finite := true
	for value in a.history:
		observations_finite = observations_finite and is_finite(value)
	check(observations_finite, "Nonfinite external deposition observations cannot contaminate optical history")
	a.reset(831)
	b.reset(831)
	for i in range(120):
		a.advance(1.0 / 30.0, {"coupling": 1.0, "tier": 0}, null, {"sample_deposition": Callable(self, "_local_deposition")})
		b.advance(1.0 / 30.0, {"coupling": 1.0, "tier": 2}, null, {"sample_deposition": Callable(self, "_local_deposition")})
	check(a.state_digest() == b.state_digest(), "Presentation tier cannot alter numerical deposition history")
	check(a.metrics().raymarch_steps == 16 and b.metrics().raymarch_steps == 40, "Performance and Excess use strict 16 and 40 step ceilings")
	check(a.metrics().layers == 1 and b.metrics().layers == 2, "Performance bounds transparent stacking to one film")
	var before_tier := a.state_digest()
	a.set_tier(99)
	check(a.state_digest() == before_tier and a.metrics().raymarch_steps == 40, "Explicit tier setter clamps quality without resetting history")
	a.set_volume_enabled(false)
	check(not a.volume.visible and a.state_digest() == before_tier, "Explicit volume-off control preserves history and immediately removes its draw")
	a.configuration.volume = true
	a.advance(0.0, {})
	check(a.volume.visible and a.state_digest() == before_tier, "Configuration-only volume control applies without a tier transition")
	a.set_adaptive_sampling(true)
	check(a.metrics().adaptive_sampling and a.state_digest() == before_tier and a.metrics().raymarch_steps == 40, "Adaptive budget preserves numerical history and the reference ceiling")
	check(a.volume_material.get_shader_parameter("adaptive_sampling") == true, "Adaptive mode reaches the actual volume shader")
	a.set_adaptive_sampling(false)
	check(not a.metrics().adaptive_sampling and a.state_digest() == before_tier, "Fixed-reference control remains available without state reset")
	check(a.sample_deposition(Vector3(3.0, 0.0, 0.0)) > a.sample_deposition(Vector3(-3.0, 0.0, 0.0)) + 0.5, "Actual spatial living deposition changes local optical matter")
	check(var_to_bytes(config) == config_before, "Optical setup does not mutate authored scene data")
	for mode in range(3):
		a.configure({"film": true, "form": mode, "volume": true, "volume_mode": mode, "seed": 831})
		a.advance(0.0, {"storm": 0.5, "temperature": 0.6, "refraction": 0.8})
		check(a.geometry_builds == base_builds and a.films[0].mesh == mesh, "Optical form %d reuses the bounded parameter mesh" % mode)
	var uniform_names: Array = []
	for uniform in Optical.VolumeShader.get_shader_uniform_list():
		uniform_names.append(uniform.name)
	# Godot deliberately omits engine-bound hint_depth_texture from the editable
	# uniform list; the explicit source declaration supplements parsed controls.
	var volume_source := FileAccess.get_file_as_string("res://phenomena/optical_volume.gdshader")
	check(volume_source.contains("uniform sampler2D depth_texture : hint_depth_texture") and uniform_names.has("march_steps"), "Volume material declares explicit opaque depth and sample budget")
	check(a.metrics().depth_copy and not a.metrics().screen_copy, "Diagnostics declare depth sampling without claiming screen refraction")
	a.disturb(Vector3.ZERO, 1.0)
	for i in range(1800):
		a.advance(1.0 / 30.0, {"coupling": 0.7, "memory": 0.8}, field, {"deposition": 0.4})
	var bounded := true
	for value in a.history:
		bounded = bounded and is_finite(value) and value >= 0.0 and value <= 1.0
	check(bounded and a.history.size() == 576 and a.disturbances.is_empty(), "60 simulated second soak bounds memory and expires transient sources")
	check(a.geometry_builds == base_builds and a.history_texture == history_texture, "Soak does not rebuild or reallocate render resources")
	var final_metrics: Dictionary = a.metrics()
	a.free()
	b.free()
	var graphics := OS.get_cmdline_user_args().has("--optical-graphics")
	if graphics:
		await _run_graphics()
	print("PHENOMENA_OPTICS_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "metrics": final_metrics, "graphical_qualification": graphics and DisplayServer.get_name() != "headless"}))
	quit(0 if failures.is_empty() else 1)

func _run_graphics() -> void:
	check(DisplayServer.get_name() != "headless", "Optical graphical witness requires a real rendering driver")
	if DisplayServer.get_name() == "headless":
		return
	var Field = load("res://phenomena/field_dynamics.gd")
	var directory := ProjectSettings.globalize_path("user://optical-graphics")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--optical-capture-dir="):
			directory = argument.trim_prefix("--optical-capture-dir=")
	DirAccess.make_dir_recursive_absolute(directory)
	root.size = Vector2i(1000, 650)
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.003, 0.007, 0.014)
	world.add_child(environment)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.0, 0.0, 14.0)
	camera.fov = 48.0
	camera.look_at(Vector3.ZERO)
	var field = Field.new()
	var optical := Optical.new()
	world.add_child(field)
	world.add_child(optical)
	var images: Array[Image] = []
	var digests: Array[String] = []
	for scenario in range(4):
		field.configure({"kind": 0, "seed": 831})
		field.hide()
		optical.configure({"film": false, "volume": true, "volume_mode": 1, "volume_gain": 1.2})
		if scenario in [1, 3]:
			field.disturb(Vector3(2.0, 0.5, 0.0), 2.0)
		var params := {"flow": 0.8, "storm": 0.5, "density": 0.75, "coupling": 1.0 if scenario < 2 else 0.0}
		for i in range(30):
			field.advance(1.0 / 30.0, params)
			optical.advance(1.0 / 30.0, params, field)
		images.append(await _picture(directory.path_join("coupling-%d.png" % scenario)))
		digests.append(optical.state_digest())
	var differences := [0.0, 0.0]
	var changed := [0, 0]
	for y in range(images[0].get_height()):
		for x in range(images[0].get_width()):
			for pair in range(2):
				var left: Color = images[pair * 2].get_pixel(x, y)
				var right: Color = images[pair * 2 + 1].get_pixel(x, y)
				var difference := absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
				differences[pair] += difference
				if difference > 0.01:
					changed[pair] += 1
	check(differences[0] > 100.0 and changed[0] > 1000 and digests[0] != digests[1], "Real field disturbance changes rendered atmospheric density and deposited history")
	check(differences[1] < 0.01 and changed[1] == 0 and digests[2] == digests[3], "Coupling-zero native negative control removes all field disturbance influence")
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	ball.mesh = sphere
	ball.position = Vector3(0.0, 0.0, 5.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.65, 0.06, 0.025)
	ball.material_override = material
	world.add_child(ball)
	optical.advance(0.0, {"density": 0.8, "coupling": 0.7}, field)
	optical.set_volume_enabled(false)
	var without := await _picture(directory.path_join("opaque-depth-off.png"))
	optical.set_volume_enabled(true)
	var with_volume := await _picture(directory.path_join("opaque-depth-on.png"))
	var error := 0.0
	var centre := Vector2i(without.get_width() / 2, without.get_height() / 2)
	for y in range(centre.y - 20, centre.y + 20):
		for x in range(centre.x - 20, centre.x + 20):
			var left: Color = without.get_pixel(x, y)
			var right: Color = with_volume.get_pixel(x, y)
			error += absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
	check(error < 0.01, "Opaque-depth clipping preserves all 1600 foreground-object pixels")
	var before_adaptive := optical.state_digest()
	optical.set_adaptive_sampling(true)
	var adaptive := await _picture(directory.path_join("adaptive-depth-on.png"))
	var adaptive_error := 0.0
	var adaptive_foreground := 0.0
	for y in range(0, adaptive.get_height(), 4):
		for x in range(0, adaptive.get_width(), 4):
			var left: Color = with_volume.get_pixel(x, y)
			var right: Color = adaptive.get_pixel(x, y)
			adaptive_error += absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
	for y in range(centre.y - 20, centre.y + 20):
		for x in range(centre.x - 20, centre.x + 20):
			var left: Color = without.get_pixel(x, y)
			var right: Color = adaptive.get_pixel(x, y)
			adaptive_foreground += absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
	var compared_samples := ceili(float(adaptive.get_width()) / 4.0) * ceili(float(adaptive.get_height()) / 4.0)
	var mean_channel_difference := adaptive_error / float(compared_samples * 3)
	check(adaptive_foreground < 0.01, "Adaptive ray clipping preserves opaque foreground")
	check(mean_channel_difference < 0.035, "Matched fixed/adaptive image mean channel error stays within provisional 0.035 budget")
	var camera_before := camera.global_transform
	camera.position = Vector3(2.0, 1.0, 13.0)
	camera.look_at(Vector3.ZERO)
	await _picture(directory.path_join("adaptive-camera-moved.png"))
	camera.global_transform = camera_before
	var returned := await _picture(directory.path_join("adaptive-camera-returned.png"))
	var return_error := 0.0
	for y in range(0, returned.get_height(), 4):
		for x in range(0, returned.get_width(), 4):
			var left: Color = adaptive.get_pixel(x, y)
			var right: Color = returned.get_pixel(x, y)
			return_error += absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
	return_error /= float(compared_samples * 3)
	check(return_error < 0.005 and optical.state_digest() == before_adaptive, "Camera motion and adaptive sampling leave state and returned view unchanged")
	ball.hide()
	for form in range(3):
		optical.configure({"film": true, "form": form, "volume": false, "opacity": 0.5, "layers": 2})
		for i in range(30):
			optical.advance(1.0 / 30.0, {"storm": 0.5, "coupling": 0.8}, field)
		var film_image := await _picture(directory.path_join("film-%d.png" % form))
		var visible_pixels := 0
		for y in range(0, film_image.get_height(), 4):
			for x in range(0, film_image.get_width(), 4):
				var colour := film_image.get_pixel(x, y)
				if colour.r + colour.g + colour.b > 0.1:
					visible_pixels += 1
		check(visible_pixels > 250, "Optical film form %d produces a substantial real rendered silhouette" % form)
	var receipt := {"driver": RenderingServer.get_current_rendering_driver_name(), "device": RenderingServer.get_video_adapter_name(),
		"field_difference": differences, "changed_pixels": changed, "opaque_foreground_difference": error, "adaptive_foreground_difference": adaptive_foreground,
		"adaptive_mean_channel_difference": mean_channel_difference, "adaptive_return_mean_channel_difference": return_error, "captures": 12,
		"scope": "Native renderer and software-device comparison; not owner GPU performance or aesthetic acceptance"}
	var file := FileAccess.open(directory.path_join("optical-graphics.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t"))
	print("PHENOMENA_OPTICS_GRAPHICAL_RESULT ", JSON.stringify(receipt))
	world.queue_free()
	await process_frame

func _picture(path: String) -> Image:
	for i in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	check(picture.save_png(path) == OK, "Retained native optical capture: " + path.get_file())
	return picture
