extends Node3D
## Synthetic landscape built from the protected ECOSYSTEM-001 numerical world.
## This adapter owns its world, wind transport and deposition history. It never
## changes the protected solver, source specimen, or another workspace's state.
## Fixed numerical work: 30 Hz; fields/instances: 10 Hz; wind transport: 5 Hz.
const World = preload("res://ecology/world.gd")
const CachedWorld = preload("res://phenomena/cached_world.gd")
const FiberShader = preload("res://phenomena/living_fiber.gdshader")
const FilmShader = preload("res://phenomena/living_membrane.gdshader")
const Bridge = preload("res://rendering/optical/material_bridge.gd")
const RenderOrder = preload("res://phenomena/render_order.gd")
const MODES := ["dendritic_tide", "glass_mycelium", "signal_prairie", "colony_front"]
const N := 32
const DT := 1.0 / 30.0
const MAX_SEGMENTS := 4096
const MAX_OPERATIONS := 64
const MAX_PROPAGULES := 128
const PUBLISH_STATE := 1
const PUBLISH_GEOMETRY := 2
const PUBLISH_MATERIALS := 4
const PROPAGULE_INTERVAL := 30
const PROPAGULE_DORMANCY := 180
const PROPAGULE_LIFETIME := 7200
const SCHEMA := "xenovection.living-landscape.v1"
const Profiles = preload("res://phenomena/world_profiles.gd")
const Flux = preload("res://phenomena/conservative_flux.gd")

var world = CachedWorld.new()
var _flux = Flux.new()
# Only new living-world recipes use this ledger; the historical path stays unchanged.
var world_ledger: Dictionary = {}
var _profile: Dictionary = {}
var config: Dictionary = {}
var parameters: Dictionary = {}
## Dormant lineage records are numerical history, never authored planting slots.
var propagules: Array[Dictionary] = []
var propagules_created := 0
var propagules_germinated := 0
var propagules_lost := 0
var deposit := PackedFloat32Array()
var scars := PackedFloat32Array()
var authored_operations: Array = []
var accumulator := 0.0
var elapsed := 0.0
var dropped_steps := 0
var transport_steps := 0
var disturbance_count := 0
var geometry_builds := 0
var instance_uploads := 0
var transform_writes := 0
var custom_writes := 0
var texture_uploads := 0
var upload_bytes := 0
var last_step_usec := 0
var last_upload_usec := 0
var peak_step_usec := 0
var segment_count := 0
var stem_count := 0
var canopy_count := 0
var _numerical_ticks := 0
var _tier := 1
## Session-local presentation only: material/resource/signal/deposit/scar.
var habitat_view := 0
## Presentation can be suspended while the hidden numerical world keeps going.
## Ordinary visible callers retain the original 10 Hz publication cadence.
var presentation_enabled := true
var _pending_publication := 0
var deferred_publications := 0
var publication_flushes := 0
var _extent := Vector2(14.0, 8.0)
var _height := 1.4
var _observation := {"growth": 0.0, "excitation": 0.0, "deposition": 0.0, "resource": 0.0}
var _strands: MultiMeshInstance3D
var _stems: MultiMeshInstance3D
var _canopies: MultiMeshInstance3D
var _terrain: MeshInstance3D
var _fiber_material: ShaderMaterial
var _film_material: ShaderMaterial
var _canopy_material: ShaderMaterial
var _state_texture: ImageTexture
var _state_image: Image
var _fiber_cache: Dictionary = {}
var _film_cache: Dictionary = {}
var _canopy_cache: Dictionary = {}
var _instance_transforms: Array = [[], [], []]
var _instance_colours: Array = [[], [], []]


static func default_config(mode: String = "dendritic_tide", seed_value: int = 4291) -> Dictionary:
	return {"mode": mode, "seed": seed_value, "extent": [14.0, 8.0], "height": 1.4,
		"film": 0.52 if mode == "glass_mycelium" else 0.18,
		"warmup_ticks": 180 if mode != "signal_prairie" else 0,
		"tier": 1, "enabled": true, "recovery": false, "habitat_feedback": false, "material_style": 0}


func configure(candidate: Dictionary) -> bool:
	var mode := str(candidate.get("mode", "dendritic_tide"))
	if mode not in MODES:
		return false
	var next := default_config(mode, 4291)
	next.merge(candidate, true)
	var profile_name = next.get("world_profile", "")
	if not profile_name is String or (not profile_name.is_empty() and not Profiles.DATA.has(profile_name)):
		return false
	for flag in ["recovery", "habitat_feedback"]:
		if not next.get(flag) is bool:
			return false
	for key in ["seed", "height", "film", "warmup_ticks", "tier", "material_style"]:
		if not World.numeric(next.get(key)):
			return false
	if not next.extent is Array or next.extent.size() != 2:
		return false
	for value in next.extent:
		if not World.numeric(value):
			return false
	next.seed = clampi(int(next.seed), 0, 2147483647)
	next.height = clampf(float(next.height), 0.2, 2.5)
	next.film = clampf(float(next.film), 0.0, 0.85)
	next.warmup_ticks = clampi(int(next.warmup_ticks), 0, 600)
	next.tier = clampi(int(next.tier), 0, 2)
	next.material_style = clampi(int(next.material_style), 0, 3 if not profile_name.is_empty() else 2)
	next.extent = [clampf(float(next.extent[0]), 6.0, 20.0), clampf(float(next.extent[1]), 4.0, 14.0)]
	config = next
	habitat_view = 0
	_profile = Profiles.DATA.get(profile_name, {}).duplicate(true)
	_extent = Vector2(float(config.extent[0]), float(config.extent[1]))
	_height = float(config.height)
	_tier = int(config.tier)
	authored_operations.clear()
	_ensure_resources()
	reset(int(config.seed))
	visible = bool(config.get("enabled", true))
	return true


