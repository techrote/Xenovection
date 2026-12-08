extends SceneTree
## The runtime's temporary numerical visibility must not undo hidden upload
## suppression. Reveal publishes the current state without changing history.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func make():
	var result = Runtime.new()
	root.add_child(result)
	result.configure(Timeline.recipe_for("estuary_succession"))
	return result

func _run() -> void:
	var visible = make()
	var hidden = make()
	var bus = Bus.new()
	visible.register_targets(bus)
	hidden.select_domain("field")
	hidden.set_isolated(true)
	check(not hidden.living.visible and not hidden.living.presentation_enabled, "Field isolation disables hidden living publication")
	var initial: Array = hidden.timeline_digest()
	var textures: int = hidden.living.texture_uploads
	var instances: int = hidden.living.instance_uploads
	for tick in range(30):
		visible.step({}, bus)
		hidden.step({}, bus)
	check(hidden.timeline_digest() != initial and hidden.timeline_digest() == visible.timeline_digest(), "Hidden runtime domains advance identical numerical continuation")
	check(hidden.living.texture_uploads == textures and hidden.living.instance_uploads == instances, "Temporary node visibility during shared stepping does not upload hidden buffers")
	check(visible.living.texture_uploads > textures and visible.living.instance_uploads > instances, "Visible control retains its ordinary publication cadence")
	check(visible.perform("carve", Vector3(0.7, -1.2, 0.0)) and hidden.perform("carve", Vector3(0.7, -1.2, 0.0)), "Both runtime paths accept the same authored intervention")
	check(hidden.timeline_digest() == visible.timeline_digest() and hidden.living.texture_uploads == textures, "Hidden authoring changes causal state while retaining pending presentation")
	var before: Array = hidden.timeline_digest()
	hidden.set_isolated(false)
	check(hidden.living.visible and hidden.living.presentation_enabled, "Reveal re-enables living presentation")
	check(hidden.timeline_digest() == before, "Reveal does not change numerical continuation")
	check(hidden.living.texture_uploads == textures + 1 and hidden.living.instance_uploads == instances + 1, "Reveal flushes the latest hidden fields and instances exactly once")
	check(hidden.living._state_texture.get_image().get_data() == visible.living._state_texture.get_image().get_data(), "Revealed field texture equals the visible numerical control byte for byte")
	check(hidden.living._strands.multimesh.buffer == visible.living._strands.multimesh.buffer
		and hidden.living._stems.multimesh.buffer == visible.living._stems.multimesh.buffer,
		"Revealed living instance buffers equal the visible control")
	textures = hidden.living.texture_uploads
	hidden._refresh_visibility()
	hidden._refresh_visibility()
	check(hidden.living.texture_uploads == textures, "Repeated visibility refresh does not republish an unchanged visible world")
	hidden.select_domain("living")
	hidden.set_isolated(true)
	check(hidden.living.presentation_enabled, "Isolating the living domain keeps its presentation active")
	hidden.select_domain("field")
	hidden.enabled.living = false
	hidden._refresh_visibility()
	var disabled: String = hidden.living.state_digest()
	for tick in range(3): hidden.step({}, bus)
	check(hidden.living.state_digest() == disabled and not hidden.living.presentation_enabled, "Disabling the living domain freezes numerical state and hides its publication")
	hidden.enabled.living = true
	hidden.set_isolated(false)
	check(hidden.living.presentation_enabled, "Re-enabling and revealing the domain restores ordinary presentation")
	print("PHENOMENA_VISIBILITY_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(), "failures": failures,
		"scope": "Actual runtime isolation/enable wiring with numerical, image-byte and instance-buffer parity; headless, no GPU timing claim."}))
	visible.free()
	hidden.free()
	quit(0 if failures.is_empty() else 1)
