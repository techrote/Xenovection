extends RefCounted
## Conservative image-content audit for source and independently extracted runs.
## This detects missing/undecodable/uniform-dark images; visual review remains required.
const MAX_CAPTURES := 512
const MAX_SAMPLES := 131072
const BRIGHT_THRESHOLD := 0.06
var directory := ""
var failures: Array[String] = []
var captures: Array[Dictionary] = []

const COMPOSITING_DIRECTORY := "phenomena-compositing-witness"
const COMPOSITING_IDS := ["pressure_garden", "spectral_reefs"]
const OPAQUE_SUFFIXES := ["-foreground-control.png", "-foreground-phenomena.png"]
var allow_opaque_controls := false
var build: Dictionary = {}

func audit(root_path: String, opaque_controls := false, expected_build: Dictionary = {}) -> Dictionary:
	directory = root_path
	allow_opaque_controls = opaque_controls
	build = expected_build
	failures.clear()
	captures.clear()
	var files: Array[String] = []
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		failures.append("Capture directory is missing or inaccessible")
	else:
		_scan(directory,files,0)
	files.sort()
	if files.is_empty():
		failures.append("No PNG captures were found")
	if files.size() > MAX_CAPTURES:
		failures.append("Capture count exceeds the declared audit bound of %d" % MAX_CAPTURES)
	else:
		for path in files:
			captures.append(_inspect(path))
	var expectations := _validate_opaque_controls() if allow_opaque_controls else {}
	var duplicate_pixels: Dictionary = {}
	for capture in captures:
		var digest: String = str(capture.get("pixel_sha256",""))
		if digest.is_empty():
			continue
		if not duplicate_pixels.has(digest):
			duplicate_pixels[digest] = []
		duplicate_pixels[digest].append(capture.file)
	var identical: Array = []
	for digest in duplicate_pixels:
		if duplicate_pixels[digest].size() > 1:
			identical.append({"pixel_sha256":digest,"files":duplicate_pixels[digest]})
	var receipt := {"schema":"xenovection.capture-audit.v1",
		"status":"PASS" if failures.is_empty() else "FAIL","captures_checked":captures.size(),
		"capture_directory":directory,"captures":captures,"failures":failures,
		"identical_pixel_groups":identical,"visual_review_required":true,
		"opaque_compositing_expectation":expectations,
		"policy":{"minimum_bright_samples":51,"bright_channel_threshold":BRIGHT_THRESHOLD,
			"minimum_rgb_range":1.0/255.0,"maximum_samples_per_image":MAX_SAMPLES,
			"note":"Conservative corruption/black-frame gate. UI pixels can satisfy coverage; central-scene statistics and independent visual inspection remain necessary. No aesthetic acceptance is implied."}}
	return receipt