func reset(seed_value: int = -1) -> void:
	if config.is_empty():
		config = default_config()
	if seed_value >= 0:
		config.seed = clampi(seed_value, 0, 2147483647)
	_ensure_resources()
	var preset: int = [0, 3, 4, 5][MODES.find(str(config.mode))]
	var initial: Dictionary = World.initial_config(preset, int(config.seed))
	initial.params.growth = 1.4
	initial.params.resource = 1.25
	initial.params.excitation = 1.65 if preset == 4 else 1.0
	initial.sources = [[0.18, 0.38, 0.9], [0.79, 0.61, 1.0], [0.49, 0.25, 0.65], [0.53, 0.78, -0.40]]
	if preset == 0:
		for y in range(3):
			for x in range(5):
				initial.plants.append([0.12 + x * 0.18, 0.18 + y * 0.29, 0])
	if preset == 5:
		initial.params.mutation = 0.09
		initial.params.resource = 1.0
		initial.sources = [[0.20, 0.48, 0.25], [0.78, 0.24, 1.0], [0.79, 0.76, 1.0], [0.28, 0.54, -0.45]]
	if not _profile.is_empty():
		initial.sources = _profile.sources.duplicate(true)
		# Unlike the historical nonreproductive modes, every new profile permits
		# actual reproduction and death. No population-floor intervention.
		initial.reproduce = true
	world.reset(initial)
	world_ledger = {"flux_steps": 0, "resource_moved": 0.0, "signal_moved": 0.0,
		"resource_error_abs": 0.0, "signal_error_abs": 0.0, "max_resource_error": 0.0,
		"max_signal_error": 0.0, "deposit_decay": 0.0, "recycle_potential": 0.0,
		"recycle_accepted": 0.0, "recycle_rejected": 0.0,
		"recycle_roundoff": 0.0, "recycle_roundoff_abs": 0.0, "season": 0.0}
	propagules.clear()
	propagules_created = 0
	propagules_germinated = 0
	propagules_lost = 0
	_layout_landscape()
	deposit.resize(N * N)
	deposit.fill(0.0)
	scars.resize(N * N)
	scars.fill(0.0)
	accumulator = 0.0
	elapsed = 0.0
	_numerical_ticks = 0
	dropped_steps = 0
	transport_steps = 0
	disturbance_count = 0
	peak_step_usec = 0
	parameters = {"growth": 0.65, "density": 0.55, "memory": 0.72, "decay": 0.25,
		"coupling": 0.65, "flow": 0.7, "storm": 0.3, "temperature": 0.45, "tension": 0.45}
	for i in range(int(config.warmup_ticks)):
		_step(null)
	# Recall reconstructs authored initial conditions, not runtime history.
	for operation in authored_operations:
		_apply_operation(operation)
	_update_observation()
	_request_publication(PUBLISH_STATE | PUBLISH_GEOMETRY)
	_apply_materials()


func advance(delta: float, values: Dictionary = {}, field_component = null) -> void:
	if config.is_empty() or not visible or not is_finite(delta) or delta <= 0.0:
		return
	for key in ["growth", "density", "memory", "decay", "coupling", "storm", "temperature", "tension"]:
		var value = values.get(key, parameters.get(key, 0.5))
		if World.numeric(value):
			parameters[key] = clampf(float(value), 0.0, 1.0)
	if World.numeric(values.get("flow", parameters.flow)):
		parameters.flow = clampf(float(values.get("flow", parameters.flow)), 0.0, 2.0)
	if values.has("tier") and World.numeric(values.tier):
		_tier = clampi(int(values.tier), 0, 2)
	var accepted := minf(delta, 0.25)
	if delta > accepted:
		dropped_steps += int((delta - accepted) / DT)
	accumulator += accepted
	var steps := 0
	while accumulator + 0.00000001 >= DT and steps < 8:
		_step(field_component)
		accumulator -= DT
		steps += 1
		if _numerical_ticks % 3 == 0:
			_request_publication(PUBLISH_STATE | PUBLISH_GEOMETRY)
	if accumulator >= DT:
		dropped_steps += int(accumulator / DT)
		accumulator = fmod(accumulator, DT)
	if steps > 0:
		if not presentation_enabled:
			# A reveal between scheduled publications still presents the latest
			# actual state, including the one or two intervening numerical ticks.
			_pending_publication |= PUBLISH_STATE | PUBLISH_GEOMETRY
		_apply_materials()


