extends Node3D
## Bounded procedural weather. Geometry stays immutable between explicit quality
## or recipe changes; the GPU evaluates visible strands and the pressure surface.
## The sampled field is an artistic analytic transport model, not a fluid solver.
const FilamentShader = preload("res://phenomena/field_filaments.gdshader")
const MembraneShader = preload("res://phenomena/field_membrane.gdshader")
const RenderOrder = preload("res://phenomena/render_order.gd")
const MAX_IMPULSES := 8
const LIMIT := Vector3(9.0, 6.0, 5.0)
const KINDS := ["Vortex Lattice", "Atmospheric River", "Pressure Membrane", "Defect Loom"]
const DEFAULTS := {"flow": 0.75, "storm": 0.35, "tension": 0.55,
	"memory": 0.65, "coupling": 0.7, "density": 0.72, "decay": 0.35, "chaos": 0.25}
var kind := 0
var seed_value := 1729
var tier := 1
var elapsed := 0.0
var transport_time := 0.0
var config: Dictionary = {}
var parameters: Dictionary = DEFAULTS.duplicate()
var impulses: Array[Dictionary] = []
var lines: MeshInstance3D
var membrane: MeshInstance3D
var line_material: ShaderMaterial
var membrane_material: ShaderMaterial
var geometry_builds := 0
var uniform_writes := 0
var advance_usec := 0
var vertex_count := 0
var triangle_count := 0
var line_count := 0
var segments := 0
var surface_resolution := 0
var disturbance_count := 0
var geometry_upload_bytes := 0
var _build_key := ""
var _uniform_cache: Dictionary = {}
var _source_positions := PackedVector4Array()
var _source_ages := PackedFloat32Array()
var _sample_cache_time := NAN
var _sample_cache_seed := -1
var _sample_cache_phase := 0.0
var _vortex_centers := PackedVector3Array()
var _pressure_centers := PackedVector2Array()
var sample_cache_builds := 0

func _ready() -> void:
	_ensure_resources()

func _ensure_resources() -> void:
	if lines != null: return
	lines = MeshInstance3D.new()
	lines.name = "FieldFilaments"
	lines.custom_aabb = AABB(-LIMIT * 1.5, LIMIT * 3.0)
	line_material = ShaderMaterial.new()
	line_material.shader = FilamentShader
	line_material.render_priority = RenderOrder.FIELD_FILAMENT
	lines.material_override = line_material
	add_child(lines)
	membrane = MeshInstance3D.new()
	membrane.name = "PressureSurface"
	membrane.custom_aabb = AABB(-LIMIT * 1.5, LIMIT * 3.0)
	membrane_material = ShaderMaterial.new()
	membrane_material.shader = MembraneShader
	# Both retained meshes have the same bounds. Equal transparent sort keys can
	# swap their blend order after hiding/showing a field. Keep the translucent
	# pressure surface behind its fine additive filaments deterministically.
	membrane_material.render_priority = RenderOrder.PRESSURE
	membrane.material_override = membrane_material
	add_child(membrane)
	_source_positions.resize(MAX_IMPULSES)
	_source_ages.resize(MAX_IMPULSES)

func configure(value: Dictionary) -> void:
	_ensure_resources()
	config = value.duplicate(true)
	kind = clampi(int(config.get("kind", 0)), 0, KINDS.size() - 1)
	tier = clampi(int(config.get("tier", 1)), 0, 2)
	line_count = clampi(int(config.get("line_count", [88, 160, 280][tier])), 32, 320)
	segments = [64, 96, 128][tier]
	surface_resolution = [40, 64, 88][tier]
	var key := "%d:%d:%d" % [line_count, segments, surface_resolution]
	if key != _build_key:
		_build_geometry()
		_build_key = key
	membrane.visible = kind == 2
	parameters = DEFAULTS.duplicate()
	for name in DEFAULTS:
		parameters[name] = _bounded(name, config.get(name, DEFAULTS[name]))
	_send("kind", kind)
	_send("strand_count", float(line_count))
	_send("line_width", clampf(float(config.get("line_width", 0.55)), 0.15, 1.8))
	_send("opacity", clampf(float(config.get("opacity", 0.76)), 0.0, 1.0))
	var tint: Variant = config.get("palette", Color(0.28, 0.82, 0.91))
	if tint is Array and tint.size() >= 3:
		tint = Color(float(tint[0]), float(tint[1]), float(tint[2]))
	if not tint is Color: tint = Color(0.28, 0.82, 0.91)
	_send("field_tint", tint)
	reset(int(config.get("seed", 1729)))

