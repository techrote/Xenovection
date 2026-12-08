extends SceneTree
## Exercise real Source, Samples, Performance and Main Selection export APIs. The optional
## process file-size limit is applied by the independent Python fault harness.
const Source = preload("res://core/source_model.gd")
const Replay = preload("res://core/sample_replay.gd")
const Recorder = preload("res://diagnostics/frame_recorder.gd")
const VerifiedFile = preload("res://core/verified_file.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)
	print("PASS " if condition else "FAIL ", label)

func _run() -> void:
	var limited := OS.get_cmdline_user_args().has("--expect-write-limit")
	var directory := "user://verified-exports-%d" % OS.get_process_id()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--export-output="): directory = argument.trim_prefix("--export-output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var source := Source.new()
	check(source.generate_synthetic(12).ok, "Export fixture uses a validated synthetic scientific source")
	var original_source: PackedByteArray = var_to_bytes(source.get_dataset())
	var replay := Replay.new()
	check(replay.generate_synthetic(source.get_dataset()), "Sample export fixture binds the exact source identity")
	var original_samples: PackedByteArray = var_to_bytes(replay._samples)
	var recorder := Recorder.new()
	recorder.setup(root)
	recorder.sample(0)
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.selection.select_layer(2, true)
	var selection_reference: Dictionary = app.selection.get_reference()
	var selection_before: PackedByteArray = var_to_bytes(selection_reference)
	var application_source: String = app.dataset.manifest.revision
	var writers := {"source": source.export_json, "samples": replay.export_json,
		"performance": func(path: String): return recorder.save(path, {"write_boundary_fixture": "x".repeat(8192)}),
		"selection": func(path: String): return app._save_json(path, app.selection.get_reference())}
	var schemas := {"source": Source.SCHEMA, "samples": Replay.SCHEMA, "performance": "xenovection.performance.v1", "selection": "xenovection.selection.v1"}
	var long_name_supported := false
	for name in writers:
		var path: String = directory.path_join(name + ".json")
		var previous := JSON.stringify({"schema": schemas[name], "previous_complete_artifact": name}).to_utf8_buffer()
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(previous)
		file.close()
		check(FileAccess.get_file_as_bytes(path) == previous, "Prior artifact exists before attempted " + name + " replacement")
		var error: Error = writers[name].call(path)
		var actual := FileAccess.get_file_as_bytes(path)
		if limited:
			check(error != OK, "Actual constrained " + name + " write reports its failure")
			check(actual == previous, "Constrained " + name + " write preserves the preceding artifact byte for byte")
			if name == "selection":
				check(app.ui.toast_label.text.begins_with("Could not save selection.json:") and not app.ui.toast_label.text.begins_with("Saved"),
					"Actual Main Selection failure shows an error instead of a false saved notification")
		else:
			check(error == OK and actual.size() > 4096, "Complete " + name + " export exceeds the fault harness limit and succeeds normally")
			var parsed: Variant = JSON.parse_string(actual.get_string_from_utf8())
			check(parsed is Dictionary and parsed.get("schema") == schemas[name], "Completed " + name + " file has its original readable schema")
			check(writers[name].call(path) == OK, "An existing " + name + " artifact can be replaced successfully")
			if name == "source":
				var imported := Source.new()
				check(imported.load_json(path).ok and imported.get_dataset().manifest.revision == source.get_dataset().manifest.revision,
					"Verified source export reimports with unchanged scientific identity")
			elif name == "selection":
				check(parsed == selection_reference and app.ui.toast_label.text == "Saved " + ProjectSettings.globalize_path(path),
					"Main Selection export retains every exact source ID and reports the actual output path")
			elif name == "samples":
				var imported := Replay.new()
				check(imported.load_json(path, source.get_dataset()) and imported._samples.size() == replay._samples.size(),
					"Verified sample export reimports with the exact source binding and complete sample count")
		var before_missing := FileAccess.get_sha256(path)
		var missing: String = directory.path_join("missing-parent").path_join(name + ".json")
		check(writers[name].call(missing) != OK and not FileAccess.file_exists(missing),
			"Missing-directory " + name + " export returns a failure without a purported receipt")
		check(FileAccess.get_sha256(path) == before_missing, "Failed alternate destination leaves the prior " + name + " artifact untouched")
	if not limited:
		verify_backup_contracts(directory)
		var long_path: String = directory.path_join("n".repeat(250) + ".json")
		var admitted := FileAccess.open(long_path, FileAccess.WRITE)
		long_name_supported = admitted != null
		if long_name_supported:
			admitted.store_string("{\"previous\":true}")
			admitted.close()
			check(source.export_json(long_path) == OK, "A 255-byte filename admitted by the native file API also supports verified export")
			var imported := Source.new()
			check(imported.load_json(long_path).ok and imported.get_dataset().manifest.revision == source.get_dataset().manifest.revision,
				"The long-filename export remains a complete source snapshot with the same identity")
	check(var_to_bytes(source.get_dataset()) == original_source, "Successful and failed exports preserve all immutable source values")
	check(var_to_bytes(replay._samples) == original_samples, "Successful and failed exports preserve the recorded sample overlay")
	check(var_to_bytes(app.selection.get_reference()) == selection_before and app.dataset.manifest.revision == application_source,
		"Actual Main Selection exports preserve exact membership and the immutable source")
	var staging := 0
	for filename in DirAccess.get_files_at(directory):
		if filename.contains(".part-"): staging += 1
	check(staging == 0, "All successful and failed export attempts clean their staging files")
	app.free()
	await process_frame
	await process_frame
	print("VERIFIED_EXPORTS_RESULT ", JSON.stringify({"checks": checks, "failures": failures,
		"write_limit_expected": limited, "long_filename_admitted_by_native_api": long_name_supported,
		"scope": "Production export boundaries and retained user artifacts; long filenames are conditional on native filesystem support, with no crash-durability or storage hardware claim"}))
	quit(0 if failures.is_empty() else 1)

func verify_backup_contracts(directory: String) -> void:
	var path := directory.path_join("checked-backup.json")
	var first := "{\"complete\":1}".to_utf8_buffer()
	var second := "{\"complete\":2}".to_utf8_buffer()
	var third := "{\"complete\":3}".to_utf8_buffer()
	check(VerifiedFile.write(path, first, true) == OK and not FileAccess.file_exists(path + ".bak"),
		"A first authored save succeeds without inventing a prior backup")
	check(VerifiedFile.write(path, second, true) == OK and FileAccess.get_file_as_bytes(path) == second and FileAccess.get_file_as_bytes(path + ".bak") == first,
		"A checked replacement retains the exact preceding save as its ordinary backup")
	check(VerifiedFile.write(path, third, true) == OK and FileAccess.get_file_as_bytes(path) == third and FileAccess.get_file_as_bytes(path + ".bak") == second,
		"Repeated checked replacements rotate the backup to the immediate preceding save")
	check(VerifiedFile.write(path, PackedByteArray(), true) == OK and FileAccess.get_file_as_bytes(path).is_empty() and FileAccess.get_file_as_bytes(path + ".bak") == third,
		"Verified readback handles an explicitly empty payload and retains the preceding nonempty backup")
	var blocked := directory.path_join("blocked-backup.json")
	check(VerifiedFile.write(blocked, first) == OK, "Backup-conflict fixture has a complete prior destination")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(blocked + ".bak"))
	check(VerifiedFile.write(blocked, second, true) != OK and FileAccess.get_file_as_bytes(blocked) == first and DirAccess.dir_exists_absolute(blocked + ".bak"),
		"An occupied backup directory refuses replacement and preserves the previous save")
	var occupied := directory.path_join("occupied-target")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(occupied))
	check(VerifiedFile.write(occupied + ".bak", first) == OK, "Occupied-target fixture retains a separately existing backup")
	check(VerifiedFile.write(occupied, second, true) != OK and DirAccess.dir_exists_absolute(occupied) and FileAccess.get_file_as_bytes(occupied + ".bak") == first,
		"A refused destination does not consume an unrelated existing backup")