func _step(field_component) -> void:
	var start := Time.get_ticks_usec()
	# A slow resource season gives bounded growth a genuine retreat/recovery
	# phase. Deposited structure survives the population's shorter energy cycle.
	var season := 0.5 + 0.5 * sin(elapsed * 0.15 + 0.75)
	var supply := 0.10 + season * 0.90
	if not _profile.is_empty():
		season = 0.5 + 0.5 * sin(elapsed * float(_profile.rate) + float(_profile.phase))
		supply = lerpf(float(_profile.floor), 1.0, season)
		world_ledger.season = season
	world.apply_effective({"eco.growth": float(parameters.growth) * 2.0,
		"eco.interaction": 0.6 + float(parameters.coupling) * 1.3,
		"eco.resource": (0.35 + float(parameters.density) * 1.4) * supply,
		"eco.alignment": 0.25 + float(parameters.coupling) * 1.5,
		"eco.excitation": 0.5 + float(parameters.storm) * 1.5,
		"eco.mutation": 0.02 + float(parameters.temperature) * 0.13})
	if field_component != null and float(parameters.coupling) > 0.0:
		for o in world.organisms:
			if int(o.kind) != 1:
				continue
			var wind: Vector3 = field_component.sample_field(domain_point(o.p))
			if wind.is_finite():
				var drift := Vector2(wind.x / _extent.x, -wind.y / _extent.y)
				o.v = (o.v + drift.limit_length(0.4) * DT * float(parameters.flow) * float(parameters.coupling) * 0.7).limit_length(0.15)
	world.step()
	_numerical_ticks += 1
	elapsed += DT
	if bool(config.get("recovery", false)) and _numerical_ticks % PROPAGULE_INTERVAL == 0:
		_evolve_recovery(season)
	if _numerical_ticks % 6 == 0 and field_component != null and float(parameters.coupling) > 0.0:
		_transport_fields(field_component)
	if _numerical_ticks % 3 == 0:
		_evolve_deposition()
		_update_observation()
	last_step_usec = Time.get_ticks_usec() - start
	peak_step_usec = maxi(peak_step_usec, last_step_usec)


## One deterministic sweep per simulated second. Healthy organisms invest
## energy in a local, finite-lived propagule. Germination consumes local
## resources and a propagule, requires a favourable season and vacant cell,
## and inherits lineage through the unchanged donor numerical spawn path.
## There is deliberately no population-floor trigger or external injection.
func _evolve_recovery(season: float) -> void:
	var occupied := {}
	for organism in world.organisms:
		var c: Vector2i = world.cell(organism.p)
		occupied[c.y * N + c.x] = true
	var retained: Array[Dictionary] = []
	var germinated := 0
	for seed_record in propagules:
		var cell_index: int = int(seed_record.cell)
		var age: int = _numerical_ticks - int(seed_record.born)
		if age >= PROPAGULE_LIFETIME or scars[cell_index] > 0.65:
			propagules_lost += 1
			continue
		var suitable: bool = age >= PROPAGULE_DORMANCY and season >= 0.60 and scars[cell_index] < 0.25
		suitable = suitable and float(parameters.growth) > 0.15 and world.resource[cell_index] >= 0.62
		if suitable and germinated < 4 and not occupied.has(cell_index):
			var location: Vector2 = seed_record.p
			if world._spawn(int(seed_record.kind), location, seed_record.parent):
				world.resource[cell_index] -= 0.18
				occupied[cell_index] = true
				propagules_germinated += 1
				germinated += 1
				continue
		retained.append(seed_record)
	propagules = retained

	# At most one stored propagule per cell; deterministic donor order.
	var bank_cells := {}
	for seed_record in propagules:
		bank_cells[int(seed_record.cell)] = true
	var created := 0
	for organism in world.organisms:
		if propagules.size() >= MAX_PROPAGULES or created >= 8:
			break
		if int(organism.age) < 90 or float(organism.energy) < 0.60:
			continue
		var c: Vector2i = world.cell(organism.p)
		var cell_index: int = c.y * N + c.x
		if bank_cells.has(cell_index) or scars[cell_index] > 0.25 or world.resource[cell_index] < 0.35:
			continue
		organism.energy = float(organism.energy) - 0.08
		propagules.append({"cell": cell_index, "p": organism.p, "kind": int(organism.kind),
			"born": _numerical_ticks, "parent": {"id": int(organism.id), "lineage": int(organism.lineage),
				"generation": int(organism.generation), "allele": float(organism.allele)}})
		bank_cells[cell_index] = true
		propagules_created += 1
		created += 1


func _layout_landscape() -> void:
	# Authored initial positions on the unchanged donor world, not render-only
	# displacement. Branch tips/trails start at these exact numerical positions.
	for i in range(world.organisms.size()):
		var organism: Dictionary = world.organisms[i]
		var p: Vector2 = organism.p
		if config.mode == "dendritic_tide":
			var along := float(i) / maxf(1.0, float(world.organisms.size() - 1))
			p = Vector2(0.11 + along * 0.78, 0.5 + sin(along * TAU) * 0.21 + sin(along * TAU * 3.0) * 0.035)
		elif config.mode == "glass_mycelium":
			var along := fposmod(float(i) * 0.6180339, 1.0)
			p = Vector2(0.14 + along * 0.72, 0.5 + sin(along * 5.5 + (i % 3) * 0.48) * 0.27)
		elif config.mode == "colony_front":
			p = Vector2(0.12 + float(i % 6) * 0.072, 0.16 + float(i / 6) * 0.127)
		elif config.mode == "signal_prairie":
			p.y += sin(p.x * 9.0) * 0.016
		organism.p = p
		organism.prev_p = p
		organism.tips = PackedVector2Array([p])
		organism.trail = PackedVector2Array([p])


func set_tier(tier: int) -> void:
	var next := clampi(tier, 0, 2)
	if next == _tier:
		return
	_tier = next
	if not config.is_empty():
		config.tier = next
	if _strands != null and not config.is_empty():
		_request_publication(PUBLISH_GEOMETRY)
		_apply_materials()


func set_presentation_enabled(value: bool) -> void:
	if presentation_enabled == value:
		return
	presentation_enabled = value
	if value:
		_flush_publication()


