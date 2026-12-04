extends Node3D
## Bounded composition owner on the existing shared 30 Hz numerical boundary.
const Field = preload("res://phenomena/field_dynamics.gd")
const Living = preload("res://phenomena/living_landscape.gd")
const Optical = preload("res://phenomena/optical_environment.gd")
const Scenes = preload("res://phenomena/scenes.gd")
const EcoAudio = preload("res://phenomena/ecological_audio.gd")
const AUDIO_QUEUE_CAP := 8
const TIMELINE_CAP := 20000
const TIMELINE_SCHEMA := "xenovection.living-world-timeline.v1"
const SCHEMA := "xenovection.phenomena.v1"
const MAX_GESTURES := 64
const MAX_STROKE_POINTS := 32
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
var _stroke_index := -1
var audio_enabled := false
var audio_gain := 0.65
var audio_model = EcoAudio.new()
var audio_player: AudioStreamPlayer
var audio_queue: Array = []
var audio_blocks := 0
var audio_dropped := 0
var audio_skips := 0
var audio_previous_events := -1
var audio_previous_flux := 0.0
var timeline_data: Dictionary = {}
var timeline_recording := false
var timeline_replaying := false
var timeline_cursor := 0
var timeline_result := "none"

func register_targets(bus) -> void:
	for key in Scenes.MACROS:
		var s: Array = Scenes.MACROS[key]
		bus.register_target("phenomena." + key, s[0], s[1], s[2], {"policy": "continuous", "category": "phenomena"})

func set_defaults(bus, preset: Dictionary) -> void:
	configure(preset.get("phenomena", {}))
	for key in Scenes.MACROS:
		bus.set_base("phenomena." + key, float(recipe.get("macros", {}).get(key, Scenes.MACROS[key][0])))

func configure(data: Dictionary) -> void:
	timeline_data = {}
	timeline_recording = false
	timeline_replaying = false
	timeline_cursor = 0
	timeline_result = "none"
	_stop_audio()
	audio_player = null
	audio_model = EcoAudio.new()
	audio_blocks = 0
	audio_dropped = 0
	audio_skips = 0
	audio_previous_events = -1
	audio_previous_flux = 0.0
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
	_stroke_index = -1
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
	if not active or timeline_replaying or (bus.paused and not force): return
	var p: Dictionary = {"tier": tier}
	for key in Scenes.MACROS:
		p[key] = float(values.get("phenomena." + key, bus.get_base("phenomena." + key)))
	last_parameters = p.duplicate()
	_reverse_frozen = false
	var nodes: Array = [field, living, optics]
	var clocks := ["filament", "displacement", "normal"]
	var deltas := [0.0, 0.0, 0.0]
	for i in range(DOMAINS.size()):
		var domain: String = DOMAINS[i]
		var node = nodes[i]
		if not is_instance_valid(node) or not enabled[domain] or frozen[domain]: continue
		var clock: Dictionary = bus.clocks[clocks[i]]
		var rate: float = float(clock.rate)
		if not force and (bool(clock.paused) or rate <= 0.0):
			_reverse_frozen = _reverse_frozen or rate < 0.0
			continue
		var dt: float = (1.0 / 30.0) * (1.0 if force else minf(rate, 4.0))
		deltas[i] = dt
		_advance_domain(i, dt, p)
	ticks += 1
	if timeline_recording:
		_timeline_event({"kind": "tick", "parameters": p.duplicate(), "deltas": deltas,
			"enabled": enabled.duplicate(), "frozen": frozen.duplicate(), "reverse": _reverse_frozen})
	if audio_enabled and audio_available() and not force and not _reverse_frozen and not frozen.living and enabled.living:
		_generate_audio()
	_refresh_visibility()

