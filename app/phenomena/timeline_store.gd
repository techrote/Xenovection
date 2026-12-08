extends RefCounted
## Portable numerical input tapes. No executable paths, arbitrary recipes or
## serialized Objects are accepted. Validation finishes before live mutation.
const Scenes = preload("res://phenomena/scenes.gd")
const SCHEMA := "xenovection.living-world-timeline.v2"
const MODEL := "living-worlds-004-v1"
const MAX_EVENTS := 20000
const MAX_BYTES := 16 * 1024 * 1024
const MAX_EXACT_VALUES := MAX_EVENTS * 14 + 2 * 64 * 100
const DOMAINS := ["field", "living", "optical"]
const SNAPSHOT_KEYS := ["schema", "active", "recipe_id", "tier", "selected", "isolated", "frozen", "enabled", "tool", "gestures"]

static func engine_version() -> String:
	var version := Engine.get_version_info()
	return "%d.%d.%d+%s" % [version.major, version.minor, version.patch, str(version.get("hash", "custom"))]

static func recipe_fingerprint(recipe: Dictionary) -> String:
	return JSON.stringify(recipe, "", true, true).sha256_text()

static func recipe_for(id: String) -> Dictionary:
	for preset in Scenes.all():
		if str(preset.phenomena.id) == id:
			return preset.phenomena.duplicate(true)
	return {}

static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return _fail("Could not open timeline: " + error_string(FileAccess.get_open_error()))
	var length := file.get_length()
	if length < 2 or length > MAX_BYTES:
		file.close()
		return _fail("Timeline must contain between 2 bytes and 16 MiB")
	# Read no more than the size already admitted. A file growing concurrently
	# must not bypass the advertised allocation bound while a worker reads it.
	var bytes := file.get_buffer(length)
	var read_error := file.get_error()
	var stable_length := file.get_length() == length and bytes.size() == length
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return _fail("Could not read the complete timeline")
	if not stable_length: return _fail("Timeline size changed while reading; choose the file again")
	var text := bytes.get_string_from_utf8()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return _fail("Invalid JSON at line %d: %s" % [parser.get_error_line(), parser.get_error_message()])
	return {"ok": true, "data": parser.data}

