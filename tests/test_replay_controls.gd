extends SceneTree
## Exercise the actual application's mutation boundaries while a numerical
## replay owns world evolution. Refused edits must not leave misleading widgets.
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func wait_replay_check(app) -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < deadline:
		await process_frame


func _run() -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	check(app.phenomena.begin_timeline(), "Control-lock fixture begins an actual authored timeline")
	for tick in range(12): app._process(1.0 / 30.0)
	check(app.phenomena.stop_timeline(), "Control-lock fixture seals numerical history")
	app.phenomena_panel.refresh()
	app.phenomena_panel.timeline_replay.pressed.emit()
	await wait_replay_check(app)
	check(app.phenomena.timeline_replaying and app.bus.paused, "Replay UI owns numerical stepping and visibly pauses transport")
	var numerical: Array = app.phenomena.timeline_digest()
	var clock_state: PackedByteArray = var_to_bytes(app.bus.clocks)
	var graph_state: PackedByteArray = var_to_bytes(app.synth.snapshot(app.bus))
	var source_revision: String = app.dataset.manifest.revision
	var preset_index: int = app.preset_index
	var flow: float = app.bus.get_base("phenomena.flow")
	var synth_object = app.synth
	for action in ["pause", "reverse", "reset", "reset_time", "scientific", "phenomena_next", "phenomena_previous", "density24"]:
		app.handle_action(action)
		check(app.phenomena.timeline_replaying and app.preset_index == preset_index and not app.scientific,
			"Replay refuses world-changing action: " + action)
	app.apply_preset(0)
	app.load_density(24)
	app.load_spatial_flow()
	app.set_workspace("planar")
	app.set_ecology_enabled(true)
	app.stop_synth()
	app.set_clock("displacement", {"rate": -2.0, "paused": false})
	app._step_ecology_manual()
	app._import_source("user://missing-source-during-replay.json")
	check(not app.load_scene("user://missing-scene-during-replay.json"), "Scene-file mutation boundary refuses replay-time recall")
	check(not app.install_synth_patch({}), "Patch-install mutation boundary refuses replay-time edits")
	check(app.workspace_mode == "instrument" and app.preset_index == preset_index and app.synth == synth_object,
		"Scene, workspace and graph identity remain intact after refused edits")
	check(app.dataset.manifest.revision == source_revision and var_to_bytes(app.bus.clocks) == clock_state,
		"Source identity and all shared clocks remain unchanged, including manual-step attempts")
	check(var_to_bytes(app.synth.snapshot(app.bus)) == graph_state and app.phenomena.timeline_digest() == numerical,
		"Refused controls leave numerical state and synthesis configuration unchanged")
	var flow_control: Range = app.ui._controls["phenomena.flow"].input
	flow_control.value = 1.7
	check(app.bus.get_base("phenomena.flow") == flow and flow_control.value == flow,
		"Refused macro edits immediately restore the visible slider to its actual value")
	var manual: Range = app.synth_panel.manual_controls["FLOW"]
	var manual_value: float = app.synth.nodes.FLOW.value
	manual.value = 0.92
	check(app.synth.nodes.FLOW.value == manual_value and manual.value == manual_value,
		"Refused Synth performance edits restore the actual manual value")
	var pad = app.synth_panel.pad
	pad.dragging = true
	pad.set_point(Vector2(0.8, -0.7))
	pad.gesture.emit(0.8, -0.7)
	var axes: Array = app.synth.patch.xy
	var actual_point := Vector2(float(app.synth.nodes.get(axes[0], {}).get("value", 0.0)), float(app.synth.nodes.get(axes[1], {}).get("value", 0.0)))
	check(not pad.dragging and pad.point == actual_point, "Refused XY gestures release dragging and show the actual manual coordinates")
	var clock_widgets := 0
	for row in app.synth_panel.perform_controls.get_children():
		if not row is HBoxContainer or row.get_child_count() != 3: continue
		if not row.get_child(0) is Label or not row.get_child(1) is SpinBox or not row.get_child(2) is CheckButton: continue
		var clock: String = row.get_child(0).text
		if not app.bus.clocks.has(clock): continue
		var speed: SpinBox = row.get_child(1)
		var pause: CheckButton = row.get_child(2)
		speed.value = -3.0
		pause.button_pressed = not bool(app.bus.clocks[clock].paused)
		check(speed.value == float(app.bus.clocks[clock].rate) and pause.button_pressed == bool(app.bus.clocks[clock].paused),
			"Synth clock widgets retain the actual replay-locked state: " + clock)
		clock_widgets += 1
	check(clock_widgets == 5, "All five shared clock widget pairs were exercised")
	app.phenomena.living.set_habitat_view(1)
	check(app.phenomena.living.habitat_view == 1 and app.phenomena.timeline_digest() == numerical,
		"Presentation-only habitat inspection remains available during replay")
	for frame in range(app.phenomena.timeline_data.events.size() + app.phenomena.authored_point_count() + 6):
		app._process(0.0)
		if not app.phenomena.timeline_replaying: break
	check(app.phenomena.timeline_result == "match" and app.bus.paused, "Main-loop replay finishes verified and holds the exact result paused")
	check(not app.phenomena_panel.timeline_replay.disabled and not app.phenomena_panel.timeline_cancel.visible and app.phenomena_panel.timeline_note.text.begins_with("Verified numerical replay"),
		"Main-loop completion immediately refreshes visible replay controls and verification")
	app.phenomena_panel.timeline_replay.pressed.emit()
	await wait_replay_check(app)
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(app.phenomena.timeline_result == "cancelled" and app.bus.paused, "Cancellation holds a labelled partial state paused")
	app.set_parameter("phenomena.flow", 1.3)
	check(app.bus.get_base("phenomena.flow") == 1.3, "Cancellation releases the mutation guard for subsequent authoring")
	_check_import_controls(app)
	app.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://timeline-controls-import.json"))
	print("REPLAY_CONTROLS_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "scope": "Integrated mutation boundaries and visible control state; graphical pointer coverage is separate"}))
	quit(0 if failures.is_empty() else 1)


func _check_import_controls(app) -> void:
	var path := "user://timeline-controls-import.json"
	check(app.phenomena.export_timeline(path), "Import guard fixture writes the actual sealed tape")
	app.bus.paused = false
	var numerical: Array = app.phenomena.timeline_digest()
	var tape: PackedByteArray = var_to_bytes(app.phenomena.timeline_data)
	var clocks: PackedByteArray = var_to_bytes(app.bus.clocks)
	var graph: PackedByteArray = var_to_bytes(app.synth.snapshot(app.bus))
	var tick: int = app.instrument_clock.ticks
	var preset: int = app.preset_index
	var source_revision: String = app.dataset.manifest.revision
	check(app.phenomena.begin_timeline_import(path) and app.phenomena.timeline_busy(), "Actual background file validation owns the shared mutation guard")
	app.phenomena_panel.refresh()
	check(app.phenomena_panel.timeline_cancel.visible and app.phenomena_panel.timeline_cancel.text == "Cancel import",
		"Validation displays its available cancellation action")
	var point: Vector2 = app.camera.unproject_position(Vector3(-0.5, 0.4, 0.0))
	check(not app._paint_phenomenon(point, true) and app.ui.toast_label.text.contains("Timeline")
		and not app.ui.toast_label.text.contains("No room"),
		"Actual import-time viewport authoring explains the busy check instead of claiming capacity exhaustion")
	for action in ["pause", "reverse", "reset", "reset_time", "scientific", "phenomena_next", "density24"]:
		app.handle_action(action)
		check(app.phenomena.timeline_importing and not app.bus.paused and not app.scientific and app.preset_index == preset,
			"Pending import refuses world-changing action without changing pause state: " + action)
	app.apply_preset(0)
	app.load_density(24)
	app.load_spatial_flow()
	app.set_workspace("planar")
	app.set_ecology_enabled(true)
	app.stop_synth()
	app.set_clock("displacement", {"rate": -2.0, "paused": false})
	app._step_ecology_manual()
	app._import_source("user://missing-source-during-import.json")
	check(not app.load_scene("user://missing-scene-during-import.json") and not app.install_synth_patch({}),
		"Pending import refuses scene recall and synthesis installation at their mutation boundaries")
	var flow_control: Range = app.ui._controls["phenomena.flow"].input
	var flow: float = app.bus.get_base("phenomena.flow")
	flow_control.value = 1.9
	check(app.bus.get_base("phenomena.flow") == flow and flow_control.value == flow,
		"Pending import restores a refused visible macro edit")
	app._process(1.0 / 30.0)
	check(app.instrument_clock.ticks == tick and var_to_bytes(app.bus.clocks) == clocks,
		"Main loop suspends every shared clock while background validation owns the world")
	check(app.phenomena.timeline_digest() == numerical and var_to_bytes(app.phenomena.timeline_data) == tape,
		"Pending file validation and refused controls retain the complete world and previous tape")
	check(app.preset_index == preset and app.workspace_mode == "instrument" and app.dataset.manifest.revision == source_revision and var_to_bytes(app.synth.snapshot(app.bus)) == graph,
		"Pending import retains scene, source, workspace and synthesis identity")
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(not app.phenomena.timeline_busy() and not app.bus.paused,
		"Cancel import immediately releases the world and preserves its previous transport state")
	app.set_parameter("phenomena.flow", 1.4)
	check(app.bus.get_base("phenomena.flow") == 1.4, "Cancelled import permits subsequent authoring while its bounded worker finishes")
