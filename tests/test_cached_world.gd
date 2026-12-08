extends SceneTree
## The untouched planar solver is the oracle. Cache tests compare complete
## numerical histories, not a second implementation of cache internals.
const World = preload("res://ecology/world.gd")
const Cached = preload("res://phenomena/cached_world.gd")
var failures: Array[String] = []
var checks := 0


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func edit_sources(world, tick: int) -> void:
	match tick:
		30: world.source_at(Vector2(0.95, 0.05), -1.0)
		60: world.config.sources[0] = [0.4, 0.6, 0.0]
		90: world.config.sources.reverse()
		120: world.config.sources.pop_front()
		150: world.config.sources.clear()
		180: world.config.sources = [[0.0, 0.0, 0.0], [1.0, 1.0, -1.0]]
		210:
			world.config.sources.clear()
			for i in range(16):
				world.source_at(Vector2(0.52, 0.48), 1.0 if i % 2 == 0 else -1.0)
		240: world.config.sources[0][0] = 0.99
		270: world.apply_parameter("resource", 0.0)
		300: world.apply_parameter("resource", 2.0)
		330: world.apply_parameter("diffusion", 0.0)
		360: world.apply_parameter("diffusion", 0.24)


func _run() -> void:
	var histories: Array = []
	_neighbor_contracts()
	for preset in range(6):
		var reference = World.new()
		var cached = Cached.new()
		var cfg: Dictionary = World.initial_config(preset, 7011 + preset)
		check(reference.reset(cfg) and cached.reset(cfg), "Inherited mode configures: %d" % preset)
		for tick in range(420):
			edit_sources(reference, tick)
			edit_sources(cached, tick)
			reference.step()
			cached.step()
			check(reference.resource == cached.resource and reference.signal_field == cached.signal_field,
				"Exact Float32 fields: %d/%d" % [preset, tick])
			if tick % 30 == 29:
				check(reference.digest() == cached.digest(), "Exact organisms, lineage and RNG: %d/%d" % [preset, tick])
				check(reference.config == cached.config and reference.effective == cached.effective,
					"Authored and effective source/parameter edits remain exact")
		check(cached.source_cache_builds == 9 and cached.cached_source_cells < 16 * 64,
			"Only source changes rebuild bounded source geometry: %d" % preset)
		var before_builds: int = cached.source_cache_builds
		for cycle in range(3):
			cfg = World.initial_config((preset + cycle) % 6, 8920 + cycle)
			if cycle == 1: cfg.sources = []
			check(reference.reset(cfg) and cached.reset(cfg), "Reset and seed change are accepted")
			for tick in range(90):
				reference.step()
				cached.step()
			check(reference.digest() == cached.digest(), "Reset/no-source history remains exact: %d/%d" % [preset, cycle])
		check(cached.source_cache_builds == before_builds + 3, "Reset sources invalidate once at next field step")
		histories.append({"mode": preset, "digest": cached.digest(), "cache": cached.field_cache_metrics()})
	# Spatially varying, saturated fields and cancellation probe every source cell.
	var reference = World.new()
	var cached = Cached.new()
	var cfg: Dictionary = World.initial_config(0, 19)
	cfg.sources = [[0.5, 0.5, 1.0], [0.5, 0.5, -1.0], [0.05, 0.95, -0.25]]
	reference.reset(cfg)
	cached.reset(cfg)
	var rng := RandomNumberGenerator.new()
	rng.seed = 833090
	for sweep in range(120):
		for i in range(1024):
			reference.resource[i] = rng.randf() if sweep % 3 else float(i % 2)
			reference.signal_field[i] = rng.randf() if sweep % 5 else float(i % 2)
		cached.resource = reference.resource.duplicate()
		cached.signal_field = reference.signal_field.duplicate()
		reference._evolve_fields()
		cached._evolve_fields()
		check(reference.resource == cached.resource and reference.signal_field == cached.signal_field,
			"Random full-lattice source/diffusion reference: %d" % sweep)
	# Alternating measurements on identical field workloads; reported, not gated.
	var timing := {"reference_usec": [], "cached_usec": []}
	for trial in range(24):
		for variant in ([0, 1] if trial % 2 == 0 else [1, 0]):
			var subject = reference if variant == 0 else cached
			subject.reset(cfg)
			subject._evolve_fields() # Source-cache construction is included separately.
			var started := Time.get_ticks_usec()
			for sweep in range(20): subject._evolve_fields()
			if trial > 1:
				timing["reference_usec" if variant == 0 else "cached_usec"].append((Time.get_ticks_usec() - started) / 20.0)
	print("CACHED_WORLD_RESULT ", JSON.stringify({"schema": "xenovection.cached-world.contracts.v1",
		"checks": checks, "failures": failures, "histories": histories, "paired_field_timings": timing,
		"scope": "Same-engine numerical identity and shared Linux CPU costs; not GPU performance"}))
	quit(0 if failures.is_empty() else 1)