func _advance_domain(index: int, dt: float, p: Dictionary) -> void:
	var nodes: Array = [field, living, optics]
	var node = nodes[index]
	if not is_instance_valid(node) or dt <= 0.0: return
	# Isolation changes presentation, never numerical progression.
	node.visible = true
	var started := Time.get_ticks_usec()
	var domain: String = DOMAINS[index]
	match domain:
		"field": field.advance(dt, p)
		"living": living.advance(dt, p, field if enabled.field else null)
		"optical":
			var observations: Dictionary = living.coupling_observation(true) if is_instance_valid(living) and enabled.living else {}
			optics.advance(dt, p, field if enabled.field else null, observations)
	var samples: Array = _timings[domain]
	samples.append(Time.get_ticks_usec() - started)
	if samples.size() > 240: samples.pop_front()

func timeline_digest() -> Array:
	return [field.state_digest() if is_instance_valid(field) else "",
		living.state_digest() if is_instance_valid(living) else "",
		optics.state_digest() if is_instance_valid(optics) else ""]

func begin_timeline() -> bool:
	if not audio_available() or timeline_replaying: return false
	# Restart is intentional: existing gestures become reproducible initial
	# conditions. Recording never labels an arbitrary elapsed state as a seed.
	restart()
	timeline_data = {"schema": TIMELINE_SCHEMA, "seed": int(recipe.seed),
		"initial": authored_snapshot(), "events": [], "truncated": false}
	timeline_recording = true
	timeline_result = "recording"
	return true

func _timeline_event(event: Dictionary) -> void:
	if not timeline_recording: return
	if timeline_data.events.size() >= TIMELINE_CAP:
		timeline_data.truncated = true
		stop_timeline()
		return
	timeline_data.events.append(event)

func stop_timeline() -> bool:
	if not timeline_recording: return false
	timeline_recording = false
	timeline_data.final = authored_snapshot()
	timeline_data.digest = timeline_digest()
	timeline_data.ticks = ticks
	timeline_result = "truncated" if bool(timeline_data.truncated) else "recorded"
	return true

func replay_timeline() -> bool:
	if timeline_recording or timeline_replaying or timeline_data.is_empty() or bool(timeline_data.get("truncated", true)):
		return false
	if not timeline_data.has("digest") or timeline_data.initial.recipe_id != str(recipe.id) or int(timeline_data.seed) != int(recipe.seed):
		return false
	var tape := timeline_data
	var original := recipe.duplicate(true)
	configure(original)
	_restore_settings(tape.initial)
	timeline_data = tape
	timeline_replaying = true
	timeline_result = "replaying"
	return true

func present_timeline() -> bool:
	if not timeline_replaying: return false
	# Bounded replay work per rendered frame; never synchronously replay minutes.
	for batch in range(4):
		if timeline_cursor >= timeline_data.events.size(): break
		var event: Dictionary = timeline_data.events[timeline_cursor]
		timeline_cursor += 1
		if event.kind == "gesture":
			if not _apply_gesture(event.gesture):
				timeline_replaying = false
				timeline_result = "intervention mismatch"
				return true
		else:
			var parameters: Dictionary = event.parameters
			set_tier(int(parameters.tier))
			enabled = event.enabled.duplicate()
			frozen = event.frozen.duplicate()
			last_parameters = parameters.duplicate()
			_reverse_frozen = bool(event.reverse)
			for index in range(DOMAINS.size()):
				_advance_domain(index, float(event.deltas[index]), parameters)
			ticks += 1
			_refresh_visibility()
	if timeline_cursor < timeline_data.events.size(): return false
	timeline_replaying = false
	timeline_result = "match" if timeline_digest() == timeline_data.digest and ticks == int(timeline_data.ticks) else "digest mismatch"
	var final_state: Dictionary = timeline_data.final
	gestures = final_state.gestures.duplicate(true)
	set_tier(int(final_state.tier))
	selected = str(final_state.selected)
	isolated = bool(final_state.isolated)
	frozen = final_state.frozen.duplicate()
	enabled = final_state.enabled.duplicate()
	tool = str(final_state.tool)
	history.clear()
	redo_history.clear()
	_refresh_visibility()
	return true

