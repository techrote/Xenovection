extends "gui_scene_browser_probe.gd"
## Escape must release every simultaneous pointer owner. Focus notifications
## below are explicit lifecycle injections; all pointer/modal keys are real input.
var observations: Array = []

func pointer_motion(point: Vector2, relative: Vector2, buttons: int) -> void:
	var event := InputEventMouseMotion.new()
	event.window_id = root.get_window_id()
	event.position = point
	event.global_position = point
	event.relative = relative
	event.button_mask = buttons
	Input.parse_input_event(event)
	input_events += 1
	await frames(1)

func pointer_button(point: Vector2, code: MouseButton, pressed: bool, buttons: int) -> void:
	var event := InputEventMouseButton.new()
	event.window_id = root.get_window_id()
	event.position = point
	event.global_position = point
	event.button_index = code
	event.pressed = pressed
	event.button_mask = buttons
	Input.parse_input_event(event)
	input_events += 1
	await frames(2)

func numerical_state() -> PackedByteArray:
	return var_to_bytes([app.phenomena.timeline_digest(), app.phenomena.authored_snapshot(),
		app.phenomena.history, app.selection.get_reference(), app.bus.get_clocks()])

func owners() -> Dictionary:
	return {"painting": app._painting_phenomena, "stroke": app.phenomena.is_stroke_active(),
		"selection": app._dragging, "flying": app.camera._flying, "orbiting": app.camera._orbiting,
		"panning": app.camera._panning, "mouse_mode": Input.mouse_mode,
		"left_held": Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
		"samples": app.phenomena.authored_point_count(), "digest": app.phenomena.timeline_digest()}

func all_released() -> bool:
	return not app._painting_phenomena and not app.phenomena.is_stroke_active() and not app._dragging \
		and not app.camera.is_navigating() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED

