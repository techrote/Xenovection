extends SceneTree
## Identical natural living workloads, alternating original and cached source
## execution. No graphics uploads in measured steps; not a frame-rate claim.
const Living = preload("res://phenomena/living_landscape.gd")
const World = preload("res://ecology/world.gd")
const Profiles = preload("res://phenomena/world_profiles.gd")

class Wind:
	extends RefCounted
	func sample_field(point: Vector3) -> Vector3:
		return Vector3(0.8 - point.y * 0.03, -0.6 + point.x * 0.02, 0.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wind := Wind.new()
	var reports: Array = []
	var failures: Array[String] = []
	for profile in Profiles.DATA:
		var report := {"profile": profile, "reference_usec": [], "cached_usec": []}
		var nodes: Array = []
		for variant in range(2):
			var node = Living.new()
			if variant == 0: node.world = World.new()
			root.add_child(node)
			var cfg: Dictionary = Living.default_config("colony_front", 7183)
			cfg.world_profile = profile
			cfg.warmup_ticks = 60
			cfg.recovery = true
			cfg.habitat_feedback = true
			if not node.configure(cfg): failures.append("Configuration rejected: " + profile)
			nodes.append(node)
		var totals := [0.0, 0.0]
		for tick in range(600):
			for variant in ([0, 1] if tick % 2 == 0 else [1, 0]):
				var started := Time.get_ticks_usec()
				nodes[variant]._step(wind)
				totals[variant] += Time.get_ticks_usec() - started
			if tick % 30 == 29:
				report.reference_usec.append(totals[0] / 30.0)
				report.cached_usec.append(totals[1] / 30.0)
				totals = [0.0, 0.0]
				if nodes[0].state_digest() != nodes[1].state_digest():
					failures.append("Different numerical history: %s/%d" % [profile, tick])
		report.digest = nodes[0].state_digest()
		for node in nodes: node.free()
		reports.append(report)
	print("LIVING_CPU_RESULT ", JSON.stringify({"schema": "xenovection.living-cpu-comparison.v1",
		"failures": failures, "profiles": reports,
		"scope": "Shared Linux CPU,600 natural ticks after60-tick warmup; per-tick alternating paired order;30-tick average samples; rendering/upload costs excluded"}))
	quit(0 if failures.is_empty() else 1)