func export_timeline() -> bool:
	if timeline_recording or timeline_replaying or not timeline_data.has("digest"): return false
	var file := FileAccess.open("user://living-world-timeline.json", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(timeline_data, "", false, true))
	file.close()
	return true

func audio_available() -> bool:
	return active and is_instance_valid(living) and not str(living.config.get("world_profile", "")).is_empty()

func set_audio_enabled(value: bool) -> void:
	if audio_enabled == value: return
	_stop_audio()
	audio_enabled = value
	audio_model = EcoAudio.new()
	audio_previous_events = -1
	audio_previous_flux = 0.0

func _generate_audio() -> void:
	var life: Dictionary = living.coupling_observation()
	var state: Dictionary = living.world.metrics()
	var ledger: Dictionary = living.world_ledger
	var event_count: int = int(state.births) + int(state.deaths) + int(living.propagules_germinated)
	var flux_total: float = float(ledger.get("resource_moved", 0.0))
	var event_delta := 0 if audio_previous_events < 0 else maxi(0, event_count - audio_previous_events)
	var flux_delta := 0.0 if audio_previous_events < 0 else maxf(0.0, flux_total - audio_previous_flux)
	audio_previous_events = event_count
	audio_previous_flux = flux_total
	var wind := Vector3.ZERO
	if is_instance_valid(field) and enabled.field:
		wind = field.sample_field(Vector3.ZERO)
	var density: float = float(optics.history_mean) if is_instance_valid(optics) and enabled.optical else 0.0
	var observation := {"population": float(state.population) / 64.0, "resource": life.resource,
		"growth": life.growth, "excitation": life.excitation, "territory": life.deposition,
		"weather": wind.length() / 3.0, "pan": 0.5 + 0.15 * wind.x,
		"optical": density, "flux": flux_delta / 8.0, "events": float(event_delta) / 4.0}
	var block: PackedVector2Array = audio_model.render(observation, audio_gain)
	audio_blocks += 1
	if audio_queue.size() >= AUDIO_QUEUE_CAP:
		audio_queue.pop_front()
		audio_dropped += 1
	audio_queue.append(block)

func _stop_audio() -> void:
	if is_instance_valid(audio_player) and audio_player.playing:
		var playback := audio_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if playback != null: audio_skips = playback.get_skips()
		audio_player.stop()
	audio_queue.clear()

func present_audio(allowed: bool) -> void:
	if not allowed or timeline_replaying or not audio_enabled or not audio_available() or frozen.living or not enabled.living or _reverse_frozen:
		_stop_audio()
		return
	# Pure PCM blocks are still inspectable in headless contracts; no device is opened.
	if DisplayServer.get_name() == "headless": return
	if not is_instance_valid(audio_player):
		audio_player = AudioStreamPlayer.new()
		audio_player.name = "EcologicalAudio"
		var stream := AudioStreamGenerator.new()
		stream.mix_rate = EcoAudio.SAMPLE_RATE
		stream.buffer_length = 0.25
		audio_player.stream = stream
		add_child(audio_player)
	if not audio_player.playing:
		if audio_queue.size() < 3: return
		audio_player.play()
	var playback := audio_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null: return
	while not audio_queue.is_empty() and playback.can_push_buffer(EcoAudio.BLOCK):
		var block: PackedVector2Array = audio_queue.front()
		if not playback.push_buffer(block): break
		audio_queue.pop_front()
	audio_skips = playback.get_skips()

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
	if not active or timeline_replaying or operation not in TOOLS or operation == "navigate" or not point.is_finite() or not is_finite(strength): return false
	if gestures.size() >= MAX_GESTURES: return false
	var gesture := {"tool": operation, "point": [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0], "strength": clampf(strength, 0.0, 2.0)}
	if not _apply_gesture(gesture): return false
	history.append(gestures.duplicate(true))
	if history.size() > 24: history.pop_front()
	redo_history.clear()
	gestures.append(gesture)
	_timeline_event({"kind": "gesture", "gesture": gesture.duplicate(true)})
	return true

