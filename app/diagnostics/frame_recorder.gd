extends RefCounted
## Bounded wall-frame samples and real rendering-server timing when available.
## GPU timestamp queries on software devices are labelled as software rendering.
const VerifiedFile = preload("res://core/verified_file.gd")

const WINDOW := 1800
var _wall := PackedFloat64Array()
var _cpu := PackedFloat64Array()
var _gpu := PackedFloat64Array()
var _script := PackedFloat64Array()
var _cursor: int = 0
var _count: int = 0
var _viewport: RID
var _viewport_node: WeakRef
var _last_usec: int = 0
var _total_frames: int = 0
var _first_usec: int = 0
var _metadata: Dictionary = {}
var _last_presentation: Array = []
var _presentation_segments: Array[Dictionary] = []

func setup(viewport: Viewport) -> void:
	_viewport = viewport.get_viewport_rid()
	_viewport_node = weakref(viewport)
	_wall.resize(WINDOW)
	_cpu.resize(WINDOW)
	_gpu.resize(WINDOW)
	_script.resize(WINDOW)
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(_viewport, true)
	var device: String = RenderingServer.get_video_adapter_name()
	_metadata = {"godot": Engine.get_version_info().string, "os": OS.get_name(),
		"cpu": OS.get_processor_name(), "logical_processors": OS.get_processor_count(),
		"software_threads_environment": OS.get_environment("LP_NUM_THREADS"),
		"device": device, "driver": RenderingServer.get_current_rendering_driver_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"api": RenderingServer.get_video_adapter_api_version(),
		"display": DisplayServer.get_name(),
		"software_device": device.to_lower().contains("llvmpipe") or device.to_lower().contains("lavapipe") or device.to_lower().contains("swiftshader") or device.to_lower().contains("basic render"),
		"headless": DisplayServer.get_name() == "headless"}
	reset()

func reset() -> void:
	_cursor = 0
	_count = 0
	_total_frames = 0
	_first_usec = Time.get_ticks_usec()
	_last_usec = _first_usec
	_last_presentation.clear()
	_presentation_segments.clear()

func sample(script_usec: int) -> void:
	var settings := _presentation_key()
	if settings != _last_presentation:
		_last_presentation = settings
		_presentation_segments.append({"frame": _total_frames, "settings": _presentation_state(false)})
	var now: int = Time.get_ticks_usec()
	_wall[_cursor] = float(now - _last_usec) / 1000.0
	_last_usec = now
	_script[_cursor] = float(script_usec) / 1000.0
	_cpu[_cursor] = 0.0
	_gpu[_cursor] = 0.0
	if not _metadata.headless:
		_cpu[_cursor] = RenderingServer.viewport_get_measured_render_time_cpu(_viewport) + RenderingServer.get_frame_setup_time_cpu()
		_gpu[_cursor] = RenderingServer.viewport_get_measured_render_time_gpu(_viewport)
	_cursor = (_cursor + 1) % WINDOW
	_count = mini(_count + 1, WINDOW)
	_total_frames += 1
	var first_retained := maxi(0, _total_frames - WINDOW)
	while _presentation_segments.size() > 1 and int(_presentation_segments[1].frame) <= first_retained:
		_presentation_segments.pop_front()

func _distribution(values: PackedFloat64Array) -> Dictionary:
	if _count == 0:
		return {"p50_ms": 0.0, "p95_ms": 0.0, "p99_ms": 0.0, "mean_ms": 0.0, "max_ms": 0.0}
	var sorted: PackedFloat64Array = values.slice(0, _count)
	sorted.sort()
	var total: float = 0.0
	for value in sorted:
		total += value
	return {"p50_ms": sorted[int((_count - 1) * 0.5)],
		"p95_ms": sorted[int(ceil((_count - 1) * 0.95))],
		"p99_ms": sorted[int(ceil((_count - 1) * 0.99))],
		"mean_ms": total / _count, "max_ms": sorted[-1]}

