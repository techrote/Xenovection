extends RefCounted
## Lightweight catalogue search and personal favourites. No simulation state is
## stored here, and filtering never changes the stable scene/picker identities.
const Catalogue = preload("res://convergence/composition_catalogue.gd")
const Store = preload("res://convergence/composition_store.gd")
const SCHEMA := "xenovection.scene-library.v1"
const DEFAULT_PATH := "user://scene-library.json"
const MAX_BYTES := 65536
const CATEGORIES := {
	"": "All scenes", "source": "Source & filaments", "matter": "Procedural matter",
	"optical": "Optical studies", "composition": "Hybrid compositions", "phenomena": "Fields & living worlds"
}

var entries: Array[Dictionary] = []
var favourites: Array[String] = []
var storage_path := DEFAULT_PATH
var last_error := ""


func configure(presets: Array) -> void:
	entries.clear()
	for index in range(presets.size()):
		var preset: Dictionary = presets[index]
		var identity := Catalogue.stable_id(preset)
		var tags: Array[String] = []
		var phenomenon: Dictionary = preset.get("phenomena", {})
		if not phenomenon.is_empty():
			if not phenomenon.get("field", {}).is_empty(): tags.append("Fields")
			if not phenomenon.get("living", {}).is_empty(): tags.append("Living matter")
			if not str(phenomenon.get("living", {}).get("world_profile", "")).is_empty(): tags.append("Ecological audio")
			if phenomenon.get("optical", {}).get("volume", false): tags.append("Volume")
			if phenomenon.get("optical", {}).get("film", false): tags.append("Optical film")
		elif bool(preset.get("scientific", false)):
			tags.append("Scientific")
		else:
			tags.append(str(CATEGORIES.get(identity.get_slice(".", 0), "Visual instrument")))
		var title := str(preset.get("title", identity))
		var description := str(preset.get("description", ""))
		entries.append({"index": index, "id": identity, "title": title,
			"description": description, "category": identity.get_slice(".", 0), "tags": tags,
			"search": (title + " " + identity + " " + description + " " + " ".join(tags)).to_lower().replace("_", " ").replace(".", " ")})
	# A removed catalogue item is never allowed to point at another scene.
	favourites = _known_favourites(favourites)


func matching(query: String = "", category: String = "", favourites_only: bool = false) -> Array[int]:
	var result: Array[int] = []
	var terms := query.to_lower().strip_edges().replace("_", " ").replace(".", " ").split(" ", false)
	for entry in entries:
		if not category.is_empty() and entry.category != category: continue
		if favourites_only and not entry.id in favourites: continue
		var matches := true
		for term in terms:
			if not str(entry.search).contains(term):
				matches = false
				break
		if matches: result.append(int(entry.index))
	return result


func entry_for_id(identity: String) -> Dictionary:
	for entry in entries:
		if entry.id == identity: return entry
	return {}


func is_favourite(identity: String) -> bool:
	return identity in favourites


func toggle_favourite(identity: String) -> bool:
	if entry_for_id(identity).is_empty(): return false
	if identity in favourites:
		favourites.erase(identity)
	else:
		favourites.append(identity)
	return true


func _known_favourites(values: Array) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		if value is String and not value in result and not entry_for_id(value).is_empty(): result.append(value)
	return result


func load_preferences() -> bool:
	last_error = ""
	if not FileAccess.file_exists(storage_path): return true
	var file := FileAccess.open(storage_path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		last_error = "Cannot read scene favourites."
		return false
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		last_error = "Scene favourites file is not valid JSON."
		return false
	var data = parser.data
	if not data is Dictionary or data.get("schema") != SCHEMA or not data.get("favourites") is Array or data.favourites.size() > 256:
		last_error = "Scene favourites file is invalid."
		return false
	for identity in data.favourites:
		if not identity is String or identity.length() > 160:
			last_error = "Scene favourites contain an invalid identity."
			return false
	favourites = _known_favourites(data.favourites)
	return true


func save_preferences() -> bool:
	last_error = ""
	if Store.write(storage_path, {"schema": SCHEMA, "favourites": favourites}): return true
	last_error = "Favourites changed for this session; the file could not be saved."
	return false
