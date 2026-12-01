extends Node3D
## Bounded composition owner on the existing shared 30 Hz numerical boundary.
const Field = preload("res://phenomena/field_dynamics.gd")
const Living = preload("res://phenomena/living_landscape.gd")
const Optical = preload("res://phenomena/optical_environment.gd")
const Scenes = preload("res://phenomena/scenes.gd")
const SCHEMA := "xenovection.phenomena.v1"
const MAX_GESTURES := 64
const DOMAINS := ["field", "living", "optical"]
const TOOLS := ["navigate", "disturb", "vortex", "plant", "resource", "carve"]
var field
var living
var optics
var active := false
var recipe: Dictionary = {}
var tier := 1
var selected := "field"
var isolated := false
var frozen := {"field": false, "living": false, "optical": false}
var enabled := {"field": true, "living": true, "optical": true}
var tool := "disturb"
var gestures: Array = []
var history: Array = []
var redo_history: Array = []
var ticks := 0
var _timings := {"field": [], "living": [], "optical": []}
var _reverse_frozen := false
var last_point := Vector3.ZERO
var last_parameters: Dictionary = {}

func register_targets(bus) -> void:
	for key in Scenes.MACROS:
		var s: Array = Scenes.MACROS[key]
		bus.register_target("phenomena." + key, s[0], s[1], s[2], {"policy": "continuous", "category": "phenomena"})

func set_defaults(bus, preset: Dictionary) -> void:
	configure(preset.get("phenomena", {}))
	for key in Scenes.MACROS:
		bus.set_base("phenomena." + key, float(recipe.get("macros", {}).get(key, Scenes.MACROS[key][0])))

