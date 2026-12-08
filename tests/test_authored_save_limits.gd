extends SceneTree
## Genuine authored files around a native write boundary. The Python driver
## prepares fixtures normally, then constrains only separate child processes.
const Main = preload("res://main.gd")
const Composition = preload("res://convergence/composition_store.gd")
const Graph = preload("res://core/synth_graph.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
var checks := 0
var failures: Array = []
var fixtures: Array = []
var directory := ""
var fixture_directory := ""
var limit_bytes := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): directory = arg.trim_prefix("--output=")
		if arg.begins_with("--fixtures="): fixture_directory = arg.trim_prefix("--fixtures=")
		if arg.begins_with("--limit="): limit_bytes = int(arg.trim_prefix("--limit="))
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func encoded(kind: String, data: Dictionary) -> PackedByteArray:
	return JSON.stringify(data, "" if kind == "timeline" else "\t", false, true).to_utf8_buffer()

func write_document(kind: String, path: String, data: Dictionary) -> Dictionary:
	match kind:
		"composition": return {"ok": Composition.write(path, data)}
		"patch": return {"ok": Graph.write_patch(path, data)}
		"timeline": return Timeline.write(path, data)
	return {"ok": false, "error": "Unknown fixture kind"}

func parser_result(bytes: PackedByteArray) -> Dictionary:
	var parser := JSON.new()
	var error := parser.parse(bytes.get_string_from_utf8())
	return {"error": int(error), "object": parser.data is Dictionary if error == OK else false,
		"line": parser.get_error_line(), "message": parser.get_error_message()}

func add_fixture(name: String, kind: String, data: Dictionary, valid: bool) -> void:
	check(valid, "Genuine authored fixture validates: " + name)
	var path := directory.path_join(name + ".json")
	var expected := encoded(kind, data)
	check(write_document(kind, path, data).ok and FileAccess.get_file_as_bytes(path) == expected,
		"Unconstrained production writer creates its complete exact fixture: " + name)
	# Preserve exact in-memory scalar types as well as readable JSON. The fault
	# exercise never introduces decimal reparse rounding before calling a writer.
	var input_path := directory.path_join(name + ".input.bin")
	var input := FileAccess.open(input_path, FileAccess.WRITE)
	input.store_buffer(var_to_bytes(data))
	input.close()
	fixtures.append({"name": name, "kind": kind, "file": name + ".json", "input": name + ".input.bin",
		"serialization_bytes": expected.size(), "sha256": FileAccess.get_sha256(path),
		"parser": parser_result(expected), "valid": valid})

func sized_patch(size_bytes: int, app) -> Dictionary:
	var data: Dictionary = Graph.blank(app.preset_index, str(app.presets[app.preset_index].stable_id))
	while data.sources.size() < Graph.MAX_NODES:
		var trial := data.duplicate(true)
		trial.sources.append(Graph.source_defaults("m%d" % data.sources.size(), "manual"))
		if encoded("patch", trial).size() > size_bytes: break
		data = trial
	var remaining := size_bytes - encoded("patch", data).size()
	# Only legitimate bounded component IDs carry the final size adjustment.
	# There are no unknown fields, opaque padding strings or invalid graph data.
	for source in data.sources:
		var amount := mini(remaining, 64 - str(source.id).length())
		source.id += "x".repeat(amount)
		remaining -= amount
	check(remaining == 0 and encoded("patch", data).size() == size_bytes,
		"Bounded authored identifiers give the requested exact patch size: %d" % size_bytes)
	return data