func begin_stroke(operation: String, point: Vector3, strength: float = 0.8) -> bool:
	# A point list is one bounded authored/undo unit. A new mouse-down finalizes
	# any previous unit; it never reapplies its last sample.
	end_stroke()
	if not active or timeline_replaying or operation not in TOOLS or operation == "navigate" or not point.is_finite() or not is_finite(strength): return false
	if gestures.size() >= MAX_GESTURES: return false
	var sample := [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0]
	var gesture := {"tool": operation, "point": sample, "points": [sample.duplicate()], "strength": clampf(strength, 0.0, 2.0)}
	if not _apply_stroke_sample(operation, sample, float(gesture.strength)): return false
	history.append(gestures.duplicate(true))
	if history.size() > 24: history.pop_front()
	redo_history.clear()
	gestures.append(gesture)
	_stroke_index = gestures.size() - 1
	_timeline_event({"kind": "gesture", "gesture": gesture.duplicate(true)})
	return true


func extend_stroke(point: Vector3) -> bool:
	if not active or timeline_replaying or not point.is_finite() or not is_stroke_active(): return false
	var gesture: Dictionary = gestures[_stroke_index]
	var sample := [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0]
	# Holding a stationary pointer does not consume the authored point budget.
	if sample == gesture.points.back(): return false
	if gesture.points.size() >= MAX_STROKE_POINTS:
		# Split at the next accepted point. The previous endpoint is already in
		# the prior chunk and must not be duplicated in either state or replay.
		return begin_stroke(str(gesture.tool), Vector3(float(sample[0]), float(sample[1]), 0.0), float(gesture.strength))
	if not _apply_stroke_sample(str(gesture.tool), sample, float(gesture.strength)): return false
	gesture.points.append(sample)
	_timeline_event({"kind": "gesture", "gesture": {"tool": gesture.tool, "point": sample.duplicate(), "points": [sample.duplicate()], "strength": gesture.strength}})
	return true


func end_stroke() -> bool:
	var was_active := is_stroke_active()
	_stroke_index = -1
	return was_active


func is_stroke_active() -> bool:
	# A legacy perform() call may add another command while a pointer is held.
	# Never extend an earlier command across that authored boundary.
	return _stroke_index >= 0 and _stroke_index == gestures.size() - 1 and gestures[_stroke_index].has("points")


func authored_point_count() -> int:
	var count := 0
	for gesture in gestures:
		count += gesture.points.size() if gesture.has("points") else 1
	return count


func _apply_stroke_sample(operation: String, coordinates: Array, strength: float) -> bool:
	var p := Vector3(float(coordinates[0]), float(coordinates[1]), 0.0)
	var changed := false
	match operation:
		"disturb":
			if is_instance_valid(field):
				field.disturb(p, strength)
				changed = true
			if is_instance_valid(living):
				changed = living.apply_hosted_operation("disturb", p, strength) or changed
			if is_instance_valid(optics):
				optics.disturb(p, strength)
				changed = true
		"vortex":
			if is_instance_valid(field):
				field.disturb(p, strength * 1.4)
				changed = true
			if is_instance_valid(optics):
				optics.disturb(p, strength * 0.5)
				changed = true
		"plant":
			changed = living.apply_hosted_operation("plant", p, strength) if is_instance_valid(living) else false
		"resource":
			changed = living.apply_hosted_operation("resource", p, strength) if is_instance_valid(living) else false
		"carve":
			if is_instance_valid(living):
				changed = living.apply_hosted_operation("erase", p, 1.0) or changed
			if is_instance_valid(optics):
				optics.disturb(p, -strength)
				changed = true
			if is_instance_valid(field):
				field.disturb(p, -strength * 0.5)
				changed = true
	if changed:
		last_point = p
	return changed


