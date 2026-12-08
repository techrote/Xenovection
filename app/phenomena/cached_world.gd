extends "res://ecology/world.gd"
## Exact execution adapter for living landscapes. The protected planar solver
## remains unchanged. Only static source geometry and grid neighbours are cached;
## every Float32 write, source order, coefficient and RNG call is retained.
## Maintenance: _evolve_fields and _neighbors mirror donor equations. Changes to
## those donor methods require the complete test_cached_world.gd differential;
## numerical features belong in the donor, not independently in this adapter.
var _neighbors_grid: Array[Vector4i] = _grid_neighbors()
var _source_definition: Array = []
var _source_cells: Array[PackedInt32Array] = []
var _source_weights: Array[PackedFloat64Array] = []
var _cache_valid := false
var source_cache_builds := 0
var cached_source_cells := 0
## The donor visits this exact dy-major, dx-minor order before applying its
## 32-candidate ceiling. Keep offsets and empty lookup fallback immutable.
const EMPTY_BUCKET := []
var _neighbor_offsets: Array[Vector2i] = _make_neighbor_offsets()


static func _make_neighbor_offsets() -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	for dy in range(-3, 4):
		for dx in range(-3, 4): offsets.append(Vector2i(dx, dy))
	return offsets


static func _grid_neighbors() -> Array[Vector4i]:
	var result: Array[Vector4i] = []
	for y in range(N):
		for x in range(N):
			result.append(Vector4i(y * N + maxi(0, x - 1), y * N + mini(N - 1, x + 1),
				maxi(0, y - 1) * N + x, mini(N - 1, y + 1) * N + x))
	return result


func _rebuild_source_cache() -> void:
	_source_definition = config.sources.duplicate(true)
	_source_cells.clear()
	_source_weights.clear()
	cached_source_cells = 0
	for src in _source_definition:
		var center := Vector2(float(src[0]), float(src[1]))
		var cells := PackedInt32Array()
		var weights := PackedFloat64Array()
		for y in range(N):
			for x in range(N):
				# Vector2 rounding and distance expression intentionally match World.
				var p := Vector2(x + 0.5, y + 0.5) / N
				if p.distance_squared_to(center) < 0.012:
					cells.append(y * N + x)
					weights.append(exp(-p.distance_squared_to(center) * 160.0))
		_source_cells.append(cells)
		_source_weights.append(weights)
		cached_source_cells += cells.size()
	_cache_valid = true
	source_cache_builds += 1


func _evolve_fields() -> void:
	var started := Time.get_ticks_usec()
	var diff: float = float(effective.diffusion)
	for i in range(N * N):
		var adjacent: Vector4i = _neighbors_grid[i]
		var a: float = resource[i]
		var s: float = signal_field[i]
		next_resource[i] = clampf(a + diff * (resource[adjacent.x] + resource[adjacent.y] + resource[adjacent.z] + resource[adjacent.w] - 4.0 * a) + 0.003 * (0.4 - a), 0.0, 1.0)
		next_signal[i] = clampf(s + diff * (signal_field[adjacent.x] + signal_field[adjacent.y] + signal_field[adjacent.z] + signal_field[adjacent.w] - 4.0 * s) - 0.018 * s, 0.0, 1.0)
	# Sources are public authored data. Equality catches additions, removals,
	# reordering and in-place edits; an empty list is also a valid cached layout.
	if not _cache_valid or _source_definition != config.sources:
		_rebuild_source_cache()
	for source_index in range(_source_definition.size()):
		var src: Array = _source_definition[source_index]
		var cells: PackedInt32Array = _source_cells[source_index]
		var weights: PackedFloat64Array = _source_weights[source_index]
		var amount: float = float(src[2]) * 0.045 * float(effective.resource)
		for entry in range(cells.size()):
			var i: int = cells[entry]
			next_resource[i] = clampf(next_resource[i] + amount * weights[entry], 0.0, 1.0)
	var old_r = resource
	var old_s = signal_field
	resource = next_resource
	signal_field = next_signal
	next_resource = old_r
	next_signal = old_s
	field_us = Time.get_ticks_usec() - started


func _neighbors(o: Dictionary) -> Dictionary:
	var b := cell(o.p)
	var force := Vector2.ZERO
	var alignment := Vector2.ZERO
	var phase := 0.0
	var excite := 0.0
	var count := 0
	var checked := 0
	for offset: Vector2i in _neighbor_offsets:
		if checked >= MAX_NEIGHBORS:
			break
		# The donor's fresh [] default allocates even for occupied buckets.
		# This immutable empty fallback is only traversed, never modified.
		var entries: Array = buckets.get(b + offset, EMPTY_BUCKET)
		for j in entries:
			if checked >= MAX_NEIGHBORS:
				break
			checked += 1
			var other: Dictionary = organisms[j]
			if other.id == o.id:
				continue
			var displacement: Vector2 = other.p - o.p
			var distance: float = displacement.length()
			if distance > 0.085 or distance < 0.00001:
				continue
			var direction: Vector2 = displacement / distance
			var w := 1.0 - distance / 0.085
			force += direction * (-1.7 * w if distance < 0.022 else 0.28 * w)
			alignment += other.v
			phase += sin(float(other.phase) - float(o.phase))
			excite += float(other.excited) * w
			count += 1
	queries += checked
	events += count
	var denom := float(maxi(count, 1))
	return {"force": force / denom, "alignment": alignment / denom,
		"phase": phase / denom, "excite": excite, "count": count}


func field_cache_metrics() -> Dictionary:
	return {"builds": source_cache_builds, "source_cells": cached_source_cells,
		"grid_payload_bytes": N * N * 16, "source_payload_bytes": cached_source_cells * 12,
		"neighbor_offsets": _neighbor_offsets.size(), "neighbor_payload_bytes": _neighbor_offsets.size() * 8,
		"scope": "Exact source footprints and neighbours; no time-varying simulation values"}
