extends SceneTree
## Ten simulated minutes of the actual cross-domain application, not GPU uptime.
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
const World = preload("res://ecology/world.gd")
const TICKS := 18000
const DT := 1.0 / 30.0
const WARMUP_TICKS := 300
const SAMPLE_INTERVAL := 300
const GESTURE_INTERVAL := 400
const SPECIMEN := "745d47fa3ebd6a91ce1c9bd11181688ce4237199bbbce11e2e330dc76d78947c"
var application
var checks := 0
var failures: Array[String] = []
var receipt_path := "user://phenomena-soak.json"
var unassisted := false
var composition := "luminous_estuary"
var samples: Array = []
var gestures: Array = []
var invalid_states := 0
var exceeded_bounds := 0
var changed_resources := 0
var changed_topology := 0
var peak_population := 0
var peak_segments := 0

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--living-world-unassisted":
			unassisted = true
			composition = "dormant_basin"
		if argument.begins_with("--receipt="):
			receipt_path = argument.trim_prefix("--receipt=")
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
	print("PASS " if condition else "FAIL ", label)

func _resources() -> Array:
	var p = application.phenomena
	var resources: Array = [
		p.field.lines.mesh, p.field.membrane.mesh, p.field.line_material, p.field.membrane_material,
		p.living._strands.multimesh, p.living._strands.multimesh.mesh,
		p.living._stems.multimesh, p.living._stems.multimesh.mesh,
		p.living._canopies.multimesh, p.living._canopies.multimesh.mesh,
		p.living._terrain.mesh, p.living._state_texture,
		p.optics.films[0].mesh, p.optics.film_material, p.optics.volume.mesh,
		p.optics.volume_material, p.optics.history_texture, p.optics.field_texture,
	]
	var ids: Array = []
	for resource in resources:
		ids.append(resource.get_instance_id())
	return ids

func _builds() -> Array:
	var p = application.phenomena
	return [p.field.geometry_builds, p.living.geometry_builds, p.optics.geometry_builds]

func _digests() -> Dictionary:
	var p = application.phenomena
	return {"field": p.field.state_digest(), "living": p.living.state_digest(),
		"optical": p.optics.state_digest()}

