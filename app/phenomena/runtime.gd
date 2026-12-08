extends Node3D
## Bounded composition owner on the existing shared 30 Hz numerical boundary.
const Field = preload("res://phenomena/field_dynamics.gd")
const Living = preload("res://phenomena/living_landscape.gd")
const Optical = preload("res://phenomena/optical_environment.gd")
const Scenes = preload("res://phenomena/scenes.gd")
const EcoAudio = preload("res://phenomena/ecological_audio.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const TimelineImportJob = preload("res://phenomena/timeline_import_job.gd")
const AUDIO_QUEUE_CAP := 8
const TIMELINE_CAP := Timeline.MAX_EVENTS
const TIMELINE_SCHEMA := Timeline.SCHEMA
const TIMELINE_BATCH_MAX := 4
const TIMELINE_FRAME_BUDGET_USEC := 6000
const SCHEMA := "xenovection.phenomena.v1"
const MAX_GESTURES := 64
const MAX_STROKE_POINTS := 32
const DOMAINS := ["field", "living", "optical"]
const TOOLS := ["navigate", "disturb", "vortex", "plant", "resource", "carve"]
static var _catalogue_living_modes: Dictionary = {}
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
var _audio_completed_skips := 0
var _audio_tick_eligible := false
var audio_previous_events := -1
var audio_previous_flux := 0.0
var timeline_data: Dictionary = {}
var timeline_recording := false
var timeline_replaying := false
var timeline_importing := false
var timeline_preparing_replay := false
var timeline_import_validation_usec := 0
var timeline_preparation_copy_usec := 0
var _timeline_import_job
var _timeline_import_ready: Dictionary = {}
var _timeline_import_path := ""
var _timeline_preparation_operation := ""
var _timeline_import_generation := 0
var _configuration_generation := 0
var timeline_cursor := 0
var timeline_initial_cursor := 0
var timeline_initial_total := 0
var _timeline_initial_gesture := 0
var _timeline_initial_sample := 0
var timeline_result := "none"
var timeline_error := ""
var timeline_path := ""

func register_targets(bus) -> void:
	for key in Scenes.MACROS:
		var s: Array = Scenes.MACROS[key]
		bus.register_target("phenomena." + key, s[0], s[1], s[2], {"policy": "continuous", "category": "phenomena"})

func set_defaults(bus, preset: Dictionary) -> void:
	configure(preset.get("phenomena", {}))
	for key in Scenes.MACROS:
		bus.set_base("phenomena." + key, float(recipe.get("macros", {}).get(key, Scenes.MACROS[key][0])))

func configure(data: Dictionary) -> void:
	_configuration_generation += 1
	_cancel_timeline_import_job()
	timeline_data = {}
	timeline_recording = false
	timeline_replaying = false
	timeline_cursor = 0
	timeline_initial_cursor = 0
	timeline_initial_total = 0
	_timeline_initial_gesture = 0
	_timeline_initial_sample = 0
	timeline_result = "none"
	timeline_error = ""
	timeline_path = ""
	_stop_audio()
	audio_player = null
	audio_model = EcoAudio.new()
	audio_blocks = 0
	audio_dropped = 0
	audio_skips = 0
	_audio_completed_skips = 0
	_audio_tick_eligible = false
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
	_audio_tick_eligible = false
	if not active or timeline_busy() or (bus.paused and not force): return
	_mark_timeline_continued()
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
	_audio_tick_eligible = audio_enabled and audio_available() and deltas[1] > 0.0 and not force and not _reverse_frozen and not frozen.living and enabled.living
	if _audio_tick_eligible:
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
	# Existing render/cadence digests remain unchanged. A portable continuation
	# also binds exact clock remainders, parameters and effective source config;
	# equal current cell arrays alone do not establish equal future evolution.
	var weather := ""
	var ecology := ""
	var optical := ""
	if is_instance_valid(field):
		weather = _timeline_hash([field.kind, field.seed_value, field.elapsed,
			field.transport_time, field.parameters, field.impulses])
	if is_instance_valid(living):
		ecology = _timeline_hash([living.state_digest(), living.accumulator, living.elapsed,
			living.parameters, living.world.config, living.world.effective,
			living.world.consumed, living.world.last_consumed, living._observation,
			living.dropped_steps, living.transport_steps, living.disturbance_count])
	if is_instance_valid(optics):
		optical = _timeline_hash([optics.state_digest(), optics.phase_time, optics.accumulator,
			optics._seed, optics.history_mean, optics.history_peak, optics.dropped_steps])
	return [weather, ecology, optical]

static func _timeline_hash(value: Array) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(value))
	return hash.finish().hex_encode()