func _build_geometry() -> void:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for row in range(line_count):
		var offset := vertices.size()
		for j in range(segments + 1):
			for side in range(2):
				vertices.append(Vector3(float(j) / segments, (float(row) + 0.5) / line_count, float(side)))
				uv.append(Vector2(float(j) / segments, float(side)))
			if j < segments:
				var k := offset + j * 2
				indices.append_array(PackedInt32Array([k, k+1, k+2, k+1, k+3, k+2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	lines.mesh = mesh
	vertex_count = vertices.size()
	triangle_count = int(indices.size() / 3)
	geometry_upload_bytes += vertices.size() * 20 + indices.size() * 4
	vertices = PackedVector3Array()
	uv = PackedVector2Array()
	indices = PackedInt32Array()
	for y in range(surface_resolution + 1):
		for x in range(surface_resolution + 1):
			var point := Vector2(float(x) / surface_resolution, float(y) / surface_resolution)
			vertices.append(Vector3(point.x, point.y, 0.0))
			uv.append(point)
			if x < surface_resolution and y < surface_resolution:
				var k := y * (surface_resolution + 1) + x
				indices.append_array(PackedInt32Array([k, k+1, k+surface_resolution+1, k+1, k+surface_resolution+2, k+surface_resolution+1]))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	membrane.mesh = mesh
	vertex_count += vertices.size()
	triangle_count += int(indices.size() / 3)
	geometry_upload_bytes += vertices.size() * 20 + indices.size() * 4
	geometry_builds += 1

func set_tier(value: int) -> void:
	# Presentation changes must not reset weather, transport or disturbance memory.
	_ensure_resources()
	tier = clampi(value, 0, 2)
	config.tier = tier
	line_count = clampi(int(config.get("line_count", [88, 160, 280][tier])), 32, 320)
	segments = [64, 96, 128][tier]
	surface_resolution = [40, 64, 88][tier]
	var key := "%d:%d:%d" % [line_count, segments, surface_resolution]
	if key != _build_key:
		_build_geometry()
		_build_key = key
	_send("strand_count", float(line_count))

func _bounded(name: String, value: Variant) -> float:
	if not (value is float or value is int) or not is_finite(float(value)):
		return float(DEFAULTS.get(name, 0.0))
	return clampf(float(value), 0.0, 2.0 if name == "flow" else 1.0)

func advance(delta: float, values: Dictionary = {}) -> void:
	var begin := Time.get_ticks_usec()
	for name in DEFAULTS:
		if values.has(name): parameters[name] = _bounded(name, values[name])
	# The host owns its clock. Negative/reverse deltas freeze memory honestly.
	if is_finite(delta) and delta > 0.0:
		var dt := minf(delta, 0.25)
		elapsed += dt
		transport_time += dt * (0.2 + float(parameters.flow) * 1.6)
		for impulse in impulses:
			impulse.age += dt
			impulse.amplitude *= exp(-dt * _decay_rate())
		while not impulses.is_empty() and absf(float(impulses[0].amplitude)) < 0.002:
			impulses.pop_front()
	_send("field_time", elapsed)
	_send("transport_time", transport_time)
	for name in DEFAULTS: _send(name, parameters[name])
	_sync_impulses()
	advance_usec = Time.get_ticks_usec() - begin

func reset(seed: int = -1) -> void:
	if seed >= 0: seed_value = clampi(seed, 0, 2147483647)
	elapsed = 0.0
	transport_time = 0.0
	impulses.clear()
	disturbance_count = 0
	_send("seed_phase", fposmod(float(seed_value) * 0.61803398875, TAU))
	advance(0.0)

func disturb(local_position: Vector3, strength: float = 1.0) -> void:
	if not local_position.is_finite() or not is_finite(strength): return
	var p := local_position.clamp(-LIMIT, LIMIT)
	if impulses.size() >= MAX_IMPULSES: impulses.pop_front()
	impulses.append({"position": p, "amplitude": clampf(strength, -2.0, 2.0), "age": 0.0})
	disturbance_count += 1
	_sync_impulses()

func _decay_rate() -> float:
	return 0.045 + (1.0 - float(parameters.memory)) * 0.65 + float(parameters.decay) * 0.25

func _sync_impulses() -> void:
	for i in range(MAX_IMPULSES):
		if i < impulses.size():
			var source: Dictionary = impulses[i]
			var p: Vector3 = source.position
			_source_positions[i] = Vector4(p.x, p.y, p.z, float(source.amplitude))
			_source_ages[i] = float(source.age)
		else:
			_source_positions[i] = Vector4.ZERO
			_source_ages[i] = 0.0
	_send("source_count", impulses.size())
	_send("sources", _source_positions.duplicate())
	_send("source_ages", _source_ages.duplicate())

func _send(name: String, value: Variant) -> void:
	if _uniform_cache.has(name) and _uniform_cache[name] == value: return
	_uniform_cache[name] = value
	if line_material != null: line_material.set_shader_parameter(name, value)
	if membrane_material != null: membrane_material.set_shader_parameter(name, value)
	uniform_writes += 2

func _seed_phase() -> float:
	return fposmod(float(seed_value) * 0.61803398875, TAU)

func _refresh_sample_cache() -> void:
	# Every point in a coupling sweep observes the same authored clock and seed.
	# Keep their trigonometric geometry once, without quantizing time or changing
	# any sample equation. Checking both public values also keeps direct callers
	# correct when they restore a checkpoint before the next advance().
	if _sample_cache_time == elapsed and _sample_cache_seed == seed_value:
		return
	_sample_cache_time = elapsed
	_sample_cache_seed = seed_value
	_sample_cache_phase = _seed_phase()
	if _vortex_centers.size() != 4:
		_vortex_centers.resize(4)
		_pressure_centers.resize(3)
	var separation := 2.15 + 1.05 * sin(elapsed * 0.19 + _sample_cache_phase)
	for i in range(4):
		var angle := float(i) * PI * 0.5 + elapsed * 0.13 + _sample_cache_phase * 0.12
		_vortex_centers[i] = Vector3(cos(angle) * separation, sin(angle) * separation * 0.69,
			0.65 * sin(angle * 2.0 + elapsed * 0.11))
	for i in range(3):
		var angle := float(i) * TAU / 3.0 + elapsed * (0.13 + float(i) * 0.025) + _sample_cache_phase
		_pressure_centers[i] = Vector2(cos(angle) * 3.3, sin(angle) * 2.1)
	sample_cache_builds += 1

func vortex_center(index: int) -> Vector3:
	_refresh_sample_cache()
	if index >= 0 and index < 4:
		return _vortex_centers[index]
	var angle := float(index) * PI * 0.5 + elapsed * 0.13 + _seed_phase() * 0.12
	var separation := 2.15 + 1.05 * sin(elapsed * 0.19 + _seed_phase())
	return Vector3(cos(angle) * separation, sin(angle) * separation * 0.69,
		0.65 * sin(angle * 2.0 + elapsed * 0.11))

func sample_field(point: Vector3) -> Vector3:
	if not point.is_finite(): return Vector3.ZERO
	_refresh_sample_cache()
	var p := point.clamp(-LIMIT * 2.0, LIMIT * 2.0)
	var result := Vector3.ZERO
	var strength := 0.25 + float(parameters.flow) * 0.95
	var phase := _sample_cache_phase
	if kind == 0:
		for i in range(4):
			var q := p - _vortex_centers[i]
			var polarity := 1.0 if i % 2 == 0 else -1.0
			var core := 0.38 + q.length_squared() * 0.24
			result += Vector3(-q.y, q.x, 0.18 * sin(q.z + elapsed * 0.3)) * polarity / core
		result += -p * 0.035
	elif kind == 1:
		var front := 1.1 * sin(p.x * 0.38 - elapsed * 0.23 + phase)
		result = Vector3(1.15 + 0.25 * sin(p.y * 1.4),
			0.42 * cos(p.x * 0.38 - elapsed * 0.23 + phase) - (p.y - front) * 0.19,
			0.32 * cos(p.x * 0.55 + elapsed * 0.15) - p.z * 0.13)
	elif kind == 2:
		var gradient := Vector2(_base_pressure(p + Vector3(0.04,0,0)) - _base_pressure(p - Vector3(0.04,0,0)),
			_base_pressure(p + Vector3(0,0.04,0)) - _base_pressure(p - Vector3(0,0.04,0))) / 0.08
		result = Vector3(-gradient.y, gradient.x, (sample_pressure(p) - p.z) * 0.3)
	else:
		var chaos := float(parameters.chaos)
		var defect := Vector2((1.2+chaos*1.6) * sin(elapsed*(0.1+chaos*0.12)+phase),
			(0.7+chaos*0.8) * cos(elapsed*(0.08+chaos*0.08)))
		var a := Vector2(p.x,p.y) - defect
		var b := Vector2(p.x,p.y) + defect
		var turn := Vector2(-a.y,a.x) / (0.4+a.length_squared()) - Vector2(-b.y,b.x) / (0.4+b.length_squared())
		result = Vector3(turn.x, turn.y, (0.25+chaos*0.4) * sin(p.x*(0.65+chaos*0.8)+p.y*(0.15+chaos*0.35)-elapsed*0.4))
	for impulse in impulses:
		var q: Vector3 = p - Vector3(impulse.position)
		var falloff := exp(-q.length_squared() * 0.18) * float(impulse.amplitude)
		result += Vector3(-q.y, q.x, sin(q.length() * 2.0 - float(impulse.age) * 2.6)) * falloff * 0.35
	result *= strength
	return result.limit_length(4.0)

func _base_pressure(point: Vector3) -> float:
	_refresh_sample_cache()
	var pressure := 0.0
	for i in range(3):
		var radius := Vector2(point.x,point.y).distance_to(_pressure_centers[i])
		pressure += cos(radius * (1.15 + float(parameters.tension) * 1.8) - elapsed * 0.62 + float(i)) * exp(-radius * 0.2) * 0.43
	return pressure * (0.35 + float(parameters.storm) * 1.4)

func sample_pressure(point: Vector3) -> float:
	if not point.is_finite(): return 0.0
	var p := point.clamp(-LIMIT * 2.0, LIMIT * 2.0)
	var pressure := _base_pressure(p)
	for impulse in impulses:
		var radius := Vector2(p.x,p.y).distance_to(Vector2(impulse.position.x,impulse.position.y))
		var wave_radius := float(impulse.age) * 0.95
		var envelope := exp(-pow((radius - wave_radius) * 0.85, 2.0))
		pressure += float(impulse.amplitude) * envelope * cos(radius * 2.6 - float(impulse.age) * 2.6)
	return clampf(pressure, -3.0, 3.0)

func state_digest() -> String:
	var records: Array = []
	for impulse in impulses:
		var p: Vector3 = impulse.position
		records.append([p.x, p.y, p.z, impulse.amplitude, impulse.age])
	return JSON.stringify({"kind":kind,"seed":seed_value,"time":elapsed,"transport":transport_time,
		"parameters":parameters,"impulses":records}).sha256_text()

func coupling_state() -> Dictionary:
	return {"kind":kind,"time":elapsed,"pressure":sample_pressure(Vector3.ZERO),
		"velocity":sample_field(Vector3.ZERO),"disturbances":impulses.size()}

func metrics() -> Dictionary:
	return {"kind":kind,"name":KINDS[kind],"tier":tier,"visible":visible,
		"geometry_builds":geometry_builds,"vertices":vertex_count,"triangles":triangle_count,
		"line_count":line_count,"segments":segments,"draw_calls_estimate":1 + int(kind == 2),
		"geometry_upload_bytes_estimate":geometry_upload_bytes,"uniform_writes":uniform_writes,
		"advance_cpu_usec":advance_usec,"elapsed":elapsed,"transport_time":transport_time,
		"sample_cache_builds":sample_cache_builds,"sample_cache_centers":7,
		"disturbances":impulses.size(),"disturbances_total":disturbance_count,
		"screen_copy":false,"depth_copy":false,"persistent_meshes":2,"materials":2,
		"state_digest":state_digest(),"model":"bounded artistic analytic weather; not numerical fluid transport"}
