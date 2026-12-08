extends SceneTree
## Real hosted compositions must recover their frozen pixels after isolation,
## visibility changes and camera returns. A headless pass checks bindings only.
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
var checks := 0
var failures: Array[String] = []
var output_directory := "user://phenomena-compositing"
var app
var capture_manifest: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _digests() -> Array:
	return [app.phenomena.field.state_digest(), app.phenomena.living.state_digest(), app.phenomena.optics.state_digest()]

func _resources() -> Array:
	var p = app.phenomena
	return [p.field.geometry_builds, p.living.geometry_builds, p.optics.geometry_builds,
		p.living.texture_uploads, p.optics.texture_uploads, p.field.lines.mesh.get_instance_id(),
		p.living._state_texture.get_instance_id(), p.optics.history_texture.get_instance_id(),
		p.optics.films[0].mesh.get_instance_id(), p.optics.films[0].material_override.get_instance_id()]

func _run() -> void:
	var graphics := OS.get_cmdline_user_args().has("--compositing-graphics")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--compositing-output="):
			output_directory = argument.trim_prefix("--compositing-output=")
	var native := DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus"
	if graphics: check(native, "Full-composition witness uses actual native Forward+ rendering")
	if graphics and not native:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_directory))
	root.size = Vector2i(1000, 650)
	root.content_scale_size = Vector2i(1000, 650)
	app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	var source_hash := FileAccess.get_sha256("res://data/synthetic_foundry.json")
	var records: Array = []
	for id in ["pressure_garden", "spectral_reefs"]:
		app.apply_preset(Catalogue.index_of(app.presets, "phenomena." + id))
		var p = app.phenomena
		if id == "pressure_garden":
			# Extend the inherited all-domain fixture with the supported two-film
			# configuration so the shared-material instance tie is exercised too.
			var optical: Dictionary = p.optics.configuration.duplicate(true)
			optical.film = true
			optical.layers = 2
			optical.form = 1
			optical.opacity = 0.24
			p.optics.configure(optical)
		app.bus.paused = false
		for tick in range(240 if graphics else 3): app._process(1.0 / 30.0)
		app.bus.paused = true
		app.ui.clean_view = true
		app.ui.root.hide()
		app._frame_canvas()
		app._process(0.0)
		var priorities := [p.optics.volume_material.render_priority, p.living._film_material.render_priority,
			p.field.membrane_material.render_priority, p.optics.film_material.render_priority,
			p.living._canopy_material.render_priority, p.field.line_material.render_priority, p.living._fiber_material.render_priority]
		check(priorities == [-10, -2, -1, 0, 1, 2, 3], "All hosted domain materials use the governed transparent order: " + id)
		check(p.living._stems.sorting_offset != p.living._strands.sorting_offset
			and p.optics.films[1].sorting_offset != p.optics.films[0].sorting_offset,
			"Shared-material stems and optical films have deterministic instance tie breakers: " + id)
		check(p.optics.films[0].mesh == p.optics.films[1].mesh
			and p.optics.films[0].material_override == p.optics.films[1].material_override,
			"Deterministic film order retains the existing shared mesh and material: " + id)
		var original_bounds := AABB(Vector3(-9.0, -7.0, -5.0), Vector3(18.0, 14.0, 10.0))
		var bounds: AABB = p.optics.films[1].custom_aabb
		check(bounds.encloses(original_bounds) and bounds.get_center().z > p.optics.films[0].custom_aabb.get_center().z,
			"Film sorting centers reflect layer depth without shrinking conservative bounds: " + id)
		var numerical := _digests()
		var resources := _resources()
		var authored: Dictionary = p.authored_snapshot()
		var record: Dictionary = {"id": id, "priorities": priorities, "simulation_ticks": p.ticks,
			"two_optical_films": id == "pressure_garden"}
		if graphics: record.merge(await _graphics(id), true)
		record.numerical_unchanged = numerical == _digests()
		record.resources_unchanged = resources == _resources()
		record.authored_unchanged = authored == p.authored_snapshot()
		check(record.numerical_unchanged and record.resources_unchanged and record.authored_unchanged,
			"Presentation round trips preserve all domain histories, authored state and retained resources: " + id)
		records.append(record)
	check(source_hash == FileAccess.get_sha256("res://data/synthetic_foundry.json"),
		"Hosted compositing preserves the immutable synthetic specimen")
	var receipt := {"schema":"xenovection.phenomena-compositing.v2", "build":app._build.duplicate(true),
		"source_unchanged":source_hash == FileAccess.get_sha256("res://data/synthetic_foundry.json"),
		"capture_manifest":capture_manifest, "driver":RenderingServer.get_current_rendering_driver_name(), "checks": checks, "failures": failures, "scenes": records, "graphical_qualification": graphics and native,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"resolution": [1000, 650], "scope": "Native artistic transparent ordering and opaque depth; no multi-hit optical transport claim"}
	var file := FileAccess.open(output_directory.path_join("phenomena-compositing.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t"))
	app.free()
	print("PHENOMENA_COMPOSITING_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)

func _graphics(id: String) -> Dictionary:
	var p = app.phenomena
	var baseline := await _capture(id + "-baseline.png")
	var cases: Array = [["terrain", p.living._terrain], ["canopies", p.living._canopies],
		["living", p.living], ["field", p.field], ["optics", p.optics]]
	if p.optics.films[1].visible: cases.append(["second-film", p.optics.films[1]])
	var visibility: Array = []
	for entry in cases:
		var node: Node3D = entry[1]
		node.hide()
		var removed := await _capture(id + "-" + entry[0] + "-hidden.png")
		node.show()
		var restored := await _capture(id + "-" + entry[0] + "-returned.png")
		var restoration := _difference(baseline, restored)
		var response := _difference(baseline, removed)
		visibility.append({"layer": entry[0], "return": restoration, "removal": response})
		check(response.changed > 1000, "Removal control proves the tested " + entry[0] + " layer contributes visible pixels: " + id)
		check(restoration.maximum == 0.0, "Frozen composition recovers exact pixels after " + entry[0] + " visibility: " + id)
	# Both the transparent material branch and its colour scale are exercised in
	# the complete composition, where other overlapping materials stay present.
	p.living.set_habitat_view(1)
	var diagnostic := await _capture(id + "-resource.png")
	p.living.set_habitat_view(0)
	var material_return := await _capture(id + "-material-returned.png")
	check(_difference(baseline, diagnostic).changed > 1000 and _difference(baseline, material_return).maximum == 0.0,
		"Literal resource inspection is visible and returns the exact complete material composition: " + id)
	var original_camera: Transform3D = app.camera.global_transform
	app.camera.position = Vector3(-original_camera.origin.x, original_camera.origin.y, -original_camera.origin.z)
	app.camera.look_at(Vector3.ZERO)
	var reversed := await _capture(id + "-reverse-camera.png")
	p.optics.hide()
	await _frames()
	p.optics.show()
	var reverse_return := await _capture(id + "-reverse-camera-optics-returned.png")
	var reverse_error := _difference(reversed, reverse_return)
	check(reverse_error.maximum == 0.0, "Opposite camera view preserves its own optical visibility order: " + id)
	app.camera.global_transform = original_camera
	var camera_return := await _capture(id + "-camera-returned.png")
	var camera_error := _difference(baseline, camera_return)
	check(_difference(baseline, reversed).changed > 1000 and camera_error.maximum == 0.0,
		"Returning the camera recovers exact frozen pixels across all domains: " + id)
	# A large opaque foreground card catches any accidental bypass of depth
	# testing introduced by priorities. Compare its interior with all phenomena
	# removed, retaining the same camera and surrounding application.
	var foreground := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 4.0)
	foreground.mesh = quad
	var opaque := StandardMaterial3D.new()
	opaque.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	opaque.albedo_color = Color(0.65, 0.06, 0.025)
	foreground.material_override = opaque
	app.add_child(foreground)
	foreground.global_transform = original_camera
	foreground.global_position -= original_camera.basis.z * 2.5
	var foreground_with := await _capture(id + "-foreground-phenomena.png")
	p.hide()
	var foreground_without := await _capture(id + "-foreground-control.png")
	p.show()
	foreground.free()
	var occlusion_error := 0.0
	for y in range(305, 345):
		for x in range(480, 520):
			var a := foreground_with.get_pixel(x, y)
			var b := foreground_without.get_pixel(x, y)
			occlusion_error = maxf(occlusion_error, absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b))
	check(occlusion_error == 0.0 and foreground_with.get_pixel(500, 325).r > 0.2,
		"Governed transparent ordering preserves every sampled opaque foreground pixel: " + id)
	var final_image := await _capture(id + "-final.png")
	var final_error := _difference(baseline, final_image)
	check(final_error.maximum == 0.0, "Whole-domain reinsertion after opaque control recovers exact pixels: " + id)
	return {"visibility": visibility, "camera_return": camera_error, "reverse_optics_return": reverse_error,
		"opaque_foreground_max_error": occlusion_error, "final_return": final_error}

func _frames() -> void:
	for i in range(5):
		await process_frame
		await RenderingServer.frame_post_draw

func _capture(name: String) -> Image:
	await _frames()
	var image := root.get_texture().get_image()
	var path := output_directory.path_join(name)
	var error := image.save_png(path)
	check(error == OK, "Retained composition capture: " + name)
	if error == OK:
		var decoded := Image.new()
		if decoded.load(path) == OK:
			var hasher := HashingContext.new()
			hasher.start(HashingContext.HASH_SHA256)
			hasher.update(decoded.get_data())
			capture_manifest[name] = {"sha256":FileAccess.get_sha256(path),
				"pixel_sha256":hasher.finish().hex_encode(), "dimensions":[decoded.get_width(), decoded.get_height()]}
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