func timeline_available() -> bool:
	return active and not recipe.is_empty()

func timeline_busy() -> bool:
	return timeline_replaying or timeline_importing or timeline_preparing_replay

func _mark_timeline_continued() -> void:
	# The stored tape remains the verified take. A live tick or accepted edit
	# changes the displayed world, so its old end-state match is no longer a
	# verification of what the user is currently viewing.
	if timeline_result == "match": timeline_result = "continued"

func timeline_import_cleanup_pending() -> bool:
	return not timeline_importing and not timeline_preparing_replay and _timeline_import_job != null

func _can_begin_timeline_preparation() -> bool:
	if timeline_recording or timeline_busy(): return false
	# A cancelled job still owns its bounded input until it finishes. Reap it
	# before accepting another, so repeated cancellation cannot spawn a queue.
	_poll_timeline_import_job()
	if _timeline_import_job != null:
		timeline_error = "The previous timeline check is finishing; try again shortly."
		return false
	return true

func _timeline_validation_context() -> Dictionary:
	var catalogue: Dictionary = {}
	var modes: Dictionary = {}
	for preset in Scenes.all():
		var candidate: Dictionary = preset.phenomena.duplicate(true)
		catalogue[str(candidate.id)] = candidate
		modes[str(candidate.id)] = str(candidate.get("living", {}).get("mode", ""))
	return {"catalogue": catalogue, "modes": modes}

func begin_timeline_import(path: String) -> bool:
	if not _can_begin_timeline_preparation(): return false
	var context := _timeline_validation_context()
	_timeline_import_job = TimelineImportJob.new()
	var error: Error = _timeline_import_job.start(path, context.catalogue, _valid_snapshot_with_modes.bind(context.modes))
	if error != OK:
		_timeline_import_job = null
		timeline_error = "Could not start timeline file validation: " + error_string(error)
		return false
	timeline_importing = true
	timeline_import_validation_usec = 0
	timeline_preparation_copy_usec = 0
	_timeline_import_generation = _configuration_generation
	_timeline_import_path = ProjectSettings.globalize_path(path)
	_timeline_preparation_operation = "import"
	_timeline_import_ready = {}
	timeline_error = ""
	_stop_audio()
	return true

func begin_timeline_replay_check() -> bool:
	if not _can_begin_timeline_preparation(): return false
	if not timeline_available() or not timeline_data.has("digest") or bool(timeline_data.get("truncated", true)):
		timeline_error = "Record or import a complete take before preparing a replay."
		return false
	# The UI's recorded/imported tape is bounded plain data. Isolate it before
	# the worker starts; even a caller holding a mutable reference cannot race
	# the check. The public synchronous replay API still validates separately.
	var copied_at := Time.get_ticks_usec()
	var snapshot := timeline_data.duplicate(true)
	timeline_preparation_copy_usec = Time.get_ticks_usec() - copied_at
	var context := _timeline_validation_context()
	_timeline_import_job = TimelineImportJob.new()
	var error: Error = _timeline_import_job.start_snapshot(snapshot, recipe.duplicate(true), _valid_snapshot_with_modes.bind(context.modes))
	if error != OK:
		_timeline_import_job = null
		timeline_error = "Could not start replay validation: " + error_string(error)
		return false
	timeline_preparing_replay = true
	timeline_import_validation_usec = 0
	_timeline_import_generation = _configuration_generation
	_timeline_import_path = timeline_path
	_timeline_preparation_operation = "replay"
	_timeline_import_ready = {}
	timeline_error = ""
	_stop_audio()
	return true

