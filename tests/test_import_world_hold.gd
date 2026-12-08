extends SceneTree
## Actual Main import ownership must hold the separately scheduled particles.
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func particle_state(application) -> PackedByteArray:
	var state: Array = []
	for region in application.matter.regions:
		state.append([region.positions, region.particle_time, region.accumulator,
			region.fixed_steps, region.dropped_steps, region.requested_seconds,
			region.admitted_seconds, region.admission_rejected_seconds,
			region.catchup_discarded_seconds])
	return var_to_bytes(state)

func clock_state(application) -> PackedByteArray:
	return var_to_bytes([application.bus.clocks, application.instrument_clock.ticks,
		application.instrument_clock.accumulator, application.synth.ticks,
		application.synth.times, application.synth.state])

func drain(application) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while application.phenomena._timeline_import_job != null and Time.get_ticks_msec() < deadline:
		application.phenomena._poll_timeline_import_job()
		if application.phenomena._timeline_import_job != null: await process_frame
	return application.phenomena._timeline_import_job == null

func _run() -> void:
	var reference: String = get_script().resource_path.get_base_dir().path_join("fixtures/living-worlds-004-linux.json")
	var application = Main.new()
	root.add_child(application)
	application.set_process(false)
	application.ecology.set_process(false)
	# Keep a completed worker result private until the tested Cancel action.
	# This makes the pending-ownership interval independent of thread speed.
	application.phenomena.set_process(false)
	application.phenomena_panel.set_process(false)
	application.apply_preset(Catalogue.index_of(application.presets, "matter.nursery"))
	application.handle_action("phenomena_workspace")
	application._process(0.0)
	check(application.matter.active and application.matter.regions[0].dots.visible,
		"Actual Nursery composition exposes its evolving particle population")
	check(not application.phenomena.active and application.phenomena_panel.timeline_import.is_visible_in_tree(),
		"Import is available from an original Matter composition")
	for condition in [
		{"label": "running", "paused": false, "clock_paused": false, "rate": 1.0},
		{"label": "paused", "paused": true, "clock_paused": false, "rate": 1.0},
		{"label": "clock-paused", "paused": false, "clock_paused": true, "rate": 1.0},
		{"label": "zero-rate", "paused": false, "clock_paused": false, "rate": 0.0},
		{"label": "reverse", "paused": false, "clock_paused": false, "rate": -1.0},
		{"label": "eight-times", "paused": false, "clock_paused": false, "rate": 8.0}
	]:
		application.matter.reset_particles(application.bus)
		application.bus.paused = bool(condition.paused)
		application.bus.set_clock("filament", {"rate": condition.rate, "paused": condition.clock_paused})
		application._process(0.0)
		var before := particle_state(application)
		var clocks := clock_state(application)
		var region = application.matter.regions[0]
		var entry_steps: int = region.fixed_steps
		application.phenomena_panel.timeline_saving = false
		application.phenomena_panel._timeline_file_selected(reference)
		check(application.phenomena.timeline_importing and application.phenomena.timeline_busy(),
			"Production import callback acquires numerical ownership: " + condition.label)
		check(application.phenomena_panel.timeline_cancel.is_visible_in_tree(),
			"Cancel remains reachable from a non-Phenomena composition: " + condition.label)
		for frame in range(60): application._process(1.0 / 60.0)
		check(particle_state(application) == before,
			"Pending import holds exact particle positions, time, remainder and all time-accounting counters: " + condition.label)
		check(clock_state(application) == clocks,
			"Common and graph clocks remain fixed during pending import: " + condition.label)
		check(application.bus.paused == condition.paused,
			"Holding import does not rewrite the previous global pause choice: " + condition.label)
		var pending_steps: int = region.fixed_steps
		var pending_time: float = region.particle_time
		var pending_requested: float = region.requested_seconds
		application.phenomena_panel.timeline_cancel.pressed.emit()
		check(not application.phenomena.timeline_busy() and application.bus.paused == condition.paused,
			"Production Cancel releases ownership and retains the original pause choice: " + condition.label)
		check(particle_state(application) == before and clock_state(application) == clocks,
			"Cancellation itself preserves the held world and clocks: " + condition.label)
		application._process(1.0 / 30.0)
		var expected_progress: bool = not condition.paused and not condition.clock_paused and condition.rate > 0.0
		check((region.fixed_steps > pending_steps) == expected_progress,
			"Post-cancel update follows the original transport eligibility: " + condition.label)
		check(await drain(application), "Cancelled worker is joined before the next import: " + condition.label)
		# Explicit resumption must advance normally after every original state,
		# including a paused, zero-rate or reverse import entry.
		application.bus.paused = false
		application.bus.set_clock("filament", {"rate": 1.0, "paused": false})
		var resume_steps: int = region.fixed_steps
		application._process(1.0 / 30.0)
		check(region.fixed_steps == resume_steps + 2,
			"Normal 60 Hz particle integration resumes after explicit transport resumption: " + condition.label)
		receipts.append({"condition": condition.label, "entry_steps": entry_steps,
			"pending_steps": pending_steps, "pending_particle_time": pending_time,
			"pending_requested_seconds": pending_requested,
			"post_cancel_progress_expected": expected_progress})
	application.free()
	print("IMPORT_WORLD_HOLD_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Actual Main and production import/Cancel callbacks; private result consumption is held to make the pending interval deterministic. Sixty accelerated updates per condition, not a wall-time or performance claim."}))
	quit(0 if failures.is_empty() else 1)
