extends Node3D
## XY landscape / Z-depth optical matter with a bounded advected deposition grid.
## Negative time reverses analytic phase and freezes irreversible history.
const RenderOrder = preload("res://phenomena/render_order.gd")
const FilmShader = preload("res://phenomena/optical_film.gdshader")
const VolumeShader = preload("res://phenomena/optical_volume.gdshader")
const GRID := 24
const FIXED_STEP := 0.1
const MAX_CATCHUP := 3
const MAX_SOURCES := 12
const MARCH_STEPS := [16, 28, 40]
const EXTENT := Vector3(7.0, 4.5, 3.0)
const COLUMNS := 64
const ROWS := 40
var configuration: Dictionary = {}
var film_material: ShaderMaterial
var volume_material: ShaderMaterial
var films: Array[MeshInstance3D] = []
var volume: MeshInstance3D
var history := PackedFloat32Array()
var next_history := PackedFloat32Array()
var history_image: Image
var field_image: Image
var history_texture: ImageTexture
var field_texture: ImageTexture
var disturbances: Array[Dictionary] = []
var phase_time := 0.0
var accumulator := 0.0
var fixed_steps := 0
var dropped_steps := 0
var geometry_builds := 0
var texture_uploads := 0
var texture_upload_bytes := 0
var sample_count := 0
var update_usec := 0
var update_peak_usec := 0
var history_mean := 0.0
var history_peak := 0.0
var tier := 1
var _seed := 73
var _film_cache: Dictionary = {}
var _volume_cache: Dictionary = {}
var uniform_writes := 0

func _ready() -> void:
	_ensure_resources()

func _ensure_resources() -> void:
	if film_material != null:
		return
	history.resize(GRID * GRID)
	next_history.resize(GRID * GRID)
	history_image = Image.create(GRID, GRID, false, Image.FORMAT_RF)
	field_image = Image.create(GRID, GRID, false, Image.FORMAT_RGBAF)
	history_image.fill(Color(0.0, 0.0, 0.0, 1.0))
	field_image.fill(Color(0.5, 0.5, 0.0, 1.0))
	history_texture = ImageTexture.create_from_image(history_image)
	field_texture = ImageTexture.create_from_image(field_image)
	film_material = ShaderMaterial.new()
	film_material.shader = FilmShader
	film_material.render_priority = RenderOrder.OPTICAL_FILM
	volume_material = ShaderMaterial.new()
	volume_material.shader = VolumeShader
	volume_material.render_priority = RenderOrder.ATMOSPHERE
	for material in [film_material, volume_material]:
		material.set_shader_parameter("history_map", history_texture)
		material.set_shader_parameter("field_map", field_texture)
	var mesh := _film_mesh()
	for layer in range(2):
		var surface := MeshInstance3D.new()
		surface.name = "OpticalFilm%d" % layer
		surface.mesh = mesh
		surface.material_override = film_material
		surface.custom_aabb = AABB(Vector3(-9.0, -7.0, -5.0), Vector3(18.0, 14.0, 10.0))
		surface.sorting_offset = float(layer) * RenderOrder.INSTANCE_TIE_OFFSET
		surface.set_instance_shader_parameter("layer_index", float(layer))
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(surface)
		films.append(surface)
	volume = MeshInstance3D.new()
	volume.name = "BoundedAtmosphere"
	var box := BoxMesh.new()
	box.size = EXTENT * 2.0
	volume.mesh = box
	volume.material_override = volume_material
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(volume)
	geometry_builds += 1

