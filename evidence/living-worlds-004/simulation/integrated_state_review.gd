extends SceneTree
const World = preload("res://ecology/world.gd")
const Cached = preload("res://phenomena/cached_world.gd")
const Flux = preload("res://phenomena/conservative_flux.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func _cache_instances() -> void:
	var a = Cached.new()
	var b = Cached.new()
	var ra = World.new()
	var rb = World.new()
	var shared: Dictionary = World.initial_config(3, 9324)
	for node in [a, b, ra, rb]: check(node.reset(shared), "Shared candidate reset")
	shared.sources[0][0] = 0.0
	check(a.config == b.config and a.config.sources[0][0] != shared.sources[0][0], "Caller mutation cannot alias either owned configuration")
	for tick in range(90):
		if tick == 3:
			for node in [a, ra]: node.config.sources[0][0] = 0.99
		if tick == 7:
			for node in [b, rb]: node.config.sources.clear()
		if tick == 11:
			for node in [a, ra]: node.config.sources.reverse()
		if tick == 17:
			for node in [b, rb]: node.config.sources = [[0.0, 1.0, -1.0], [1.0, 0.0, 1.0]]
		if tick == 23:
			for node in [a, ra]: node.apply_parameter("resource", 0.0)
		if tick == 29:
			for node in [a, ra]: node.apply_parameter("resource", 2.0)
		if tick == 41:
			var reset: Dictionary = World.initial_config(4, 4421)
			for node in [a, ra]: check(node.reset(reset), "New preset/seed reset preserves independent ownership")
		if tick == 59:
			var before: String = a.digest()
			var rejected: Dictionary = World.initial_config(4, 2)
			rejected.sources.append([NAN, 0.0, 1.0])
			check(not a.reset(rejected) and a.digest() == before, "Rejected reset leaves the live cached state intact")
		for node in ([a, rb, b, ra] if tick % 2 else [b, ra, a, rb]): node.step()
		check(a.digest() == ra.digest() and b.digest() == rb.digest(), "Interleaved cached instances retain independent donor parity %d" % tick)
	check(a.source_cache_builds == 4 and b.source_cache_builds == 3, "Only each instance's own source edits rebuild its cache")

func _data(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var result := {"r": PackedFloat32Array(), "s": PackedFloat32Array(), "d": PackedFloat32Array(), "w": PackedVector2Array()}
	for i in range(1024):
		result.r.append(rng.randf())
		result.s.append(rng.randf())
		result.d.append(rng.randf())
	for i in range(64): result.w.append(Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)))
	return result

func _flux_instances() -> void:
	var owners := [Flux.new(), Flux.new()]
	var actual := [_data(92), _data(13)]
	var reference := [actual[0].duplicate(true), actual[1].duplicate(true)]
	for tick in range(36):
		for index in ([0, 1] if tick % 2 else [1, 0]):
			var a: Dictionary = actual[index]
			var r: Dictionary = reference[index]
			var scale_value: float = [0.0, 0.5, 1000.0, -1.0][tick % 4]
			var feedback := tick % 3 == 0
			var measured: Dictionary = owners[index].transport_cached(a.r, a.s, a.d, a.w, 32, scale_value, feedback)
			var expected: Dictionary = Flux.transport(r.r, r.s, r.d, r.w, 32, scale_value, feedback)
			check(a.r == r.r and a.s == r.s and measured == expected, "Interleaved owner scratch, invalid/no-op and large flux %d/%d" % [tick, index])

func _runtime() -> void:
	var audio = Runtime.new()
	var silent = Runtime.new()
	root.add_child(audio)
	root.add_child(silent)
	for target in [audio, silent]: target.configure(Timeline.recipe_for("estuary_succession"))
	var bus = Bus.new()
	audio.register_targets(bus)
	audio.set_audio_enabled(true)
	audio.select_domain("field")
	audio.set_isolated(true)
	check(audio.begin_timeline() and silent.begin_timeline(), "Audio and silent baseline recordings start")
	for tick in range(12):
		for target in [audio, silent]:
			target.frozen.living = tick in [2, 3]
			target.enabled.living = tick not in [5, 6]
			target.enabled.field = tick != 8
			if tick == 9: check(target.perform("disturb", Vector3(-2, 1, 0), 0.8), "Shared intervention during lifecycle recording")
			target.step({}, bus)
		check(audio.timeline_digest() == silent.timeline_digest(), "Audio and hidden publication do not change causal state %d" % tick)
		if tick in [2, 3, 5, 6]:
			audio.present_audio(true)
			check(audio.audio_queue.is_empty() and audio.audio_previous_events == -1 and not audio._audio_tick_eligible, "Frozen/disabled time stops and resets audio baseline %d" % tick)
		check(not audio.living.presentation_enabled, "Isolation remains an independent publication gate %d" % tick)
	audio.select_domain("living")
	audio.set_isolated(false)
	check(audio.living.presentation_enabled and not audio.living.metrics().publication_pending, "Reveal flushes pending state after actual progression")
	check(audio.stop_timeline() and silent.stop_timeline(), "Both lifecycle takes stop")
	var expected: Array = audio.timeline_digest()
	var tape: Dictionary = audio.timeline_data.duplicate(true)
	check(audio.replay_timeline() and audio.audio_queue.is_empty() and not audio._audio_tick_eligible, "Replay immediately discards queued live PCM")
	audio.set_audio_enabled(false)
	check(audio.audio_enabled, "Audio toggle cannot mutate active replay preference")
	audio.present_timeline()
	audio.present_audio(true)
	check(audio.audio_blocks == 0 and audio.audio_queue.is_empty(), "Replay cannot generate or retain live audio")
	check(audio.cancel_timeline() and audio.audio_queue.is_empty(), "Cancellation remains silent")
	var eligible: bool = audio.enabled.living and not audio.frozen.living
	audio.step({}, bus)
	check(audio._audio_tick_eligible == eligible and audio.audio_blocks == (1 if eligible else 0), "An ordinary step after cancellation respects the partial state's enable/freeze flags")
	audio.present_audio(false)
	audio.frozen.living = false
	audio.enabled.living = true
	var before_blocks: int = audio.audio_blocks
	audio.step({}, bus)
	check(audio._audio_tick_eligible and audio.audio_queue.size() == 1 and audio.audio_blocks == before_blocks + 1, "Explicit unfreeze and ordinary step after cancellation starts one fresh audio block")
	check(audio.timeline_data == tape and audio.replay_timeline(), "Cancellation/resume leaves the original tape replayable")
	while audio.timeline_replaying:
		audio.present_timeline()
		audio.present_audio(true)
		check(audio.audio_blocks == 0 and audio.audio_queue.is_empty(), "Every replay batch remains silent")
	check(audio.timeline_result == "match" and audio.timeline_digest() == expected, "Enable/freeze/hidden-domain replay retains exact continuation")
	check(audio.living.presentation_enabled and not audio.living.metrics().publication_pending, "Completed replay restores final visible presentation")
	audio.step({}, bus)
	check(audio.audio_blocks == 1 and audio.audio_queue.size() == 1, "Explicit ordinary step after completion resumes fresh PCM")
	audio.free()
	silent.free()

func _run() -> void:
	_cache_instances()
	_flux_instances()
	_runtime()
	print("INTEGRATED_STATE_REVIEW_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "source_head": "15d94ea27c327e487cf3dcfe54d95c41d790e25a", "scope": "Read-only integration review; interleaved ownership/invalidation, numerical/audio independence, replay enable/freeze/isolation/cancel/resume. No performance or device-playback claims."}))
	quit(0 if failures.is_empty() else 1)