func snapshot(extra: Dictionary = {}) -> Dictionary:
	var wall: Dictionary = _distribution(_wall)
	var cpu: Dictionary = _distribution(_cpu)
	var gpu: Dictionary = _distribution(_gpu)
	var result: Dictionary = {
		"schema": "xenovection.performance.v1", "platform": _metadata,
		"samples": _count, "total_frames": _total_frames,
		"duration_seconds": float(Time.get_ticks_usec() - _first_usec) / 1000000.0,
		"fps_from_mean_frame": 1000.0 / wall.mean_ms if _count > 0 and wall.mean_ms > 0.0 else 0.0,
		"wall_frame": wall, "render_cpu": cpu,
		"gpu_timing_available": gpu.mean_ms > 0.0 and not _metadata.headless,
		"render_gpu": gpu if gpu.mean_ms > 0.0 and not _metadata.headless else null,
		"application_update": _distribution(_script),
		"draw_calls_3d": RenderingServer.viewport_get_render_info(_viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"draw_calls_total": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"rendered_primitives": RenderingServer.viewport_get_render_info(_viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"primitive_count_scope": "Visible 3D viewport; UI canvas excluded",
		"engine_static_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"engine_video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"memory_scope": "Engine allocations/proxies, not process RSS or total driver VRAM",
		"presentation": _presentation_state(false),
		"measurement_presentation": _measurement_presentation(),
		"timestamp": Time.get_datetime_string_from_system(true)}
	result.merge(extra)
	return result

func save(path: String, extra: Dictionary = {}) -> Error:
	# Observe presentation when the receipt is emitted, not only when the
	# recorder starts. F8 can change both scale and VSync during one session.
	var receipt := snapshot(extra)
	receipt.presentation = _presentation_state(true)
	receipt.render_target_pixels = receipt.presentation.output_image_pixels
	return VerifiedFile.write(path, JSON.stringify(receipt, "\t").to_utf8_buffer())

func _presentation_key() -> Array:
	var viewport: Viewport = _viewport_node.get_ref() if _viewport_node != null else null
	if viewport == null: return [false]
	var logical := viewport.get_visible_rect().size
	var pixels := Vector2i.ZERO
	var vsync := -1
	if DisplayServer.get_name() != "headless":
		var window_id := viewport.get_window().get_window_id()
		pixels = DisplayServer.window_get_size(window_id)
		vsync = DisplayServer.window_get_vsync_mode(window_id)
	return [logical.x, logical.y, pixels.x, pixels.y, viewport.scaling_3d_scale,
		viewport.scaling_3d_mode, viewport.msaa_3d, viewport.screen_space_aa, viewport.use_taa, vsync]

func _measurement_presentation() -> Dictionary:
	var segments: Array = []
	var first_retained := maxi(0, _total_frames - WINDOW)
	for segment in _presentation_segments:
		segments.append({"first_sample": maxi(0, int(segment.frame) - first_retained), "settings": segment.settings.duplicate(true)})
	return {"consistent": _count > 0 and segments.size() == 1,
		"current_matches_last_sample": _count > 0 and _presentation_key() == _last_presentation,
		"segments": segments, "scope": "Settings observed at each retained frame-sample boundary; final image readback occurs only when saving"}

func _presentation_state(read_image: bool) -> Dictionary:
	var viewport: Viewport = _viewport_node.get_ref() if _viewport_node != null else null
	var available := viewport != null and DisplayServer.get_name() != "headless"
	var result := {"available": available, "logical_canvas": [0, 0], "window_pixels": [0, 0],
		"output_image_pixels": [0, 0], "output_image_readback": false,
		"output_image_scope": "Final composited image, including UI and 3D upscaling; not inferred internal 3D texture dimensions",
		"render_scale_3d": null, "scaling_mode_3d": null, "msaa_3d": null, "screen_space_aa": null, "taa": null,
		"vsync_mode": null, "vsync_name": "unavailable", "vsync_source": "DisplayServer.window_get_vsync_mode",
		"vsync_scope": "Engine-reported window mode; compositor and driver frame pacing require separate observation"}
	if viewport == null: return result
	var logical := viewport.get_visible_rect().size
	result.logical_canvas = [logical.x, logical.y]
	result.render_scale_3d = viewport.scaling_3d_scale
	result.scaling_mode_3d = viewport.scaling_3d_mode
	result.msaa_3d = viewport.msaa_3d
	result.screen_space_aa = viewport.screen_space_aa
	result.taa = viewport.use_taa
	if not available: return result
	var window := viewport.get_window()
	var window_id := window.get_window_id()
	var pixels := DisplayServer.window_get_size(window_id)
	result.window_pixels = [pixels.x, pixels.y]
	var mode := DisplayServer.window_get_vsync_mode(window_id)
	result.vsync_mode = mode
	match mode:
		DisplayServer.VSYNC_DISABLED: result.vsync_name = "Disabled"
		DisplayServer.VSYNC_ENABLED: result.vsync_name = "Enabled"
		DisplayServer.VSYNC_ADAPTIVE: result.vsync_name = "Adaptive"
		DisplayServer.VSYNC_MAILBOX: result.vsync_name = "Mailbox"
		_: result.vsync_name = "Unknown (%d)" % mode
	if read_image:
		var image := viewport.get_texture().get_image()
		if image != null and not image.is_empty():
			result.output_image_pixels = [image.get_width(), image.get_height()]
			result.output_image_readback = true
	return result
