extends PopupPanel
## A modal catalogue: inspecting a scene never resets the playing instrument.
signal scene_requested(index: int)
signal message_requested(message: String)

const Library = preload("res://convergence/scene_library.gd")
var library = Library.new()
var search: LineEdit
var category: OptionButton
var favourites_only: CheckButton
var results: ItemList
var description: Label
var detail_title: Label
var detail_tags: Label
var count_label: Label
var favourite_button: Button
var launch_button: Button
var status: Label
var _rows: Array[int] = []
var _categories: Array = []
var _current_id := ""
var _margin: MarginContainer


func _ready() -> void:
	name = "SceneBrowser"
	# Wrapping labels compute their height after width negotiation. Do not let
	# their first zero-width pass grow the popup beyond the visible window.
	wrap_controls = false
	size = Vector2i(900, 620)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	var margin := MarginContainer.new()
	_margin = margin
	for edge in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 18)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_child(content)
	margin.minimum_size_changed.connect(func(): _fit_content.call_deferred())
	size_changed.connect(func(): _fit_content.call_deferred())
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := Label.new()
	title.text = "EXPLORE XENOVECTION"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := Button.new()
	close.text = "Close  [Esc]"
	close.pressed.connect(hide)
	heading.add_child(close)
	search = LineEdit.new()
	search.set_meta("target", "library.search")
	search.placeholder_text = "Search scenes, materials, descriptions…"
	search.clear_button_enabled = true
	search.keep_editing_on_text_submit = true
	search.max_length = 160
	search.text_changed.connect(func(_text): _refresh())
	search.text_submitted.connect(func(_text): _launch())
	search.gui_input.connect(_search_key)
	content.add_child(search)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 12)
	content.add_child(filters)
	category = OptionButton.new()
	category.set_meta("target", "library.category")
	category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_categories = Library.CATEGORIES.keys()
	for key in _categories: category.add_item(Library.CATEGORIES[key])
	category.item_selected.connect(func(_index): _refresh())
	filters.add_child(category)
	favourites_only = CheckButton.new()
	favourites_only.text = "Favourites only"
	favourites_only.set_meta("target", "library.favourites")
	favourites_only.toggled.connect(func(_on): _refresh())
	filters.add_child(favourites_only)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 20)
	content.add_child(columns)
	results = ItemList.new()
	results.set_meta("target", "library.results")
	results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	results.custom_minimum_size = Vector2(350, 300)
	results.item_selected.connect(func(_index): _details())
	results.item_activated.connect(func(_index): _launch())
	columns.add_child(results)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio = 0.8
	detail.custom_minimum_size.x = 245
	detail.add_theme_constant_override("separation", 14)
	columns.add_child(detail)
	detail_title = Label.new()
	detail_title.add_theme_font_size_override("font_size", 21)
	detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(detail_title)
	detail_tags = Label.new()
	detail_tags.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_tags.modulate = Color(0.4, 0.88, 0.83)
	detail.add_child(detail_tags)
	description = Label.new()
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(description)
	favourite_button = Button.new()
	favourite_button.text = "Add to favourites"
	favourite_button.set_meta("target", "library.favourite")
	favourite_button.pressed.connect(_toggle_favourite)
	detail.add_child(favourite_button)
	launch_button = Button.new()
	launch_button.text = "Open scene  [Enter]"
	launch_button.set_meta("target", "library.open")
	launch_button.pressed.connect(_launch)
	detail.add_child(launch_button)
	count_label = Label.new()
	content.add_child(count_label)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = "Choose a scene to read about it. Open starts its seeded composition."
	content.add_child(status)
	close_requested.connect(hide)
	window_input.connect(func(event):
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			hide()
			set_input_as_handled())


func setup(presets: Array, theme_value: Theme, preferences_path: String = Library.DEFAULT_PATH) -> void:
	theme = theme_value
	library.configure(presets)
	library.storage_path = preferences_path
	if not library.load_preferences(): status.text = library.last_error
	_refresh()


func open(current_id: String) -> void:
	_current_id = current_id
	_refresh(current_id)
	popup_centered_clamped(Vector2i(900, 620), 0.92)
	_fit_content.call_deferred()
	search.grab_focus()
	search.select_all()


func _fit_content() -> void:
	if not visible or not is_instance_valid(_margin): return
	var style := get_theme_stylebox("panel")
	_margin.position = Vector2(style.get_content_margin(SIDE_LEFT), style.get_content_margin(SIDE_TOP))
	_margin.size = Vector2(size) - style.get_minimum_size()


func selected_entry() -> Dictionary:
	var selection := results.get_selected_items()
	if selection.is_empty() or int(selection[0]) >= _rows.size(): return {}
	return library.entries[_rows[int(selection[0])]]


func _refresh(prefer_id: String = "") -> void:
	if not is_instance_valid(results): return
	if prefer_id.is_empty(): prefer_id = str(selected_entry().get("id", _current_id))
	_rows = library.matching(search.text, str(_categories[category.selected]), favourites_only.button_pressed)
	results.clear()
	var selected := 0
	for row in range(_rows.size()):
		var entry: Dictionary = library.entries[_rows[row]]
		results.add_item(("★  " if library.is_favourite(entry.id) else "    ") + str(entry.title))
		results.set_item_metadata(row, entry.id)
		results.set_item_tooltip(row, str(entry.description))
		if entry.id == prefer_id: selected = row
	if not _rows.is_empty():
		results.select(selected)
		results.ensure_current_is_visible()
	count_label.text = "%d of %d scenes  ·  ↑ / ↓ to browse  ·  Enter to open" % [_rows.size(), library.entries.size()]
	_details()


func _details() -> void:
	var entry := selected_entry()
	launch_button.disabled = entry.is_empty()
	favourite_button.disabled = entry.is_empty()
	if entry.is_empty():
		detail_title.text = "No scenes found"
		detail_tags.text = ""
		description.text = "Try fewer search terms or a different category. Turn off Favourites only to see the full catalogue."
		return
	detail_title.text = str(entry.title)
	detail_tags.text = " · ".join(entry.tags)
	description.text = str(entry.description)
	favourite_button.text = "Remove from favourites" if library.is_favourite(entry.id) else "Add to favourites"


func _toggle_favourite() -> void:
	var entry := selected_entry()
	if entry.is_empty() or not library.toggle_favourite(entry.id): return
	if not library.save_preferences():
		status.text = library.last_error
		message_requested.emit(library.last_error)
	else:
		status.text = "Favourites saved. Opening a scene resets that scene's seeded evolution."
	_refresh(entry.id)


func _launch() -> void:
	var entry := selected_entry()
	if entry.is_empty(): return
	hide()
	scene_requested.emit(int(entry.index))


func _search_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or not event.keycode in [KEY_DOWN, KEY_UP]: return
	if not _rows.is_empty():
		var items := results.get_selected_items()
		var index := int(items[0]) if not items.is_empty() else 0
		index = clampi(index + (1 if event.keycode == KEY_DOWN else -1), 0, _rows.size() - 1)
		results.select(index)
		results.ensure_current_is_visible()
		_details()
	search.accept_event()