func _request_publication(parts: int) -> void:
	_pending_publication |= parts
	if not presentation_enabled:
		deferred_publications += 1
		return
	_flush_publication()


func _flush_publication() -> void:
	if not presentation_enabled or _pending_publication == 0 or config.is_empty():
		return
	var pending := _pending_publication
	_pending_publication = 0
	if pending & PUBLISH_STATE:
		_upload_state()
	if pending & PUBLISH_GEOMETRY:
		_upload_geometry()
	if pending & PUBLISH_MATERIALS:
		_apply_materials()
	publication_flushes += 1


func set_habitat_view(index: int) -> void:
	var next := clampi(index, 0, 4)
	if habitat_view == next:
		return
	habitat_view = next
	if _film_material != null:
		# The existing terrain pass reads its existing RGBA simulation texture.
		# Canopies retain their material; no numerical/geometry/texture mutation.
		Bridge.set_uniform(_film_material, "habitat_view", habitat_view, _film_cache)


func _transport_fields(field_component) -> void:
	# 64 analytical field samples and 1024 bilinear backtraces every six ticks.
	# Resource/signals move; existing structural deposition remains attached.
	var winds := PackedVector2Array()
	winds.resize(64)
	for y in range(8):
		for x in range(8):
			var p := Vector2((x + 0.5) / 8.0, (y + 0.5) / 8.0)
			var wind: Vector3 = field_component.sample_field(domain_point(p))
			if not wind.is_finite():
				wind = Vector3.ZERO
			winds[y * 8 + x] = Vector2(wind.x / _extent.x, -wind.y / _extent.y).limit_length(0.3)
	if not _profile.is_empty():
		var coupling := float(parameters.coupling) * float(parameters.flow) * 0.12 * N
		var result: Dictionary = _flux.transport_cached(world.resource, world.signal_field, deposit, winds, N, coupling, bool(config.get("habitat_feedback", false)))
		world_ledger.flux_steps += 1
		for key in ["resource_moved", "signal_moved", "resource_error_abs", "signal_error_abs"]:
			world_ledger[key] = float(world_ledger[key]) + float(result[key])
		world_ledger.max_resource_error = maxf(float(world_ledger.max_resource_error), float(result.resource_error_abs))
		world_ledger.max_signal_error = maxf(float(world_ledger.max_signal_error), float(result.signal_error_abs))
		transport_steps += 1
		return
	var r: PackedFloat32Array = world.resource.duplicate()
	var s: PackedFloat32Array = world.signal_field.duplicate()
	var scale_value := float(parameters.coupling) * float(parameters.flow) * 0.12
	for y in range(N):
		for x in range(N):
			var p := Vector2((x + 0.5) / N, (y + 0.5) / N)
			var wind := winds[(y / 4) * 8 + x / 4]
			var index := y * N + x
			# Deposited structure reduces local advective mobility, not the prescribed wind itself.
			# Legacy and zero-coupling controls retain the donor transport path.
			var mobility := 1.0
			if bool(config.get("habitat_feedback", false)):
				mobility -= 0.75 * deposit[index]
			var back := (p - wind * scale_value * mobility).clamp(Vector2.ZERO, Vector2.ONE)
			world.resource[index] = _sample(r, back)
			world.signal_field[index] = _sample(s, back)
	transport_steps += 1


func _evolve_deposition() -> void:
	var retention := 1.0 - (0.001 + (1.0 - float(parameters.memory)) * 0.035 + float(parameters.decay) * 0.009)
	var healing := 1.0 - (0.001 + float(parameters.growth) * 0.012)
	if _profile.is_empty():
		for i in range(N * N):
			deposit[i] *= retention
			scars[i] *= healing
	else:
		# Deposit is an artistic structural-memory scalar, not conserved biomass.
		# Accepted means the actual Float32 inventory increment. Saturation and
		# signed writeback roundoff are distinct; clamping the increment to the
		# ideal amount would silently hide positive rounding-created resource.
		var decay_total: float = world_ledger.deposit_decay
		var potential_total: float = world_ledger.recycle_potential
		var accepted_total: float = world_ledger.recycle_accepted
		var rejected_total: float = world_ledger.recycle_rejected
		var roundoff_total: float = world_ledger.recycle_roundoff
		var roundoff_abs: float = world_ledger.recycle_roundoff_abs
		var recycle_yield: float = _profile.recycle
		for i in range(N * N):
			var old: float = deposit[i]
			deposit[i] *= retention
			scars[i] *= healing
			var loss: float = maxf(0.0, old - deposit[i])
			var potential: float = loss * recycle_yield
			var before: float = world.resource[i]
			world.resource[i] = minf(1.0, before + potential)
			var accepted := float(world.resource[i]) - before
			var ideal := minf(potential, 1.0 - before)
			var roundoff := accepted - ideal
			# Continue the original cell order from the cumulative values while
			# avoiding thousands of Dictionary writes in a single 10 Hz sweep.
			decay_total += loss
			potential_total += potential
			accepted_total += accepted
			rejected_total += potential - ideal
			roundoff_total += roundoff
			roundoff_abs += absf(roundoff)
		world_ledger.deposit_decay = decay_total
		world_ledger.recycle_potential = potential_total
		world_ledger.recycle_accepted = accepted_total
		world_ledger.recycle_rejected = rejected_total
		world_ledger.recycle_roundoff = roundoff_total
		world_ledger.recycle_roundoff_abs = roundoff_abs
	for o in world.organisms:
		var amount := (0.006 + float(o.energy) * 0.025) * (0.3 + float(parameters.growth))
		if int(o.kind) == 3:
			amount *= 0.1 + float(o.excited) * 2.0
		_deposit_at(o.p, amount)
		if int(o.kind) == 0:
			for tip in o.tips:
				_deposit_at(tip, amount * 0.75)


