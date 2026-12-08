extends SceneTree
## Actual shared Life widgets and viewport interventions respect timeline ownership.
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Fixtures = preload("timeline_fixture_support.gd")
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

func ecology_state(app) -> PackedByteArray:
	var parameters: Dictionary = {}
	for key in app.ecology.world.BOUNDS:
		parameters[key] = app.bus.get_base("eco." + str(key))
	return var_to_bytes([app.ecology.world.digest(), app.ecology.world.config,
		app.ecology.world.effective, app.ecology.paused, app.ecology.simulation_enabled,
		app.ecology.seed_box.value, app.ecology.accum, app.ecology.dropped_steps,
		parameters, app.bus.clocks, app.instrument_clock.ticks, app.instrument_clock.accumulator])

func find_button(parent: Node, text_value: String) -> Button:
	for child in parent.get_children():
		if child is Button and child.text == text_value: return child
		var found := find_button(child, text_value)
		if found != null: return found
	return null

func drain(app) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena._timeline_import_job != null and Time.get_ticks_msec() < deadline:
		app.phenomena._poll_timeline_import_job()
		if app.phenomena._timeline_import_job != null: await process_frame
	return app.phenomena._timeline_import_job == null

func viewport_click(app, domain_point: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = app.spatial_ecology.domain_to_screen(app.camera, domain_point)
	app._unhandled_input(click)

func _run() -> void:
	var recorded: Dictionary = Fixtures.record_reference(root)
	check(recorded.ok, "Life ownership fixture records a genuine local numerical take")
	var tape: Dictionary = recorded.data
	# Tool selection only decides the next input recipient; these values leave
	# the recorded numerical trajectory and three original digests untouched.
	tape.initial.tool = "navigate"
	tape.final.tool = "navigate"
	var path := "user://timeline-life-controls-local.json"
	check(Timeline.write(path, tape).ok, "Life ownership fixture writes through the production timeline store")
	for phase in ["import", "preparation", "reconstruction"]:
		await exercise_phase(phase, path, tape)
	for suffix in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("TIMELINE_LIFE_CONTROLS_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Actual Main, production Life widget signals, timeline import/Replay/Cancel callbacks and viewport input handlers. Worker result consumption is held to make ownership deterministic; no native OS pointer or throughput claim."}))
	quit(0 if failures.is_empty() else 1)

