extends VBoxContainer
## Compact performance controls; all macros are ordinary typed bus targets.
const Scenes = preload("res://phenomena/scenes.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
var host
var gallery: OptionButton
var quality: OptionButton
var volume_quality: OptionButton
var habitat_view: OptionButton
var habitat_legend: Label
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
var timeline_import: Button
var timeline_cancel: Button
var timeline_files: HBoxContainer
var timeline_note: Label
var timeline_dialog: FileDialog
var timeline_saving := false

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
	habitat_view = OptionButton.new()
	habitat_view.set_meta("target", "phenomena.habitat_view")
	habitat_view.focus_mode = Control.FOCUS_NONE
	for label in ["Habitat view · Material", "Habitat view · Resource", "Habitat view · Signal", "Habitat view · Deposits", "Habitat view · Scars"]:
		habitat_view.add_item(label)
	habitat_view.tooltip_text = "Inspect actual normalized living fields. This display choice resets when a scene or replay is opened."
	habitat_view.item_selected.connect(func(i: int):
		if is_instance_valid(host.phenomena.living) and host.phenomena.living.has_method("set_habitat_view"):
			host.phenomena.living.set_habitat_view(i)
		refresh())
	add_child(habitat_view)
	habitat_legend = host.ui._label("Normalized living field · 0 → 1", 11, host.ui.MUTED)
	habitat_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(habitat_legend)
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
		button.tooltip_text = "Freeze %s independently. Its shared %s clock advances up to 4× forward; zero or reverse holds history." % [key, {"field": "Filament", "living": "Displacement", "optical": "Normal"}[key]]
		button.set_meta("target", "phenomena.freeze." + key)
		button.focus_mode = Control.FOCUS_NONE
		button.toggled.connect(func(value: bool): host.phenomena.frozen[key] = value)
		freeze_row.add_child(button)
		freezes[key] = button
	var temporal_scope: Label = host.ui._label("Time · up to 4× forward; zero or reverse holds history. Step advances one forward tick.", 11, host.ui.MUTED)
	temporal_scope.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(temporal_scope)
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
	host.ui._section(self, "Numerical timeline", "Record/reset starts from authored initial conditions. Import reconstructs recorded evolution and verifies three state digests; camera, synthesis graph and audio playback are separate.")
	timeline_row = HBoxContainer.new()
	add_child(timeline_row)
	timeline_record = Button.new()
	timeline_record.text = "Record/reset"
	timeline_record.set_meta("target", "phenomena.timeline.record")
	timeline_record.focus_mode = Control.FOCUS_NONE
	timeline_record.tooltip_text = "Restarts from authored initial conditions, then records actual shared ticks and interventions. Up to 20,000 events."
	timeline_record.pressed.connect(func():
		if host.phenomena.timeline_recording:
			host.phenomena.stop_timeline()
		else:
			if host.phenomena.begin_timeline(): host.bus.paused = false
		host.ui.set_transport(host.scientific, host.bus.paused)
		refresh())
	timeline_row.add_child(timeline_record)
	timeline_replay = Button.new()
	timeline_replay.text = "Replay"
	timeline_replay.set_meta("target", "phenomena.timeline.replay")
	timeline_replay.focus_mode = Control.FOCUS_NONE
	timeline_replay.tooltip_text = "Reconstruct this recorded numerical history, then hold the result paused."
	timeline_replay.pressed.connect(func():
		host.phenomena.begin_timeline_replay_check()
		host.ui.set_transport(host.scientific, host.bus.paused)
		refresh())
	timeline_row.add_child(timeline_replay)
	timeline_cancel = Button.new()
	timeline_cancel.text = "Cancel replay"
	timeline_cancel.set_meta("target", "phenomena.timeline.cancel")
	timeline_cancel.focus_mode = Control.FOCUS_NONE
	timeline_cancel.tooltip_text = "Stop reconstruction and hold the partially replayed state paused. The original tape remains available."
	timeline_cancel.pressed.connect(func():
		if host.phenomena.timeline_importing or host.phenomena.timeline_preparing_replay:
			if host.phenomena.cancel_timeline_preparation():
				host.ui.show_message("Timeline check cancelled · current world and stored take retained", 6)
		elif host.phenomena.cancel_timeline():
			host.bus.paused = true
			host.ui.show_message("Replay cancelled · partial state held paused · stored take retained", 6)
		host.ui.set_transport(host.scientific, host.bus.paused)
		refresh())
	timeline_row.add_child(timeline_cancel)
	timeline_files = HBoxContainer.new()
	add_child(timeline_files)
	timeline_import = Button.new()
	timeline_import.text = "Import timeline…"
	timeline_import.set_meta("target", "phenomena.timeline.import")
	timeline_import.focus_mode = Control.FOCUS_NONE
	timeline_import.tooltip_text = "Validate a saved v2 timeline, open its catalogue composition and reconstruct its recorded numerical history."
	timeline_import.pressed.connect(func(): _open_timeline_dialog(false))
	timeline_files.add_child(timeline_import)
	timeline_export = Button.new()
	timeline_export.text = "Export timeline…"
	timeline_export.set_meta("target", "phenomena.timeline.export")
	timeline_export.focus_mode = Control.FOCUS_NONE
	timeline_export.tooltip_text = "Save a portable numerical timeline JSON. A previous file is retained as .bak."
	timeline_export.pressed.connect(func(): _open_timeline_dialog(true))
	timeline_files.add_child(timeline_export)
	timeline_note = host.ui._label("", 11, host.ui.MUTED)
	timeline_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(timeline_note)
	timeline_dialog = FileDialog.new()
	timeline_dialog.access = FileDialog.ACCESS_FILESYSTEM
	timeline_dialog.filters = PackedStringArray(["*.json ; Xenovection numerical timeline"])
	timeline_dialog.file_selected.connect(_timeline_file_selected)
	host.ui.add_child(timeline_dialog)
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
	# Import is offered from every composition, including original source and
	# matter scenes. Its Cancel button must not inherit an inactive hidden row.
	timeline_row.visible = p.timeline_available() or p.timeline_busy()
	timeline_files.visible = true
	timeline_note.visible = true
	timeline_record.text = "Stop recording" if p.timeline_recording else "Record/reset"
	timeline_record.disabled = p.timeline_busy() or not p.timeline_available()
	timeline_replay.disabled = p.timeline_recording or p.timeline_busy() or p.timeline_import_cleanup_pending() or not p.timeline_data.has("digest") or bool(p.timeline_data.get("truncated", true))
	timeline_export.disabled = p.timeline_recording or p.timeline_busy() or not p.timeline_data.has("digest")
	timeline_import.disabled = p.timeline_recording or p.timeline_busy() or p.timeline_import_cleanup_pending()
	timeline_cancel.visible = p.timeline_busy()
	timeline_cancel.disabled = not p.timeline_busy()
	timeline_cancel.text = "Cancel check" if p.timeline_preparing_replay else "Cancel import" if p.timeline_importing else "Cancel replay"
	timeline_cancel.tooltip_text = "Discard the check and retain the current world, previous tape and transport state." if p.timeline_importing or p.timeline_preparing_replay else "Stop reconstruction and hold the partially replayed state paused. The original tape remains available."
	var event_count: int = p.timeline_data.get("events", []).size()
	timeline_note.text = "Timeline: %s · %d / %d events" % [p.timeline_result, event_count, Runtime.TIMELINE_CAP]
	if p.timeline_preparing_replay:
		timeline_note.text = "Checking recorded take… Cancel check retains the current world and tape."
	elif p.timeline_importing:
		timeline_note.text = "Checking timeline file… Cancel import retains the current world and previous tape."
	elif p.timeline_replaying:
		if p.timeline_initial_cursor < p.timeline_initial_total:
			timeline_note.text = "Reconstructing initial strokes · %d / %d samples" % [p.timeline_initial_cursor, p.timeline_initial_total]
		else:
			timeline_note.text = "Replaying %d / %d events · tick %d / %d" % [p.timeline_cursor, event_count, p.ticks, p.timeline_data.get("ticks", 0)]
	elif p.timeline_result == "match":
		timeline_note.text = "Verified numerical replay · %d recorded ticks · all three state digests match" % int(p.timeline_data.get("ticks", p.ticks))
	elif p.timeline_result == "continued":
		timeline_note.text = "Current world changed after verification.\nStored take: %d recorded ticks. Replay restores the recorded result." % int(p.timeline_data.get("ticks", 0))
	if not p.timeline_error.is_empty(): timeline_note.text += "\n" + p.timeline_error
	if not p.timeline_path.is_empty(): timeline_note.text += "\n" + p.timeline_path
	var replaying: bool = p.timeline_busy()
	gallery.disabled = replaying
	quality.disabled = replaying
	audio_toggle.disabled = replaying or not p.audio_available()
	audio_level.editable = not replaying and p.audio_available()
	tools.disabled = replaying
	domain.disabled = replaying
	isolate.disabled = replaying
	for key in freezes: freezes[key].disabled = replaying
	volume_quality.disabled = not is_instance_valid(p.optics)
	var volume_mode := 0
	if is_instance_valid(p.optics) and p.optics.volume.visible:
		volume_mode = 2 if bool(p.optics.configuration.get("adaptive_sampling", false)) else 1
	volume_quality.select(volume_mode)
	var living_ready: bool = is_instance_valid(p.living) and p.living.has_method("set_habitat_view")
	habitat_view.visible = is_instance_valid(p.living)
	habitat_view.disabled = not living_ready
	var living_view: int = int(p.living.get("habitat_view")) if living_ready else 0
	habitat_view.select(living_view)
	habitat_legend.visible = living_ready and living_view > 0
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

func _open_timeline_dialog(saving: bool) -> void:
	if host.phenomena.timeline_recording or host.phenomena.timeline_busy(): return
	timeline_saving = saving
	timeline_dialog.title = "Export numerical timeline" if saving else "Import numerical timeline"
	timeline_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	var previous: String = host.phenomena.timeline_path
	timeline_dialog.current_dir = previous.get_base_dir() if not previous.is_empty() else OS.get_user_data_dir()
	timeline_dialog.current_file = "xenovection-%s-timeline.json" % str(host.phenomena.recipe.get("id", "world")) if saving else ""
	timeline_dialog.popup_centered_ratio(0.72)

func _timeline_file_selected(path: String) -> void:
	if timeline_saving:
		if host.phenomena.export_timeline(path):
			host.ui.show_message("Saved numerical timeline · " + path, 8)
		else:
			host.ui.show_message("Timeline not saved · " + host.phenomena.timeline_error, 10)
		refresh()
		return
	if host.phenomena.timeline_recording or host.phenomena.timeline_busy(): return
	if host.phenomena.begin_timeline_import(path):
		host.ui.show_message("Checking numerical timeline · Cancel import remains available", 6)
	else:
		host.ui.show_message("Timeline not opened · " + host.phenomena.timeline_error, 10)
	refresh()

func _process(_delta: float) -> void:
	if not is_instance_valid(host) or not is_instance_valid(host.phenomena): return
	var prepared: Dictionary = host.phenomena._take_timeline_import_result()
	if not prepared.is_empty(): _complete_timeline_import(prepared)

func _complete_timeline_import(prepared: Dictionary) -> void:
	# A private worker result is consumed once, on the main thread, without an
	# intervening callback/yield that could expose or alter its checked data.
	if not prepared.ok:
		host.phenomena.timeline_error = str(prepared.error)
		host.ui.show_message("Timeline refused · " + str(prepared.error), 10)
		refresh()
		return
	if prepared.get("operation", "import") == "replay":
		if Timeline.recipe_fingerprint(host.phenomena.recipe) != prepared.data.recipe_hash:
			host.phenomena.timeline_error = "The composition changed while checking this take."
			host.ui.show_message("Replay refused · " + host.phenomena.timeline_error, 10)
			refresh()
			return
		# Retained-tape replay keeps the current camera, graph and catalogue
		# selection. Only its numerical domains restart, as in public replay.
		host.phenomena._start_validated_timeline(prepared.data, str(prepared.path))
		host.bus.paused = true
		host.ui.set_transport(host.scientific, host.bus.paused)
		host.ui.show_message("Reconstructing numerical timeline · Cancel replay remains available", 6)
		refresh()
		return
	var index: int = host.Catalogue.index_of(host.presets, "phenomena." + str(prepared.recipe_id))
	if index < 0 or Timeline.recipe_fingerprint(host.presets[index].phenomena) != prepared.data.recipe_hash:
		host.phenomena.timeline_error = "The checked timeline recipe is no longer available in this catalogue."
		host.ui.show_message("Timeline refused · " + host.phenomena.timeline_error, 10)
		refresh()
		return
	# All file validation is finished before this first scene mutation. The
	# freshly configured world can start directly, without two redundant full
	# validations or a second catalogue warmup. Public dictionary APIs remain
	# independently validating for every outside caller.
	host.apply_preset(index)
	host.phenomena._start_validated_timeline(prepared.data, str(prepared.path), false)
	host.bus.paused = true
	host.ui.show_message("Reconstructing numerical timeline · Cancel replay remains available", 6)
	host.ui.set_transport(host.scientific, host.bus.paused)
	refresh()
