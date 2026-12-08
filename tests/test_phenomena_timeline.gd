extends SceneTree
## Independent JSON/file-boundary and replay lifecycle contracts.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
const Scenes = preload("res://phenomena/scenes.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []
var runtime
var bus
var tape: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func make(id: String):
	var result = Runtime.new()
	root.add_child(result)
	result.configure(Timeline.recipe_for(id))
	return result

func step(count: int = 1) -> void:
	for index in range(count): runtime.step({}, bus)

func replay_to_end(target) -> int:
	var frames := 0
	var limit: int = target.timeline_data.events.size() + target.timeline_initial_total + 1
	while target.timeline_replaying and frames <= limit:
		var before: int = target.timeline_cursor + target.timeline_initial_cursor
		target.present_timeline()
		if target.timeline_cursor + target.timeline_initial_cursor - before > Runtime.TIMELINE_BATCH_MAX:
			check(false, "Replay exceeded its per-frame event budget")
			break
		frames += 1
	return frames

func _run() -> void:
	runtime = make("estuary_succession")
	bus = Bus.new()
	runtime.register_targets(bus)
	check(runtime.perform("disturb", Vector3(1, 1, 0), 0.6), "Authored initial disturbance is accepted")
	check(runtime.begin_stroke("carve", Vector3(-2, 0, 0), 0.4), "Authored initial stroke begins")
	runtime.extend_stroke(Vector3(-1, 0, 0))
	runtime.end_stroke()
	check(runtime.begin_timeline(), "Portable tape starts from deterministic authored initial conditions")
	check(not runtime.begin_timeline(), "Duplicate record requests do not destroy an active recording")
	step(2)
	check(runtime.perform("resource", Vector3(2, -1, 0), 0.7), "Recorded source intervention changes living state")
	check(runtime.begin_stroke("disturb", Vector3(-2, 2, 0), 0.8), "Recorded stroke starts")
	check(runtime.extend_stroke(Vector3(-1, 2, 0)), "Recorded stroke extension retains its identity")
	runtime.end_stroke()
	bus.set_base("phenomena.flow", 1.35)
	step(2)
	bus.clocks.displacement.paused = true
	step()
	bus.clocks.displacement.paused = false
	bus.clocks.filament.rate = 2.5
	runtime.frozen.optical = true
	step()
	runtime.frozen.optical = false
	runtime.enabled.field = false
	step()
	runtime.enabled.field = true
	bus.clocks.filament.rate = -1.0
	step()
	bus.clocks.filament.rate = 1.0
	runtime.set_tier(0)
	runtime.select_domain("living")
	runtime.set_isolated(true)
	step(2)
	check(runtime.stop_timeline(), "Recording stops with final numerical digests")
	tape = runtime.timeline_data.duplicate(true)
	check(tape.events.size() == 13 and tape.ticks == 10, "Tape counts ten real ticks and three accepted intervention samples")
	var validation: Dictionary = Timeline.validate(tape, runtime.recipe, Runtime.valid_snapshot)
	check(validation.ok, "Recorded tape passes strict portable validation: " + str(validation.get("error", "")))
	var expected: Array = runtime.timeline_digest()
	var authored: Dictionary = runtime.authored_snapshot()
	var path := "user://timeline-contract.json"
	check(runtime.export_timeline(path), "Timeline saves to a caller-chosen path")
	var parsed: Dictionary = Runtime.prepare_timeline_file(path)
	check(parsed.ok, "Exported JSON reads and validates independently: " + str(parsed.get("error", "")))
	check(parsed.get("data", {}).get("events", [{}])[0].get("parameters", {}).get("tier") is int, "JSON tier is normalized back to the live integer type")
	var restored = make("estuary_succession")
	var before: Array = restored.timeline_digest()
	check(restored.import_timeline(path) and restored.timeline_digest() == before, "Loading a valid tape stores it without changing numerical state")
	check(restored.replay_timeline(), "A fresh runtime can replay an imported timeline")
	var frames := replay_to_end(restored)
	check(restored.timeline_result == "match" and restored.timeline_digest() == expected, "Fresh-runtime JSON round trip reproduces all three digests")
	check(restored.authored_snapshot() == authored and not restored.is_stroke_active(), "Replay restores final authored identities, tier, isolation and closed pointer state")
	receipts.append({"case": "portable-roundtrip", "events": tape.events.size(), "ticks": tape.ticks,
		"replay_batches": frames, "digests": restored.timeline_digest(), "file_bytes": FileAccess.get_file_as_bytes(path).size()})
	_cancel_and_mutation(restored)
	_rejections(restored)
	_maximum_format()
	_file_contracts(restored)
	restored.free()
	_audio_lifecycle()
	runtime.free()
	_field_only()
	_terminal_controls()
	_binary64_matrix()
	print("PHENOMENA_TIMELINE_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Actual Godot JSON/file validation, independent runtime numerical reconstruction and audio lifecycle. Device playback and cross-engine identity are not claimed."}))
	quit(0 if failures.is_empty() else 1)

