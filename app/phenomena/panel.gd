extends VBoxContainer
## Compact performance controls; all macros are ordinary typed bus targets.
const Scenes = preload("res://phenomena/scenes.gd")
const Runtime = preload("res://phenomena/runtime.gd")
var host
var gallery: OptionButton
var quality: OptionButton
var volume_quality: OptionButton
var tools: OptionButton
var domain: OptionButton
var isolate: CheckButton
var status: Label
var freezes: Dictionary = {}
var description: Label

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
	status.custom_minimum_size.y = 74
	status.clip_text = true
	add_child(status)
	host.ui._section(self, "Perform and remember", "F7 opens the editable patch and XY pad. F5/F6 save/recall authored gestures and macros. A stroke holds up to 32 samples; long drags continue in another undo unit. Undo restarts evolution from the edited initial gestures. Reverse freezes irreversible histories.")
	refresh()

func refresh() -> void:
	if not is_instance_valid(host) or not is_instance_valid(status): return
	var p = host.phenomena
	for i in range(gallery.item_count):
		if gallery.get_item_metadata(i) == host.presets[host.preset_index].stable_id: gallery.select(i)
	quality.select(p.tier)
	volume_quality.disabled = not is_instance_valid(p.optics)
	var volume_mode := 0
	if is_instance_valid(p.optics) and p.optics.volume.visible:
		volume_mode = 2 if bool(p.optics.configuration.get("adaptive_sampling", false)) else 1
	volume_quality.select(volume_mode)
	tools.select(Runtime.TOOLS.find(p.tool))
	tools.set_item_disabled(3, not is_instance_valid(p.living))
	tools.set_item_disabled(4, not is_instance_valid(p.living))
	domain.select(Runtime.DOMAINS.find(p.selected))
	isolate.set_pressed_no_signal(p.isolated)
	for key in freezes: freezes[key].set_pressed_no_signal(p.frozen[key])
	description.text = str(host.presets[host.preset_index].description) if p.active else "Choose a phenomenon above. All original source, matter, optical and ecology scenes remain in the main picker."
	status.text = "%d / %d authored strokes · %d shared ticks\n%s" % [p.gestures.size(), Runtime.MAX_GESTURES, p.ticks,
		"Synthetic field + living history + artistic optics" if p.active else "Original instrument remains active"]
	if is_instance_valid(p.living):
		status.text += "\nLife %d · dormant %d · germinated %d" % [p.living.world.organisms.size(), p.living.propagules.size(), p.living.propagules_germinated]
		status.text += " · recovery" if bool(p.living.config.get("recovery", false)) else " · no recovery"
