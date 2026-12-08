extends SceneTree
## Explicit authoring utility. Never regenerate a reference during qualification:
## its recorded origin is the independent side of a cross-platform comparison.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
const Scenes = preload("res://phenomena/scenes.gd")

func _initialize() -> void:
	_run.call_deferred()

func unit(rng: RandomNumberGenerator) -> float:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_u64(0, 0x3ff0000000000000 | (int(rng.randi()) << 20) | (int(rng.randi()) & 0xfffff))
	return bytes.decode_double(0) - 1.0

func _run() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	if output.is_empty() or FileAccess.file_exists(output):
		printerr("Provide --output=<new-path>; reference generation refuses an existing file.")
		quit(1)
		return
	var runtime = Runtime.new()
	root.add_child(runtime)
	runtime.configure(Timeline.recipe_for("estuary_succession"))
	var bus = Bus.new()
	runtime.register_targets(bus)
	var rng := RandomNumberGenerator.new()
	rng.seed = 14886731
	var accepted: bool = runtime.begin_stroke("carve", Vector3(-1.25, 0.375, 0), unit(rng) * 2.0)
	accepted = runtime.extend_stroke(Vector3(-0.875, 0.625, 0)) and accepted
	runtime.end_stroke()
	accepted = runtime.begin_timeline() and accepted
	for tick in range(30):
		for key in Scenes.MACROS: bus.set_base("phenomena." + key, unit(rng) * float(Scenes.MACROS[key][2]))
		for clock in ["filament", "displacement", "normal"]: bus.clocks[clock].rate = 0.1 + unit(rng) * 3.9
		runtime.frozen.optical = tick in [8, 9]
		runtime.step({}, bus)
		if tick == 5: accepted = runtime.perform("resource", Vector3(1.375, -1.125, 0), unit(rng) * 2.0) and accepted
		if tick == 17: accepted = runtime.perform("disturb", Vector3(-0.75, 1.25, 0), unit(rng) * 2.0) and accepted
	# Terminal controls deliberately change without a subsequent recorded tick.
	runtime.set_tier(0)
	runtime.frozen.field = true
	runtime.tool = "resource"
	accepted = runtime.stop_timeline() and accepted
	var saved: bool = accepted and runtime.export_timeline(output)
	print("TIMELINE_REFERENCE_GENERATED ", JSON.stringify({"saved": saved, "path": output,
		"platform": OS.get_name(), "engine": Timeline.engine_version(),
		"events": runtime.timeline_data.events.size(), "ticks": runtime.ticks,
		"digests": runtime.timeline_digest(), "exact_scalars": Timeline.numeric_values(runtime.timeline_data).size()}))
	runtime.free()
	quit(0 if saved else 1)
