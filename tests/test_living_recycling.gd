extends SceneTree
## Account for the resource actually stored in Float32, including both signs of
## rounding. A conservation identity by construction is not an inventory check.
const Living = preload("res://phenomena/living_landscape.gd")
const Flux = preload("res://phenomena/conservative_flux.gd")
var checks := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var node = Living.new()
	root.add_child(node)
	var cfg: Dictionary = Living.default_config("colony_front", 8129)
	cfg.world_profile = "reef"
	cfg.warmup_ticks = 0
	check(node.configure(cfg), "Recycling profile configures")
	node.world.organisms.clear() # Isolate the explicitly open recycling substep.
	var receipts: Array = []
	var accumulated_actual := 0.0
	for trial in range(40):
		for i in range(1024):
			node.world.resource[i] = [0.0, 0.5, 0.999999, 1.0][(i + trial) % 4]
			node.deposit[i] = [0.00001, 0.001, 0.1, 1.0][(i / 4 + trial) % 4]
		var resources: PackedFloat32Array = node.world.resource.duplicate()
		var deposit: PackedFloat32Array = node.deposit.duplicate()
		var before := Flux.total(resources)
		var before_deposit := Flux.total(deposit)
		var previous: Dictionary = node.world_ledger.duplicate(true)
		node._evolve_deposition()
		var actual := Flux.total(node.world.resource) - before
		accumulated_actual += actual
		var ledger: Dictionary = node.world_ledger
		var accepted: float = float(ledger.recycle_accepted) - float(previous.recycle_accepted)
		var lost: float = before_deposit - Flux.total(node.deposit)
		check(absf(actual - accepted) < 0.000000001, "Actual resource inventory matches accepted ledger: %d" % trial)
		check(absf(lost - (float(ledger.deposit_decay) - float(previous.deposit_decay))) < 0.000000001,
			"Actual deposit loss matches decay ledger: %d" % trial)
		var conservative_identity: float = ledger.recycle_accepted + ledger.recycle_rejected - ledger.recycle_potential - float(ledger.get("recycle_roundoff", 0.0))
		check(absf(conservative_identity) < 0.000000001, "Potential = stored + saturated - rounding: %d" % trial)
		check(float(ledger.get("recycle_roundoff_abs", 0.0)) >= absf(float(ledger.get("recycle_roundoff", 0.0))),
			"Signed roundoff cannot hide absolute error")
		var bounded := true
		for value in node.world.resource:
			bounded = bounded and is_finite(value) and value >= 0.0 and value <= 1.0
		check(bounded and float(ledger.recycle_rejected) >= 0.0, "Saturation remains bounded and explicit")
		if trial < 4: receipts.append({"trial": trial, "actual_resource_delta": actual, "reported_accepted_delta": accepted})
	check(absf(accumulated_actual - float(node.world_ledger.recycle_accepted)) < 0.000000001,
		"Cumulative accepted ledger equals all actual resource increments")
	check(float(node.world_ledger.get("recycle_roundoff_abs", 0.0)) > 0.0, "Nonzero Float32 rounding is retained explicitly")
	print("LIVING_RECYCLING_RESULT ", JSON.stringify({"schema": "xenovection.recycling-accounting.v1",
		"checks": checks, "failures": failures, "receipts": receipts, "ledger": node.world_ledger}))
	node.free()
	quit(0 if failures.is_empty() else 1)
