extends PopupPanel
## Discoverable controls stay in the application, including the history scope.
var _scroll: ScrollContainer
var _guide: RichTextLabel
var _heading: Label
var _instrument_text := ""
const PLANAR_TEXT := """[b]Explore planar Ecology[/b]
This workspace shows the artificial-life simulation on its numerical plane. Choose a preset and seed in the Ecology panel. Select Inspect, Plant, Resource source, Resource sink, Excite or Inhibit, then click the canvas. The family selector chooses the kind of organism to plant.
[color=#66e0d4]B[/color] opens the scene catalogue. [color=#66e0d4]F1[/color] opens this guide.

[b]Pause and restart[/b]
[color=#66e0d4]Space[/color] pauses or resumes ecology. Step advances one numerical tick. [color=#66e0d4]R[/color] restarts the current authored ecology configuration with the displayed seed, retaining its placed plants, resource sources and parameters. Choose a preset to start a different configuration.

[b]Keep your configuration[/b]
[color=#66e0d4]F5 / F6[/color] save and recall ecosystem-configuration.json: the authored ecology configuration, not its elapsed simulation history. These planar shortcuts do not save the instrument's camera or complete synthesis graph. Return to the instrument to save or recall a full composition there.
[color=#66e0d4]F10[/color] writes ecosystem-observations.json with the bounded observation trace and measured frame counters.

[b]Return to the instrument[/b]
[color=#66e0d4]Tab[/color] hides or shows the Ecology panel. [color=#66e0d4]Esc[/color] first reveals a hidden panel; when the panel is visible, Esc returns to the 3D instrument.
The instrument's [color=#66e0d4]F8[/color] Phenomena panel and [color=#66e0d4]F12[/color] screenshot shortcut are inactive in this planar workspace. Return to the instrument to use them. Its 3D camera shortcuts also belong to that workspace.
"""


func _ready() -> void:
	name = "InstrumentHelp"
	var margin := MarginContainer.new()
	for edge in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 20)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := Label.new()
	_heading = title
	title.text = "PLAY THE INSTRUMENT"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := Button.new()
	close.text = "Close  [Esc]"
	close.pressed.connect(hide)
	heading.add_child(close)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(660, 390)
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.gui_input.connect(_scroll_key)
	content.add_child(scroll)
	var text := RichTextLabel.new()
	_guide = text
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.text = """[b]Explore[/b]
[color=#66e0d4]B[/color] opens the searchable catalogue. Filter by category or save favourites. Select a result to read about it; Enter or double-click starts that scene.
[color=#66e0d4]Middle drag[/color] orbits, [color=#66e0d4]Shift + middle drag[/color] pans, and the wheel zooms. Hold [color=#66e0d4]right mouse[/color] and use [color=#66e0d4]W A S D / Q E[/color] to fly. Shift flies faster; Ctrl moves precisely. [color=#66e0d4]F[/color] focuses; Esc releases the pointer.

[b]Perform[/b]
[color=#66e0d4]Space[/color] pauses. [color=#66e0d4]V[/color] reverses visual clocks; history-dependent worlds freeze during reverse. The Clocks page can pause and change the rate of each clock. [color=#66e0d4]G[/color] isolates the exact scientific source.
[color=#66e0d4]F7[/color] opens Synth for modulation routes, the XY pad and performance macros. [color=#66e0d4]F8[/color] opens Phenomena for fields, living worlds, optical controls, quality, audio and numerical timeline recording. [color=#66e0d4][ / ][/color] move through the phenomenon scenes.

[b]Shape a world[/b]
Choose Disturb, Vortex, Plant, Feed or Carve in F8, then drag across the world. Plant and Feed need living matter. Navigate releases the brush. Each stroke records bounded samples; [color=#66e0d4]Ctrl+Z / Ctrl+Shift+Z[/color] undo and redo the active authoring page.
[color=#66e0d4]F2[/color] opens Matter, [color=#66e0d4]F3[/color] Optics, [color=#66e0d4]F4[/color] Life. [color=#66e0d4]I[/color] isolates a selection; domains keep evolving while hidden.

[b]Keep your work[/b]
[color=#66e0d4]F5 / F6[/color] save and recall the authored composition: sources, camera, macros and initial conditions. The Scenes page offers named files. Recall restarts numerical history. [color=#66e0d4]R[/color] resets to the original preset; save first to keep authored changes.
F8's numerical timeline records seeded evolution and accepted interventions. Import checks a compatible tape while keeping the interface responsive, then reconstructs it and verifies its final numerical digests. Cancel import retains the previous world and recording; Cancel replay holds a labelled partial state paused. Camera motion, modulation graph history and audio-device output are outside that replay.

[b]See and measure[/b]
[color=#66e0d4]H[/color] hides the interface; [color=#66e0d4]Tab[/color] toggles the rail. [color=#66e0d4]F10[/color] writes a performance receipt and [color=#66e0d4]F12[/color] saves a screenshot. The application shows their location.
F8's volume, render scale and VSync controls remain available while exploring. Ecological audio is opt-in. Empty populations are possible: Plant reseeds; Feed alone cannot create organisms.
"""
	_instrument_text = text.text
	scroll.add_child(text)
	var keys := Label.new()
	# Keep this short line unwrapped: a PopupPanel may measure a wrapping
	# label before its first width allocation and grow beyond the viewport.
	keys.text = "↑ / ↓ scroll · PgUp / PgDn · Home / End · Tab: Close · Esc: return"
	content.add_child(keys)
	close_requested.connect(hide)
	window_input.connect(func(event):
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_F1]:
			hide()
			set_input_as_handled())


func open(theme_value: Theme, workspace: String = "instrument") -> void:
	theme = theme_value
	var planar := workspace == "planar"
	_heading.text = "PLANAR ECOLOGY" if planar else "PLAY THE INSTRUMENT"
	_guide.text = PLANAR_TEXT if planar else _instrument_text
	_scroll.scroll_vertical = 0
	popup_centered_clamped(Vector2i(780, 620), 0.92)
	_scroll.grab_focus()


func _scroll_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed: return
	var bar := _scroll.get_v_scroll_bar()
	var page := maxi(1, roundi(bar.page * 0.9))
	var next := _scroll.scroll_vertical
	match event.keycode:
		KEY_UP: next -= 40
		KEY_DOWN: next += 40
		KEY_PAGEUP: next -= page
		KEY_PAGEDOWN: next += page
		KEY_HOME: next = 0
		KEY_END: next = ceili(bar.max_value - bar.page)
		_: return
	_scroll.scroll_vertical = clampi(next, 0, maxi(0, ceili(bar.max_value - bar.page)))
	_scroll.accept_event()
