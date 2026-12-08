extends SceneTree
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var application = Main.new()
	root.add_child(application)
	application.set_process(false)
	application.ecology.set_process(false)
	var receipts: Array = []
	for rate in [0.25, 1.0, 4.0, 8.0, -1.0]:
		application.apply_preset(Catalogue.index_of(application.presets, "phenomena.estuary_succession"))
		application.bus.paused = false
		for clock in ["filament", "displacement", "normal"]:
			application.bus.set_clock(clock, {"rate": rate, "paused": false})
		var target = application.phenomena
		var living_before: int = target.living._numerical_ticks
		var field_before: float = target.field.elapsed
		var optical_before: float = target.optics.phase_time
		application._process(1.0 / 30.0)
		receipts.append({"requested_rate": rate, "common_clock_seconds": application.bus.clocks.filament.time,
			"field_seconds": target.field.elapsed - field_before,
			"living_completed_ticks": target.living._numerical_ticks - living_before,
			"living_pending_seconds": target.living.accumulator,
			"optical_seconds": target.optics.phase_time - optical_before})
	print("PHENOMENA_RATE_SCOPE_REVIEW ", JSON.stringify({"receipts": receipts,
		"scope": "One actual Main update at 1/30 second per supported rate; existing capped policy, not a timing or throughput measurement."}))
	application.free()
	quit()