func _scan(path: String, files: Array[String], depth: int) -> void:
	if depth > 8:
		failures.append("Capture directory nesting exceeds audit bound")
		return
	for name in DirAccess.get_files_at(path):
		if name.get_extension().to_lower() == "png":
			files.append(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		_scan(path.path_join(name),files,depth+1)

func _inspect(path: String) -> Dictionary:
	var relative := path.trim_prefix(directory).trim_prefix("/").trim_prefix("\\")
	var result := {"file":relative.replace("\\", "/"),"sha256":FileAccess.get_sha256(path),"status":"FAIL"}
	var image := Image.new()
	var error := image.load(path)
	if error != OK or image.is_empty():
		failures.append("PNG failed actual image decoding: "+relative)
		result.decode_error = error
		return result
	var width := image.get_width()
	var height := image.get_height()
	result.dimensions = [width,height]
	var hasher := HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	hasher.update(image.get_data())
	result.pixel_sha256 = hasher.finish().hex_encode()
	if width < 32 or height < 32:
		failures.append("Capture has implausibly small dimensions: "+relative)
		return result
	var stride := maxi(4,ceili(sqrt(float(width)*float(height)/MAX_SAMPLES)))
	var count := 0
	var bright := 0
	var luma_lit := 0
	var central_count := 0
	var central_bright := 0
	var rgb_sum := Vector3.ZERO
	var rgb_min := Vector3.ONE
	var rgb_max := Vector3.ZERO
	var luma_min := 1.0
	var luma_max := 0.0
	var luma_sum := 0.0
	var luma_squared_sum := 0.0
	var central := Rect2(Vector2(width*0.20,height*0.20),Vector2(width*0.55,height*0.50))
	for y in range(0,height,stride):
		for x in range(0,width,stride):
			var colour := image.get_pixel(x,y)
			var rgb := Vector3(colour.r,colour.g,colour.b)*colour.a
			var luma := rgb.dot(Vector3(0.2126,0.7152,0.0722))
			var is_bright := maxf(rgb.x,maxf(rgb.y,rgb.z)) > BRIGHT_THRESHOLD
			rgb_sum += rgb
			rgb_min = Vector3(minf(rgb_min.x,rgb.x),minf(rgb_min.y,rgb.y),minf(rgb_min.z,rgb.z))
			rgb_max = Vector3(maxf(rgb_max.x,rgb.x),maxf(rgb_max.y,rgb.y),maxf(rgb_max.z,rgb.z))
			luma_min = minf(luma_min,luma)
			luma_max = maxf(luma_max,luma)
			luma_sum += luma
			luma_squared_sum += luma*luma
			count += 1
			bright += int(is_bright)
			luma_lit += int(luma > BRIGHT_THRESHOLD)
			if central.has_point(Vector2(x,y)):
				central_count += 1
				central_bright += int(is_bright)
	var rgb_mean := rgb_sum/maxi(1,count)
	var luma_mean := luma_sum/maxi(1,count)
	var rgb_range := rgb_max-rgb_min
	var variation := maxf(rgb_range.x,maxf(rgb_range.y,rgb_range.z))
	result.merge({"samples":count,"stride":stride,"bright_samples":bright,
		"lit_fraction":float(bright)/maxi(1,count),"luminance_lit_fraction":float(luma_lit)/maxi(1,count),
		"rgb_mean":[rgb_mean.x,rgb_mean.y,rgb_mean.z],"rgb_min":[rgb_min.x,rgb_min.y,rgb_min.z],
		"rgb_max":[rgb_max.x,rgb_max.y,rgb_max.z],"maximum_channel_range":variation,
		"luminance_mean":luma_mean,"luminance_min":luma_min,"luminance_max":luma_max,
		"luminance_stddev":sqrt(maxf(0.0,luma_squared_sum/maxi(1,count)-luma_mean*luma_mean)),
		"central_scene_samples":central_count,"central_scene_lit_fraction":float(central_bright)/maxi(1,central_count)})
	result.ordinary_status = "PASS" if bright > 50 and variation >= 1.0/255.0 else "FAIL"
	if allow_opaque_controls and _is_opaque_control(str(result.file)):
		# Only the later, source-bound relation check can accept this image.
		result.expectation = "opaque-compositing-negative-control"
	elif result.ordinary_status == "FAIL":
		failures.append("Capture is black, empty or effectively uniform: "+relative)
	else:
		result.status = "PASS"
	return result

static func compositing_capture_names(id: String) -> Array[String]:
	var names: Array[String] = [id + "-baseline.png"]
	var layers := ["terrain", "canopies", "living", "field", "optics"]
	if id == "pressure_garden": layers.append("second-film")
	for layer in layers:
		names.append(id + "-" + layer + "-hidden.png")
		names.append(id + "-" + layer + "-returned.png")
	for suffix in ["resource", "material-returned", "reverse-camera", "reverse-camera-optics-returned",
		"camera-returned", "foreground-phenomena", "foreground-control", "final"]:
		names.append(id + "-" + suffix + ".png")
	return names

static func _is_opaque_control(relative: String) -> bool:
	for id in COMPOSITING_IDS:
		for suffix in OPAQUE_SUFFIXES:
			if relative == COMPOSITING_DIRECTORY + "/" + id + suffix: return true
	return false

static func _is_sha(value: Variant, length: int) -> bool:
	if not value is String or value.length() != length: return false
	for character in value:
		if not character in "0123456789abcdef": return false
	return true

func _validate_opaque_controls() -> Dictionary:
	var issues: Array[String] = []
	var receipt_path := directory.path_join(COMPOSITING_DIRECTORY).path_join("phenomena-compositing.json")
	var result := {"enabled":true, "status":"FAIL", "receipt":COMPOSITING_DIRECTORY + "/phenomena-compositing.json",
		"accepted_controls":[], "failures":issues,
		"policy":"Only four named opaque-red depth controls; complete source-bound passing witness, hashed captures, exact paired pixels and healthy unoccluded returns are required. All other images keep the ordinary nonuniformity gate."}
	var parsed: Variant = null
	if FileAccess.file_exists(receipt_path):
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(receipt_path)) == OK: parsed = parser.data
	if not parsed is Dictionary:
		issues.append("Missing or malformed compositing witness receipt")
		return _reject_expectation(result)
	var witness: Dictionary = parsed
	result.receipt_sha256 = FileAccess.get_sha256(receipt_path)
	var declared: Variant = witness.get("build")
	if not declared is Dictionary or not _is_sha(build.get("source_sha"), 40) or not _is_sha(build.get("tree_sha"), 40):
		issues.append("Opaque controls require an independently supplied committed source/tree identity")
	elif declared.get("source_sha") != build.source_sha or declared.get("tree_sha") != build.tree_sha:
		issues.append("Compositing witness source/tree identity does not match the executing build")
	else:
		result.build = {"source_sha":build.source_sha, "tree_sha":build.tree_sha}
	if witness.get("schema") != "xenovection.phenomena-compositing.v2" or not _number_at_least(witness.get("checks"), 84) \
		or witness.get("failures") != [] or witness.get("graphical_qualification") != true \
		or witness.get("renderer") != "forward_plus" or witness.get("driver") != "vulkan" \
		or witness.get("source_unchanged") != true or not _numeric_array_equal(witness.get("resolution"), [1000, 650]):
		issues.append("Compositing witness is incomplete, failed, non-native or has unexpected dimensions")
	var manifest: Variant = witness.get("capture_manifest")
	var scenes: Variant = witness.get("scenes")
	if not manifest is Dictionary or not scenes is Array or scenes.size() != 2:
		issues.append("Compositing witness is missing its complete image manifest or two scene records")
		return _reject_expectation(result)
	var actual := {}
	for capture in captures: actual[capture.file] = capture
	var expected_names: Array[String] = []
	for id in COMPOSITING_IDS: expected_names.append_array(compositing_capture_names(id))
	if manifest.size() != expected_names.size(): issues.append("Compositing capture manifest has an unexpected image count")
	var actual_witness_count := 0
	for relative in actual:
		if str(relative).begins_with(COMPOSITING_DIRECTORY + "/"): actual_witness_count += 1
	if actual_witness_count != expected_names.size(): issues.append("Compositing capture directory is incomplete or contains undeclared images")
	for name in expected_names:
		var relative := COMPOSITING_DIRECTORY + "/" + name
		var capture: Dictionary = actual.get(relative, {})
		var entry: Variant = manifest.get(name)
		if capture.is_empty() or not entry is Dictionary:
			issues.append("Expected compositing capture or manifest entry is missing: " + name)
			continue
		if capture.get("dimensions") != [1000, 650] or not _numeric_array_equal(entry.get("dimensions"), capture.get("dimensions", [])) \
			or not _is_sha(entry.get("sha256"), 64) or entry.get("sha256") != capture.get("sha256") \
			or not _is_sha(entry.get("pixel_sha256"), 64) or entry.get("pixel_sha256") != capture.get("pixel_sha256"):
			issues.append("Compositing capture dimensions or hashes disagree: " + name)
		if not _is_opaque_control(relative) and capture.get("ordinary_status") != "PASS":
			issues.append("Unoccluded compositing control is not a healthy nonuniform image: " + name)
	var seen := {}
	for scene in scenes:
		if not scene is Dictionary or not scene.get("id") in COMPOSITING_IDS or seen.has(scene.get("id")):
			issues.append("Compositing scene records are missing, duplicated or unexpected")
			continue
		var id: String = scene.id
		seen[id] = true
		if scene.get("simulation_ticks") != 240 or scene.get("opaque_foreground_max_error") != 0.0 \
			or scene.get("numerical_unchanged") != true or scene.get("resources_unchanged") != true \
			or scene.get("authored_unchanged") != true or not _numeric_array_equal(scene.get("priorities"), [-10, -2, -1, 0, 1, 2, 3]):
			issues.append("Compositing scene did not complete its required state/depth checks: " + id)
		for relation in ["camera_return", "reverse_optics_return", "final_return"]:
			var value: Variant = scene.get(relation)
			if not value is Dictionary or value.get("maximum") != 0.0 or value.get("changed") != 0 or value.get("pixels") != 650000:
				issues.append("Compositing round trip is missing or failed: " + id + "/" + relation)
		var layers: Variant = scene.get("visibility")
		var expected_layers := ["terrain", "canopies", "living", "field", "optics"]
		if id == "pressure_garden": expected_layers.append("second-film")
		var seen_layers := {}
		if not layers is Array or layers.size() != expected_layers.size():
			issues.append("Compositing visibility controls are incomplete: " + id)
		else:
			for layer in layers:
				if not layer is Dictionary or not layer.get("layer") in expected_layers or seen_layers.has(layer.get("layer")):
					issues.append("Compositing visibility control is duplicated or unexpected: " + id)
					continue
				seen_layers[layer.layer] = true
				var removal: Variant = layer.get("removal")
				var restoration: Variant = layer.get("return")
				if not removal is Dictionary or not restoration is Dictionary \
					or not _number_at_least(removal.get("changed"), 1001) or removal.get("pixels") != 650000 \
					or restoration.get("maximum") != 0.0 or restoration.get("changed") != 0 or restoration.get("pixels") != 650000:
					issues.append("Compositing visibility relation failed: " + id + "/" + str(layer.layer))
		var prefix := COMPOSITING_DIRECTORY + "/" + id
		var baseline: Dictionary = actual.get(prefix + "-baseline.png", {})
		var final_image: Dictionary = actual.get(prefix + "-final.png", {})
		if baseline.get("pixel_sha256", "") == "" or baseline.get("pixel_sha256") != final_image.get("pixel_sha256"):
			issues.append("Unoccluded baseline/final pixels do not match: " + id)
		var left: Dictionary = actual.get(prefix + OPAQUE_SUFFIXES[0], {})
		var right: Dictionary = actual.get(prefix + OPAQUE_SUFFIXES[1], {})
		if left.get("pixel_sha256", "") == "" or left.get("pixel_sha256") != right.get("pixel_sha256"):
			issues.append("Opaque foreground pair does not have exact matching pixels: " + id)
		# Decode and inspect every foreground pixel; the ordinary stride samples
		# cannot authorize an exemption or miss a one-pixel corrupt control.
		for suffix in OPAQUE_SUFFIXES:
			var path := directory.path_join(prefix + suffix)
			if not _full_opaque_red(path): issues.append("Opaque foreground is outside its expected fully opaque red range: " + id + suffix)
	if not issues.is_empty(): return _reject_expectation(result)
	for id in COMPOSITING_IDS:
		for suffix in OPAQUE_SUFFIXES:
			var relative: String = COMPOSITING_DIRECTORY + "/" + id + suffix
			actual[relative].status = "PASS"
			result.accepted_controls.append(relative)
	result.status = "PASS"
	return result

