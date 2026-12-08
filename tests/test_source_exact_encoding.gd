extends SceneTree
## Scientific binary64 byte strings must be rejected atomically when malformed;
## a numeric-sign prefix must never reach the engine's empty-buffer fallback.
const Source = preload("res://core/source_model.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)
	print("PASS " if condition else "FAIL ", label)

func fixture() -> Dictionary:
	return {"schema": Source.SCHEMA, "manifest": {"source_id": "exact-byte-boundary"},
		"nodes": [{"id": "a", "position": [0, 0, 0], "value": 0.125}, {"id": "b", "position": [1, 0, 0], "value": -0.375}],
		"edges": [{"id": "ab", "from_index": 0, "to_index": 1, "weight": 0.75}]}

func _run() -> void:
	var source := Source.new()
	check(source.set_validated(fixture()).ok, "Ordinary finite source fixture loads")
	var original: Dictionary = source.get_dataset()
	var malformed: Array = ["+000000000000000", "-000000000000000", "000000000000000g", "0x00000000000000",
		"000000000000000", "00000000000000000", " 000000000000000", "000000000000000 ", "", null, 0, true, [], {},
		"000000000000f07f", "000000000000f0ff", "ffffffffffffffff"]
	var path := "user://qualification-source-hex-boundary.json"
	for kind in ["node", "edge"]:
		for value in malformed:
			var candidate := fixture()
			if kind == "node": candidate.nodes[0].value_f64_le = value
			else: candidate.edges[0].weight_f64_le = value
			var result := source.set_validated(candidate)
			check(not result.ok, "Malformed/nonfinite " + kind + " binary64 payload is refused: " + str(value))
			check(source.get_dataset() == original and source.get_node("a").value == 0.125 and source.get_edge("ab").weight == 0.75
				and source.incident_edges("a") == ["ab"], "Refusal preserves immutable snapshot and lookup indices")
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(JSON.stringify(candidate, "", false, true))
			file.close()
			check(not source.load_json(path).ok and source.get_dataset() == original,
				"Real JSON import also refuses malformed " + kind + " bytes without replacement")
	# Preserve supported values, case-insensitive hex and signed zero exactly.
	var valid: Array = [0.0, -0.0, 0.1, -0.7, 1.0e-300, -1.0e-300, 1.0e12, -1.0e12]
	for value in valid:
		var candidate := fixture()
		var bytes := PackedByteArray()
		bytes.resize(8)
		bytes.encode_double(0, value)
		candidate.nodes[0].value = value
		candidate.nodes[0].value_f64_le = bytes.hex_encode().to_upper()
		candidate.edges[0].weight = value
		candidate.edges[0].weight_f64_le = bytes.hex_encode()
		check(source.set_validated(candidate).ok, "Valid signed/finite binary64 encoding remains supported")
		check(Source._encode_exact(source.get_node("a").value) == bytes.hex_encode()
			and Source._encode_exact(source.get_edge("ab").weight) == bytes.hex_encode(),
			"Node and edge preserve the exact eight input bytes")
		check(source.export_json(path) == OK, "Exact supported payload exports")
		var imported := Source.new()
		check(imported.load_json(path).ok and Source._encode_exact(imported.get_node("a").value) == bytes.hex_encode()
			and Source._encode_exact(imported.get_edge("ab").weight) == bytes.hex_encode(),
			"Export and real-file import preserve all binary64 bits")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(source.load_json("res://data/synthetic_foundry.json").ok and source.get_dataset().manifest.historical_custody_verified,
		"Strict byte decoding preserves independently verified historical custody")
	print("SOURCE_EXACT_ENCODING_RESULT ", JSON.stringify({"checks": checks, "failures": failures,
		"malformed_payloads": malformed.size(), "valid_roundtrips": valid.size(), "scope": "Strict binary64 byte encoding, atomic source import and valid bit preservation"}))
	quit(0 if failures.is_empty() else 1)