func _deposit_at(p: Vector2, amount: float) -> void:
	var c: Vector2i = world.cell(p)
	for y in range(maxi(0, c.y - 1), mini(N, c.y + 2)):
		for x in range(maxi(0, c.x - 1), mini(N, c.x + 2)):
			var index := y * N + x
			var weight := 1.0 if x == c.x and y == c.y else 0.28
			deposit[index] = clampf(deposit[index] + amount * weight * (1.0 - scars[index]), 0.0, 1.0)


func _update_observation() -> void:
	var state: Dictionary = world.metrics()
	var total := 0.0
	for value in deposit:
		total += value
	_observation = {"growth": clampf(float(state.segments) / 1600.0 + float(state.energy_mean) * 0.2, 0.0, 1.0),
		"excitation": float(state.excited_count) / maxf(1.0, float(state.population)),
		"deposition": total / float(N * N), "resource": float(state.resource_mean)}


func coupling_observation(include_sampler: bool = false) -> Dictionary:
	var result := _observation.duplicate()
	if include_sampler:
		result.sample_deposition = Callable(self, "sample_deposition")
	return result


func sample_deposition(p: Vector3) -> float:
	return _sample(deposit, domain_uv(p)) if deposit.size() == N * N else 0.0


func sample_scar(p: Vector3) -> float:
	return _sample(scars, domain_uv(p)) if scars.size() == N * N else 0.0


func domain_uv(p: Vector3) -> Vector2:
	return Vector2(p.x / _extent.x + 0.5, 0.5 - p.y / _extent.y).clamp(Vector2.ZERO, Vector2.ONE)


func domain_point(p: Vector2, z: float = 0.0) -> Vector3:
	return Vector3((p.x - 0.5) * _extent.x, (0.5 - p.y) * _extent.y, z)


func _sample(field: PackedFloat32Array, p: Vector2) -> float:
	var xy := (p * N - Vector2.ONE * 0.5).clamp(Vector2.ZERO, Vector2.ONE * (N - 1))
	var x := int(xy.x)
	var y := int(xy.y)
	var x1 := mini(N - 1, x + 1)
	var y1 := mini(N - 1, y + 1)
	return lerpf(lerpf(field[y * N + x], field[y * N + x1], xy.x - x),
		lerpf(field[y1 * N + x], field[y1 * N + x1], xy.x - x), xy.y - y)


func disturb(p: Vector3, strength: float = 1.0) -> bool:
	return _record_operation("disturb", p, strength)


func plant(p: Vector3, family: int = -1) -> bool:
	var selected := family
	if selected < 0:
		selected = 3 if str(config.get("mode", "")) == "signal_prairie" else 0
	return _record_operation("plant", p, clampi(selected, 0, 3))


func inject_resource(p: Vector3, strength: float = 1.0) -> bool:
	return _record_operation("resource", p, strength)


func erase(p: Vector3, strength: float = 1.0) -> bool:
	return _record_operation("erase", p, strength)


func _record_operation(kind: String, p: Vector3, amount: float) -> bool:
	return _apply_intervention(kind, p, amount, true)


func apply_hosted_operation(kind: String, p: Vector3, amount: float = 1.0, family: int = -1) -> bool:
	# The shared runtime owns complete bounded strokes and replays each sample.
	# Do not duplicate that history in this component's standalone operation log.
	if kind == "plant":
		amount = float(family if family >= 0 else (3 if str(config.get("mode", "")) == "signal_prairie" else 0))
	return _apply_intervention(kind, p, amount, false)


func _apply_intervention(kind: String, p: Vector3, amount: float, record: bool) -> bool:
	if kind not in ["plant", "resource", "disturb", "erase"] or config.is_empty() or not p.is_finite() or not is_finite(amount):
		return false
	if record and authored_operations.size() >= MAX_OPERATIONS:
		return false
	var uv := domain_uv(p)
	var bounded := float(clampi(int(amount), 0, 3)) if kind == "plant" else clampf(amount, -1.0, 1.0)
	var operation := {"kind": kind, "point": [uv.x, uv.y], "amount": bounded}
	if not _apply_operation(operation):
		return false
	if record:
		authored_operations.append(operation)
	_update_observation()
	_request_publication(PUBLISH_STATE | PUBLISH_GEOMETRY)
	return true


func _apply_operation(operation: Dictionary) -> bool:
	var p := Vector2(float(operation.point[0]), float(operation.point[1]))
	var amount := clampf(float(operation.amount), -1.0, 1.0)
	match str(operation.kind):
		"plant":
			return world.plant(clampi(int(operation.amount), 0, 3), p)
		"resource":
			return world.source_at(p, amount)
		"disturb", "erase":
			world.perturb(p, amount if operation.kind == "disturb" else -absf(amount))
			for y in range(N):
				for x in range(N):
					var q := Vector2((x + 0.5) / N, (y + 0.5) / N)
					var weight := exp(-q.distance_squared_to(p) * 260.0)
					var index := y * N + x
					if operation.kind == "erase":
						scars[index] = clampf(scars[index] + weight * absf(amount), 0.0, 1.0)
						deposit[index] *= 1.0 - weight * absf(amount)
						world.resource[index] *= 1.0 - weight * absf(amount) * 0.8
					else:
						deposit[index] = clampf(deposit[index] + weight * absf(amount) * 0.12, 0.0, 1.0)
			for organism in world.organisms:
				var weight := exp(-organism.p.distance_squared_to(p) * 150.0)
				if operation.kind == "erase":
					organism.energy *= 1.0 - weight * absf(amount) * 0.7
				elif organism.kind == 3 and weight > 0.35:
					organism.excited = maxf(float(organism.excited), weight)
					organism.refractory = 1.35
			if operation.kind == "erase":
				_carve_branches(p, 0.075 * sqrt(absf(amount)))
			disturbance_count += 1
			return true
	return false


