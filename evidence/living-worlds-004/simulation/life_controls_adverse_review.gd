extends SceneTree
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var application = Main.new()
	root.add_child(application)
	application.set_process(false)
	application.ecology.set_process(false)
	application.phenomena.set_process(false)
	application.phenomena_panel.set_process(false)
	application.apply_preset(Catalogue.index_of(application.presets, "composition.living_membrane"))
	application.bus.paused = false
	for tick in range(5): application._process(1.0 / 30.0)
	application.handle_action("phenomena_workspace")
	var reference := ProjectSettings.globalize_path("res://").path_join("../tests/fixtures/living-worlds-004-linux.json").simplify_path()
	application.phenomena_panel.timeline_saving = false
	application.phenomena_panel._timeline_file_selected(reference)
	application.ui.set_tab(application.ui.tabs.get_node("Life").get_index())
	application.life_panel.refresh()
	var before := {"busy": application.phenomena.timeline_busy(),
		"life_panel_visible": application.life_panel.is_visible_in_tree(),
		"growth": application.ecology.world.config.params.growth,
		"bus_growth": application.bus.get_base("eco.growth"), "paused": application.ecology.paused,
		"preset": application.ecology.world.config.preset, "tick": application.ecology.world.tick,
		"digest": application.ecology.world.digest()}
	application.life_panel.tool_picker.select(1)
	application.life_panel.tool_picker.item_selected.emit(1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = application.camera.unproject_position(Vector3.ZERO)
	var planted_before: int = application.ecology.world.config.plants.size()
	application._unhandled_input(click)
	var after_viewport := {"plants_before": planted_before, "plants_after": application.ecology.world.config.plants.size(),
		"spatial_visible": application.spatial_ecology.visible, "life_owns_pointer": application.life_panel.owns_spatial_pointer()}
	application.life_panel.parameters.growth.input.value = 1.77
	var after_slider := {"growth": application.ecology.world.config.params.growth,
		"bus_growth": application.bus.get_base("eco.growth")}
	application.life_panel.pause_control.pressed.emit()
	var after_pause: bool = application.ecology.paused
	application.life_panel.preset_picker.item_selected.emit(0)
	var after_preset := {"preset": application.ecology.world.config.preset,
		"tick": application.ecology.world.tick, "digest": application.ecology.world.digest(),
		"busy": application.phenomena.timeline_busy()}
	application.phenomena.cancel_timeline_import()
	print("IMPORT_LIFE_CONTROLS_REVIEW ", JSON.stringify({"before": before,
		"after_viewport": after_viewport, "after_slider": after_slider, "after_pause": after_pause, "after_preset": after_preset,
		"scope": "Actual Main, production file callback and visible Life control signals during pending import; The actual Main input handler also receives a viewport click; native OS pointer delivery is not part of this headless witness."}))
	application.free()
	quit()
