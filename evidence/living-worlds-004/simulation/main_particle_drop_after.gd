extends SceneTree
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
const Field = preload("res://matter/field_model.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var application = Main.new()
	root.add_child(application)
	application.set_process(false)
	application.apply_preset(Catalogue.index_of(application.presets, "matter.nursery"))
	application.bus.set_clock("filament", {"rate": 8.0, "paused": false})
	application.bus.paused = false
	var region = application.matter.regions[0]
	var receipts: Array = []
	for delta in [1.0 / 60.0, 1.0 / 30.0, 1.0]:
		application.matter.reset_particles(application.bus)
		application._process(delta)
		var supplied: float = delta * 8.0
		var accounted: float = (region.fixed_steps + region.dropped_steps) * Field.FIXED_STEP + region.accumulator
		receipts.append({"render_delta": delta, "rate": 8.0, "region_visible": region.visible,
			"particles_visible": region.dots.visible, "supplied_domain_seconds": supplied,
			"fixed_steps": region.fixed_steps, "reported_dropped_steps": region.dropped_steps,
			"remaining_seconds": region.accumulator, "legacy_unreported_seconds": supplied - accounted, "accounting": region.metrics().get("particle_time_accounting", {})})
	print("PARTICLE_DROP_PROBE ", JSON.stringify({"receipts": receipts,
		"scope": "Actual Main supported 8x particle clock; accelerated stalled-frame cases inspect accounting, not real-time performance."}))
	application.free()
	quit()