func cancel_timeline_import() -> bool:
	if not timeline_importing: return false
	return cancel_timeline_preparation()

func cancel_timeline_preparation() -> bool:
	if not timeline_importing and not timeline_preparing_replay: return false
	var label := "import" if timeline_importing else "replay preparation"
	_cancel_timeline_import_job()
	timeline_error = "Timeline %s cancelled; the current world and previous tape were retained." % label
	return true

func _cancel_timeline_import_job() -> void:
	timeline_importing = false
	timeline_preparing_replay = false
	_timeline_import_ready = {}
	_timeline_import_path = ""
	_timeline_preparation_operation = ""
	if _timeline_import_job != null: _timeline_import_job.cancel()

func _poll_timeline_import_job() -> void:
	if _timeline_import_job == null or not _timeline_import_job.is_finished(): return
	var result: Dictionary = _timeline_import_job.finish()
	_timeline_import_job = null
	if not (timeline_importing or timeline_preparing_replay) or _timeline_import_generation != _configuration_generation or bool(result.get("cancelled", false)):
		return
	timeline_import_validation_usec = int(result.get("validation_usec", 0))
	result.path = _timeline_import_path
	result.operation = _timeline_preparation_operation
	_timeline_import_ready = result

func _take_timeline_import_result() -> Dictionary:
	# Internal main-thread transaction boundary. The worker's fully checked
	# dictionary has not been exposed to callers or mutated since validation.
	_poll_timeline_import_job()
	if _timeline_import_ready.is_empty(): return {}
	var result := _timeline_import_ready
	_timeline_import_ready = {}
	_timeline_import_path = ""
	timeline_importing = false
	timeline_preparing_replay = false
	_timeline_preparation_operation = ""
	return result

func _process(_delta: float) -> void:
	_poll_timeline_import_job()

func _exit_tree() -> void:
	_shutdown_timeline_import()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: _shutdown_timeline_import()

func _shutdown_timeline_import() -> void:
	_cancel_timeline_import_job()
	if _timeline_import_job != null:
		_timeline_import_job.shutdown()
		_timeline_import_job = null

func begin_timeline() -> bool:
	if not timeline_available() or timeline_recording or timeline_busy(): return false
	# Existing gestures become reproducible initial conditions. Arbitrary elapsed
	# state is never labelled as a seed or a portable snapshot.
	restart()
	timeline_data = {"schema": TIMELINE_SCHEMA, "model": Timeline.MODEL,
		"engine": Timeline.engine_version(), "recipe_hash": Timeline.recipe_fingerprint(recipe),
		"seed": int(recipe.seed), "initial": authored_snapshot(), "events": [], "truncated": false}
	timeline_recording = true
	timeline_result = "recording"
	timeline_error = ""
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
	end_stroke()
	timeline_recording = false
	timeline_data.final = authored_snapshot()
	timeline_data.digest = timeline_digest()
	timeline_data.ticks = ticks
	timeline_data = Timeline.seal(timeline_data)
	timeline_result = "truncated" if bool(timeline_data.truncated) else "recorded"
	if bool(timeline_data.truncated):
		timeline_error = "The 20,000-event budget was reached; record a shorter take to replay it."
	return true

static func prepare_timeline_file(path: String) -> Dictionary:
	var result := Timeline.read(path)
	if not result.ok: return result
	var data: Variant = result.data
	if not data is Dictionary or not data.get("initial") is Dictionary:
		return {"ok": false, "error": "Timeline has no authored initial settings"}
	var candidate := Timeline.recipe_for(str(data.initial.get("recipe_id", "")))
	return Timeline.validate(data, candidate, valid_snapshot)