func _cancel_and_mutation(target) -> void:
	check(target.replay_timeline(), "A completed imported take can replay again")
	target.present_timeline()
	var before: Array = target.timeline_digest()
	var settings: Dictionary = target.authored_snapshot()
	target.set_tier(2)
	target.select_domain("optical")
	target.set_isolated(not target.isolated)
	target.undo()
	target.restart()
	check(not target.perform("disturb", Vector3.ZERO) and target.timeline_digest() == before and target.authored_snapshot() == settings,
		"Runtime authoring, reset, undo and domain settings cannot alter active replay")
	check(not target.import_prepared_timeline(tape) and not target.begin_timeline(), "Import and recording refuse to replace an active replay")
	check(target.cancel_timeline() and not target.timeline_replaying and target.timeline_result == "cancelled", "Cancellation returns promptly with a labelled partial state")
	check(target.timeline_data.digest == tape.digest and target.timeline_digest() == before, "Cancel preserves both the original tape and the actual partial result")
	check(target.replay_timeline(), "A cancelled tape can restart from its recorded beginning")
	replay_to_end(target)
	check(target.timeline_result == "match", "Cancellation does not corrupt later reconstruction")

func reject(target, candidate: Dictionary, label: String) -> void:
	var before: Array = target.timeline_digest()
	var settings: Dictionary = target.authored_snapshot()
	var retained: Dictionary = target.timeline_data.duplicate(true)
	check(not target.import_prepared_timeline(candidate) and target.timeline_digest() == before
		and target.authored_snapshot() == settings and target.timeline_data == retained and not target.timeline_error.is_empty(), label)

