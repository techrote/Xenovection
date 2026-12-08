extends Node
## Export templates do not implement the editor's --script command-line option.
## The exact packaged SceneTree tests instead run on this application's own tree.

const ALLOWED_SCRIPTS := [
	"test_core.gd", "test_integration.gd", "test_matter.gd", "test_synth.gd",
	"test_ecology.gd", "test_compositions.gd", "test_matter_optics.gd",
	"test_convergence_ecology.gd", "test_convergence.gd", "test_soak.gd",
	"verify_filaments.gd", "verify_optical.gd", "export_source_bits.gd",
	"gui_material_probe.gd", "gui_spatial_ecology_probe.gd", "gui_convergence_probe.gd",
	"gui_synth_probe.gd", "gui_input_probe.gd", "gui_ecology_probe.gd", "verify_captures.gd",
	"test_phenomena_fields.gd", "test_phenomena_life.gd", "test_phenomena_optics.gd",
	"test_phenomena.gd", "test_phenomena_strokes.gd", "gui_phenomena_probe.gd", "soak_phenomena.gd",
	"test_field_sampling.gd", "test_conservative_flux.gd", "test_cached_world.gd",
	"test_living_recycling.gd", "test_living_publication.gd", "test_field_compositing.gd",
	"test_replay_controls.gd", "test_phenomena_timeline_setup.gd", "test_phenomena_visibility.gd",
	"test_phenomena_timeline.gd", "test_living_habitat.gd", "test_scene_library.gd",
	"gui_scene_browser_probe.gd", "gui_timeline_probe.gd",
	"test_timeline_cross_platform.gd", "test_scene_clock_bounds.gd", "test_phenomena_compositing.gd",
	"test_particle_time_accounting.gd", "test_source_exact_encoding.gd", "test_timeline_import.gd", "gui_timeline_import_probe.gd",
	"test_frame_recorder.gd",
	"test_import_world_hold.gd",
	"test_timeline_verification.gd", "test_verified_exports.gd", "test_authored_save_limits.gd", "test_capture_audit.gd",
	"test_screenshot_write.gd", "gui_help_screenshot_probe.gd", "gui_pointer_cancel_probe.gd",
	"test_timeline_replay_check.gd", "gui_timeline_replay_check_probe.gd", "test_timeline_life_controls.gd", "test_authored_restore_publication.gd",
	"test_phenomena_edit_feedback.gd", "gui_timeline_status_probe.gd", "gui_timeline_record_reset_probe.gd", "gui_scene_browser_keyboard_probe.gd",
]

func _ready() -> void:
	var requests: Array[String] = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--qualification-script="):
			requests.append(argument.trim_prefix("--qualification-script="))
		elif argument == "--qualification-script":
			requests.append("")
	if requests.is_empty():
		_start_application.call_deferred()
		return
	if requests.size() != 1 or not requests[0] in ALLOWED_SCRIPTS:
		_fail("Qualification requires one exact allowlisted script filename")
		return
	_start_qualification.call_deferred(requests[0])

func _start_application() -> void:
	var error := get_tree().change_scene_to_file("res://main.tscn")
	if error != OK:
		_fail("Cannot start the Xenovection application: " + error_string(error))

func _start_qualification(filename: String) -> void:
	var path := "res://qualification/" + filename
	if not FileAccess.file_exists("res://qualification/SOURCE.json"):
		_fail("Exact qualification source manifest is absent")
		return
	if not ResourceLoader.exists(path, "Script"):
		_fail("Exact qualification resource is absent: " + filename)
		return
	var qualified_script: Script = load(path)
	if qualified_script == null or qualified_script.get_instance_base_type() != "SceneTree":
		_fail("Qualification resource must be an exact SceneTree script: " + filename)
		return
	var tree := get_tree()
	# Remove only the startup node before deferred test initialization. A test may
	# then load main.tscn normally without encountering another dispatcher.
	if tree.current_scene == self:
		tree.current_scene = null
	get_parent().remove_child(self)
	queue_free()
	print("XENOVECTION_QUALIFICATION_SCRIPT_STARTED ", filename)
	tree.set_script(qualified_script)
	tree.call_deferred("_initialize")

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(2)
