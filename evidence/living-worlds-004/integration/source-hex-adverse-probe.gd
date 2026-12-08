extends SceneTree
const Source = preload("res://core/source_model.gd")
func _initialize() -> void:
	var source := Source.new()
	for code in ["000000000000e03f", "+000000000000000", "-000000000000000", "000000000000000g"]:
		var result := source.set_validated({"schema": Source.SCHEMA, "manifest": {"source_id": "hex-review"},
			"nodes": [{"id": "n", "position": [0, 0, 0], "value": 0.5, "value_f64_le": code}], "edges": []})
		print("SOURCE_HEX_REVIEW ", JSON.stringify({"hex": code, "valid_hex_number": code.is_valid_hex_number(false), "result": result,
			"value": source.get_dataset().get("nodes", [{}])[0].get("value")}))
	quit()