func exercise_phase(phase: String, path: String, tape: Dictionary) -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	# Leave actual Life processing enabled, while holding private worker
	# consumption so even a very fast validation cannot skip this interval.
	app.phenomena.set_process(false)
	app.phenomena_panel.set_process(false)
	var preset := "composition.living_membrane" if phase == "import" else "phenomena.estuary_succession"
	app.apply_preset(Catalogue.index_of(app.presets, preset))
	app.set_ecology_enabled(true)
	app.ecology._choose(2)
	app.ecology.paused = false
	app.bus.paused = false
	for tick in range(5): app._process(1.0 / 30.0)
	app.phenomena.tool = "navigate"
	app.handle_action("phenomena_workspace")
	if phase == "import":
		app.phenomena_panel.timeline_saving = false
		app.phenomena_panel._timeline_file_selected(path)
		check(app.phenomena.timeline_importing, "Production file callback owns import: " + phase)
	else:
		check(app.phenomena.import_prepared_timeline(tape), "Local take passes strict public import: " + phase)
		if phase == "preparation":
			app.phenomena_panel.timeline_replay.pressed.emit()
			check(app.phenomena.timeline_preparing_replay, "Production Replay callback owns preparation: " + phase)
		else:
			check(app.phenomena.replay_timeline(), "Public validated reconstruction starts: " + phase)
			app.bus.paused = true
			app.phenomena_panel.refresh()
	check(app.phenomena.timeline_busy(), "Timeline owns numerical state: " + phase)
	app.ui.set_tab(app.ui.tabs.get_node("Life").get_index())
	# process_frame fires before Node._process; allow a complete node pass.
	await process_frame
	await process_frame
	var life = app.life_panel
	var step_button := find_button(life, "Step ecology")
	var reset_button := find_button(life, "Reset ecology")
	check(life.is_visible_in_tree() and life.owns_spatial_pointer() and app.spatial_ecology.visible,
		"The actual Life page and spatial ecology remain available for inspection: " + phase)
	check(life.enabled_control.disabled and life.preset_picker.disabled and not life.seed_control.editable,
		"Active, preset and seed controls visibly disable on the real process ownership edge: " + phase)
	check(life.pause_control.disabled and step_button.disabled and reset_button.disabled,
		"Pause, Step and Reset visibly disable while timeline work is pending: " + phase)
	var parameters_disabled := true
	for key in life.parameters: parameters_disabled = parameters_disabled and not life.parameters[key].input.editable
	check(parameters_disabled, "Every shared numerical parameter visibly disables: " + phase)
	check(not life.tool_picker.disabled and not life.family_picker.disabled and not life.quality_picker.disabled
		and not life.edit_control.disabled and app.camera.navigation_enabled,
		"Inspection, representation choices and camera navigation remain available: " + phase)
	var before := ecology_state(app)
	var tick_before: int = app.ecology.world.tick
	var digest_before: String = app.ecology.world.digest()
	var paused_before: bool = app.ecology.paused
	var transport_before: bool = app.bus.paused
	# Explicit signal emission checks the callback boundary even if a caller
	# bypasses the disabled widget. Refusal must restore the displayed value.
	life.enabled_control.button_pressed = not app.ecology.simulation_enabled
	check(ecology_state(app) == before and life.enabled_control.button_pressed == app.ecology.simulation_enabled,
		"Refused active toggle retains the world and restores its visible state: " + phase)
	life.preset_picker.select(0)
	life.preset_picker.item_selected.emit(0)
	check(ecology_state(app) == before and life.preset_picker.selected == int(app.ecology.world.config.preset),
		"Refused preset callback retains the complete world and restores selection: " + phase)
	life.seed_control.value = app.ecology.seed_box.value + 1
	check(ecology_state(app) == before and life.seed_control.value == app.ecology.seed_box.value,
		"Refused seed callback retains the pending seed and restores the editor: " + phase)
	for key in life.parameters:
		var current: float = app.ecology.world.config.params[key]
		var input: Range = life.parameters[key].input
		input.value = input.max_value if current < input.max_value else input.min_value
		check(ecology_state(app) == before and input.value == current
			and life.parameters[key].label.text == "%s  %.2f" % [str(key).capitalize(), current],
			"Refused parameter callback restores exact state, slider and caption: %s / %s" % [phase, key])
	for button in [life.pause_control, step_button, reset_button]:
		var label: String = button.text
		button.pressed.emit()
		check(ecology_state(app) == before and life.pause_control.text == ("Resume ecology" if paused_before else "Pause ecology"),
			"Refused direct callback has no pause/reset/step side effects: %s / %s" % [phase, label])
	life.tool_picker.select(1)
	life.tool_picker.item_selected.emit(1)
	var plants_before: int = app.ecology.world.config.plants.size()
	viewport_click(app, Vector2(0.5, 0.5))
	check(ecology_state(app) == before and app.ecology.world.config.plants.size() == plants_before,
		"Actual Main viewport handler refuses a spatial Plant intervention: " + phase)
	life.tool_picker.select(0)
	life.tool_picker.item_selected.emit(0)
	app.ecology.selected = -1
	var organism: Dictionary = app.ecology.world.organisms[0]
	viewport_click(app, organism.p)
	check(app.ecology.selected == organism.id and ecology_state(app) == before,
		"Actual Main viewport handler still inspects an existing organism: " + phase)
	life.quality_picker.select(2)
	life.quality_picker.item_selected.emit(2)
	check(app.ecology.stride == 4 and ecology_state(app) == before,
		"Representation detail can change without altering numerical or authored state: " + phase)
	var distance_before: float = app.camera.orbit_distance
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	app.camera._unhandled_input(wheel)
	check(app.camera.orbit_distance < distance_before and ecology_state(app) == before,
		"The actual camera wheel handler still navigates while numerical controls are held: " + phase)
	app.phenomena_panel.timeline_cancel.pressed.emit()
	await process_frame
	await process_frame
	check(not app.phenomena.timeline_busy() and ecology_state(app) == before and app.bus.paused == transport_before,
		"Production Cancel releases ownership while retaining ecology and transport: " + phase)
	check(not life.enabled_control.disabled and not life.preset_picker.disabled and life.seed_control.editable
		and not life.pause_control.disabled and not step_button.disabled and not reset_button.disabled,
		"The real post-cancel process edge re-enables numerical controls: " + phase)
	var parameters_enabled := true
	for key in life.parameters: parameters_enabled = parameters_enabled and life.parameters[key].input.editable
	check(parameters_enabled, "Every numerical parameter is editable again after Cancel: " + phase)
	check(await drain(app), "The cancelled worker is joined before releasing Main: " + phase)
	life.parameters.growth.input.value = 1.77
	check(app.ecology.world.config.params.growth == 1.77 and app.bus.get_base("eco.growth") == 1.77,
		"Ordinary parameter editing resumes after ownership ends: " + phase)
	life.pause_control.pressed.emit()
	check(app.ecology.paused != paused_before, "Ordinary ecology pause control resumes after Cancel: " + phase)
	var step_tick: int = app.ecology.world.tick
	step_button.pressed.emit()
	check(app.ecology.world.tick == step_tick + 1 and app.ecology.paused,
		"Ordinary single ecology Step resumes after Cancel: " + phase)
	reset_button.pressed.emit()
	check(app.ecology.world.tick == 0, "Ordinary ecology Reset resumes after Cancel: " + phase)
	receipts.append({"phase": phase, "held_tick": tick_before, "held_digest": digest_before,
		"ecology_paused": paused_before, "transport_paused": transport_before,
		"parameter_count": life.parameters.size(), "plants_before": plants_before})
	app.free()
