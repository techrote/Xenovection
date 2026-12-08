extends SceneTree
const Main = preload("res://main.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var tests := ProjectSettings.globalize_path("res://").path_join("../tests").simplify_path()
	var fixture_support = load(tests.path_join("timeline_fixture_support.gd"))
	var base: Dictionary = Runtime.prepare_timeline_file(tests.path_join("fixtures/living-worlds-004-linux.json")).data
	var path := "user://independent-matter-import-review.json"
	var written: Dictionary = Timeline.write(path, fixture_support.maximum(base))
	if not written.ok:
		print("IMPORT_MATTER_REVIEW_ERROR ", JSON.stringify(written))
		quit(1)
		return
	var application = Main.new()
	root.add_child(application)
	application.set_process(false)
	application.ecology.set_process(false)
	application.apply_preset(Catalogue.index_of(application.presets, "matter.nursery"))
	application.handle_action("phenomena_workspace")
	application.bus.paused = false
	application.bus.set_clock("filament", {"rate": 1.0, "paused": false})
	application._process(0.0)
	var region = application.matter.regions[0]
	var before := {"clock": application.bus.clocks.filament.time,
		"instrument_ticks": application.instrument_clock.ticks, "particle_steps": region.fixed_steps,
		"particle_time": region.particle_time, "positions": region.positions.to_byte_array().hex_encode().sha256_text()}
	application.phenomena_panel.timeline_saving = false
	application.phenomena_panel._timeline_file_selected(path)
	var entry := {"busy": application.phenomena.timeline_busy(),
		"cancel_visible_in_tree": application.phenomena_panel.timeline_cancel.is_visible_in_tree(),
		"matter_active": application.matter.active, "paused": application.bus.paused}
	# Repeated actual Main updates while the privately owned validation request
	# remains pending. These are accelerated updates, not rendered elapsed time.
	for frame in range(60): application._process(1.0 / 60.0)
	var after := {"clock": application.bus.clocks.filament.time,
		"instrument_ticks": application.instrument_clock.ticks, "particle_steps": region.fixed_steps,
		"particle_time": region.particle_time, "positions": region.positions.to_byte_array().hex_encode().sha256_text(),
		"busy": application.phenomena.timeline_busy()}
	application.phenomena.cancel_timeline_import()
	var cancelled := {"busy": application.phenomena.timeline_busy(), "paused": application.bus.paused,
		"particle_steps": region.fixed_steps, "particle_time": region.particle_time}
	print("IMPORT_MATTER_REVIEW_RESULT ", JSON.stringify({"entry": entry, "before": before, "after": after,
		"cancelled": cancelled, "scope": "Actual Main and production import callback, 60 accelerated 1/60-second updates. No frame-rate or wall-time claim."}))
	application.free()
	for suffix in ["", ".tmp", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	quit()