func _apply_gesture(gesture: Dictionary) -> bool:
	if gesture.has("points"):
		var changed := false
		for point in gesture.points:
			changed = _apply_stroke_sample(str(gesture.tool), point, float(gesture.strength)) or changed
		return changed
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
			return living.plant(p) if is_instance_valid(living) else false
		"resource":
			return living.inject_resource(p, strength) if is_instance_valid(living) else false
		"carve":
			if is_instance_valid(living): living.erase(p)
			if is_instance_valid(optics): optics.disturb(p, -strength)
			if is_instance_valid(field): field.disturb(p, -strength * 0.5)
	return true

func restart() -> void:
	if timeline_replaying: return
	var saved := authored_snapshot()
	var data := recipe.duplicate(true)
	configure(data)
	_restore_settings(saved)

func undo(redo: bool = false) -> void:
	if timeline_replaying: return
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
	if not value.active: return value.gestures.is_empty()
	# Resolve the seeded living budget from the actual recipe. Recorded points
	# are operations, so a stroke consumes the same donor slots as live painting.
	var living_mode := ""
	for preset in Scenes.all():
		var candidate: Dictionary = preset.get("phenomena", {})
		if str(candidate.get("id", "")) == expected_id:
			living_mode = str(candidate.get("living", {}).get("mode", ""))
			break
	var planted_count := 15 if living_mode == "dendritic_tide" else 0
	var source_count := 4
	for gesture in value.gestures:
		if not gesture is Dictionary or gesture.get("tool", "") not in TOOLS or gesture.get("tool") == "navigate": return false
		if not _valid_authored_point(gesture.get("point")): return false
		if gesture.has("points"):
			if not gesture.points is Array or gesture.points.is_empty() or gesture.points.size() > MAX_STROKE_POINTS: return false
			for point in gesture.points:
				if not _valid_authored_point(point): return false
			if gesture.points[0] != gesture.point: return false
		var strength = gesture.get("strength")
		if not (strength is int or strength is float) or not is_finite(float(strength)) or strength < 0.0 or strength > 2.0: return false
		if gesture.tool in ["plant", "resource"]:
			if living_mode.is_empty(): return false
			var authored_count: int = gesture.points.size() if gesture.has("points") else 1
			if gesture.tool == "plant":
				planted_count += authored_count
				if planted_count > 32: return false
			else:
				source_count += authored_count
				if source_count > 16: return false
	return true

static func _valid_authored_point(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for i in range(3):
		var coordinate = value[i]
		if not (coordinate is int or coordinate is float) or not is_finite(float(coordinate)) or absf(float(coordinate)) > [9.0, 6.0, 0.0][i]: return false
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
		"p95_usec": ordered[int((ordered.size() - 1) * 0.95)] if not ordered.is_empty() else 0,
		"p99_usec": ordered[int((ordered.size() - 1) * 0.99)] if not ordered.is_empty() else 0,
		"max_usec": ordered.back() if not ordered.is_empty() else 0}

func metrics() -> Dictionary:
	return {"schema": SCHEMA, "active": active, "visible": visible, "id": recipe.get("id", ""), "tier": tier,
		"ticks": ticks, "gestures": gestures.size(), "authored_points": authored_point_count(), "stroke_active": is_stroke_active(), "reverse_freezes_history": _reverse_frozen,
		"field": field.metrics() if is_instance_valid(field) else {}, "living": living.metrics() if is_instance_valid(living) else {},
		"optical": optics.metrics() if is_instance_valid(optics) else {},
		"step_cpu": {"field": _timing(_timings.field), "living": _timing(_timings.living), "optical": _timing(_timings.optical)},
		"timeline": {"state": timeline_result, "events": timeline_data.get("events", []).size(), "cursor": timeline_cursor},
		"audio": {"enabled": audio_enabled, "available": audio_available(), "blocks": audio_blocks, "queued": audio_queue.size(), "dropped": audio_dropped, "device_skips": audio_skips, "playing": is_instance_valid(audio_player) and audio_player.playing},
		"provenance": "Synthetic fields; donor ecology with explicit weather/deposition adapter; artistic optical mapping.",
		"history_scope": "Authored gestures restart on recall/undo. Irreversible histories freeze under reverse."}
