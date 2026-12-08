extends RefCounted
## One bounded file or retained-take check. Catalogue and schema inputs are copies;
## this worker never touches a Node, a scene, the live tape or shared caches.
const Timeline = preload("res://phenomena/timeline_store.gd")
var _thread: Thread
var _cancelled := false

func start(path: String, catalogue: Dictionary, snapshot_validator: Callable) -> Error:
	return _launch(_prepare.bind(path, catalogue, snapshot_validator))

func start_snapshot(value: Dictionary, recipe: Dictionary, snapshot_validator: Callable) -> Error:
	return _launch(_prepare_snapshot.bind(value, recipe, snapshot_validator))

func _launch(work: Callable) -> Error:
	if _thread != null: return ERR_ALREADY_IN_USE
	_cancelled = false
	_thread = Thread.new()
	var error := _thread.start(work, Thread.PRIORITY_LOW)
	if error != OK: _thread = null
	return error

func is_finished() -> bool:
	return _thread != null and not _thread.is_alive()

func cancel() -> void:
	# Cancellation is a main-thread ownership decision. The bounded worker may
	# finish its current validation, but its data can no longer enter the world.
	_cancelled = true

func finish() -> Dictionary:
	if not is_finished(): return {}
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	return {"ok": false, "cancelled": true} if _cancelled else result

func shutdown() -> void:
	_cancelled = true
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

func _prepare(path: String, catalogue: Dictionary, snapshot_validator: Callable) -> Dictionary:
	var started := Time.get_ticks_usec()
	var result := Timeline.read(path)
	if result.ok:
		var value: Variant = result.data
		if not value is Dictionary or not value.get("initial") is Dictionary:
			result = {"ok": false, "error": "Timeline has no authored initial settings"}
		else:
			var candidate: Dictionary = catalogue.get(str(value.initial.get("recipe_id", "")), {})
			result = Timeline.validate(value, candidate, snapshot_validator)
	result.validation_usec = Time.get_ticks_usec() - started
	return result

func _prepare_snapshot(value: Dictionary, recipe: Dictionary, snapshot_validator: Callable) -> Dictionary:
	var started := Time.get_ticks_usec()
	var result := Timeline.validate(value, recipe, snapshot_validator)
	result.validation_usec = Time.get_ticks_usec() - started
	return result
