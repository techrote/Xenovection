extends SceneTree
## Independent actual-Main persistence review. Run with isolated XDG_DATA_HOME.
const Main = preload("res://main.gd")
const Library = preload("res://convergence/scene_library.gd")
const Workspace = preload("res://ecology/workspace.gd")
const World = preload("res://ecology/world.gd")
var checks := 0
var failures: Array[String] = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func write_raw(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "Fixture opens: " + path.get_file())
	if file != null:
		file.store_string(text)
		file.close()

func read_json(path: String):
	var parser := JSON.new()
	var error := parser.parse(FileAccess.get_file_as_string(path))
	check(error == OK, "Saved artifact parses: " + path.get_file())
	return parser.data

func hash_file(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"

func freeze_processes(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): freeze_processes(child)

func button_named(node: Node, label: String) -> Button:
	if node is Button and node.text == label: return node
	for child in node.get_children():
		var result := button_named(child, label)
		if result != null: return result
	return null

func shared_state(application) -> PackedByteArray:
	return var_to_bytes([application.preset_index, application.dataset, application.bus.snapshot(),
		application.bus._effective, application.bus._smoothed, application.synth.patch,
		application.synth.state, application.synth.times, application.synth.ticks,
		application.instrument_clock.ticks, application.instrument_clock.accumulator])

func ecology_state(workspace) -> PackedByteArray:
	var world = workspace.world
	return var_to_bytes([world.config, world.effective, world.tick, world.next_id,
		world.rng.state, world.organisms, world.resource, world.signal_field,
		world.next_resource, world.next_signal, world.buckets, world.history,
		world.births, world.deaths, world.events, world.queries,
		world.consumed, world.last_consumed, workspace.latest_snapshot,
		workspace.selected, workspace.isolated, workspace.paused,
		workspace.simulation_enabled, workspace.seed_box.value,
		workspace.accum, workspace.dropped_steps, workspace.solver_samples,
		workspace.sampled_graph_boundaries])

func staging_files() -> Array[String]:
	var result: Array[String] = []
	for file in DirAccess.get_files_at(OS.get_user_data_dir()):
		if file.begins_with("xenovection.part-"): result.append(file)
	return result

func _run() -> void:
	var reviewed_source := "unbound working tree"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--review-source="): reviewed_source = arg.trim_prefix("--review-source=")
	print("PERSISTENCE_REVIEW_USER_DIR ", OS.get_user_data_dir())
	if not OS.get_user_data_dir().begins_with("/tmp/xeno-persistence-ui-review/xdg/"):
		printerr("Refusing to touch non-isolated user files")
		quit(2)
		return
	root.size = Vector2i(1440, 900)
	var application = Main.new()
	root.add_child(application)
	freeze_processes(application)
	application.bus.paused = true
	var browser = application.scene_browser
	var favourite_path: String = browser.library.storage_path
	var initial_shared := shared_state(application)
	var initial_ecology := ecology_state(application.ecology)
	check(browser.library.favourites.is_empty(), "Isolated Main starts with no stored favourites")
	application.handle_action("scene_browser")
	check(browser.visible and not browser.selected_entry().is_empty(), "Main action opens the actual scene browser")
	var original_id: String = browser.selected_entry().id
	browser.favourite_button.pressed.emit()
	check(browser.library.is_favourite(original_id), "Actual Favourite button adds the selected stable identity")
	check(browser.status.text.begins_with("Favourites saved.") and browser.favourite_button.text == "Remove from favourites", "Successful save status and button reflect the authored favourite")
	var stored = read_json(favourite_path)
	check(stored.favourites == [original_id], "First favourite is persisted by identity")
	var favourite_hash := hash_file(favourite_path)
	var backup_path := ProjectSettings.globalize_path(favourite_path + ".bak")
	check(DirAccess.make_dir_absolute(backup_path) == OK, "Create genuine backup-path conflict for favourite save")
	write_raw(backup_path.path_join("keep.txt"), "preserve this blocking directory")
	browser.favourite_button.pressed.emit()
	check(not browser.library.is_favourite(original_id), "Failed save intentionally retains removal for this session")
	check(browser.favourite_button.text == "Add to favourites", "Failed-save favourite button matches actual session state")
	check(browser.status.text == "Favourites changed for this session; the file could not be saved.", "Favourite write failure remains explicit in the scene browser")
	check(application.ui.toast_label.text == browser.status.text, "Actual Main receives and displays the same favourite failure")
	check(hash_file(favourite_path) == favourite_hash and FileAccess.get_file_as_string(backup_path.path_join("keep.txt")) == "preserve this blocking directory", "Refused favourite save preserves previous document and conflicting backup contents")
	check(staging_files().is_empty(), "Refused favourite save leaves no temporary file")
	browser.search.text = "lantern"
	browser.search.text_changed.emit(browser.search.text)
	check(browser.status.text.contains("could not be saved"), "Filtering does not silently replace the failure status")
	var recovered := Library.new()
	recovered.configure(application.presets)
	recovered.storage_path = favourite_path
	check(recovered.load_preferences() and recovered.favourites == [original_id], "A new reader sees the previous on-disk favourite after failed removal")
	check(shared_state(application) == initial_shared and ecology_state(application.ecology) == initial_ecology, "Opening, filtering and changing favourites never reset or mutate the active instrument")
	receipts.append({"case": "favourite-save-refused", "disk_sha256": hash_file(favourite_path), "session_favourites": browser.library.favourites.duplicate(), "status": browser.status.text, "toast": application.ui.toast_label.text})
	DirAccess.remove_absolute(backup_path.path_join("keep.txt"))
	DirAccess.remove_absolute(backup_path)
	browser.search.text = ""
	browser.search.text_changed.emit("")
	browser._refresh(original_id)
	browser.favourite_button.pressed.emit()
	browser.favourites_only.button_pressed = true
	check(browser._rows.size() == 1, "Favourites-only view shows the successfully saved favourite")
	browser.favourite_button.pressed.emit()
	check(browser._rows.is_empty() and browser.launch_button.disabled and browser.favourite_button.disabled, "Removing the last favourite leaves an explicit disabled empty view")
	check(read_json(favourite_path).favourites.is_empty(), "Removing the last favourite persists the empty list")
	check(hash_file(favourite_path + ".bak") == favourite_hash, "Ordinary successful favourite removal retains the preceding valid favourite as backup")
	browser.favourites_only.button_pressed = false
	browser._refresh(original_id)
	browser.favourite_button.pressed.emit()
	var favourites_before: Array = browser.library.favourites.duplicate()
	for invalid in ["{", "[]", '{"schema":"wrong","favourites":[]}', '{"schema":"xenovection.scene-library.v1","favourites":[4]}', "x".repeat(Library.MAX_BYTES + 1)]:
		write_raw(favourite_path, invalid)
		browser.setup(application.presets, application.ui.root.theme, favourite_path)
		check(browser.library.favourites == favourites_before, "Invalid favourites setup retains session identities: " + str(invalid.length()))
		check(not browser.status.text.is_empty() and not browser.status.text.begins_with("Favourites saved."), "Invalid favourites setup exposes its load error: " + str(invalid.length()))
		check(browser._rows.size() == 45 and browser.favourite_button.text == "Remove from favourites", "Invalid favourites never hide the full catalogue or falsify selection state: " + str(invalid.length()))
	check(shared_state(application) == initial_shared, "Invalid favourites reads preserve active source, shared graph and clocks")
	browser.hide()
	application.set_workspace("planar")
	var workspace = application.ecology
	workspace.paused = true
	workspace._sync_controls()
	for tick in range(61): workspace.step_resolved(application.bus.evaluate(), true)
	workspace.selected = int(workspace.world.organisms[0].id)
	workspace.isolated = int(workspace.world.organisms[0].kind)
	workspace.accum = 0.0125
	workspace.dropped_steps = 7
	workspace.seed_box.value = 9981
	var save_button := button_named(workspace, "Save initial configuration")
	var load_button := button_named(workspace, "Recall initial configuration")
	var export_button := button_named(workspace, "Export observation trace")
	check(workspace.visible and save_button != null and load_button != null and export_button != null, "Actual planar workspace exposes all three persistence buttons")
	check(workspace.world.tick == 61 and workspace.world.history.size() == 2, "Planar persistence is exercised with an evolved world and nonempty observation history")
	var evolved := ecology_state(workspace)
	var evolved_shared := shared_state(application)
	save_button.pressed.emit()
	check(workspace.message.text == "Initial configuration saved; not live state", "Planar Save states authored-initial-condition scope")
	check(ecology_state(workspace) == evolved and shared_state(application) == evolved_shared, "Saving does not reset the evolved world, pending seed or shared graph")
	var saved: Dictionary = read_json(Workspace.SAVE_PATH)
	check(saved.seed == 9981 and workspace.world.config.seed != saved.seed, "Save deliberately records pending Seed without applying it to the evolving world")
	check(not saved.has("tick") and not saved.has("organisms") and not saved.has("history"), "Saved configuration does not pretend to be a live checkpoint")
	var config_hash := hash_file(Workspace.SAVE_PATH)
	backup_path = ProjectSettings.globalize_path(Workspace.SAVE_PATH + ".bak")
	check(DirAccess.make_dir_absolute(backup_path) == OK, "Create genuine configuration backup-path conflict")
	write_raw(backup_path.path_join("keep.txt"), "keep configuration backup obstacle")
	workspace.seed_box.value = 9982
	var before_refused_save := ecology_state(workspace)
	save_button.pressed.emit()
	check(workspace.message.text == "Configuration write failed; previous save retained for recovery", "Planar Save exposes refusal instead of success")
	check(hash_file(Workspace.SAVE_PATH) == config_hash and hash_file(backup_path.path_join("keep.txt")) != "missing", "Refused planar Save preserves earlier authored configuration and obstacle")
	check(ecology_state(workspace) == before_refused_save and shared_state(application) == evolved_shared, "Refused Save preserves live world, pending seed, selection, pause, graph and clocks")
	check(staging_files().is_empty(), "Refused configuration Save cleans staging files")
	receipts.append({"case": "configuration-save-refused", "disk_sha256": hash_file(Workspace.SAVE_PATH), "world_tick": workspace.world.tick, "world_seed": workspace.world.config.seed, "pending_seed": workspace.seed_box.value, "message": workspace.message.text})
	DirAccess.remove_absolute(backup_path.path_join("keep.txt"))
	DirAccess.remove_absolute(backup_path)
	var invalid_documents: Array = [
		{"label": "malformed JSON", "text": "{"},
		{"label": "non-object JSON", "text": "[]"},
		{"label": "wrong schema", "text": '{"schema":"wrong"}'},
		{"label": "oversized", "text": "x".repeat(65537)}]
	for variant in ["seed", "parameter", "source", "plant"]:
		var candidate: Dictionary = saved.duplicate(true)
		match variant:
			"seed": candidate.seed = -1
			"parameter": candidate.params.growth = 2.5
			"source": candidate.sources.append([0.5, 0.5, 2.0])
			"plant": candidate.plants.append([0.5, 0.5, 4])
		invalid_documents.append({"label": "invalid " + variant, "text": JSON.stringify(candidate)})
	for invalid in invalid_documents:
		write_raw(Workspace.SAVE_PATH, invalid.text)
		var before_invalid := ecology_state(workspace)
		var shared_before_invalid := shared_state(application)
		load_button.pressed.emit()
		check(workspace.message.text == ("Configuration unreadable or exceeds 64 KiB" if invalid.label == "oversized" else "Invalid configuration; current ecology preserved"), "Recall exposes its invalid-input reason: " + invalid.label)
		check(ecology_state(workspace) == before_invalid and shared_state(application) == shared_before_invalid, "Invalid Recall atomically preserves all live numerical, authoring and transport state: " + invalid.label)
		receipts.append({"case": "configuration-recall-invalid", "kind": invalid.label, "message": workspace.message.text, "world_tick": workspace.world.tick, "digest": workspace.world.digest()})
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Workspace.SAVE_PATH))
	load_button.pressed.emit()
	check(workspace.message.text == "No saved configuration" and ecology_state(workspace) == before_refused_save, "Missing-file Recall clearly refuses and preserves current work")
	write_raw(Workspace.SAVE_PATH, JSON.stringify(saved))
	load_button.pressed.emit()
	check(workspace.message.text == "Recalled authored initial conditions", "Valid Recall reports a successful authored reset")
	check(workspace.world.tick == 0 and workspace.world.config.seed == 9981 and workspace.world.history.is_empty(), "Valid Recall restores saved seed and starts fresh elapsed history")
	check(workspace.seed_box.value == 9981 and workspace.paused and workspace.selected == -1 and workspace.isolated == -1 and workspace.accum == 0.0 and workspace.dropped_steps == 0, "Valid Recall synchronizes controls and clears stale selection/remainder while retaining pause")
	var expected = World.new()
	check(expected.reset(saved) and expected.digest() == workspace.world.digest(), "Valid Recall exactly matches an independent reset from the saved document")
	for tick in range(61): workspace.step_resolved(application.bus.evaluate(), true)
	var before_export := ecology_state(workspace)
	var shared_before_export := shared_state(application)
	export_button.pressed.emit()
	var observation_path := "user://ecosystem-observations.json"
	check(workspace.message.text == "Observation trace exported", "Actual observation Export reports success after a complete write")
	var observation: Dictionary = read_json(observation_path)
	check(observation.ecology_schema == "xenovection.ecology.observations.v1" and int(observation.simulation.tick) == 61 and observation.history.size() == 2, "Observation artifact identifies its schema and actual elapsed sample history")
	check(observation.digest == workspace.world.digest() and observation.spatial_digest == workspace.world.spatial_digest(), "Observation artifact binds both current numerical and spatial digests")
	check(observation.fixed_step_hz == 30 and observation.field_step_hz == 10 and observation.growth_step_hz == 5 and observation.canvas_render_scope == "Planar CanvasItem geometry; no 3D primitive count claim", "Observation reports explicit solver cadence and planar-render scope")
	check(ecology_state(workspace) == before_export and shared_state(application) == shared_before_export, "Observation Export does not mutate live state, pending controls or shared transport")
	var observation_hash := hash_file(observation_path)
	var retained_path := ProjectSettings.globalize_path(observation_path + ".retained-control")
	var observation_absolute := ProjectSettings.globalize_path(observation_path)
	check(DirAccess.rename_absolute(observation_absolute, retained_path) == OK and DirAccess.make_dir_absolute(observation_absolute) == OK, "Replace observation destination with an explicit directory conflict while keeping prior receipt separately")
	write_raw(observation_absolute.path_join("keep.txt"), "retain conflicting destination")
	export_button.pressed.emit()
	check(workspace.message.text == "Export failed", "Observation Export exposes real destination refusal")
	check(hash_file(retained_path) == observation_hash and FileAccess.get_file_as_string(observation_absolute.path_join("keep.txt")) == "retain conflicting destination", "Refused export preserves the blocking directory and separately retained control receipt")
	check(ecology_state(workspace) == before_export and shared_state(application) == shared_before_export, "Refused Export leaves numerical state, live configuration, UI and transport unchanged")
	check(staging_files().is_empty(), "Refused observation Export leaves no temporary file")
	receipts.append({"case": "observation-export-refused", "retained_control_sha256": hash_file(retained_path), "message": workspace.message.text, "world_tick": workspace.world.tick, "digest": workspace.world.digest()})
	DirAccess.remove_absolute(observation_absolute.path_join("keep.txt"))
	DirAccess.remove_absolute(observation_absolute)
	DirAccess.rename_absolute(retained_path, observation_absolute)
	check(hash_file(observation_path) == observation_hash, "Review restores the independently retained observation control")
	application.free()
	var result := {"checks": checks, "passed": checks - failures.size(), "failures": failures,
		"engine": Engine.get_version_info(), "source": reviewed_source,
		"user_directory": OS.get_user_data_dir(), "receipts": receipts,
		"scope": "Headless actual Main and production button signals; no native input/rendering, disk-full matrix, performance or soak claim. Source frozen in detached worktree."}
	var result_file := FileAccess.open("/tmp/xeno-persistence-ui-review/result.json", FileAccess.WRITE)
	result_file.store_string(JSON.stringify(result, "\t"))
	result_file.close()
	print("UI_PERSISTENCE_REVIEW_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