func _film_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in range(ROWS + 1):
		for x in range(COLUMNS + 1):
			vertices.append(Vector3(float(x) / COLUMNS, float(y) / ROWS, 0.0))
			normals.append(Vector3.BACK)
			uv.append(Vector2(float(x) / COLUMNS, float(y) / ROWS))
	for y in range(ROWS):
		for x in range(COLUMNS):
			var a := y * (COLUMNS + 1) + x
			var b := a + COLUMNS + 1
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func configure(config: Dictionary) -> void:
	_ensure_resources()
	configuration = config.duplicate(true)
	tier = clampi(int(config.get("tier", 1)), 0, 2)
	visible = bool(config.get("enabled", true))
	var form := clampi(int(config.get("form", 0)), 0, 2)
	var span := clampf(float(config.get("span", 1.0)), 0.3, 1.3)
	_send(film_material, _film_cache, "form", form)
	_send(film_material, _film_cache, "opacity", clampf(float(config.get("opacity", 0.34)), 0.0, 0.65))
	_send(film_material, _film_cache, "span", span)
	# The shared shader offsets each layer in Z without moving its node. Reflect
	# that offset in the transparent sorting center while retaining the entire
	# original conservative bounds; no mesh or shared material is duplicated.
	var layer_offset: float = [0.24, 0.31, 0.27][form] * span
	for layer in range(films.size()):
		films[layer].custom_aabb = AABB(Vector3(-9.0, -7.0, -5.0),
			Vector3(18.0, 14.0, 10.0 + 2.0 * layer_offset * float(layer)))
	_send(volume_material, _volume_cache, "mode", clampi(int(config.get("volume_mode", 0)), 0, 2))
	_send(volume_material, _volume_cache, "extent", EXTENT)
	var tint := Vector3(0.25, 0.78, 0.95)
	var supplied: Variant = config.get("tint", [0.25, 0.78, 0.95])
	if supplied is Array and supplied.size() >= 3:
		tint = Vector3(clampf(float(supplied[0]), 0.0, 1.0), clampf(float(supplied[1]), 0.0, 1.0), clampf(float(supplied[2]), 0.0, 1.0))
	_send(film_material, _film_cache, "tint", tint)
	_send(volume_material, _volume_cache, "tint", tint)
	_apply_visibility()
	reset(int(config.get("seed", 73)))
	_update_uniforms({}, {})

func _apply_visibility() -> void:
	var layer_count := clampi(int(configuration.get("layers", 1)), 1, 2)
	if tier == 0:
		layer_count = 1
	for i in range(films.size()):
		films[i].visible = bool(configuration.get("film", true)) and i < layer_count
	volume.visible = bool(configuration.get("volume", false))
	_send(volume_material, _volume_cache, "march_steps", MARCH_STEPS[tier])
	_send(volume_material, _volume_cache, "adaptive_sampling", bool(configuration.get("adaptive_sampling", false)))

func set_tier(value: int) -> void:
	_ensure_resources()
	tier = clampi(value, 0, 2)
	_apply_visibility()

func set_volume_enabled(value: bool) -> void:
	_ensure_resources()
	configuration.volume = value
	_apply_visibility()

func set_adaptive_sampling(value: bool) -> void:
	_ensure_resources()
	configuration.adaptive_sampling = value
	_apply_visibility()

func reset(seed_value: int = 73) -> void:
	_ensure_resources()
	_seed = seed_value
	phase_time = 0.0
	accumulator = 0.0
	fixed_steps = 0
	dropped_steps = 0
	disturbances.clear()
	history_mean = 0.0
	history_peak = 0.0
	for y in range(GRID):
		for x in range(GRID):
			var p := _point(x, y)
			var value := 0.035 + 0.025 * sin(p.x * 0.9 + seed_value * 0.17) * cos(p.y * 1.1 - seed_value * 0.07)
			history[y * GRID + x] = value
			history_mean += value / (GRID * GRID)
			history_peak = maxf(history_peak, value)
			history_image.set_pixel(x, y, Color(value, 0.0, 0.0, 1.0))
			field_image.set_pixel(x, y, Color(0.5, 0.5, 0.0, 1.0))
	_upload_maps()

func advance(dt: float, parameters: Dictionary, field_component: Variant = null, living_context: Dictionary = {}) -> void:
	if not visible or not is_finite(dt):
		return
	_ensure_resources()
	var start := Time.get_ticks_usec()
	if parameters.has("tier"):
		var requested := clampi(int(parameters.tier), 0, 2)
		if requested != tier:
			tier = requested
	# Configuration-only effect controls (including the existing CLI control)
	# take effect without requiring an unrelated quality-tier transition.
	_apply_visibility()
	phase_time = clampf(phase_time + clampf(dt, -0.3, 0.3), -1000000.0, 1000000.0)
	if dt > 0.0:
		accumulator += minf(dt, 0.3)
		var steps := 0
		while accumulator + 1.0e-8 >= FIXED_STEP and steps < MAX_CATCHUP:
			_step(parameters, field_component, living_context)
			accumulator -= FIXED_STEP
			steps += 1
			fixed_steps += 1
		if accumulator >= FIXED_STEP:
			dropped_steps += int(accumulator / FIXED_STEP)
			accumulator = fposmod(accumulator, FIXED_STEP)
		if steps > 0:
			_upload_maps()
	_update_uniforms(parameters, living_context)
	update_usec = Time.get_ticks_usec() - start
	update_peak_usec = maxi(update_peak_usec, update_usec)