func _reject_expectation(result: Dictionary) -> Dictionary:
	for issue in result.failures: failures.append("Opaque compositing expectation: " + str(issue))
	return result

static func _full_opaque_red(path: String) -> bool:
	var image := Image.new()
	if not FileAccess.file_exists(path) or image.load(path) != OK or image.get_size() != Vector2i(1000, 650): return false
	image.convert(Image.FORMAT_RGBA8)
	var pixels := image.get_data()
	# The unshaded fixture's (0.65, 0.06, 0.025) material is tone mapped.
	# Both observed native platforms produce RGB8 (185, 15, 6). These narrow
	# channel intervals allow small renderer quantization differences, not any
	# arbitrary red/dark/uniform image. Paired hashes must still agree exactly.
	for offset in range(0, pixels.size(), 4):
		if pixels[offset] < 180 or pixels[offset] > 190 or pixels[offset + 1] < 12 or pixels[offset + 1] > 18 \
			or pixels[offset + 2] < 3 or pixels[offset + 2] > 9 or pixels[offset + 3] != 255: return false
	return true

static func _number_at_least(value: Variant, minimum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= minimum

static func _numeric_array_equal(value: Variant, expected: Array) -> bool:
	if not value is Array or value.size() != expected.size(): return false
	for index in range(expected.size()):
		if not (value[index] is int or value[index] is float) or value[index] != expected[index]: return false
	return true