func configure(data: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	field = null
	living = null
	optics = null
	recipe = data.duplicate(true)
	active = not recipe.is_empty()
	visible = active
	tier = clampi(int(recipe.get("tier", 1)), 0, 2)
	ticks = 0
	gestures.clear()
	history.clear()
	redo_history.clear()
	selected = "field"
	isolated = false
	frozen = {"field": false, "living": false, "optical": false}
	enabled = {"field": true, "living": true, "optical": true}
	_timings = {"field": [], "living": [], "optical": []}
	last_parameters.clear()
	if not active: return
	for domain in DOMAINS:
		var config: Dictionary = recipe.get(domain, {}).duplicate(true)
		if config.is_empty():
			enabled[domain] = false
			continue
		config.seed = int(recipe.get("seed", 19473))
		config.tier = tier
		var node
		match domain:
			"field":
				field = Field.new()
				node = field
			"living":
				living = Living.new()
				node = living
			"optical":
				optics = Optical.new()
				node = optics
		node.name = "Phenomena" + domain.capitalize()
		add_child(node)
		node.configure(config)
	_refresh_visibility()

func step(values: Dictionary, bus, force: bool = false) -> void:
	if not active or (bus.paused and not force): return
	var p: Dictionary = {"tier": tier}
	for key in Scenes.MACROS:
		p[key] = float(values.get("phenomena." + key, bus.get_base("phenomena." + key)))
	last_parameters = p.duplicate()
	_reverse_frozen = false
	var nodes: Array = [field, living, optics]
	var clocks := ["filament", "displacement", "normal"]
	for i in range(DOMAINS.size()):
		var domain: String = DOMAINS[i]
		var node = nodes[i]
		if not is_instance_valid(node) or not enabled[domain] or frozen[domain]: continue
		var clock: Dictionary = bus.clocks[clocks[i]]
		var rate: float = float(clock.rate)
		if not force and (bool(clock.paused) or rate <= 0.0):
			_reverse_frozen = _reverse_frozen or rate < 0.0
			continue
		# Isolation changes presentation, never numerical progression.
		node.visible = true
		var dt: float = (1.0 / 30.0) * (1.0 if force else minf(rate, 4.0))
		var started := Time.get_ticks_usec()
		match domain:
			"field": field.advance(dt, p)
			"living": living.advance(dt, p, field if enabled.field else null)
			"optical":
				var observations: Dictionary = living.coupling_observation(true) if is_instance_valid(living) and enabled.living else {}
				optics.advance(dt, p, field if enabled.field else null, observations)
		var samples: Array = _timings[domain]
		samples.append(Time.get_ticks_usec() - started)
		if samples.size() > 240: samples.pop_front()
	ticks += 1
	_refresh_visibility()

func _refresh_visibility() -> void:
	var nodes: Array = [field, living, optics]
	for i in range(DOMAINS.size()):
		if is_instance_valid(nodes[i]):
			nodes[i].visible = active and enabled[DOMAINS[i]] and (not isolated or selected == DOMAINS[i])

func set_tier(value: int) -> void:
	tier = clampi(value, 0, 2)
	for node in [field, living, optics]:
		if is_instance_valid(node) and node.has_method("set_tier"): node.set_tier(tier)

func select_domain(value: String) -> void:
	if value in DOMAINS:
		selected = value
		_refresh_visibility()

func set_isolated(value: bool) -> void:
	isolated = value
	_refresh_visibility()

func ray_to_plane(camera: Camera3D, point: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	if absf(direction.z) < 0.00001: return {"valid": false}
	var distance := -origin.z / direction.z
	var hit := origin + direction * distance
	return {"valid": distance > 0.0 and absf(hit.x) <= 9.0 and absf(hit.y) <= 6.0, "point": hit}

func perform(operation: String, point: Vector3, strength: float = 0.8) -> bool:
	if not active or operation not in TOOLS or operation == "navigate" or not point.is_finite() or not is_finite(strength): return false
	if gestures.size() >= MAX_GESTURES: return false
	var gesture := {"tool": operation, "point": [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0], "strength": clampf(strength, 0.0, 2.0)}
	history.append(gestures.duplicate(true))
	if history.size() > 24: history.pop_front()
	redo_history.clear()
	gestures.append(gesture)
	_apply_gesture(gesture)
	return true

func _apply_gesture(gesture: Dictionary) -> void:
	var a: Array = gesture.point
	var p := Vector3(float(a[0]), float(a[1]), 0.0)
	var strength: float = float(gesture.strength)
	last_point = p
	match str(gesture.tool):
		"disturb":
			if is_instance_valid(field): field.disturb(p, strength)
			if is_instance_valid(living): living.disturb(p, strength)
			if is_instance_valid(optics): optics.disturb(p, strength)
		"vortex":
			if is_instance_valid(field): field.disturb(p, strength * 1.4)
			if is_instance_valid(optics): optics.disturb(p, strength * 0.5)
		"plant":
			if is_instance_valid(living): living.plant(p)
		"resource":
			if is_instance_valid(living): living.inject_resource(p, strength)
		"carve":
			if is_instance_valid(living): living.erase(p)
			if is_instance_valid(optics): optics.disturb(p, -strength)
			if is_instance_valid(field): field.disturb(p, -strength * 0.5)

func restart() -> void:
	var saved := authored_snapshot()
	var data := recipe.duplicate(true)
	configure(data)
	_restore_settings(saved)

func undo(redo: bool = false) -> void:
	var source: Array = redo_history if redo else history
	var destination: Array = history if redo else redo_history
	if source.is_empty(): return
	destination.append(gestures.duplicate(true))
	var restored: Array = source.pop_back()
	var old_history := history.duplicate(true)
	var old_redo := redo_history.duplicate(true)
	var saved := authored_snapshot()
	saved.gestures = restored
	var data := recipe.duplicate(true)
	configure(data)
	_restore_settings(saved)
	history = old_history
	redo_history = old_redo

func authored_snapshot() -> Dictionary:
	return {"schema": SCHEMA, "active": active, "recipe_id": str(recipe.get("id", "")), "tier": tier,
		"selected": selected, "isolated": isolated, "frozen": frozen.duplicate(), "enabled": enabled.duplicate(), "tool": tool, "gestures": gestures.duplicate(true)}

static func valid_snapshot(value: Variant, expected_id: String = "") -> bool:
	if not value is Dictionary or value.get("schema", "") != SCHEMA or not value.get("active") is bool: return false
	if not value.get("recipe_id") is String or str(value.recipe_id) != expected_id: return false
	if value.active != (not expected_id.is_empty()) or (value.active and expected_id not in Scenes.IDS): return false
	var quality = value.get("tier")
	if not (quality is int or quality is float) or not is_finite(float(quality)) or float(quality) != floorf(float(quality)) or quality < 0 or quality > 2: return false
	if value.get("selected", "") not in DOMAINS or value.get("tool", "") not in TOOLS or not value.get("isolated") is bool: return false
	for key in ["frozen", "enabled"]:
		if not value.get(key) is Dictionary or value[key].size() != 3: return false
		for domain in DOMAINS:
			if not value[key].get(domain) is bool: return false
	if not value.get("gestures") is Array or value.gestures.size() > MAX_GESTURES: return false
	for gesture in value.gestures:
		if not gesture is Dictionary or gesture.get("tool", "") not in TOOLS or gesture.get("tool") == "navigate": return false
		if not gesture.get("point") is Array or gesture.point.size() != 3: return false
		for i in range(3):
			var v = gesture.point[i]
			if not (v is int or v is float) or not is_finite(float(v)) or absf(float(v)) > [9.0, 6.0, 0.0][i]: return false
		var strength = gesture.get("strength")
		if not (strength is int or strength is float) or not is_finite(float(strength)) or strength < 0.0 or strength > 2.0: return false
	return true

func restore_authored(value: Dictionary, preset: Dictionary) -> void:
	configure(preset.get("phenomena", {}))
	_restore_settings(value)

func _restore_settings(value: Dictionary) -> void:
	set_tier(int(value.tier))
	selected = str(value.selected)
	isolated = bool(value.isolated)
	frozen = value.frozen.duplicate()
	enabled = value.enabled.duplicate()
	tool = str(value.tool)
	gestures = value.gestures.duplicate(true)
	for gesture in gestures: _apply_gesture(gesture)
	_refresh_visibility()

static func _timing(values: Array) -> Dictionary:
	var ordered := values.duplicate()
	ordered.sort()
	return {"samples": ordered.size(), "p50_usec": ordered[int((ordered.size() - 1) * 0.5)] if not ordered.is_empty() else 0,
		"p95_usec": ordered[int((ordered.size() - 1) * 0.95)] if not ordered.is_empty() else 0}

func metrics() -> Dictionary:
	return {"schema": SCHEMA, "active": active, "visible": visible, "id": recipe.get("id", ""), "tier": tier,
		"ticks": ticks, "gestures": gestures.size(), "reverse_freezes_history": _reverse_frozen,
		"field": field.metrics() if is_instance_valid(field) else {}, "living": living.metrics() if is_instance_valid(living) else {},
		"optical": optics.metrics() if is_instance_valid(optics) else {},
		"step_cpu": {"field": _timing(_timings.field), "living": _timing(_timings.living), "optical": _timing(_timings.optical)},
		"provenance": "Synthetic fields; donor ecology with explicit weather/deposition adapter; artistic optical mapping.",
		"history_scope": "Authored gestures restart on recall/undo. Irreversible histories freeze under reverse."}
