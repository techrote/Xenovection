extends SceneTree
## Search and persistent favourites must not change composition identity or the
## active instrument. Includes malformed files and reordered catalogues.
const Library = preload("res://convergence/scene_library.gd")
const Main = preload("res://main.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)


func write_raw(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value)
	file.close()


func _run() -> void:
	var presets := Main._composition_presets()
	var library := Library.new()
	library.storage_path = "user://test-scene-library.json"
	library.configure(presets)
	check(library.entries.size() == 45 and library.matching().size() == 45, "Search retains all 45 existing compositions")
	for index in range(presets.size()):
		check(library.entries[index].id == presets[index].stable_id and library.entries[index].index == index,
			"Unfiltered catalogue preserves identity and picker index: " + str(presets[index].stable_id))
	var matches := library.matching("  LANTERN   MARSH ")
	check(matches.size() == 1 and library.entries[matches[0]].id == "phenomena.lantern_marsh", "Case-insensitive AND search finds a world by name")
	check(library.matching("phenomena.lantern_marsh") == matches, "Persistent dotted identity and underscore search resolve the same world")
	check(library.matching("ecological audio").size() == 8, "Capability search discovers all eight audio-capable worlds")
	check(library.matching("", "source").size() == 7 and library.matching("", "phenomena").size() == 20,
		"Categories retain both legacy source scenes and all phenomenon scenes")
	check(library.matching("lantern", "source").is_empty() and library.matching("no-such-scene").is_empty(), "Empty intersections never fall back to another scene")
	check(not library.toggle_favourite("unknown") and library.favourites.is_empty(), "Unknown favourite cannot target a different composition")
	check(library.toggle_favourite("phenomena.lantern_marsh") and library.toggle_favourite("source.flow"), "Distinct domain favourites can be authored")
	check(library.matching("", "", true).size() == 2 and library.matching("", "phenomena", true) == matches,
		"Favourite-only filter composes with category filtering")
	check(library.save_preferences(), "Bounded favourites save succeeds")
	var recovered := Library.new()
	var reordered := presets.duplicate(true)
	reordered.reverse()
	recovered.configure(reordered)
	recovered.storage_path = library.storage_path
	check(recovered.load_preferences() and recovered.favourites == library.favourites, "Favourites round-trip by stable ID after catalogue reorder")
	var reordered_match := recovered.matching("lantern", "", true)
	check(reordered_match.size() == 1 and recovered.entries[reordered_match[0]].id == "phenomena.lantern_marsh",
		"Reordered search returns the new picker index for the original identity")
	library.toggle_favourite("source.flow")
	check(library.save_preferences() and FileAccess.file_exists(library.storage_path + ".bak"), "Second save retains the previous favourites file")
	var before := recovered.favourites.duplicate()
	for invalid in ["{", "[]", '{"schema":"wrong","favourites":[]}', '{"schema":"xenovection.scene-library.v1","favourites":[4]}']:
		write_raw(library.storage_path, invalid)
		check(not recovered.load_preferences() and recovered.favourites == before, "Malformed favourites reject atomically: " + invalid)
	write_raw(library.storage_path, "x".repeat(Library.MAX_BYTES + 1))
	check(not recovered.load_preferences() and recovered.favourites == before, "Oversized favourites reject before parsing or state mutation")
	write_raw(library.storage_path, JSON.stringify({"schema": Library.SCHEMA, "favourites": ["source.flow", "source.flow", "removed.scene"]}))
	check(recovered.load_preferences() and recovered.favourites == ["source.flow"], "Duplicate and removed identities are pruned without index substitution")
	for suffix in ["", ".tmp", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(library.storage_path + suffix))
	check(recovered.load_preferences(), "Absent preferences do not prevent scene browsing")
	print("SCENE_LIBRARY_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
