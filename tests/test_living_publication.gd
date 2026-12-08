extends SceneTree
## Hidden presentation may save uploads, never numerical evolution. Compare the
## complete causal continuation as well as existing numerical digest contracts.
const Living = preload("res://phenomena/living_landscape.gd")
var checks := 0
var failures: Array[String] = []
var receipts: Array = []

class Wind:
	extends RefCounted
	func sample_field(point: Vector3) -> Vector3:
		return Vector3(0.8 - point.y * 0.03, -0.6 + point.x * 0.02, 0.0)


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func continuation(node) -> PackedByteArray:
	return var_to_bytes([node.state_digest(), node.accumulator, node.elapsed, node.parameters,
		node.world.config, node.world.effective, node._observation])


func same_published_state(a, b) -> bool:
	if a._state_image.get_data() != b._state_image.get_data(): return false
	var a_pools: Array = [a._strands, a._stems, a._canopies]
	var b_pools: Array = [b._strands, b._stems, b._canopies]
	for pool in range(3):
		var am: MultiMesh = a_pools[pool].multimesh
		var bm: MultiMesh = b_pools[pool].multimesh
		if am.visible_instance_count != bm.visible_instance_count: return false
		for index in range(am.visible_instance_count):
			if am.get_instance_transform(index) != bm.get_instance_transform(index): return false
			if am.get_instance_custom_data(index) != bm.get_instance_custom_data(index): return false
	return true


func _run() -> void:
	var wind := Wind.new()
	for mode in ["colony_front", "signal_prairie", "dendritic_tide"]:
		var visible = Living.new()
		var hidden = Living.new()
		root.add_child(visible)
		root.add_child(hidden)
		var cfg: Dictionary = Living.default_config(mode, 7183)
		cfg.world_profile = "estuary"
		cfg.warmup_ticks = 30
		cfg.recovery = true
		cfg.habitat_feedback = true
		check(visible.configure(cfg) and hidden.configure(cfg), "Matched presentation subjects configure")
		var uploads: int = hidden.texture_uploads
		var geometry_uploads: int = hidden.instance_uploads
		hidden.set_presentation_enabled(false)
		for tick in range(90):
			if tick == 21:
				visible.set_tier(2)
				hidden.set_tier(2)
			if tick == 47:
				check(visible.inject_resource(Vector3(2, -1, 0), 0.7) and hidden.inject_resource(Vector3(2, -1, 0), 0.7),
					"Hidden resource intervention is accepted normally")
			if tick == 58:
				visible.erase(Vector3(-1, 0, 0), 0.6)
				hidden.erase(Vector3(-1, 0, 0), 0.6)
			visible.advance(1.0 / 30.0, {}, wind)
			hidden.advance(1.0 / 30.0, {}, wind)
			check(continuation(visible) == continuation(hidden), "Hidden complete numerical continuation: %s/%d" % [mode, tick])
		check(hidden.texture_uploads == uploads and hidden.instance_uploads == geometry_uploads and hidden.metrics().publication_pending,
			"Hidden evolution, tier changes and gestures defer every bulk upload")
		var before: PackedByteArray = continuation(hidden)
		hidden.set_presentation_enabled(true)
		check(hidden.texture_uploads == uploads + 1 and hidden.instance_uploads == geometry_uploads + 1 and not hidden.metrics().publication_pending,
			"Reveal flushes the latest state and geometry exactly once")
		check(continuation(hidden) == before and same_published_state(visible, hidden),
			"Revealed texture and active instances match the continuously presented control")
		hidden.set_presentation_enabled(true)
		check(hidden.texture_uploads == uploads + 1 and hidden.instance_uploads == geometry_uploads + 1,
			"Repeated reveal is an idempotent no-op")
		for tick in range(12):
			visible.advance(1.0 / 30.0, {}, wind)
			hidden.advance(1.0 / 30.0, {}, wind)
		check(continuation(hidden) == continuation(visible) and same_published_state(visible, hidden),
			"Resumed ordinary presentation and numerical futures match")
		# Reveal after one sub-cadence step must not leave stale GPU state.
		hidden.set_presentation_enabled(false)
		hidden.advance(1.0 / 30.0, {}, wind)
		check(hidden.metrics().publication_pending, "A hidden step between 10Hz publication boundaries is marked dirty")
		hidden.set_presentation_enabled(true)
		var index := 16 * 32 + 16
		check(hidden._state_image.get_pixel(16, 16).r == hidden.world.resource[index], "Sub-cadence reveal uploads the current field")
		receipts.append({"mode": mode, "visible_uploads": visible.texture_uploads, "hidden_uploads": hidden.texture_uploads,
			"deferred_publications": hidden.deferred_publications, "digest": hidden.state_digest()})
		visible.free()
		hidden.free()
	var deferred = Living.new()
	root.add_child(deferred)
	deferred.set_presentation_enabled(false)
	check(deferred.configure(Living.default_config("glass_mycelium", 13)) and deferred.texture_uploads == 0 and deferred.instance_uploads == 0,
		"A newly configured hidden landscape also defers initial publication")
	deferred.set_presentation_enabled(true)
	check(deferred.texture_uploads == 1 and deferred.instance_uploads == 1, "First reveal publishes one complete initialized state")
	deferred.free()
	print("LIVING_PUBLICATION_RESULT ", JSON.stringify({"schema": "xenovection.living-publication.v1",
		"checks": checks, "failures": failures, "receipts": receipts,
		"scope": "Same-engine numerical continuation, actual texture contents and active MultiMesh instance data; no GPU timing claim"}))
	quit(0 if failures.is_empty() else 1)