func import_timeline(path: String) -> bool:
	if timeline_recording or timeline_busy():
		timeline_error = "Stop recording or cancel replay before importing a timeline."
		return false
	var prepared := prepare_timeline_file(path)
	if not prepared.ok:
		timeline_error = str(prepared.error)
		return false
	if str(prepared.recipe_id) != str(recipe.get("id", "")):
		timeline_error = "Open the matching phenomenon before loading this timeline: " + str(prepared.recipe_id)
		return false
	# The public file boundary just performed full validation on data that has
	# not escaped this call. The public dictionary boundary remains separate.
	_install_validated_timeline(prepared.data)
	timeline_path = ProjectSettings.globalize_path(path)
	return true

func import_prepared_timeline(value: Dictionary) -> bool:
	if timeline_recording or timeline_busy(): return false
	# Validate again at the public mutation boundary, even when a dialog already
	# prepared the file. Callers cannot bypass the current recipe binding.
	var checked := Timeline.validate(value, recipe, valid_snapshot)
	if not checked.ok:
		timeline_error = str(checked.error)
		return false
	_install_validated_timeline(checked.data)
	return true

func _install_validated_timeline(value: Dictionary) -> void:
	timeline_data = value
	timeline_cursor = 0
	timeline_initial_cursor = 0
	timeline_initial_total = 0
	timeline_result = "loaded"
	timeline_error = ""

func replay_timeline() -> bool:
	if timeline_recording or timeline_busy(): return false
	var checked := Timeline.validate(timeline_data, recipe, valid_snapshot)
	if not checked.ok:
		timeline_error = str(checked.error)
		return false
	_start_validated_timeline(checked.data, timeline_path)
	return true

func _start_validated_timeline(tape: Dictionary, path: String, reset_world: bool = true) -> void:
	# The panel may skip resetting only immediately after its canonical scene
	# switch, with the private worker result. Public replay always resets.
	if reset_world:
		var original := recipe.duplicate(true)
		configure(original)
	_restore_domain_settings(tape.initial)
	for gesture in tape.initial.gestures:
		timeline_initial_total += gesture.points.size() if gesture.has("points") else 1
	timeline_data = tape
	timeline_path = path
	timeline_replaying = true
	timeline_result = "replaying"

func cancel_timeline() -> bool:
	if not timeline_replaying: return false
	timeline_replaying = false
	timeline_result = "cancelled"
	timeline_error = "Replay stopped at initial sample %d/%d and event %d/%d; this is a partial state." % [timeline_initial_cursor, timeline_initial_total, timeline_cursor, timeline_data.events.size()]
	end_stroke()
	history.clear()
	redo_history.clear()
	_stop_audio()
	_refresh_visibility()
	return true