func _carve_branches(point: Vector2, radius: float) -> void:
	if radius <= 0.0:
		return
	for organism in world.organisms:
		if int(organism.kind) == 0:
			var retained := PackedVector2Array()
			for i in range(0, organism.segments.size() - 1, 2):
				var a: Vector2 = organism.segments[i]
				var b: Vector2 = organism.segments[i + 1]
				var edge := b - a
				var parameter := clampf((point - a).dot(edge) / maxf(0.0000001, edge.length_squared()), 0.0, 1.0)
				if (a + parameter * edge).distance_squared_to(point) >= radius * radius:
					retained.append(a)
					retained.append(b)
			organism.segments = retained
			var tips := PackedVector2Array()
			for tip in organism.tips:
				if tip.distance_squared_to(point) >= radius * radius:
					tips.append(tip)
			if tips.is_empty():
				tips.append(retained[retained.size() - 1] if not retained.is_empty() else organism.p)
			organism.tips = tips
		elif int(organism.kind) == 2:
			var weight := exp(-organism.p.distance_squared_to(point) / maxf(0.00001, radius * radius))
			organism.radius = maxf(0.005, float(organism.radius) * (1.0 - weight * 0.9))


func authored_snapshot() -> Dictionary:
	return {"schema": SCHEMA, "config": config.duplicate(true), "operations": authored_operations.duplicate(true)}


func restore_authored(value: Dictionary) -> bool:
	if value.get("schema") != SCHEMA or not value.get("config") is Dictionary or not value.get("operations") is Array or value.operations.size() > MAX_OPERATIONS:
		return false
	var planted := 15 if str(value.config.get("mode", "")) == "dendritic_tide" else 0
	var sources := 4
	for operation in value.operations:
		if not operation is Dictionary or operation.get("kind") not in ["plant", "resource", "disturb", "erase"]:
			return false
		if not operation.get("point") is Array or operation.point.size() != 2 or not World.numeric(operation.get("amount")):
			return false
		for coordinate in operation.point:
			if not World.numeric(coordinate) or float(coordinate) < 0.0 or float(coordinate) > 1.0:
				return false
		if operation.kind == "plant":
			if not World.valid_integer(operation.amount, 0, 3):
				return false
			planted += 1
		elif operation.kind == "resource":
			sources += 1
			if absf(float(operation.amount)) > 1.0:
				return false
		elif absf(float(operation.amount)) > 1.0:
			return false
	if planted > 32 or sources > 16:
		return false
	if not configure(value.config):
		return false
	authored_operations = value.operations.duplicate(true)
	reset(int(config.seed))
	return true


func state_digest() -> String:
	var state := [world.digest(), deposit, scars, _numerical_ticks]
	if bool(config.get("recovery", false)):
		state.append([propagules, propagules_created, propagules_germinated, propagules_lost])
	if not _profile.is_empty():
		state.append([config.world_profile, world_ledger])
	return var_to_bytes(state).hex_encode().sha256_text()


func set_optical_context(context: Dictionary, clocks: Dictionary = {}) -> void:
	if _film_material == null:
		return
	Bridge.apply_context(_film_material, context, clocks, 0.4, _film_cache)
	Bridge.apply_context(_canopy_material, context, clocks, 0.4, _canopy_cache)


func metrics() -> Dictionary:
	return {"mode": config.get("mode", "unconfigured"), "numerical_ticks": _numerical_ticks,
		"world": world.metrics() if not config.is_empty() else {}, "segments": segment_count,
		"stems": stem_count, "canopies": canopy_count, "instance_capacity": MAX_SEGMENTS + World.MAX_POP * 2,
		"grid_cells": N * N, "geometry_builds": geometry_builds, "instance_uploads": instance_uploads,
		"instance_transform_writes": transform_writes, "instance_custom_writes": custom_writes,
		"texture_uploads": texture_uploads, "upload_bytes": upload_bytes, "transport_steps": transport_steps,
		"last_step_usec": last_step_usec, "peak_step_usec": peak_step_usec, "last_upload_usec": last_upload_usec,
		"dropped_steps": dropped_steps, "authored_operations": authored_operations.size(),
		"draw_passes": 3 + (1 if _canopies != null and _canopies.visible else 0),
		"screen_copy": false, "depth_copy": false, "state_texture_bytes": N * N * 16,
		"observation": coupling_observation(), "tier": _tier, "procedural": true,
		"habitat_view": habitat_view,
		"presentation_enabled": presentation_enabled, "publication_pending": _pending_publication != 0,
		"deferred_publications": deferred_publications, "publication_flushes": publication_flushes,
		"material_style": int(config.get("material_style", 0)), "recovery_enabled": bool(config.get("recovery", false)), "habitat_feedback": bool(config.get("habitat_feedback", false)),
		"propagules": propagules.size(), "propagules_created": propagules_created,
		"propagules_germinated": propagules_germinated, "propagules_lost": propagules_lost,
		"world_profile": str(config.get("world_profile", "")), "world_ledger": world_ledger.duplicate() if not _profile.is_empty() else {},
		"reverse": "stateful living history freezes; authored reset is supported"}