func _rejections(target) -> void:
	var invalid: Dictionary
	for change in [["schema", "xenovection.living-world-timeline.v1"], ["model", "unknown"], ["engine", "0.0.0"],
		["recipe_hash", "0".repeat(64)], ["seed", 1], ["truncated", true], ["ticks", 11], ["ticks", 1.5]]:
		invalid = tape.duplicate(true)
		invalid[change[0]] = change[1]
		reject(target, invalid, "Atomic rejection of incompatible " + str(change[0]) + ": " + str(change[1]))
	invalid = tape.duplicate(true)
	invalid.extra = "untrusted"
	reject(target, invalid, "Unknown top-level fields cannot enter a portable tape")
	invalid = tape.duplicate(true)
	invalid.final.gestures = []
	reject(target, invalid, "Final authored history must equal reconstructed event history")
	for malformed in [[], ["bad", "bad", "bad"], [1, 2, 3], ["x".repeat(64), "0".repeat(64), "0".repeat(64)]]:
		invalid = tape.duplicate(true)
		invalid.digest = malformed
		reject(target, invalid, "Malformed numerical digests are refused: " + str(malformed))
	for malformed in [null, 4, [], {"kind": "execute", "script": "res://main.gd"}]:
		invalid = tape.duplicate(true)
		invalid.events[0] = malformed
		reject(target, invalid, "Only known structured events can be imported: " + str(malformed))
	for malformed in [NAN, INF, -1.0, 3.0, "1.0", true]:
		invalid = tape.duplicate(true)
		invalid.events[0].parameters.flow = malformed
		reject(target, invalid, "Nonfinite, out-of-range or wrongly typed macro is refused: " + str(malformed))
	invalid = tape.duplicate(true)
	invalid.events[0].parameters.erase("storm")
	reject(target, invalid, "Missing effective macro is refused before mutation")
	for malformed in [[0.1], [-0.1, 0.0, 0.0], [1.0, 0.0, 0.0], [NAN, 0.0, 0.0], ["0.0", 0.0, 0.0]]:
		invalid = tape.duplicate(true)
		invalid.events[0].deltas = malformed
		reject(target, invalid, "Invalid domain time deltas are refused: " + str(malformed))
	invalid = tape.duplicate(true)
	invalid.events[0].frozen.field = true
	reject(target, invalid, "A frozen domain cannot receive a positive delta")
	invalid = tape.duplicate(true)
	invalid.events[0].enabled = {"field": true}
	reject(target, invalid, "Partial enable maps are refused")
	invalid = tape.duplicate(true)
	invalid.events[2].index = 0
	reject(target, invalid, "Out-of-order authored identities are refused")
	for malformed in [[0.0, 0.0, 1.0], [0.0, 7.0, 0.0], ["x", 0, 0], 3, {}, null]:
		invalid = tape.duplicate(true)
		invalid.events[4].gesture.point = malformed
		invalid.events[4].gesture.points = [malformed]
		reject(target, invalid, "Malformed stroke extension rejects atomically: " + str(malformed))
	invalid = tape.duplicate(true)
	invalid.events[4].gesture.tool = "carve"
	reject(target, invalid, "Stroke extension cannot change tools silently")
	invalid = tape.duplicate(true)
	invalid.events.resize(Timeline.MAX_EVENTS + 1)
	reject(target, invalid, "Over-budget event tapes are rejected before walking event data")
	for malformed in ["", "xyz", "-" + str(tape.f64_le).substr(1), str(tape.f64_le) + "00", "000000000000f87f" + str(tape.f64_le).substr(16), "0000000000000000" + str(tape.f64_le).substr(16)]:
		invalid = tape.duplicate(true)
		invalid.f64_le = malformed
		reject(target, invalid, "Malformed, nonfinite or contradictory exact sidecar is rejected: " + str(malformed).substr(0, 32))
	invalid = tape.duplicate(true)
	invalid.digest[0] = "0".repeat(64)
	check(target.import_prepared_timeline(invalid) and target.replay_timeline(), "A well-formed altered expected digest is evaluated by real replay")
	replay_to_end(target)
	check(target.timeline_result == "digest mismatch" and not target.timeline_error.is_empty(), "Numerical disagreement is reported rather than labelled a match")
	check(target.import_prepared_timeline(tape), "The valid take remains loadable after an adverse replay result")