static func seal(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	var values := numeric_values(result)
	var bytes := PackedByteArray()
	bytes.resize(values.size() * 8)
	for index in range(values.size()): bytes.encode_double(index * 8, values[index])
	result.f64_le = bytes.hex_encode()
	return result

static func validate(value: Variant, recipe: Dictionary, snapshot_validator: Callable) -> Dictionary:
	# Readable decimal fields are still structurally and semantically checked.
	# Godot's JSON decimal parser can move a binary64 value by one ULP, so the
	# bounded little-endian sidecar is authoritative for all replaying scalars.
	var shape := _validate_decoded(value, recipe, snapshot_validator)
	if not shape.ok: return shape
	var data: Dictionary = shape.data
	var exact: Variant = data.get("f64_le")
	if not exact is String or exact.length() > MAX_EXACT_VALUES * 16:
		return _fail("Invalid exact numeric sidecar")
	var count := numeric_values(data).size()
	if exact.length() != count * 16 or (not exact.is_empty() and (not exact.is_valid_hex_number(false) or exact.begins_with("-") or exact.begins_with("+"))):
		return _fail("Exact numeric sidecar has invalid hexadecimal content or scalar count")
	var bytes: PackedByteArray = exact.hex_decode()
	if bytes.size() != count * 8: return _fail("Could not decode the exact numeric sidecar")
	var cursor := {"bytes": bytes, "offset": 0, "error": ""}
	if not _restore_exact(data, cursor): return _fail(str(cursor.error))
	# Bounds and ordered gesture equality are rechecked on decoded exact values;
	# a finite decimal cannot conceal an out-of-domain binary payload.
	return _validate_decoded(data, recipe, snapshot_validator)

static func _validate_decoded(value: Variant, recipe: Dictionary, snapshot_validator: Callable) -> Dictionary:
	if not value is Dictionary: return _fail("Timeline must be a JSON object")
	if value.get("schema", "") != SCHEMA:
		return _fail("Unsupported timeline version; v1 exports are evidence only. Record a new v2 timeline.")
	if not _keys(value, ["schema", "model", "engine", "recipe_hash", "seed", "initial", "events", "truncated", "final", "digest", "ticks", "f64_le"]):
		return _fail("Timeline fields are missing or unknown")
	if value.model != MODEL: return _fail("Timeline belongs to a different numerical model version")
	if value.engine != engine_version():
		return _fail("Timeline requires a different Godot build; this build is " + engine_version())
	if recipe.is_empty() or value.recipe_hash != recipe_fingerprint(recipe):
		return _fail("Timeline recipe differs from this application's catalogue")
	if not _integer(value.seed, 0, 2147483647) or int(value.seed) != int(recipe.get("seed", -1)):
		return _fail("Timeline seed differs from its recipe")
	var id := str(recipe.get("id", ""))
	for key in ["initial", "final"]:
		if not value[key] is Dictionary or not _keys(value[key], SNAPSHOT_KEYS) or not snapshot_validator.call(value[key], id):
			return _fail("Invalid " + key + " authored settings")
		for gesture in value[key].gestures:
			if not _gesture_keys(gesture): return _fail("Unknown authored gesture fields")
	if not value.truncated is bool or value.truncated:
		return _fail("A truncated timeline cannot reproduce its final state")
	if not value.events is Array or value.events.size() > MAX_EVENTS:
		return _fail("Timeline exceeds the 20,000-event budget")
	if not _integer(value.ticks, 0, MAX_EVENTS): return _fail("Invalid recorded tick count")
	if not value.digest is Array or value.digest.size() != 3: return _fail("Expected three numerical state digests")
	for index in range(DOMAINS.size()):
		var digest: Variant = value.digest[index]
		if not digest is String: return _fail("State digest must be text")
		if recipe.get(DOMAINS[index], {}).is_empty():
			if not digest.is_empty(): return _fail("Digest supplied for an absent domain")
		elif not _sha256(digest): return _fail("Invalid numerical state digest")
	var normalized: Dictionary = value.duplicate(true)
	normalized.seed = int(value.seed)
	normalized.ticks = int(value.ticks)
	normalized.initial.tier = int(value.initial.tier)
	normalized.final.tier = int(value.final.tier)
	var authored: Array = value.initial.gestures.duplicate(true)
	var tick_count := 0
	for index in range(value.events.size()):
		var event: Variant = value.events[index]
		if not event is Dictionary: return _event_fail(index, "event must be an object")
		match event.get("kind", ""):
			"tick":
				if not _keys(event, ["kind", "parameters", "deltas", "enabled", "frozen", "reverse"]):
					return _event_fail(index, "tick fields are missing or unknown")
				if not event.parameters is Dictionary or event.parameters.size() != Scenes.MACROS.size() + 1 or not _integer(event.parameters.get("tier"), 0, 2):
					return _event_fail(index, "invalid effective parameters")
				# JSON numbers have one type. Rebuild the same typed, ordered input
				# dictionary as live stepping before any digest-bearing simulation.
				var parameters := {"tier": int(event.parameters.tier)}
				for key in Scenes.MACROS:
					var bounds: Array = Scenes.MACROS[key]
					if not _number(event.parameters.get(key), float(bounds[1]), float(bounds[2])):
						return _event_fail(index, "out-of-range macro " + key)
					parameters[key] = float(event.parameters[key])
				if not _flags(event.enabled) or not _flags(event.frozen) or not event.reverse is bool:
					return _event_fail(index, "invalid enable/freeze/reverse flags")
				if not event.deltas is Array or event.deltas.size() != 3:
					return _event_fail(index, "expected three domain deltas")
				var deltas: Array = []
				for domain_index in range(DOMAINS.size()):
					var domain: String = DOMAINS[domain_index]
					var delta: Variant = event.deltas[domain_index]
					if not _number(delta, 0.0, 4.0 / 30.0): return _event_fail(index, "out-of-range domain delta")
					if float(delta) != 0.0 and (recipe.get(domain, {}).is_empty() or not event.enabled[domain] or event.frozen[domain]):
						return _event_fail(index, "inactive domain cannot advance")
					deltas.append(float(delta))
				normalized.events[index].parameters = parameters
				normalized.events[index].deltas = deltas
				tick_count += 1
			"gesture":
				if not _keys(event, ["kind", "gesture", "index", "extend"]):
					return _event_fail(index, "gesture fields are missing or unknown")
				if not _integer(event.index, 0, 63) or not event.extend is bool or not event.gesture is Dictionary or not _gesture_keys(event.gesture):
					return _event_fail(index, "invalid authored gesture event")
				var gesture: Dictionary = event.gesture
				# Only the gesture list changes. Recopying all preceding strokes for
				# every sample would turn a bounded tape into quadratic validation.
				var single: Dictionary = value.initial.duplicate()
				single.gestures = [gesture]
				if not snapshot_validator.call(single, id): return _event_fail(index, "malformed gesture sample")
				if event.extend:
					if int(event.index) != authored.size() - 1 or authored.is_empty() or not authored.back().has("points"):
						return _event_fail(index, "extension has no active stroke")
					if not gesture.get("points") is Array or gesture.points.size() != 1 or gesture.get("tool") != authored.back().tool or gesture.get("strength") != authored.back().strength:
						return _event_fail(index, "extension does not match its stroke")
					if gesture.get("point") != gesture.points[0] or gesture.points[0] == authored.back().points.back():
						return _event_fail(index, "invalid or repeated stroke sample")
					if authored.back().points.size() >= 32: return _event_fail(index, "stroke point budget exceeded")
					authored.back().points.append(gesture.points[0].duplicate())
				else:
					if int(event.index) != authored.size(): return _event_fail(index, "authored gesture index is out of order")
					if gesture.has("points") and (not gesture.points is Array or gesture.points.size() != 1):
						return _event_fail(index, "a live stroke starts with exactly one sample")
					authored.append(gesture.duplicate(true))
				# Final authored validation already checks all cumulative plant,
				# source and stroke budgets. Events append only, and must exactly
				# reconstruct that final list; no hidden remove can evade its caps.
				normalized.events[index].index = int(event.index)
			_:
				return _event_fail(index, "unknown event kind")
	if tick_count != int(value.ticks): return _fail("Recorded tick count does not match the event stream")
	if authored != value.final.gestures: return _fail("Final authored gestures do not match the event stream")
	return {"ok": true, "data": normalized, "recipe_id": id}

static func numeric_values(value: Dictionary) -> PackedFloat64Array:
	# Fixed schema order, independent of JSON object-key order. Integer identity
	# fields are bounded below 2^31 and are normalized separately.
	var result := PackedFloat64Array()
	for gesture in value.initial.gestures: _append_gesture_numbers(result, gesture)
	for event in value.events:
		if event.kind == "tick":
			for key in Scenes.MACROS: result.append(float(event.parameters[key]))
			for delta in event.deltas: result.append(float(delta))
		else:
			_append_gesture_numbers(result, event.gesture)
	for gesture in value.final.gestures: _append_gesture_numbers(result, gesture)
	return result

static func _append_gesture_numbers(values: PackedFloat64Array, gesture: Dictionary) -> void:
	values.append(float(gesture.strength))
	for coordinate in gesture.point: values.append(float(coordinate))
	if gesture.has("points"):
		for point in gesture.points:
			for coordinate in point: values.append(float(coordinate))

static func _restore_exact(value: Dictionary, cursor: Dictionary) -> bool:
	for gesture in value.initial.gestures:
		if not _restore_gesture_numbers(gesture, cursor): return false
	for event in value.events:
		if event.kind == "tick":
			for key in Scenes.MACROS:
				if not _restore_number(event.parameters, key, cursor): return false
			for index in range(event.deltas.size()):
				if not _restore_number(event.deltas, index, cursor): return false
		else:
			if not _restore_gesture_numbers(event.gesture, cursor): return false
	for gesture in value.final.gestures:
		if not _restore_gesture_numbers(gesture, cursor): return false
	return int(cursor.offset) == cursor.bytes.size()

static func _restore_gesture_numbers(gesture: Dictionary, cursor: Dictionary) -> bool:
	if not _restore_number(gesture, "strength", cursor): return false
	for index in range(gesture.point.size()):
		if not _restore_number(gesture.point, index, cursor): return false
	if gesture.has("points"):
		for point in gesture.points:
			for index in range(point.size()):
				if not _restore_number(point, index, cursor): return false
	return true

static func _restore_number(container: Variant, key: Variant, cursor: Dictionary) -> bool:
	var bytes: PackedByteArray = cursor.bytes
	var exact := bytes.decode_double(int(cursor.offset))
	var readable := float(container[key])
	cursor.offset += 8
	if not is_finite(exact):
		cursor.error = "Exact numeric sidecar contains a nonfinite value"
		return false
	# Accept either the original in-memory scalar or the deterministic result
	# of parsing its canonical decimal on this exact pinned engine. No epsilon
	# or broad approximate-equality tolerance can conceal a different value.
	if readable != exact:
		var reparsed: Variant = JSON.parse_string(JSON.stringify(exact, "", false, true))
		if not (reparsed is int or reparsed is float) or float(reparsed) != readable:
			cursor.error = "Exact numeric sidecar disagrees with readable scalar %d" % int(cursor.offset / 8)
			return false
	container[key] = exact
	return true

static func write(path: String, value: Dictionary) -> Dictionary:
	var encoded := JSON.stringify(value, "", false, true)
	if encoded.to_utf8_buffer().size() > MAX_BYTES: return _fail("Timeline exceeds the 16 MiB file budget")
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return _fail("Could not create timeline file: " + error_string(FileAccess.get_open_error()))
	file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK: return _fail("Timeline write failed: " + error_string(error))
	var absolute := ProjectSettings.globalize_path(path)
	var backup := absolute + ".bak"
	if FileAccess.file_exists(absolute):
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			return _fail("Could not replace the previous timeline backup")
		if DirAccess.rename_absolute(absolute, backup) != OK: return _fail("Could not preserve the previous timeline")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), absolute) != OK:
		if FileAccess.file_exists(backup): DirAccess.rename_absolute(backup, absolute)
		return _fail("Could not finish the atomic timeline save")
	return {"ok": true, "path": absolute, "bytes": encoded.to_utf8_buffer().size()}

static func _gesture_keys(gesture: Dictionary) -> bool:
	return _keys(gesture, ["tool", "point", "points", "strength"] if gesture.has("points") else ["tool", "point", "strength"])

static func _keys(value: Dictionary, expected: Array) -> bool:
	if value.size() != expected.size(): return false
	for key in expected:
		if not value.has(key): return false
	return true

static func _flags(value: Variant) -> bool:
	if not value is Dictionary or value.size() != DOMAINS.size(): return false
	for domain in DOMAINS:
		if not value.get(domain) is bool: return false
	return true

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))

static func _sha256(value: String) -> bool:
	if value.length() != 64: return false
	for code in value.to_ascii_buffer():
		if not (code >= 48 and code <= 57) and not (code >= 97 and code <= 102): return false
	return true

static func _event_fail(index: int, message: String) -> Dictionary:
	return _fail("Event %d: %s" % [index + 1, message])

static func _fail(message: String) -> Dictionary:
	# Imported identifiers and parser diagnostics must never create an
	# unbounded UI label or toast, even inside an otherwise bounded JSON file.
	return {"ok": false, "error": message.substr(0, 384)}
