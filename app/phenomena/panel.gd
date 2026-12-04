extends VBoxContainer
## Compact performance controls; all macros are ordinary typed bus targets.
const Scenes = preload("res://phenomena/scenes.gd")
const Runtime = preload("res://phenomena/runtime.gd")
var host
var gallery: OptionButton
var quality: OptionButton
var volume_quality: OptionButton
var render_scale: OptionButton
var vsync: CheckButton
var tools: OptionButton
var domain: OptionButton
var isolate: CheckButton
var status: Label
var freezes: Dictionary = {}
var description: Label
var audio_toggle: CheckButton
var audio_level: HSlider
var audio_row: HBoxContainer
var timeline_row: HBoxContainer
var timeline_record: Button
var timeline_replay: Button
var timeline_export: Button
var timeline_note: Label

func setup(application) -> void:
	host = application
	add_theme_constant_override("separation", 8)
	host.ui._section(self, "Phenomena", "Left-drag disturbs the world. Middle-drag orbits; right-drag looks. [ / ] changes phenomenon.")
	gallery = OptionButton.new()
	gallery.set_meta("target", "phenomena.gallery")
	gallery.focus_mode = Control.FOCUS_NONE
	gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for preset in host.presets:
		if preset.has("phenomena"):
			gallery.add_item(str(preset.title).substr(4))
			gallery.set_item_metadata(gallery.item_count - 1, preset.stable_id)
	gallery.item_selected.connect(func(i: int): host.apply_preset(host.Catalogue.index_of(host.presets, str(gallery.get_item_metadata(i)))))
	add_child(gallery)
	var nav := HBoxContainer.new()
	add_child(nav)
	host.ui._button(nav, "← Previous", "phenomena_previous")
	host.ui._button(nav, "Next →", "phenomena_next")
	host.ui._button(nav, "Focus", "phenomena_focus")
	description = host.ui._label("", 12, host.ui.MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.y = 60
	add_child(description)
	quality = OptionButton.new()
	quality.set_meta("target", "phenomena.tier")
	for label in ["PERFORMANCE · restrained volume", "FULL · intended composition", "EXCESS · bounded GPU stress"]: quality.add_item(label)
	quality.focus_mode = Control.FOCUS_NONE
	quality.item_selected.connect(func(i: int): host.phenomena.set_tier(i))
	add_child(quality)
	volume_quality = OptionButton.new()
	volume_quality.set_meta("target", "phenomena.volume_mode")
	volume_quality.focus_mode = Control.FOCUS_NONE
	for label in ["Volume · Off", "Volume · Fixed reference", "Volume · Adaptive"]:
		volume_quality.add_item(label)
	volume_quality.tooltip_text = "Presentation only. Adaptive uses a clipped spatial sample budget; tier supplies the maximum. Reset/recall uses the scene default."
	volume_quality.item_selected.connect(func(i: int):
		if is_instance_valid(host.phenomena.optics):
			host.phenomena.optics.set_adaptive_sampling(i == 2)
			host.phenomena.optics.set_volume_enabled(i != 0))
	add_child(volume_quality)
	audio_row = HBoxContainer.new()
	add_child(audio_row)
	audio_toggle = CheckButton.new()
	audio_toggle.text = "Ecological audio"
	audio_toggle.set_meta("target", "phenomena.audio")
	audio_toggle.focus_mode = Control.FOCUS_NONE
	audio_toggle.tooltip_text = "Optional real-time sonification of the new living worlds. Silent in original scenes and scientific mode."
	audio_toggle.toggled.connect(func(value: bool): host.phenomena.set_audio_enabled(value))
	audio_row.add_child(audio_toggle)
	audio_level = HSlider.new()
	audio_level.min_value = 0.0
	audio_level.max_value = 1.0
	audio_level.step = 0.01
	audio_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_level.tooltip_text = "Ecological audio gain"
	audio_level.value_changed.connect(func(value: float): host.phenomena.audio_gain = value)
	audio_row.add_child(audio_level)
	var graphics_row := HBoxContainer.new()
	add_child(graphics_row)
	render_scale = OptionButton.new()
	render_scale.set_meta("target", "phenomena.render_scale")
	render_scale.focus_mode = Control.FOCUS_NONE
	for label in ["3D · 100%", "3D · 75%", "3D · 50%"]:
		render_scale.add_item(label)
	render_scale.item_selected.connect(func(i: int): host.get_viewport().scaling_3d_scale = [1.0, 0.75, 0.5][i])
	graphics_row.add_child(render_scale)
	vsync = CheckButton.new()
	vsync.text = "VSync"
	vsync.set_meta("target", "phenomena.vsync")
	vsync.focus_mode = Control.FOCUS_NONE
	vsync.toggled.connect(func(value: bool):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		vsync.set_pressed_no_signal(DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED))
	graphics_row.add_child(vsync)
	tools = OptionButton.new()
	tools.set_meta("target", "phenomena.tool")
	for label in ["Navigate / select", "Disturb · shared wake", "Vortex · field source", "Plant · new organism", "Feed · resource source", "Carve · persistent scar"]: tools.add_item(label)
	tools.item_selected.connect(func(i: int): host.phenomena.tool = Runtime.TOOLS[i])
	tools.focus_mode = Control.FOCUS_NONE
	add_child(tools)
	var row := HBoxContainer.new()
	add_child(row)
	domain = OptionButton.new()
	domain.set_meta("target", "phenomena.domain")
	for label in ["Field", "Living", "Optical"]: domain.add_item(label)
	domain.focus_mode = Control.FOCUS_NONE
	domain.item_selected.connect(func(i: int): host.phenomena.select_domain(Runtime.DOMAINS[i]))
	row.add_child(domain)
	isolate = CheckButton.new()
	isolate.text = "Isolate"
	isolate.set_meta("target", "phenomena.isolate")
	isolate.focus_mode = Control.FOCUS_NONE
	isolate.toggled.connect(func(value: bool): host.phenomena.set_isolated(value))
	row.add_child(isolate)
	var freeze_row := HBoxContainer.new()
	add_child(freeze_row)
	for key in Runtime.DOMAINS:
		var button := CheckButton.new()
		button.text = {"field": "Wind", "living": "Life", "optical": "Light"}[key]
		button.tooltip_text = "Freeze " + key + " independently"
		button.set_meta("target", "phenomena.freeze." + key)
		button.focus_mode = Control.FOCUS_NONE
		button.toggled.connect(func(value: bool): host.phenomena.frozen[key] = value)
		freeze_row.add_child(button)
		freezes[key] = button
	for key in ["storm", "flow", "growth", "density", "memory", "coupling"]:
		var spec: Array = Scenes.MACROS[key]
		host.ui._slider(self, key.to_upper(), "phenomena." + key, spec[1], spec[2], 0.01, spec[0])
	var actions := HBoxContainer.new()
	add_child(actions)
	host.ui._button(actions, "Restart evolution", "phenomena_restart")
	host.ui._button(actions, "Step", "phenomena_step")
	status = host.ui._label("", 11, host.ui.MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 94
	status.clip_text = true
	add_child(status)
	timeline_row = HBoxContainer.new()
	add_child(timeline_row)
	timeline_record = Button.new()
	timeline_record.text = "Record/reset"
	timeline_record.tooltip_text = "Restarts from authored initial conditions, then records actual shared ticks and interventions."
	timeline_record.pressed.connect(func():
		if host.phenomena.timeline_recording:
			host.phenomena.stop_timeline()
		else:
			host.phenomena.begin_timeline()
		refresh())
	timeline_row.add_child(timeline_record)
	timeline_replay = Button.new()
	timeline_replay.text = "Replay"
	timeline_replay.pressed.connect(func(): host.phenomena.replay_timeline())
	timeline_row.add_child(timeline_replay)
	timeline_export = Button.new()
	timeline_export.text = "Export"
	timeline_export.tooltip_text = "Writes the numerical timeline to user://living-world-timeline.json."
	timeline_export.pressed.connect(func():
		if host.phenomena.export_timeline(): timeline_note.text = "Saved to user://living-world-timeline.json")
	timeline_row.add_child(timeline_export)
	timeline_note = host.ui._label("", 11, host.ui.MUTED)
	timeline_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(timeline_note)
	host.ui._section(self, "Perform and remember", "F7 opens the editable patch and XY pad. F5/F6 save/recall authored gestures and macros. A stroke holds up to 32 samples; long drags continue in another undo unit. Undo restarts evolution from the edited initial gestures. Reverse freezes irreversible histories.")
	refresh()

func refresh() -> void:
	if not is_instance_valid(host) or not is_instance_valid(status): return
	var p = host.phenomena
	for i in range(gallery.item_count):
		if gallery.get_item_metadata(i) == host.presets[host.preset_index].stable_id: gallery.select(i)
	quality.select(p.tier)
	audio_toggle.disabled = not p.audio_available()
	audio_toggle.set_pressed_no_signal(p.audio_enabled and p.audio_available())
	audio_level.set_value_no_signal(p.audio_gain)
	audio_level.editable = p.audio_available()
	audio_row.visible = p.audio_available()
	timeline_row.visible = p.audio_available()
	timeline_note.visible = p.audio_available()
	timeline_record.text = "Stop recording" if p.timeline_recording else "Record/reset"
	timeline_record.disabled = p.timeline_replaying
	timeline_replay.disabled = p.timeline_recording or p.timeline_replaying or not p.timeline_data.has("digest") or bool(p.timeline_data.get("truncated", true))
	timeline_export.disabled = p.timeline_recording or p.timeline_replaying or not p.timeline_data.has("digest")
	timeline_note.text = "Timeline: %s · %d events" % [p.timeline_result, p.timeline_data.get("events", []).size()]
	volume_quality.disabled = not is_instance_valid(p.optics)
	var volume_mode := 0
	if is_instance_valid(p.optics) and p.optics.volume.visible:
		volume_mode = 2 if bool(p.optics.configuration.get("adaptive_sampling", false)) else 1
	volume_quality.select(volume_mode)
	var scale_value: float = host.get_viewport().scaling_3d_scale
	render_scale.select(0 if scale_value > 0.875 else (1 if scale_value > 0.625 else 2))
	vsync.disabled = DisplayServer.get_name() == "headless"
	vsync.set_pressed_no_signal(DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED)
	tools.select(Runtime.TOOLS.find(p.tool))
	tools.set_item_disabled(3, not is_instance_valid(p.living))
	tools.set_item_disabled(4, not is_instance_valid(p.living))
	domain.select(Runtime.DOMAINS.find(p.selected))
	isolate.set_pressed_no_signal(p.isolated)
	for key in freezes: freezes[key].set_pressed_no_signal(p.frozen[key])
	description.text = str(host.presets[host.preset_index].description) if p.active else "Choose a phenomenon above. All original source, matter, optical and ecology scenes remain in the main picker."
	status.text = "%d / %d strokes · %d ticks · %d FPS\n%s" % [p.gestures.size(), Runtime.MAX_GESTURES, p.ticks, Engine.get_frames_per_second(),
		"Synthetic field + living history + artistic optics" if p.active else "Original instrument remains active"]
	if is_instance_valid(p.living):
		status.text += "\nLife %d · dormant %d · germinated %d" % [p.living.world.organisms.size(), p.living.propagules.size(), p.living.propagules_germinated]
		status.text += " · recovery" if bool(p.living.config.get("recovery", false)) else " · no recovery"
		if not str(p.living.config.get("world_profile", "")).is_empty():
			var ledger: Dictionary = p.living.world_ledger
			status.text += "\nSeason %.2f · moved %.1f · recycled %.2f" % [ledger.season, ledger.resource_moved, ledger.recycle_accepted]