func _bounded(parameters: Dictionary, name: String, fallback: float, maximum: float = 1.0) -> float:
	var value := float(parameters.get(name, fallback))
	return clampf(value, 0.0, maximum) if is_finite(value) else fallback

func _update_uniforms(parameters: Dictionary, life: Dictionary) -> void:
	var base_growth := _bounded(parameters, "growth", 0.4)
	var coupled := _bounded(parameters, "coupling", 0.65)
	var growth := lerpf(base_growth, _bounded(life, "growth", base_growth), coupled)
	var excitation := _bounded(life, "excitation", 0.0) * coupled
	for name in ["storm", "coupling"]:
		var value := _bounded(parameters, name, 0.4 if name == "storm" else 0.65)
		_send(film_material, _film_cache, name, value)
		_send(volume_material, _volume_cache, name, value)
	for material in [film_material, volume_material]:
		var cache: Dictionary = _film_cache if material == film_material else _volume_cache
		_send(material, cache, "phase_time", phase_time)
		_send(material, cache, "excitation", excitation)
	_send(film_material, _film_cache, "growth", growth)
	_send(film_material, _film_cache, "tension", _bounded(parameters, "tension", 0.5))
	_send(film_material, _film_cache, "temperature", _bounded(parameters, "temperature", 0.5))
	_send(film_material, _film_cache, "optical_gain", _bounded(parameters, "refraction", 0.65))
	_send(volume_material, _volume_cache, "density", _bounded(parameters, "density", 0.45) * clampf(float(configuration.get("volume_gain", 0.8)), 0.0, 1.5))
	_send(volume_material, _volume_cache, "flow", _bounded(parameters, "flow", 0.8, 2.0))
	_send(volume_material, _volume_cache, "world_to_volume", global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY)

func _step(parameters: Dictionary, field_component: Variant, life: Dictionary) -> void:
	var memory := _bounded(parameters, "memory", 0.75)
	var decay := _bounded(parameters, "decay", 0.2)
	var coupling := _bounded(parameters, "coupling", 0.65)
	var flow := _bounded(parameters, "flow", 0.8, 2.0)
	var life_deposition := _bounded(life, "deposition", 0.0)
	var sampler: Callable = life.get("sample_deposition", Callable())
	var retained := exp(-FIXED_STEP * (0.02 + decay * 0.45) * (1.05 - memory))
	var sum := 0.0
	var peak := 0.0
	for y in range(GRID):
		for x in range(GRID):
			var p := _point(x, y)
			var velocity := Vector3.ZERO
			var pressure := 0.0
			if is_instance_valid(field_component):
				if field_component.has_method("sample_field"):
					velocity = field_component.sample_field(p)
				if field_component.has_method("sample_pressure"):
					pressure = float(field_component.sample_pressure(p))
				sample_count += 1
			if not velocity.is_finite():
				velocity = Vector3.ZERO
			velocity = velocity.limit_length(4.0)
			pressure = clampf(pressure, -1.0, 1.0) if is_finite(pressure) else 0.0
			var previous := Vector2(float(x) - velocity.x * FIXED_STEP * flow * coupling * (GRID - 1) / (EXTENT.x * 2.0),
				float(y) - velocity.y * FIXED_STEP * flow * coupling * (GRID - 1) / (EXTENT.y * 2.0))
			var value := _sample_grid(previous) * retained
			var deposit := life_deposition * 0.06
			if sampler.is_valid():
				var observed := float(sampler.call(p))
				deposit = clampf(observed, 0.0, 1.0) * 0.22 if is_finite(observed) else 0.0
			value += FIXED_STEP * coupling * (maxf(pressure, 0.0) * 0.04 + deposit)
			for source in disturbances:
				var d: float = p.distance_squared_to(source.position)
				value += exp(-d * 0.95) * float(source.strength) * FIXED_STEP * 0.65
			value = clampf(value, 0.0, 1.0)
			next_history[y * GRID + x] = value
			history_image.set_pixel(x, y, Color(value, 0.0, 0.0, 1.0))
			field_image.set_pixel(x, y, Color(0.5 + velocity.x * 0.125, 0.5 + velocity.y * 0.125, pressure, 1.0))
			sum += value
			peak = maxf(peak, value)
	var swap := history
	history = next_history
	next_history = swap
	history_mean = sum / (GRID * GRID)
	history_peak = peak
	for i in range(disturbances.size() - 1, -1, -1):
		disturbances[i].strength *= exp(-FIXED_STEP * 0.8)
		disturbances[i].age += FIXED_STEP
		if float(disturbances[i].age) > 12.0:
			disturbances.remove_at(i)