func _finite(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is int or value is bool or value is String or value == null:
		return true
	if value is Vector2 or value is Vector3 or value is Vector4:
		return value.is_finite()
	if value is Color:
		return is_finite(value.r) and is_finite(value.g) and is_finite(value.b) and is_finite(value.a)
	if value is Dictionary:
		for item in value.values():
			if not _finite(item): return false
		return true
	if value is Array or value is PackedFloat32Array or value is PackedFloat64Array \
			or value is PackedVector2Array or value is PackedVector3Array or value is PackedColorArray:
		for item in value:
			if not _finite(item): return false
		return true
	return false

func _unit_grid(values: PackedFloat32Array, count: int) -> bool:
	if values.size() != count: return false
	for value in values:
		if not is_finite(value) or value < -0.000001 or value > 1.000001: return false
	return true

func _bounded() -> bool:
	var p = application.phenomena
	var life = p.living
	var world = life.world
	var population: int = world.organisms.size()
	peak_population = maxi(peak_population, population)
	var segments := 0
	if population > World.MAX_POP or world.history.size() > 240: return false
	if world.config.sources.size() > 16 or world.config.plants.size() > 32: return false
	if life.propagules.size() > 128: return false
	if life.propagules_created != life.propagules.size() + life.propagules_germinated + life.propagules_lost: return false
	var bank_cells := {}
	for record in life.propagules:
		var cell_index: int = int(record.cell)
		if cell_index < 0 or cell_index >= 1024 or bank_cells.has(cell_index): return false
		bank_cells[cell_index] = true
	if life.authored_operations.size() > 64 or p.gestures.size() > 64: return false
	if p.history.size() > 24 or p.redo_history.size() > 24: return false
	if p.field.impulses.size() > 8 or p.optics.disturbances.size() > 12: return false
	for organism in world.organisms:
		if organism.segments.size() > World.MAX_SEGMENTS * 2 or organism.trail.size() > World.MAX_TRAIL:
			return false
		segments += int(organism.segments.size() / 2)
	peak_segments = maxi(peak_segments, segments)
	for grid in [world.resource, world.signal_field, world.next_resource, world.next_signal, life.deposit, life.scars]:
		if not _unit_grid(grid, 1024): return false
	for grid in [p.optics.history, p.optics.next_history]:
		if not _unit_grid(grid, 576): return false
	if life._strands.multimesh.instance_count != 4096: return false
	if life._stems.multimesh.instance_count != World.MAX_POP: return false
	if life._canopies.multimesh.instance_count != World.MAX_POP: return false
	if life.segment_count > 4096 or life.stem_count > World.MAX_POP or life.canopy_count > World.MAX_POP:
		return false
	if p.optics.films.size() != 2: return false
	return true

func _state_finite() -> bool:
	var p = application.phenomena
	return _finite([p.field.parameters, p.field.impulses, p.field.elapsed, p.field.transport_time,
		p.living.world.organisms, p.living.world.effective, p.living.world.history,
		p.living.authored_operations, p.living.propagules, p.living.elapsed, p.living.coupling_observation(),
		p.optics.disturbances, p.optics.phase_time, p.optics.accumulator,
		p.gestures, application.bus.get_parameters(), application.bus.clocks])

func _observe(tick: int, resources: Array, builds: Array) -> void:
	if not _state_finite(): invalid_states += 1
	if not _bounded(): exceeded_bounds += 1
	if _resources() != resources: changed_resources += 1
	if _builds() != builds: changed_topology += 1
	var p = application.phenomena
	samples.append({"tick": tick, "simulated_seconds": tick * DT,
		"engine_static_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"population": p.living.world.organisms.size(), "world_history": p.living.world.history.size(),
		"dormant": p.living.propagules.size(), "propagules_created": p.living.propagules_created,
		"propagules_germinated": p.living.propagules_germinated, "propagules_lost": p.living.propagules_lost,
		"resource_mean": p.living.coupling_observation().resource, "world_ledger": p.living.world_ledger.duplicate(true),
		"living_deposition": p.living.coupling_observation().deposition,
		"optical_deposition": p.optics.history_mean, "digests": _digests()})

func _memory_tail() -> Dictionary:
	var first := maxi(0, samples.size() - 12)
	var minimum := 9223372036854775807
	var maximum := 0
	var object_minimum := 9223372036854775807
	var object_maximum := 0
	for i in range(first, samples.size()):
		var sample: Dictionary = samples[i]
		minimum = mini(minimum, int(sample.engine_static_bytes))
		maximum = maxi(maximum, int(sample.engine_static_bytes))
		object_minimum = mini(object_minimum, int(sample.objects))
		object_maximum = maxi(object_maximum, int(sample.objects))
	return {"samples": samples.size() - first, "first_tick": samples[first].tick,
		"last_tick": samples.back().tick, "engine_static_min_bytes": minimum,
		"engine_static_max_bytes": maximum, "engine_static_span_bytes": maximum - minimum,
		"engine_static_delta_bytes": int(samples.back().engine_static_bytes) - int(samples[first].engine_static_bytes),
		"object_min": object_minimum, "object_max": object_maximum,
		"scope": "Godot tracked static allocations and objects; not process RSS or GPU VRAM. Diagnostic tail, not a constant-memory claim."}

func _run() -> void:
	var started := Time.get_ticks_usec()
	application = Main.new()
	root.add_child(application)
	application.set_process(false)
	application.ecology.set_process(false)
	var index: int = Catalogue.index_of(application.presets, "phenomena." + composition)
	check(index >= 0, "Cross-domain composition exists in the actual application: " + composition)
	if index < 0:
		_write_receipt({"status": "FAIL", "checks": checks, "failures": failures})
		application.free()
		quit(1)
		return
	application.apply_preset(index)
	application._process(0.0)
	application.bus.paused = false
	for name in ["filament", "displacement", "normal"]:
		application.bus.set_clock(name, {"rate": 1.0, "paused": false})
	var p = application.phenomena
	check(p.active and is_instance_valid(p.field) and is_instance_valid(p.living) and is_instance_valid(p.optics),
		"Actual composition owns field, living landscape and optical matter")
	check(not application.scientific and not application.ecology.automated,
		"Normal shared-clock path is active")
	var revision: String = application.dataset.manifest.revision
	var source_before := FileAccess.get_sha256("res://data/synthetic_foundry.json")
	check(source_before == SPECIMEN and revision == "sha256:" + SPECIMEN,
		"Protected source starts with its exact accepted SHA-256")
	for tick in range(WARMUP_TICKS):
		application._process(DT)
		if tick % 60 == 59:
			await process_frame
	var initial_clock: Dictionary = application.instrument_clock.metrics()
	var initial_metrics: Dictionary = p.metrics()
	var initial_living_ticks: int = p.living._numerical_ticks
	var initial_optical_ticks: int = p.optics.fixed_steps
	var initial_runtime_ticks: int = p.ticks
	var initial_graph_ticks: int = application.synth.ticks
	var initial_transport: int = p.living.transport_steps
	var initial_builds := _builds()
	var initial_resources := _resources()
	var initial_filaments: Dictionary = application.filaments.get_metrics()
	var initial_digests := _digests()
	var gesture_counts := {"plant": 0, "resource": 0, "disturb": 0, "carve": 0}
	var living_accepts := {"plant": 0, "resource": 0, "disturb": 0, "carve": 0}
	_observe(0, initial_resources, initial_builds)
	var measured_start := Time.get_ticks_usec()
	for tick in range(TICKS):
		if not unassisted and tick % GESTURE_INTERVAL == 0:
			var event: int = tick / GESTURE_INTERVAL
			var operation: String = ["plant", "resource", "disturb", "carve"][event % 4]
			var point := Vector3(4.5 * sin(event * 1.7), 2.4 * cos(event * 0.93), 0.0)
			var before: int = p.living.authored_operations.size()
			var accepted: bool = p.perform(operation, point, 0.65)
			var observed_accept: bool = p.living.authored_operations.size() > before
			gesture_counts[operation] += 1
			if observed_accept:
				living_accepts[operation] += 1
			gestures.append({"tick": tick, "tool": operation, "point": [point.x, point.y, point.z],
				"accepted_by_runtime": accepted, "accepted_by_living": observed_accept})
		application._process(DT)
		if (tick + 1) % SAMPLE_INTERVAL == 0:
			_observe(tick + 1, initial_resources, initial_builds)
		if tick % 60 == 59:
			await process_frame
	var measured_seconds := float(Time.get_ticks_usec() - measured_start) / 1000000.0
	var final_clock: Dictionary = application.instrument_clock.metrics()
	var final_metrics: Dictionary = p.metrics()
	var final_filaments: Dictionary = application.filaments.get_metrics()
	var final_digests := _digests()
	check(int(final_clock.fixed_ticks) - int(initial_clock.fixed_ticks) == TICKS * 4,
		"18,000 application updates execute exactly 72,000 shared 120 Hz ticks")
	check(int(final_clock.ecology_boundaries) - int(initial_clock.ecology_boundaries) == TICKS,
		"Actual shared callback completes all 18,000 numerical boundaries")
	check(p.ticks - initial_runtime_ticks == TICKS,
		"Phenomena receives every completed shared numerical boundary")
	check(application.synth.ticks - initial_graph_ticks == TICKS * 4,
		"Existing synthesis graph advances on all 72,000 shared modulation ticks")
	check(p.living._numerical_ticks - initial_living_ticks == TICKS,
		"Living history advances exactly ten simulated minutes")
	check(p.optics.fixed_steps - initial_optical_ticks == TICKS / 3,
		"Optical deposition advances exactly 6,000 fixed 10 Hz steps")
	check(absf(float(final_clock.dropped_seconds)) < 0.000000001
		and p.living.dropped_steps == 0 and p.optics.dropped_steps == 0,
		"Shared, living and optical clocks drop no numerical work")
	check(p.living.transport_steps > initial_transport,
		"Actual field transports the living resource and signal fields")
	check(exceeded_bounds == 0, "All sampled populations, grids, histories and instance pools stay within declared bounds")
	check(invalid_states == 0, "All sampled field, organism, optical, gesture and bus values remain finite")
	check(changed_resources == 0 and _resources() == initial_resources,
		"Persistent meshes, materials, MultiMeshes and textures keep their identities")
	check(changed_topology == 0 and _builds() == initial_builds,
		"Continuous coupled evolution performs no spontaneous topology rebuilds")
	check(final_filaments.mesh_build_count == initial_filaments.mesh_build_count
		and final_filaments.instance_upload_count == initial_filaments.instance_upload_count,
		"Coupled growth does not rebuild or upload the protected source filament population")
	if unassisted:
		check(gestures.is_empty() and p.gestures.is_empty() and p.living.authored_operations.is_empty(),
			"Unassisted living-world soak injects no authored interventions")
		check(str(p.living.config.get("world_profile", "")) == "basin" and p.living.world_ledger.flux_steps > 0,
			"New Basin profile actually executes conservative transport")
		check(p.living.world_ledger.max_resource_error < 0.0001 and p.living.world_ledger.max_signal_error < 0.0001,
			"Conservative transport maintains scalar roundoff bounds throughout the soak")
	else:
		check(gestures.size() == 45 and gesture_counts.plant > 0 and gesture_counts.resource > 0
			and gesture_counts.disturb > 0 and gesture_counts.carve > 0,
			"Forty-five scheduled spatial actions exercise all four authoring operations")
		check(living_accepts.plant > 0 and living_accepts.resource > 0
			and living_accepts.disturb > 0 and living_accepts.carve > 0,
			"Planting, resources, disturbances and carving each reach actual living state")
	check(initial_digests.field != final_digests.field and initial_digests.living != final_digests.living
		and initial_digests.optical != final_digests.optical,
		"All three cross-domain histories evolve throughout the sustained run")
	var source_after := FileAccess.get_sha256("res://data/synthetic_foundry.json")
	check(source_after == SPECIMEN and application.dataset.manifest.revision == revision
		and application._source_sha == revision,
		"Exact source bytes and in-memory source revision remain unchanged")
	check(samples.size() == 61, "Memory and state observations include baseline plus every ten simulated seconds")
	var receipt := {
		"schema": "xenovection.phenomena.soak.v1", "suite": "actual-application-cross-domain-soak",
		"status": "PASS" if failures.is_empty() else "FAIL", "checks": checks, "failures": failures,
		"preset_id": "phenomena." + composition, "unassisted": unassisted, "tier": p.tier,
		"simulated_ticks": TICKS, "numerical_hz": 30, "simulated_seconds": TICKS * DT,
		"warmup_ticks": WARMUP_TICKS, "warmup_seconds": WARMUP_TICKS * DT,
		"measured_loop_wall_seconds": measured_seconds,
		"total_wall_seconds": float(Time.get_ticks_usec() - started) / 1000000.0,
		"clock_before": initial_clock, "clock_after": final_clock,
		"metrics_before": initial_metrics, "metrics_after": final_metrics,
		"digests_before": initial_digests, "digests_after": final_digests,
		"source_sha256_before": source_before, "source_sha256_after": source_after,
		"peak_sampled_population": peak_population, "peak_sampled_segments": peak_segments,
		"invalid_state_samples": invalid_states, "exceeded_bound_samples": exceeded_bounds,
		"resource_identity_changes": changed_resources, "topology_changes": changed_topology,
		"gesture_attempts": gesture_counts, "living_accepted_gestures": living_accepts,
		"gestures": gestures, "samples": samples, "memory_tail": _memory_tail(),
		"headless": DisplayServer.get_name() == "headless",
		"physical_owner_acceptance": false,
		"evidence_kind": "Actual Main._process with shared instrument clock; ten simulated minutes, not ten minutes of GPU uptime.",
		"memory_scope": "Fixed-capacity state and persistent render resources are checked. Sampled Godot allocations are not process RSS or GPU VRAM.",
	}
	_write_receipt(receipt)
	root.remove_child(application)
	application.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _write_receipt(receipt: Dictionary) -> void:
	var path := ProjectSettings.globalize_path(receipt_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		check(false, "Soak receipt can be written: " + path)
		receipt.status = "FAIL"
		receipt.checks = checks
		receipt.failures = failures
	else:
		file.store_string(JSON.stringify(receipt, "\t"))
		file.close()
	print("PHENOMENA_SOAK_RESULT ", JSON.stringify(receipt))