func paint_cancel_case(label: String, navigation: MouseButton, action: String) -> void:
	var point: Vector2 = app.camera.unproject_position(Vector3(-1.5, 0.4, 0.0))
	var navigation_mask := MOUSE_BUTTON_MASK_RIGHT if navigation == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_MIDDLE if navigation == MOUSE_BUTTON_MIDDLE else 0
	var held_mask: int = MOUSE_BUTTON_MASK_LEFT | navigation_mask
	await pointer_motion(point, Vector2.ZERO, 0)
	await pointer_button(point, MOUSE_BUTTON_LEFT, true, MOUSE_BUTTON_MASK_LEFT)
	if navigation != MOUSE_BUTTON_NONE:
		await pointer_button(point, navigation, true, held_mask)
	var before := owners()
	check(app._painting_phenomena and app.phenomena.is_stroke_active()
		and app.camera.is_navigating() == (navigation != MOUSE_BUTTON_NONE), label + ": real input starts the intended simultaneous owners")
	match action:
		"escape": await key(KEY_ESCAPE)
		"browse": await key(KEY_B)
		"help": await key(KEY_F1)
		"application_focus_out":
			app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			await frames(1)
		"window_focus_out":
			app.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			await frames(1)
	check(all_released(), label + ": cancellation releases painting, selection and camera together")
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), label + ": cancellation happens before the held left button is released")
	if action == "browse": check(app.scene_browser.visible, label + ": Browse opens normally")
	if action == "help": check(app.instrument_help.visible, label + ": Help opens normally")
	var after := owners()
	var retained := numerical_state()
	var pose: PackedByteArray = var_to_bytes(app.camera.get_pose())
	await create_timer(0.13).timeout
	await pointer_motion(point + Vector2(50.0, 24.0), Vector2(50.0, 24.0), held_mask)
	var after_motion := owners()
	check(numerical_state() == retained and var_to_bytes(app.camera.get_pose()) == pose,
		label + ": continued held motion adds no numerical, authored, selection or camera change")
	if action == "browse": await key(KEY_ESCAPE, app.scene_browser)
	if action == "help": await key(KEY_ESCAPE, app.instrument_help)
	if navigation != MOUSE_BUTTON_NONE:
		await pointer_button(point + Vector2(50.0, 24.0), navigation, false, MOUSE_BUTTON_MASK_LEFT)
	await pointer_button(point + Vector2(50.0, 24.0), MOUSE_BUTTON_LEFT, false, 0)
	check(all_released() and numerical_state() == retained and var_to_bytes(app.camera.get_pose()) == pose,
		label + ": delayed button releases preserve the cancelled state")
	observations.append({"case": label, "action": action, "before": before, "after": after,
		"after_motion": after_motion, "after_release": owners(),
		"focus_notification_injected": action.ends_with("focus_out")})

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.gui_embed_subwindows = true
	root.size = Vector2i(1000, 650)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	if str(app.phenomena.recipe.get("id", "")) != "vortex_lattice":
		app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.vortex_lattice"))
	app.bus.paused = true
	root.grab_focus()
	await frames(5)
	var source_revision: String = app.dataset.manifest.revision
	check(app.phenomena.active and app.phenomena.tool == "disturb" and app.bus.paused,
		"The targeted cancellation fixture has a paused numerical domain and ordinary disturbance tool")
	await paint_cancel_case("LMB Escape", MOUSE_BUTTON_NONE, "escape")
	await paint_cancel_case("LMB + RMB Escape", MOUSE_BUTTON_RIGHT, "escape")
	await paint_cancel_case("LMB + MMB Escape", MOUSE_BUTTON_MIDDLE, "escape")
	await paint_cancel_case("LMB + RMB Browse", MOUSE_BUTTON_RIGHT, "browse")
	await paint_cancel_case("LMB + MMB Help", MOUSE_BUTTON_MIDDLE, "help")
	await paint_cancel_case("LMB + RMB application focus out", MOUSE_BUTTON_RIGHT, "application_focus_out")
	await paint_cancel_case("LMB + MMB window focus out", MOUSE_BUTTON_MIDDLE, "window_focus_out")
	# A simultaneous source-selection owner must also receive the common release.
	await key(KEY_G)
	var point: Vector2 = Vector2(420, 300)
	var reference: PackedByteArray = var_to_bytes(app.selection.get_reference())
	await pointer_motion(point, Vector2.ZERO, 0)
	await pointer_button(point, MOUSE_BUTTON_LEFT, true, MOUSE_BUTTON_MASK_LEFT)
	await pointer_button(point, MOUSE_BUTTON_RIGHT, true, MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)
	check(app._dragging and app.camera._flying, "Source selection and RMB flight start together through real input")
	await key(KEY_ESCAPE)
	check(all_released() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "Escape also releases a simultaneous source-selection owner before mouse-up")
	await pointer_motion(point + Vector2(80, 40), Vector2(80, 40), MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)
	await pointer_button(point + Vector2(80, 40), MOUSE_BUTTON_RIGHT, false, MOUSE_BUTTON_MASK_LEFT)
	await pointer_button(point + Vector2(80, 40), MOUSE_BUTTON_LEFT, false, 0)
	check(var_to_bytes(app.selection.get_reference()) == reference and all_released(),
		"Movement and delayed release after Escape do not commit a cancelled source selection")
	await key(KEY_G)
	# Ordinary camera-only Escape and a second unowned Escape remain harmless.
	point = app.camera.unproject_position(Vector3(-1.5, 0.4, 0.0))
	var retained := numerical_state()
	await pointer_motion(point, Vector2.ZERO, 0)
	await pointer_button(point, MOUSE_BUTTON_RIGHT, true, MOUSE_BUTTON_MASK_RIGHT)
	check(app.camera._flying and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Ordinary RMB still captures camera flight")
	await key(KEY_ESCAPE)
	check(all_released() and numerical_state() == retained, "Ordinary camera-only Escape releases immediately without editing the world")
	var pose: PackedByteArray = var_to_bytes(app.camera.get_pose())
	await key(KEY_ESCAPE)
	check(all_released() and numerical_state() == retained and var_to_bytes(app.camera.get_pose()) == pose,
		"A second Escape with no owner leaves numerical state and camera unchanged")
	await pointer_button(point, MOUSE_BUTTON_RIGHT, false, 0)
	# Cancellation must not require a scene reset before deliberate authoring resumes.
	var previous_samples: int = app.phenomena.authored_point_count()
	await pointer_button(point, MOUSE_BUTTON_LEFT, true, MOUSE_BUTTON_MASK_LEFT)
	check(app._painting_phenomena and app.phenomena.is_stroke_active()
		and app.phenomena.authored_point_count() == previous_samples + 1,
		"A fresh left-button press intentionally starts another accepted stroke")
	await pointer_button(point, MOUSE_BUTTON_LEFT, false, 0)
	check(all_released(), "Ordinary release completes the newly started stroke")
	check(app.dataset.manifest.revision == source_revision, "All pointer cancellation paths preserve the immutable scientific source")
	var receipt := {"suite": "graphical-pointer-cancel", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"source_revision": source_revision, "build": app._build, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "platform": OS.get_name(), "observations": observations,
		"scope": "Targeted real pointer/key dispatch for simultaneous paint/selection/camera cancellation, Browse and Help. Application/window focus-out notifications are explicitly injected lifecycle controls. Exact paused numerical/authoring/camera equality after held motion; software Vulkan, no physical owner acceptance."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(receipt, "\t", true, true))
		file.close()
	print("POINTER_CANCEL_GUI_RESULT ", JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)