func present_timeline() -> bool:
	if not timeline_replaying: return false
	# A count cap and elapsed CPU budget keep cancellation responsive. A single
	# domain step remains indivisible; no minutes-long synchronous catch-up.
	var started := Time.get_ticks_usec()
	for batch in range(TIMELINE_BATCH_MAX):
		if batch > 0 and Time.get_ticks_usec() - started >= TIMELINE_FRAME_BUDGET_USEC: break
		if timeline_initial_cursor < timeline_initial_total:
			if not _advance_timeline_initial():
				timeline_replaying = false
				timeline_result = "initial intervention mismatch"
				timeline_error = "Initial intervention failed at sample %d; replay cannot be verified." % (timeline_initial_cursor + 1)
				return true
			continue
		if timeline_cursor >= timeline_data.events.size(): break
		var event: Dictionary = timeline_data.events[timeline_cursor]
		timeline_cursor += 1
		if event.kind == "gesture":
			if not _apply_gesture(event.gesture):
				timeline_replaying = false
				timeline_result = "intervention mismatch"
				timeline_error = "Recorded intervention failed at event %d; replay cannot be verified." % timeline_cursor
				return true
			if bool(event.extend):
				gestures[int(event.index)].points.append(event.gesture.point.duplicate())
			else:
				gestures.append(event.gesture.duplicate(true))
		else:
			var parameters: Dictionary = event.parameters
			_apply_tier(int(parameters.tier))
			enabled = event.enabled.duplicate()
			frozen = event.frozen.duplicate()
			last_parameters = parameters.duplicate()
			_reverse_frozen = bool(event.reverse)
			for index in range(DOMAINS.size()):
				_advance_domain(index, float(event.deltas[index]), parameters)
			ticks += 1
			_refresh_visibility()
	if timeline_initial_cursor < timeline_initial_total or timeline_cursor < timeline_data.events.size(): return false
	timeline_replaying = false
	timeline_result = "match" if timeline_digest() == timeline_data.digest and ticks == int(timeline_data.ticks) else "digest mismatch"
	if timeline_result != "match":
		timeline_error = "Replayed numerical state differs from the recorded digests; this take is not verified on this build."
	var final_state: Dictionary = timeline_data.final
	gestures = final_state.gestures.duplicate(true)
	_apply_tier(int(final_state.tier))
	selected = str(final_state.selected)
	isolated = bool(final_state.isolated)
	frozen = final_state.frozen.duplicate()
	enabled = final_state.enabled.duplicate()
	tool = str(final_state.tool)
	history.clear()
	redo_history.clear()
	_refresh_visibility()
	return true

func _advance_timeline_initial() -> bool:
	var source: Dictionary = timeline_data.initial.gestures[_timeline_initial_gesture]
	var sample_count: int = source.points.size() if source.has("points") else 1
	var sample: Array = source.points[_timeline_initial_sample] if source.has("points") else source.point
	var gesture := {"tool": source.tool, "point": sample.duplicate(), "strength": source.strength}
	if source.has("points"): gesture.points = [sample.duplicate()]
	# A stroke sample uses hosted semantics; legacy point records retain their
	# original standalone semantics. Neither path replays a preceding endpoint.
	if not _apply_gesture(gesture): return false
	if _timeline_initial_sample == 0:
		gestures.append(gesture.duplicate(true))
	else:
		gestures.back().points.append(sample.duplicate())
	timeline_initial_cursor += 1
	_timeline_initial_sample += 1
	if _timeline_initial_sample >= sample_count:
		_timeline_initial_sample = 0
		_timeline_initial_gesture += 1
	return true

func export_timeline(path: String = "user://living-world-timeline.json") -> bool:
	if timeline_recording or timeline_busy() or not timeline_data.has("digest"): return false
	var saved := Timeline.write(path, timeline_data)
	if not saved.ok:
		timeline_error = str(saved.error)
		return false
	timeline_path = str(saved.path)
	timeline_error = ""
	return true

func audio_available() -> bool:
	return active and is_instance_valid(living) and not str(living.config.get("world_profile", "")).is_empty()

func set_audio_enabled(value: bool) -> void:
	if timeline_busy(): return
	if audio_enabled == value: return
	_stop_audio()
	audio_enabled = value
	audio_model = EcoAudio.new()
	audio_previous_events = -1
	audio_previous_flux = 0.0