func _file_contracts(target) -> void:
	var path := "user://timeline-contract-copy.json"
	check(target.export_timeline(path), "Initial atomic file save succeeds")
	var first := FileAccess.get_file_as_string(path)
	check(target.export_timeline(path) and FileAccess.get_file_as_string(path + ".bak") == first, "Replacing a timeline preserves the previous exact file as a backup")
	var bad := FileAccess.open("user://timeline-malformed.json", FileAccess.WRITE)
	bad.store_string("{\"schema\": broken}")
	bad.close()
	var before: Array = target.timeline_digest()
	var retained: Dictionary = target.timeline_data.duplicate(true)
	check(not target.import_timeline("user://timeline-malformed.json") and target.timeline_digest() == before
		and target.timeline_data == retained, "Malformed JSON refuses without scene or tape mutation")
	bad = FileAccess.open("user://timeline-oversized.json", FileAccess.WRITE)
	bad.seek(Timeline.MAX_BYTES)
	bad.store_8(32)
	bad.close()
	check(not Runtime.prepare_timeline_file("user://timeline-oversized.json").ok, "File size is checked before JSON allocation")
	check(not Runtime.prepare_timeline_file("user://missing-timeline-contract.json").ok, "Missing file reports a read failure")
	check(not target.export_timeline("user://missing-directory/timeline.json") and not target.timeline_error.is_empty(), "Failed writes return a useful error")
	for filename in ["timeline-contract.json", "timeline-contract.json.bak", "timeline-contract-copy.json", "timeline-contract-copy.json.bak", "timeline-malformed.json", "timeline-oversized.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + filename))

func _maximum_format() -> void:
	# Exercise the maximum valid envelope independently of numerical execution.
	# A plausible digest is not treated as proof; real replay checks it later.
	var maximum: Dictionary = tape.duplicate(true)
	maximum.initial.gestures = []
	maximum.final.gestures = []
	maximum.events = []
	for stroke in range(Runtime.MAX_GESTURES):
		var points: Array = []
		for sample in range(Runtime.MAX_STROKE_POINTS):
			var point := [float(sample % 29) * 0.25 - 3.5, float(stroke % 16) * 0.3 - 2.4, 0.0]
			points.append(point)
			maximum.events.append({"kind": "gesture", "index": stroke, "extend": sample > 0,
				"gesture": {"tool": "disturb", "point": point, "points": [point], "strength": 0.7}})
		maximum.final.gestures.append({"tool": "disturb", "point": points[0], "points": points, "strength": 0.7})
	maximum.ticks = Timeline.MAX_EVENTS - maximum.events.size()
	var tick_event: Dictionary = tape.events[0]
	while maximum.events.size() < Timeline.MAX_EVENTS:
		maximum.events.append(tick_event.duplicate(true))
	maximum = Timeline.seal(maximum)
	var encoded := JSON.stringify(maximum, "", false, true)
	check(encoded.to_utf8_buffer().size() <= Timeline.MAX_BYTES, "The full event and stroke budgets fit the advertised file envelope")
	var started := Time.get_ticks_usec()
	var checked: Dictionary = Timeline.validate(maximum, runtime.recipe, Runtime.valid_snapshot)
	var elapsed := Time.get_ticks_usec() - started
	check(checked.ok, "A maximum 20,000-event, 2,048-sample authored envelope validates without quadratic prefix copies: " + str(checked.get("error", "")))
	receipts.append({"case": "maximum-format-only", "events": maximum.events.size(), "stroke_samples": 2048,
		"bytes": encoded.to_utf8_buffer().size(), "validation_usec": elapsed,
		"scope": "Validation cost witness; synthetic final digest is not executed or claimed as matching."})

func _audio_lifecycle() -> void:
	runtime.configure(Timeline.recipe_for("estuary_succession"))
	bus = Bus.new()
	runtime.register_targets(bus)
	runtime.set_audio_enabled(true)
	step(3)
	check(runtime.audio_blocks == 3 and runtime.audio_queue.size() == 3, "Three eligible living ticks prepare bounded audio blocks")
	for condition in ["global", "clock_pause", "clock_zero", "clock_reverse", "frozen", "disabled", "force"]:
		bus.paused = condition == "global"
		bus.clocks.displacement.paused = condition == "clock_pause"
		bus.clocks.displacement.rate = 0.0 if condition == "clock_zero" else (-1.0 if condition == "clock_reverse" else 1.0)
		runtime.frozen.living = condition == "frozen"
		runtime.enabled.living = condition != "disabled"
		var blocks: int = runtime.audio_blocks
		runtime.step({}, bus, condition == "force")
		runtime.present_audio(true)
		check(runtime.audio_blocks == blocks and runtime.audio_queue.is_empty() and runtime.audio_previous_events == -1,
			"Ineligible living time stops PCM and clears stale event baseline: " + condition)
	bus.paused = false
	bus.clocks.displacement.paused = false
	bus.clocks.displacement.rate = 1.0
	runtime.frozen.living = false
	runtime.enabled.living = true
	var blocks: int = runtime.audio_blocks
	step()
	check(runtime.audio_blocks == blocks + 1 and runtime.audio_queue.size() == 1, "Eligible resume starts a fresh bounded audio queue")

func _field_only() -> void:
	var target = make("vortex_lattice")
	var controls = Bus.new()
	target.register_targets(controls)
	check(target.timeline_available() and not target.audio_available() and target.begin_timeline(), "Field-only inherited scenes can record without ecological audio")
	target.step({}, controls)
	target.perform("vortex", Vector3.ZERO, 0.8)
	target.step({}, controls)
	target.stop_timeline()
	var expected: Array = target.timeline_digest()
	check(target.replay_timeline(), "Field-only tape validates absent living-domain digest and deltas")
	replay_to_end(target)
	check(target.timeline_result == "match" and target.timeline_digest() == expected, "Inherited field-only scene reconstructs both present domains")
	target.free()

func random_unit(rng: RandomNumberGenerator) -> float:
	# Randomize all 52 mantissa bits rather than sampling the engine's float32
	# randf API. The result is an exactly representable number in [0, 1).
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_u64(0, 0x3ff0000000000000 | (int(rng.randi()) << 20) | (int(rng.randi()) & 0xfffff))
	return bytes.decode_double(0) - 1.0

func _terminal_controls() -> void:
	for id in ["vortex_lattice", "estuary_succession", "colony_front"]:
		for tick_count in [0, 2]:
			var target = make(id)
			var controls = Bus.new()
			target.register_targets(controls)
			target.begin_timeline()
			for tick in range(tick_count): target.step({}, controls)
			# No tick follows these controls. They still belong to the held final
			# authoring state even though they do not alter numerical histories.
			target.set_tier(2)
			target.frozen.field = true
			target.enabled.optical = false
			target.select_domain("living")
			target.set_isolated(true)
			target.tool = "carve"
			target.stop_timeline()
			var settings: Dictionary = target.authored_snapshot()
			var expected: Array = target.timeline_digest()
			check(target.replay_timeline(), "Terminal controls validate with %d prior ticks: %s" % [tick_count, id])
			replay_to_end(target)
			check(target.timeline_result == "match" and target.authored_snapshot() == settings and target.timeline_digest() == expected,
				"Terminal tier, freeze, enable, isolation and tool state restore without a following tick: " + id)
			target.free()

func _binary64_matrix() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12082026
	var scalar_count := 0
	var decimal_mismatches := 0
	var matrix: Array = []
	var path := "user://timeline-binary64-matrix.json"
	for id in Scenes.IDS:
		var original = make(id)
		var controls = Bus.new()
		original.register_targets(controls)
		original.perform("disturb", Vector3(1.3, -0.7, 0.0), random_unit(rng) * 2.0)
		original.begin_timeline()
		for tick in range(12):
			for key in Scenes.MACROS:
				controls.set_base("phenomena." + key, random_unit(rng) * float(Scenes.MACROS[key][2]))
			for clock in ["filament", "displacement", "normal"]:
				controls.clocks[clock].rate = 0.1 + random_unit(rng) * 3.9
			original.step({}, controls)
			if tick == 2:
				original.begin_stroke("disturb", Vector3(-1.7, 0.4, 0.0), random_unit(rng) * 2.0)
				original.extend_stroke(Vector3(-1.1, 0.6, 0.0))
				original.end_stroke()
		original.stop_timeline()
		var expected: Array = original.timeline_digest()
		var numbers: PackedFloat64Array = Timeline.numeric_values(original.timeline_data)
		scalar_count += numbers.size()
		original.export_timeline(path)
		var raw := Timeline.read(path)
		var decimal: PackedFloat64Array = Timeline.numeric_values(raw.data)
		for index in range(numbers.size()):
			var a := PackedByteArray()
			var b := PackedByteArray()
			a.resize(8)
			b.resize(8)
			a.encode_double(0, numbers[index])
			b.encode_double(0, decimal[index])
			if a != b: decimal_mismatches += 1
		var prepared := Runtime.prepare_timeline_file(path)
		check(prepared.ok and Timeline.numeric_values(prepared.get("data", original.timeline_data)).to_byte_array() == numbers.to_byte_array(),
			"All random binary64 inputs survive an actual file round trip: " + id)
		var restored = make(id)
		var started: bool = prepared.ok and restored.import_prepared_timeline(prepared.data) and restored.replay_timeline()
		var batches := replay_to_end(restored) if started else 0
		check(started and restored.timeline_result == "match" and restored.timeline_digest() == expected,
			"Random clocks, macros and intervention strength reconstruct exact continuation state: " + id)
		var verified_result: String = restored.timeline_result
		for future in range(7):
			original.step({}, controls)
			restored.step({}, controls)
		check(original.timeline_digest() == restored.timeline_digest(), "Equal future input continues identically after file replay: " + id)
		matrix.append({"id": id, "scalars": numbers.size(), "batches": batches, "result": verified_result,
			"after_future_input": restored.timeline_result})
		original.free()
		restored.free()
	check(decimal_mismatches > 0, "Independent decimal-only control reproduces the engine's binary64 JSON loss")
	receipts.append({"case": "all-scenes-binary64-file-roundtrip", "scalars": scalar_count,
		"decimal_only_mismatches": decimal_mismatches, "exact_sidecar_mismatches": 0 if failures.is_empty() else -1,
		"scenes": matrix})
	for suffix in ["", ".bak"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