func _point(x: int, y: int) -> Vector3:
	return Vector3((float(x) / (GRID - 1) * 2.0 - 1.0) * EXTENT.x,
		(float(y) / (GRID - 1) * 2.0 - 1.0) * EXTENT.y, 0.0)

func _sample_grid(p: Vector2) -> float:
	var x := clampf(p.x, 0.0, GRID - 1.0)
	var y := clampf(p.y, 0.0, GRID - 1.0)
	var x0 := int(floor(x))
	var y0 := int(floor(y))
	var x1 := mini(x0 + 1, GRID - 1)
	var y1 := mini(y0 + 1, GRID - 1)
	return lerpf(lerpf(history[y0 * GRID + x0], history[y0 * GRID + x1], x - x0),
		lerpf(history[y1 * GRID + x0], history[y1 * GRID + x1], x - x0), y - y0)

func sample_deposition(p: Vector3) -> float:
	if history.is_empty() or not p.is_finite():
		return 0.0
	return _sample_grid(Vector2((p.x / (EXTENT.x * 2.0) + 0.5) * (GRID - 1),
		(p.y / (EXTENT.y * 2.0) + 0.5) * (GRID - 1)))

func disturb(local_position: Vector3, strength: float = 1.0) -> void:
	if not local_position.is_finite() or not is_finite(strength):
		return
	if disturbances.size() >= MAX_SOURCES:
		disturbances.pop_front()
	disturbances.append({"position": Vector3(clampf(local_position.x, -EXTENT.x, EXTENT.x),
		clampf(local_position.y, -EXTENT.y, EXTENT.y), 0.0), "strength": clampf(strength, -1.0, 1.0), "age": 0.0})

func _upload_maps() -> void:
	history_texture.update(history_image)
	field_texture.update(field_image)
	texture_uploads += 2
	texture_upload_bytes += GRID * GRID * 20

func _send(material: ShaderMaterial, cache: Dictionary, key: String, value: Variant) -> void:
	if not cache.has(key) or cache[key] != value:
		material.set_shader_parameter(key, value)
		cache[key] = value
		uniform_writes += 1

func state_digest() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([history, disturbances, fixed_steps]))
	return digest.finish().hex_encode()

func metrics() -> Dictionary:
	return {"enabled": visible, "visible_in_tree": is_visible_in_tree(), "film": films.size() > 0 and films[0].visible,
		"layers": int(films.size() > 0 and films[0].visible) + int(films.size() > 1 and films[1].visible),
		"volume": volume != null and volume.visible, "tier": tier, "raymarch_steps": MARCH_STEPS[tier],
		"adaptive_sampling": bool(configuration.get("adaptive_sampling", false)),
		"volume_proxy_count": 1 if volume != null and volume.visible else 0,
		"depth_copy": volume != null and volume.visible, "screen_copy": false,
		"grid_cells": GRID * GRID, "fixed_steps": fixed_steps, "dropped_steps": dropped_steps,
		"history_mean": history_mean, "history_peak": history_peak, "disturbances": disturbances.size(),
		"geometry_builds": geometry_builds, "mesh_vertices": (COLUMNS + 1) * (ROWS + 1),
		"mesh_triangles": COLUMNS * ROWS * 2, "texture_uploads": texture_uploads,
		"texture_upload_bytes": texture_upload_bytes, "field_samples": sample_count,
		"update_usec": update_usec, "update_peak_usec": update_peak_usec, "uniform_writes": uniform_writes,
		"reverse_history": "freeze", "optics": "artistic RGB bands; analytic illumination and Snell environment direction",
		"volume_model": "bounded analytic density; opaque-depth clipping; no multi-hit transparent transport"}