func _generate_audio() -> void:
	var life: Dictionary = living.coupling_observation()
	var ledger: Dictionary = living.world_ledger
	# Only these authoritative counters are needed; the full diagnostic metrics
	# scan recomputes all field totals and organism phase statistics.
	var event_count: int = living.world.births + living.world.deaths + int(living.propagules_germinated)
	var flux_total: float = float(ledger.get("resource_moved", 0.0))
	var event_delta := 0 if audio_previous_events < 0 else maxi(0, event_count - audio_previous_events)
	var flux_delta := 0.0 if audio_previous_events < 0 else maxf(0.0, flux_total - audio_previous_flux)
	audio_previous_events = event_count
	audio_previous_flux = flux_total
	var wind := Vector3.ZERO
	if is_instance_valid(field) and enabled.field:
		wind = field.sample_field(Vector3.ZERO)
	var density: float = float(optics.history_mean) if is_instance_valid(optics) and enabled.optical else 0.0
	var observation := {"population": float(living.world.organisms.size()) / 64.0, "resource": life.resource,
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
		if playback != null: _audio_completed_skips += playback.get_skips()
		audio_player.stop()
	audio_skips = _audio_completed_skips
	audio_queue.clear()
	# Muted history is not a new event burst on resume. Oscillator phase remains
	# continuous; only a scene/reset or explicit audio toggle replaces the model.
	audio_previous_events = -1
	audio_previous_flux = 0.0

func present_audio(allowed: bool) -> void:
	if not allowed or timeline_busy() or not _audio_tick_eligible or not audio_enabled or not audio_available() or frozen.living or not enabled.living or _reverse_frozen:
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
	audio_skips = _audio_completed_skips + playback.get_skips()

func _refresh_visibility() -> void:
	var nodes: Array = [field, living, optics]
	for i in range(DOMAINS.size()):
		if is_instance_valid(nodes[i]):
			nodes[i].visible = active and enabled[DOMAINS[i]] and (not isolated or selected == DOMAINS[i])
			if DOMAINS[i] == "living":
				# Numerical stepping temporarily sets node.visible=true even for
				# hidden domains. Publication uses this independent presentation
				# decision, retaining causal observations and flushing on reveal.
				living.set_presentation_enabled(nodes[i].visible)

func set_tier(value: int) -> void:
	if timeline_busy(): return
	_apply_tier(value)

func _apply_tier(value: int) -> void:
	tier = clampi(value, 0, 2)
	for node in [field, living, optics]:
		if is_instance_valid(node) and node.has_method("set_tier"): node.set_tier(tier)

func select_domain(value: String) -> void:
	if timeline_busy(): return
	if value in DOMAINS:
		selected = value
		_refresh_visibility()

func set_isolated(value: bool) -> void:
	if timeline_busy(): return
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
	if not active or timeline_busy() or operation not in TOOLS or operation == "navigate" or not point.is_finite() or not is_finite(strength): return false
	if gestures.size() >= MAX_GESTURES: return false
	var gesture := {"tool": operation, "point": [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0], "strength": clampf(strength, 0.0, 2.0)}
	if not _apply_gesture(gesture): return false
	_mark_timeline_continued()
	history.append(gestures.duplicate(true))
	if history.size() > 24: history.pop_front()
	redo_history.clear()
	gestures.append(gesture)
	_timeline_event({"kind": "gesture", "gesture": gesture.duplicate(true), "index": gestures.size() - 1, "extend": false})
	return true

func begin_stroke(operation: String, point: Vector3, strength: float = 0.8) -> bool:
	# A point list is one bounded authored/undo unit. A new mouse-down finalizes
	# any previous unit; it never reapplies its last sample.
	end_stroke()
	if not active or timeline_busy() or operation not in TOOLS or operation == "navigate" or not point.is_finite() or not is_finite(strength): return false
	if gestures.size() >= MAX_GESTURES: return false
	var sample := [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0]
	var gesture := {"tool": operation, "point": sample, "points": [sample.duplicate()], "strength": clampf(strength, 0.0, 2.0)}
	if not _apply_stroke_sample(operation, sample, float(gesture.strength)): return false
	_mark_timeline_continued()
	history.append(gestures.duplicate(true))
	if history.size() > 24: history.pop_front()
	redo_history.clear()
	gestures.append(gesture)
	_stroke_index = gestures.size() - 1
	_timeline_event({"kind": "gesture", "gesture": gesture.duplicate(true), "index": gestures.size() - 1, "extend": false})
	return true


func extend_stroke(point: Vector3) -> bool:
	if not active or timeline_busy() or not point.is_finite() or not is_stroke_active(): return false
	var gesture: Dictionary = gestures[_stroke_index]
	var sample := [clampf(point.x, -9.0, 9.0), clampf(point.y, -6.0, 6.0), 0.0]
	# Holding a stationary pointer does not consume the authored point budget.
	if sample == gesture.points.back(): return false
	if gesture.points.size() >= MAX_STROKE_POINTS:
		# Split at the next accepted point. The previous endpoint is already in
		# the prior chunk and must not be duplicated in either state or replay.
		return begin_stroke(str(gesture.tool), Vector3(float(sample[0]), float(sample[1]), 0.0), float(gesture.strength))
	if not _apply_stroke_sample(str(gesture.tool), sample, float(gesture.strength)): return false
	_mark_timeline_continued()
	gesture.points.append(sample)
	_timeline_event({"kind": "gesture", "gesture": {"tool": gesture.tool, "point": sample.duplicate(), "points": [sample.duplicate()], "strength": gesture.strength}, "index": _stroke_index, "extend": true})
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
	if timeline_busy(): return
	var saved := authored_snapshot()
	var data := recipe.duplicate(true)
	configure(data)
	_restore_settings(saved)

func undo(redo: bool = false) -> bool:
	if timeline_busy(): return false
	var source: Array = redo_history if redo else history
	var destination: Array = history if redo else redo_history
	if source.is_empty(): return false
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
	return true

func authored_snapshot() -> Dictionary:
	return {"schema": SCHEMA, "active": active, "recipe_id": str(recipe.get("id", "")), "tier": tier,
		"selected": selected, "isolated": isolated, "frozen": frozen.duplicate(), "enabled": enabled.duplicate(), "tool": tool, "gestures": gestures.duplicate(true)}

static func valid_snapshot(value: Variant, expected_id: String = "") -> bool:
	if _catalogue_living_modes.is_empty():
		for preset in Scenes.all():
			var candidate: Dictionary = preset.get("phenomena", {})
			_catalogue_living_modes[str(candidate.get("id", ""))] = str(candidate.get("living", {}).get("mode", ""))
	return _valid_snapshot_with_modes(value, expected_id, _catalogue_living_modes)

static func _valid_snapshot_with_modes(value: Variant, expected_id: String, modes: Dictionary) -> bool:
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
	var living_mode := str(modes.get(expected_id, ""))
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

func _restore_domain_settings(value: Dictionary) -> void:
	_apply_tier(int(value.tier))
	selected = str(value.selected)
	isolated = bool(value.isolated)
	frozen = value.frozen.duplicate()
	enabled = value.enabled.duplicate()
	tool = str(value.tool)
	_refresh_visibility()

func _restore_settings(value: Dictionary) -> void:
	_restore_domain_settings(value)
	gestures = value.gestures.duplicate(true)
	# This restore is synchronous: no intermediate sample can be presented.
	# Keep every numerical intervention and causal observation in order, then
	# publish the final living texture and instances once if the domain is shown.
	if is_instance_valid(living): living.set_presentation_enabled(false)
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
		"timeline": {"state": timeline_result, "events": timeline_data.get("events", []).size(), "cursor": timeline_cursor,
			"ticks": ticks, "recorded_ticks": timeline_data.get("ticks", 0),
			"importing": timeline_importing, "preparing_replay": timeline_preparing_replay,
			"import_cleanup_pending": timeline_import_cleanup_pending(), "validation_usec": timeline_import_validation_usec,
			"preparation_copy_usec": timeline_preparation_copy_usec,
			"initial_cursor": timeline_initial_cursor, "initial_total": timeline_initial_total, "error": timeline_error, "path": timeline_path},
		"audio": {"enabled": audio_enabled, "available": audio_available(), "blocks": audio_blocks, "queued": audio_queue.size(), "dropped": audio_dropped, "device_skips": audio_skips, "playing": is_instance_valid(audio_player) and audio_player.playing},
		"provenance": "Synthetic fields; donor ecology with explicit weather/deposition adapter; artistic optical mapping.",
		"history_scope": "Authored gestures restart on recall/undo. Irreversible histories freeze under reverse."}
