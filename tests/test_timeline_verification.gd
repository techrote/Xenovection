extends SceneTree
## Verification must describe the displayed end state, not a later evolution.
const Main = preload("res://main.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Fixtures = preload("timeline_fixture_support.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func replay(application) -> void:
	application.phenomena_panel.timeline_replay.pressed.emit()
	var deadline := Time.get_ticks_msec() + 30000
	while application.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < deadline:
		await process_frame
	var limit: int = application.phenomena.timeline_data.events.size() + application.phenomena.timeline_initial_total + 2
	for frame in range(limit):
		if not application.phenomena.timeline_replaying: break
		application._process(0.0)
	check(not application.phenomena.timeline_busy() and application.phenomena.timeline_result == "match" and application.phenomena.timeline_digest() == application.phenomena.timeline_data.digest,
		"Ordinary Replay reconstructs and verifies the retained original take")
	check(application.phenomena_panel.timeline_note.text.begins_with("Verified numerical replay · 30 recorded ticks")
		and application.bus.paused, "Verified UI reports the recorded tick count and holds its end state paused")
	check(application.ui.toast_label.text.begins_with("Numerical replay verified · 30 recorded ticks")
		and not application.ui.toast_label.text.contains("Cancel replay"),
		"Completion immediately replaces the obsolete reconstruction/cancellation toast")

func changed(application, original: PackedByteArray, label: String) -> void:
	application.phenomena_panel.refresh()
	check(application.phenomena.timeline_result == "continued"
		and application.phenomena.timeline_digest() != application.phenomena.timeline_data.digest, label + " changes the live state and clears its current verification claim")
	check(application.phenomena_panel.timeline_note.text.begins_with("Current world changed after verification.")
		and application.phenomena_panel.timeline_note.text.contains("30 recorded ticks")
		and not application.phenomena_panel.timeline_note.text.contains("digests match"),
		label + " shows changed-world status while retaining the recorded tick count")
	check(var_to_bytes(application.phenomena.timeline_data) == original, label + " retains the exact original tape for export and replay")

func _run() -> void:
	var local_take: Dictionary = Fixtures.record_reference(root)
	var reference := "user://timeline-verification-local-reference.json"
	check(local_take.ok and Timeline.write(reference, local_take.data).ok,
		"Functional verification fixture is a genuine take recorded on this platform")
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	app.bus.paused = true
	check(app.phenomena.import_timeline(reference), "The local genuine reference loads through the public file boundary")
	await replay(app)
	var tape: PackedByteArray = var_to_bytes(app.phenomena.timeline_data)
	var numerical: Array = app.phenomena.timeline_digest()
	app._process(0.1)
	app.phenomena.select_domain("living")
	app.phenomena.set_isolated(true)
	app.phenomena.living.set_habitat_view(1)
	check(app.phenomena.timeline_result == "match" and app.phenomena.timeline_digest() == numerical,
		"Paused frames and presentation-only inspection preserve the verified numerical state")
	check(not app.phenomena.perform("navigate", Vector3.ZERO) and not app.phenomena.extend_stroke(Vector3.ZERO)
		and app.phenomena.timeline_result == "match", "Rejected interventions do not discard a genuine numerical match")
	app.handle_action("phenomena_step")
	check(app.phenomena.ticks == 31 and int(app.phenomena.timeline_data.ticks) == 30,
		"Actual Main Step advances the live tick count without changing the recorded count")
	changed(app, tape, "Main Step")
	var path := "user://timeline-after-verified-step.json"
	check(app.phenomena.export_timeline(path), "A continued world can still export its retained take")
	var saved: Dictionary = Runtime.prepare_timeline_file(path)
	check(saved.ok and var_to_bytes(saved.data) == tape, "Export after continued evolution contains the original verified numerical input tape")
	await replay(app)
	app.handle_action("pause")
	for frame in range(4): app._process(1.0 / 30.0)
	check(not app.bus.paused and app.phenomena.ticks > 30, "Ordinary Main transport resume advances the live world")
	changed(app, tape, "Normal transport resume")
	app.handle_action("pause")
	await replay(app)
	app.phenomena_panel.tools.select(1)
	app.phenomena_panel.tools.item_selected.emit(1)
	var point: Vector2 = app.camera.unproject_position(Vector3(-0.5, 0.4, 0.0))
	check(app._paint_phenomenon(point, true), "Actual Main viewport authoring route accepts a new disturbance")
	app.phenomena.end_stroke()
	check(app.phenomena.ticks == 30, "A new intervention can change a verified world without advancing its clock")
	changed(app, tape, "Accepted viewport intervention")
	await replay(app)
	check(app.phenomena.perform("disturb", Vector3(1.0, -0.5, 0.0), 0.6), "Legacy public intervention entry accepts an edit after verification")
	changed(app, tape, "Legacy intervention")
	await replay(app)
	var incorrect_expected: Dictionary = app.phenomena.timeline_data.duplicate(true)
	incorrect_expected.digest[0] = "0".repeat(64)
	check(app.phenomena.import_prepared_timeline(incorrect_expected), "A structurally valid take can carry an expected digest that this build does not reproduce")
	app.phenomena_panel.timeline_replay.pressed.emit()
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < deadline:
		await process_frame
	for frame in range(app.phenomena.timeline_data.events.size() + app.phenomena.timeline_initial_total + 2):
		if not app.phenomena.timeline_replaying: break
		app._process(0.0)
	check(app.phenomena.timeline_result == "digest mismatch" and app.bus.paused,
		"An actual unmatched reconstruction finishes explicitly unverified and remains paused")
	check(app.ui.toast_label.text.begins_with("Replay finished without verification")
		and not app.ui.toast_label.text.contains("Cancel replay"),
		"An unmatched completion replaces the old cancellation prompt with an honest result")
	for file in [path, reference]:
		for suffix in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(file + suffix))
	app.free()
	print("TIMELINE_VERIFICATION_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(), "failures": failures,
		"scope": "Actual Main Step, transport resume and viewport authoring routing, retained file contents, visible status and Replay recovery; numerical algorithms and tape format unchanged."}))
	quit(0 if failures.is_empty() else 1)