func _neighbor_contracts() -> void:
	var reference = World.new()
	var cached = Cached.new()
	var cfg: Dictionary = World.initial_config(1, 5052)
	reference.reset(cfg)
	cached.reset(cfg)
	while reference.organisms.size() < World.MAX_POP:
		reference._spawn(1, Vector2(0.5, 0.5))
		cached._spawn(1, Vector2(0.5, 0.5))
	for pattern in range(5):
		for i in range(World.MAX_POP):
			var point := Vector2(0.5, 0.5)
			match pattern:
				1: point += Vector2((i % 7 - 3) / 32.0, (int(i / 7) % 7 - 3) / 32.0)
				2: point = Vector2((i % 7) / 32.0, (int(i / 7) % 7) / 32.0)
				3: point = Vector2(1.0, 1.0) - Vector2((i % 7) / 32.0, (int(i / 7) % 7) / 32.0)
				4: point += Vector2(0.084 if i % 2 else 0.086, float(i % 3) * 0.00001)
			reference.organisms[i].p = point
			cached.organisms[i].p = point
		# Exercise bucket insertion order independently of stable organism IDs.
		if pattern % 2:
			reference.organisms.reverse()
			cached.organisms.reverse()
		reference._build_buckets()
		cached._build_buckets()
		reference.queries = 0
		cached.queries = 0
		reference.events = 0
		cached.events = 0
		for i in range(World.MAX_POP):
			var expected: Dictionary = reference._neighbors(reference.organisms[i])
			var actual: Dictionary = cached._neighbors(cached.organisms[i])
			check(actual == expected and reference.queries == cached.queries and reference.events == cached.events,
				"Exact candidate order/cap/counters at dense pattern %d/%d" % [pattern, i])
		check(cached.queries <= World.MAX_POP * World.MAX_NEIGHBORS, "Dense neighbor candidate ceiling")
	# Equal complete stepping at both ordinary dense and maximum populations,
	# not only isolated neighbor queries. No reproduction changes the counts.
	for population in [144, World.MAX_POP]:
		var timings := {"population": population, "reference_usec": [], "cached_usec": []}
		reference.reset(World.initial_config(4, 5052))
		cached.reset(World.initial_config(4, 5052))
		while reference.organisms.size() < population:
			var i: int = reference.organisms.size() - 144
			var p := Vector2(0.15 + float(i % 8) * 0.1, 0.2 + float(i / 8) * 0.1)
			reference._spawn(3, p)
			cached._spawn(3, p)
		for tick in range(240):
			for variant in ([0, 1] if tick % 2 == 0 else [1, 0]):
				var subject = reference if variant == 0 else cached
				var started := Time.get_ticks_usec()
				subject.step()
				if tick >= 30: timings["reference_usec" if variant == 0 else "cached_usec"].append(Time.get_ticks_usec() - started)
			if tick % 30 == 29:
				check(reference.digest() == cached.digest(), "Dense %d-organism full-step state stays exact" % population)
		print("DENSE_WORLD_TIMINGS ", JSON.stringify(timings))