func _ensure_resources() -> void:
	if _strands != null:
		return
	_fiber_material = ShaderMaterial.new()
	_fiber_material.shader = FiberShader
	_fiber_material.render_priority = RenderOrder.LIVING_FILAMENT
	_film_material = ShaderMaterial.new()
	_film_material.shader = FilmShader
	_film_material.render_priority = RenderOrder.TERRAIN
	_canopy_material = ShaderMaterial.new()
	_canopy_material.shader = FilmShader
	_canopy_material.render_priority = RenderOrder.CANOPY
	_canopy_material.set_shader_parameter("canopy", true)
	var ribbon := _ribbon_mesh()
	_strands = _buffer("PersistentLivingFilaments", MAX_SEGMENTS, ribbon, _fiber_material)
	_stems = _buffer("ExcitableStems", World.MAX_POP, ribbon, _fiber_material)
	_stems.sorting_offset = RenderOrder.INSTANCE_TIE_OFFSET
	_canopies = _buffer("GrowthDepositedOpticalCanopies", World.MAX_POP, _grid_mesh(16, 16), _canopy_material)
	for pool in range(3):
		_instance_transforms[pool].resize(MAX_SEGMENTS if pool == 0 else World.MAX_POP)
		_instance_colours[pool].resize(MAX_SEGMENTS if pool == 0 else World.MAX_POP)
	_terrain = MeshInstance3D.new()
	_terrain.name = "PersistentDepositionMembrane"
	_terrain.mesh = _grid_mesh(64, 40)
	_terrain.material_override = _film_material
	_terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain.custom_aabb = AABB(Vector3(-12, -9, -5), Vector3(24, 18, 10))
	add_child(_terrain)
	_state_image = Image.create(N, N, false, Image.FORMAT_RGBAF)
	_state_texture = ImageTexture.create_from_image(_state_image)
	_film_material.set_shader_parameter("state_texture", _state_texture)
	_canopy_material.set_shader_parameter("state_texture", _state_texture)
	geometry_builds += 3


