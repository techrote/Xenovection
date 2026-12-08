extends "gui_scene_browser_probe.gd"
## Observe two scoped user-visible discrepancies without altering the app.
var observations: Dictionary = {}

func captures() -> Array:
	var found: Array = []
	for name in DirAccess.get_files_at(OS.get_user_data_dir()):
		if name.begins_with("capture-") and name.ends_with(".png"): found.append(name)
	found.sort()
	return found

func _run() -> void:
	if DisplayServer.get_name() == "headless": quit(2); return
	root.gui_embed_subwindows = true
	root.size = Vector2i(1000, 650)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.bus.paused = true
	app.ecology.paused = true
	await frames(5)
	var before_files := captures()
	await key(KEY_F12)
	await frames(3)
	var after_files := captures()
	var success_message: String = app.ui.toast_label.text
	check(after_files.size() > before_files.size() and success_message.begins_with("Saved capture-"),
		"Actual F12 writes a native screenshot and displays its basename")
	observations.screenshot_success = {"files": after_files, "message": success_message,
		"actual_directory": OS.get_user_data_dir(), "shows_directory": success_message.contains(OS.get_user_data_dir())}
	# Isolated-directory fault injection: temporarily remove the parent from
	# the expected path, trigger actual F12, then restore it immediately.
	var directory := OS.get_user_data_dir()
	var held := directory + "-held-screenshot-audit"
	var rename_error := DirAccess.rename_absolute(directory, held)
	check(rename_error == OK, "Only the isolated audit user directory is moved for the save-failure control")
	if rename_error == OK:
		await key(KEY_F12)
		await frames(3)
		var failed_message: String = app.ui.toast_label.text
		var restore_error := DirAccess.rename_absolute(held, directory)
		check(restore_error == OK, "The isolated audit directory is restored after the failed screenshot")
		observations.screenshot_failure = {"message_before": success_message, "message_after": failed_message,
			"unchanged_success_toast": failed_message == success_message, "files_after_restore": captures(),
			"scope": "Actual F12 under an intentionally absent parent directory; failure result is retained in the engine log."}
	app.set_workspace("planar")
	app.ecology.paused = true
	await frames(3)
	await key(KEY_F1)
	check(app.instrument_help.visible and app.workspace_mode == "planar", "F1 opens the same guide in planar Ecology")
	var guide_text := ""
	for child in app.instrument_help._scroll.get_children():
		if child is RichTextLabel: guide_text = child.text
	observations.planar_help = {"mentions_composition_save": guide_text.contains("save and recall the authored composition"),
		"mentions_f8": guide_text.contains("F8"), "mentions_f12": guide_text.contains("F12"),
		"mentions_planar_scope": guide_text.to_lower().contains("planar")}
	await capture("-planar-help")
	await key(KEY_ESCAPE, app.instrument_help)
	await key(KEY_F8)
	check(app.workspace_mode == "planar" and not app.ui.visible,
		"Actual planar F8 leaves the instrument panel unavailable")
	await key(KEY_F5)
	check(FileAccess.file_exists("user://ecosystem-configuration.json") and not FileAccess.file_exists("user://scene.json"),
		"Actual planar F5 writes ecology configuration, not the advertised composition file")
	observations.planar_save = {"workspace": app.workspace_mode, "message": app.ecology.message.text,
		"ecology_configuration_exists": FileAccess.file_exists("user://ecosystem-configuration.json"),
		"composition_exists": FileAccess.file_exists("user://scene.json")}
	await key(KEY_ESCAPE)
	await key(KEY_F8)
	check(app.workspace_mode == "instrument" and app.ui.visible,
		"Escape returns to the instrument where F8 opens its normal panel")
	var receipt := {"suite": "native-documented-controls-audit", "source": "40b646b0b298086b8e6dd568b7c45a669130cb2f",
		"status": "OBSERVED" if failures.is_empty() else "PROBE_FAILED", "checks": checks,
		"failures": failures, "input_events": input_events, "observations": observations,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"scope": "Read-only native observations of existing Help scope and screenshot feedback; no application correction or package acceptance claim."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t", true, true)); file.close()
	print("DOCUMENTED_CONTROLS_AUDIT_RESULT ", JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)
