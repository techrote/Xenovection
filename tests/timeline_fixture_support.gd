extends RefCounted
## A maximum valid envelope for import responsiveness, not an executed take.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
const Scenes = preload("res://phenomena/scenes.gd")

static func record_reference(parent: Node) -> Dictionary:
	# Functional lifecycle suites require a genuine take recorded on their
	# current platform. The immutable Linux-origin cross-platform comparison
	# is a separate witness and must never become an implicit matching gate.
	var runtime = Runtime.new()
	parent.add_child(runtime)
	runtime.configure(Timeline.recipe_for("estuary_succession"))
	var bus = Bus.new()
	runtime.register_targets(bus)
	var rng := RandomNumberGenerator.new()
	rng.seed = 14886731
	var accepted: bool = runtime.begin_stroke("carve", Vector3(-1.25, 0.375, 0), _unit(rng) * 2.0)
	accepted = runtime.extend_stroke(Vector3(-0.875, 0.625, 0)) and accepted
	runtime.end_stroke()
	accepted = runtime.begin_timeline() and accepted
	for tick in range(30):
		for key in Scenes.MACROS: bus.set_base("phenomena." + key, _unit(rng) * float(Scenes.MACROS[key][2]))
		for clock in ["filament", "displacement", "normal"]: bus.clocks[clock].rate = 0.1 + _unit(rng) * 3.9
		runtime.frozen.optical = tick in [8, 9]
		runtime.step({}, bus)
		if tick == 5: accepted = runtime.perform("resource", Vector3(1.375, -1.125, 0), _unit(rng) * 2.0) and accepted
		if tick == 17: accepted = runtime.perform("disturb", Vector3(-0.75, 1.25, 0), _unit(rng) * 2.0) and accepted
	runtime.set_tier(0)
	runtime.frozen.field = true
	runtime.tool = "resource"
	accepted = runtime.stop_timeline() and accepted
	var result := {"ok": accepted, "data": runtime.timeline_data.duplicate(true)}
	runtime.free()
	return result

static func _unit(rng: RandomNumberGenerator) -> float:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_u64(0, 0x3ff0000000000000 | (int(rng.randi()) << 20) | (int(rng.randi()) & 0xfffff))
	return bytes.decode_double(0) - 1.0

static func maximum(base: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	result.initial.gestures = []
	result.final.gestures = []
	result.events = []
	for stroke in range(Runtime.MAX_GESTURES):
		var points: Array = []
		for sample in range(Runtime.MAX_STROKE_POINTS):
			var point := [float(sample % 29) * 0.25 - 3.5, float(stroke % 16) * 0.3 - 2.4, 0.0]
			points.append(point)
			result.events.append({"kind": "gesture", "index": stroke, "extend": sample > 0,
				"gesture": {"tool": "disturb", "point": point, "points": [point], "strength": 0.7}})
		result.final.gestures.append({"tool": "disturb", "point": points[0], "points": points, "strength": 0.7})
	result.ticks = Timeline.MAX_EVENTS - result.events.size()
	while result.events.size() < Timeline.MAX_EVENTS: result.events.append(base.events[0].duplicate(true))
	return Timeline.seal(result)