func _buffer(label: String, capacity: int, mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = material
	instance.custom_aabb = AABB(Vector3(-12, -9, -5), Vector3(24, 18, 10))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mm.mesh = mesh
	instance.multimesh = mm
	add_child(instance)
	return instance


func _ribbon_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in range(9):
		for side in range(2):
			vertices.append(Vector3(0, float(j) / 8.0, 0))
			uv.append(Vector2(float(j) / 8.0, float(side)))
		if j < 8:
			var k := j * 2
			indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
	return _mesh(vertices, uv, indices)


func _grid_mesh(columns: int, rows: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in range(rows + 1):
		for x in range(columns + 1):
			var q := Vector2(float(x) / columns, float(y) / rows)
			vertices.append(Vector3(q.x - 0.5, 0.5 - q.y, 0))
			uv.append(q)
			if x < columns and y < rows:
				var k := y * (columns + 1) + x
				indices.append_array(PackedInt32Array([k, k + 1, k + columns + 1, k + 1, k + columns + 2, k + columns + 1]))
	return _mesh(vertices, uv, indices)


func _mesh(vertices: PackedVector3Array, uv: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _terrain_height(p: Vector2) -> float:
	return _height * (0.18 * sin(p.x * 9.0 + p.y * 6.0) + 0.11 * cos(p.y * 12.0 - p.x * 3.0)) - 0.65


func _branch_point(p: Vector2, organism: Dictionary) -> Vector3:
	var rise := minf(p.distance_to(organism.p) * 3.2, 0.8)
	return domain_point(p, _terrain_height(p) + _height * (0.12 + rise + 0.07 * sin(p.x * 26.0 + p.y * 22.0 + float(organism.id))))


func _segment_transform(a: Vector3, b: Vector3, bend_scale: float = 1.0) -> Transform3D:
	var delta := b - a
	var length_value := maxf(0.00001, delta.length())
	var direction := delta / length_value
	if direction.length_squared() < 0.1:
		direction = Vector3.UP
	var basis := Basis(Quaternion(Vector3.UP, direction)) * Basis.from_scale(Vector3(bend_scale, length_value, bend_scale))
	return Transform3D(basis, a)


func _upload_geometry() -> void:
	var started := Time.get_ticks_usec()
	segment_count = 0
	stem_count = 0
	canopy_count = 0
	var stride: int = 2 if _tier == 0 else 1
	for o in world.organisms:
		var energy := clampf(float(o.energy), 0.0, 1.0)
		var excited := clampf(float(o.excited), 0.0, 1.0)
		var seed_phase := fposmod(float(o.lineage) * 0.6180339, 1.0)
		var phase := float(o.phase) / TAU
		var custom := Color(seed_phase, energy, excited, phase)
		var root_point := domain_point(o.p, _terrain_height(o.p))
		var lift := _height * (0.18 + energy * 0.35 + (0.32 if o.kind == 3 else 0.0))
		var head_point := root_point + Vector3(0.08 * sin(float(o.id)), 0.06 * cos(float(o.id)), lift)
		if stem_count < World.MAX_POP:
			_write_instance(1, stem_count, _segment_transform(root_point, head_point, 0.24), custom)
			stem_count += 1
		if o.kind == 0:
			for i in range(0, o.segments.size() - 1, 2 * stride):
				if segment_count >= MAX_SEGMENTS:
					break
				var a := _branch_point(o.segments[i], o)
				var b := _branch_point(o.segments[i + 1], o)
				_write_instance(0, segment_count, _segment_transform(a, b, 0.3), custom)
				segment_count += 1
		elif o.kind == 1:
			for i in range(1, o.trail.size(), stride):
				if segment_count >= MAX_SEGMENTS:
					break
				var a := domain_point(o.trail[i - 1], _terrain_height(o.trail[i - 1]) + lift)
				var b := domain_point(o.trail[i], _terrain_height(o.trail[i]) + lift)
				_write_instance(0, segment_count, _segment_transform(a, b, 0.17), custom)
				segment_count += 1
		if canopy_count < World.MAX_POP:
			var radius := 0.10 + energy * 0.22
			if o.kind == 0:
				radius += minf(float(o.segments.size()) * 0.002, 0.25)
			elif o.kind == 2:
				radius += float(o.radius) * 5.4
			elif o.kind == 3:
				radius = 0.10 + excited * 0.13
			var basis := Basis.from_scale(Vector3(radius * 2.0, radius * 2.0, radius))
			if config.mode == "colony_front":
				# Lineage-aligned lamellae keep the frontier's membrane family
				# visually distinct from glass caps and preserve the fine roots.
				var angle := float(o.lineage % 7) * 0.39 + float(o.phase) * 0.12
				basis = Basis(Vector3.BACK, angle) * Basis.from_scale(Vector3(radius * 2.8, radius * 0.68, radius * 0.7))
			if int(config.get("material_style", 0)) == 1:
				var angle := float(o.lineage % 13) * 0.47 + float(o.phase) * 0.06
				basis = Basis(Vector3.BACK, angle) * Basis.from_scale(Vector3(radius * 2.2, radius * 0.42, radius * 0.55))
			_write_instance(2, canopy_count, Transform3D(basis, head_point), custom)
			canopy_count += 1
	_strands.multimesh.visible_instance_count = segment_count
	_stems.multimesh.visible_instance_count = stem_count
	_canopies.multimesh.visible_instance_count = canopy_count
	instance_uploads += 1
	last_upload_usec = Time.get_ticks_usec() - started


func _write_instance(pool_index: int, index: int, transform: Transform3D, colour: Color) -> void:
	var pool: MultiMesh = _strands.multimesh
	if pool_index == 1:
		pool = _stems.multimesh
	elif pool_index == 2:
		pool = _canopies.multimesh
	# Stable branches retain their GPU transforms between actual growth/carving
	# events. Colour/state updates do not resend the unchanged 3x4 transform.
	if _instance_transforms[pool_index][index] != transform:
		pool.set_instance_transform(index, transform)
		_instance_transforms[pool_index][index] = transform
		transform_writes += 1
		upload_bytes += 48
	if _instance_colours[pool_index][index] != colour:
		pool.set_instance_custom_data(index, colour)
		_instance_colours[pool_index][index] = colour
		custom_writes += 1
		upload_bytes += 16


func _upload_state() -> void:
	for y in range(N):
		for x in range(N):
			var i := y * N + x
			_state_image.set_pixel(x, y, Color(world.resource[i], world.signal_field[i], deposit[i], scars[i]))
	_state_texture.update(_state_image)
	texture_uploads += 1
	upload_bytes += N * N * 16


func _apply_materials() -> void:
	if not presentation_enabled:
		_pending_publication |= PUBLISH_MATERIALS
		return
	var mode_index := MODES.find(str(config.mode))
	Bridge.set_uniform(_fiber_material, "life_time", elapsed, _fiber_cache)
	Bridge.set_uniform(_fiber_material, "mode", mode_index, _fiber_cache)
	Bridge.set_uniform(_fiber_material, "storm", float(parameters.storm), _fiber_cache)
	Bridge.set_uniform(_fiber_material, "flow", float(parameters.flow), _fiber_cache)
	Bridge.set_uniform(_fiber_material, "temperature", float(parameters.temperature), _fiber_cache)
	Bridge.set_uniform(_fiber_material, "line_width", 0.58 if _tier == 0 else 0.72, _fiber_cache)
	for pair in [[_film_material, _film_cache], [_canopy_material, _canopy_cache]]:
		var material: ShaderMaterial = pair[0]
		var cache: Dictionary = pair[1]
		Bridge.set_uniform(material, "life_time", elapsed, cache)
		Bridge.set_uniform(material, "mode", mode_index, cache)
		Bridge.set_uniform(material, "material_style", int(config.get("material_style", 0)), cache)
		Bridge.set_uniform(material, "domain_extent", _extent, cache)
		Bridge.set_uniform(material, "terrain_height", _height, cache)
		Bridge.set_uniform(material, "film_amount", float(config.film), cache)
		Bridge.set_uniform(material, "storm", float(parameters.storm), cache)
		Bridge.set_uniform(material, "temperature", float(parameters.temperature), cache)
		Bridge.set_uniform(material, "tension", float(parameters.tension), cache)
	Bridge.set_uniform(_film_material, "habitat_view", habitat_view, _film_cache)
	Bridge.set_uniform(_film_material, "terrain_edge_feather", 0.035 if not _profile.is_empty() else 0.0, _film_cache)
	_canopies.visible = mode_index != 0 and (_tier > 0 or mode_index == 2)