func prepare() -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	var scene_path := directory.path_join("main-composition.json")
	app.save_scene(scene_path)
	var scene: Dictionary = Composition.read(scene_path)
	check(app.load_scene(scene_path), "The actual Main composition roundtrips through public recall")
	add_fixture("composition_live", "composition", scene, true)
	var live_patch: Dictionary = app.synth.snapshot(app.bus)
	var verifier := Graph.new()
	add_fixture("patch_live", "patch", live_patch, verifier.configure(live_patch, app.bus))
	for size_bytes in [4095, 4096, 4097, 8191, 8192, 8193]:
		var patch := sized_patch(size_bytes, app)
		add_fixture("patch_%d" % size_bytes, "patch", patch, verifier.configure(patch, app.bus))
	for ticks in [0, 4, 5, 6, 8, 12, 16]:
		var accepted: bool = app.phenomena.begin_timeline()
		for tick in range(ticks): app.phenomena.step({}, app.bus, true)
		accepted = app.phenomena.stop_timeline() and accepted
		var tape: Dictionary = app.phenomena.timeline_data.duplicate(true)
		accepted = Timeline.validate(tape, app.phenomena.recipe, app.phenomena.valid_snapshot).ok and accepted
		add_fixture("timeline_%02d" % ticks, "timeline", tape, accepted)
	app.free()
	var manifest := FileAccess.open(directory.path_join("fixtures.json"), FileAccess.WRITE)
	manifest.store_string(JSON.stringify(fixtures, "\t", false, true))
	manifest.close()
	print("AUTHORED_SAVE_LIMIT_RESULT ", JSON.stringify({"phase": "prepare", "engine": Timeline.engine_version(), "checks": checks,
		"failures": failures, "fixtures": fixtures}))

func exercise() -> void:
	fixtures = JSON.parse_string(FileAccess.get_file_as_string(fixture_directory.path_join("fixtures.json")))
	var receipts: Array = []
	for fixture in fixtures:
		var data: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(fixture_directory.path_join(fixture.input)))
		var expected := encoded(fixture.kind, data)
		var original := FileAccess.get_file_as_bytes(fixture_directory.path_join(fixture.file))
		var path := directory.path_join(fixture.file)
		var before_hash := FileAccess.get_sha256(path)
		var backup_before_hash := FileAccess.get_sha256(path + ".bak")
		check(expected == original and expected.size() == int(fixture.serialization_bytes),
			"Fault input retains exact prepared serialization: " + fixture.name)
		var should_succeed: bool = limit_bytes == 0 or expected.size() <= limit_bytes
		var result: Dictionary = write_document(fixture.kind, path, data)
		var actual := FileAccess.get_file_as_bytes(path)
		var backup := FileAccess.get_file_as_bytes(path + ".bak") if FileAccess.file_exists(path + ".bak") else PackedByteArray()
		var parsed := parser_result(actual)
		check(bool(result.ok) == should_succeed, "Writer reports the actual bounded result: " + fixture.name)
		check(actual == original, "Current complete authored artifact survives the attempted replacement: " + fixture.name)
		check(backup == original, "Complete previous backup survives failure or receives the successful prior artifact: " + fixture.name)
		check(parsed.error == OK and parsed.object, "Current authored artifact remains valid readable JSON: " + fixture.name)
		receipts.append({"name": fixture.name, "kind": fixture.kind, "serialization_bytes": expected.size(),
			"limit_bytes": limit_bytes, "expected_success": should_succeed, "reported": result,
			"before_sha256": before_hash, "backup_before_sha256": backup_before_hash,
			"current_bytes": actual.size(), "current_sha256": FileAccess.get_sha256(path), "current_parser": parsed,
			"backup_bytes": backup.size(), "backup_sha256": FileAccess.get_sha256(path + ".bak") if not backup.is_empty() else "",
			"backup_parser": parser_result(backup)})
	var staging: Array = []
	for name in DirAccess.get_files_at(directory):
		if name.ends_with(".tmp") or name.contains(".part-"): staging.append(name)
	check(staging.is_empty(), "Both successful and refused saves clean all staged output")
	print("AUTHORED_SAVE_LIMIT_RESULT ", JSON.stringify({"phase": "exercise", "engine": Timeline.engine_version(), "checks": checks,
		"failures": failures, "limit_bytes": limit_bytes, "receipts": receipts, "staging": staging}))

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	if OS.get_cmdline_user_args().has("--prepare"): prepare()
	else: exercise()
	quit(0 if failures.is_empty() else 1)
