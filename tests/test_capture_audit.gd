extends SceneTree
## Real PNG fixtures exercise the production audit. Synthetic receipts test the
## contract only; they never constitute native graphics qualification.
const Audit = preload("capture_audit.gd")
const BUILD := {"source_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "tree_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}
var checks := 0
var failures: Array[String] = []
var cases: Array[Dictionary] = []
var temporary := ""
var fixture := ""
var witness: Dictionary = {}
var original: Dictionary = {}
var output := "user://capture-audit-contracts"

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-contracts-output="): output = argument.trim_prefix("--capture-contracts-output=")
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _run() -> void:
	temporary = ProjectSettings.globalize_path("user://capture-audit-fixtures-" + str(OS.get_process_id()))
	fixture = temporary.path_join(Audit.COMPOSITING_DIRECTORY)
	DirAccess.make_dir_recursive_absolute(fixture)
	var ordinary := temporary.path_join("ordinary")
	DirAccess.make_dir_recursive_absolute(ordinary)
	var ordinary_path := ordinary.path_join("frame.png")
	_healthy().save_png(ordinary_path)
	_case("ordinary healthy image", Audit.new().audit(ordinary), true)
	_solid(Color.BLACK).save_png(ordinary_path)
	_case("ordinary black remains rejected", Audit.new().audit(ordinary), false)
	_red().save_png(ordinary_path)
	_case("ordinary all-red remains rejected", Audit.new().audit(ordinary), false)
	DirAccess.remove_absolute(ordinary_path)
	DirAccess.remove_absolute(ordinary)
	_build_fixture()
	_case("uniform controls require explicit option", Audit.new().audit(temporary), false)
	_audit("complete source-bound opaque controls", true)
	DirAccess.remove_absolute(fixture.path_join("phenomena-compositing.json"))
	_case("missing witness receipt", Audit.new().audit(temporary, true, BUILD), false)
	FileAccess.open(fixture.path_join("phenomena-compositing.json"), FileAccess.WRITE).store_string("not JSON")
	_case("malformed witness receipt", Audit.new().audit(temporary, true, BUILD), false)
	_write_witness()
	_case("missing independent build identity", Audit.new().audit(temporary, true), false)
	witness.build.source_sha = "cccccccccccccccccccccccccccccccccccccccc"
	_audit("wrong source revision", false)
	_reset_witness()
	witness.build.tree_sha = "cccccccccccccccccccccccccccccccccccccccc"
	_audit("wrong source tree", false)
	_reset_witness()
	witness.failures = ["failed depth test"]
	_audit("failed native witness", false)
	_reset_witness()
	witness.graphical_qualification = false
	_audit("headless witness", false)
	_reset_witness()
	witness.checks = "not a number"
	_audit("malformed check count", false)
	_reset_witness()
	witness.scenes[0].visibility[0].removal.changed = "not a number"
	_audit("malformed visibility count", false)
	_reset_witness()
	var control := "pressure_garden-foreground-control.png"
	var phenomena := "pressure_garden-foreground-phenomena.png"
	witness.capture_manifest[control].sha256 = "0".repeat(64)
	_audit("wrong file hash", false)
	_reset_witness()
	witness.capture_manifest[control].pixel_sha256 = "0".repeat(64)
	_audit("wrong pixel hash", false)
	_reset_witness()
	var changed := _red()
	changed.set_pixel(1, 1, Color8(186, 15, 6))
	_save(control, changed)
	_audit("unequal pair with refreshed hashes", false)
	_save(control, _red())
	for name in [control, phenomena]: _save(name, _solid(Color.BLACK))
	_audit("black pair with matching hashes", false)
	for name in [control, phenomena]: _save(name, _solid(Color.RED))
	_audit("wrong red with matching hashes", false)
	changed = _red()
	changed.set_pixel(1, 1, Color.BLACK)
	for name in [control, phenomena]: _save(name, changed)
	_audit("one off-stride corrupt pixel in matching pair", false)
	changed = _red()
	changed.set_pixel(1, 1, Color8(185, 15, 6, 254))
	for name in [control, phenomena]: _save(name, changed)
	_audit("one transparent pixel in matching pair", false)
	for name in [control, phenomena]: _save(name, _red())
	DirAccess.remove_absolute(fixture.path_join(control))
	_audit("missing expected opaque control", false)
	_save(control, _red())
	var baseline := "pressure_garden-baseline.png"
	var final_image := "pressure_garden-final.png"
	for name in [baseline, final_image]: _save(name, _red())
	_audit("uniform unoccluded baseline and final", false)
	for name in [baseline, final_image]: _save(name, _healthy())
	changed = _healthy()
	changed.set_pixel(1, 1, Color.WHITE)
	_save(final_image, changed)
	_audit("unoccluded restoration mismatch", false)
	_save(final_image, _healthy())
	var missing := "spectral_reefs-reverse-camera.png"
	DirAccess.remove_absolute(fixture.path_join(missing))
	_audit("missing expected unoccluded control", false)
	_save(missing, _healthy())
	witness.scenes[0].opaque_foreground_max_error = 0.1
	_audit("failed foreground relation", false)
	_reset_witness()
	witness.scenes[1].visibility.pop_back()
	_audit("incomplete visibility relations", false)
	_reset_witness()
	var small := Image.create(64, 64, false, Image.FORMAT_RGB8)
	small.fill(Color8(185, 15, 6))
	for name in [control, phenomena]: _save(name, small)
	_audit("wrong foreground dimensions", false)
	for name in [control, phenomena]: _save(name, _red())
	_red().save_png(temporary.path_join("pressure_garden-foreground-control.png"))
	_audit("same-name control outside exact witness path", false)
	DirAccess.remove_absolute(temporary.path_join("pressure_garden-foreground-control.png"))
	_audit("valid fixture recovers after adverse cases", true)
	check(_remove_tree(temporary) == OK, "Temporary image fixtures are removed from the final evidence")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var receipt := {"schema":"xenovection.capture-audit-contracts.v1", "checks":checks,
		"failures":failures, "cases":cases, "graphical_qualification":false,
		"scope":"Production image audit with generated PNG and synthetic metadata controls; not a native rendering witness"}
	var file := FileAccess.open(output.path_join("capture-audit-contracts.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot retain capture audit contracts")
		quit(1)
		return
	file.store_string(JSON.stringify(receipt, "\t"))
	file.close()
	print("CAPTURE_AUDIT_CONTRACTS ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)

func _case(label: String, result: Dictionary, expected: bool) -> void:
	var passed: bool = result.status == "PASS"
	check(passed == expected, label)
	cases.append({"case":label, "expected_pass":expected, "actual_status":result.status,
		"captures_checked":result.captures_checked, "failures":result.failures.duplicate()})

func _audit(label: String, expected: bool) -> void:
	_write_witness()
	_case(label, Audit.new().audit(temporary, true, BUILD), expected)

func _write_witness() -> void:
	var file := FileAccess.open(fixture.path_join("phenomena-compositing.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(witness))
	file.close()

func _reset_witness() -> void:
	witness = original.duplicate(true)

func _build_fixture() -> void:
	witness = {"schema":"xenovection.phenomena-compositing.v2", "checks":84, "failures":[],
		"build":BUILD.duplicate(true), "graphical_qualification":true, "renderer":"forward_plus", "driver":"vulkan",
		"source_unchanged":true, "resolution":[1000,650], "capture_manifest":{}, "scenes":[]}
	var exact := {"maximum":0.0, "changed":0, "pixels":650000}
	for id in Audit.COMPOSITING_IDS:
		var scene := {"id":id, "simulation_ticks":240, "opaque_foreground_max_error":0.0,
			"numerical_unchanged":true, "resources_unchanged":true, "authored_unchanged":true,
			"priorities":[-10,-2,-1,0,1,2,3], "visibility":[], "camera_return":exact.duplicate(),
			"reverse_optics_return":exact.duplicate(), "final_return":exact.duplicate()}
		var layers := ["terrain", "canopies", "living", "field", "optics"]
		if id == "pressure_garden": layers.append("second-film")
		for layer in layers: scene.visibility.append({"layer":layer, "return":exact.duplicate(),
			"removal":{"changed":2000, "pixels":650000}})
		witness.scenes.append(scene)
		for name in Audit.compositing_capture_names(id):
			_save(name, _red() if "-foreground-" in name else _healthy())
	original = witness.duplicate(true)
	_write_witness()

func _save(name: String, image: Image) -> void:
	var path := fixture.path_join(name)
	image.save_png(path)
	var decoded := Image.load_from_file(path)
	var hasher := HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	hasher.update(decoded.get_data())
	witness.capture_manifest[name] = {"sha256":FileAccess.get_sha256(path),
		"pixel_sha256":hasher.finish().hex_encode(), "dimensions":[decoded.get_width(), decoded.get_height()]}

func _solid(colour: Color) -> Image:
	var image := Image.create(1000, 650, false, Image.FORMAT_RGBA8)
	image.fill(colour)
	return image

func _red() -> Image:
	return _solid(Color8(185, 15, 6))

func _healthy() -> Image:
	var image := _solid(Color.BLACK)
	image.fill_rect(Rect2i(250, 100, 500, 450), Color8(70, 140, 180))
	return image

func _remove_tree(path: String) -> Error:
	for name in DirAccess.get_files_at(path):
		var error := DirAccess.remove_absolute(path.path_join(name))
		if error != OK: return error
	for name in DirAccess.get_directories_at(path):
		var error := _remove_tree(path.path_join(name))
		if error != OK: return error
	return DirAccess.remove_absolute(path)
