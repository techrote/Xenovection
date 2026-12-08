extends SceneTree
## Tests the new living bridge independently of the protected 81 World contracts.
const Living = preload("res://phenomena/living_landscape.gd")
const Flux = preload("res://phenomena/conservative_flux.gd")
var passed := 0
var failed := 0
var failures: Array = []
var receipts: Array = []

class Wind:
	extends RefCounted
	var value := Vector3(1.7, -0.8, 0.0)
	func sample_field(_point: Vector3) -> Vector3:
		return value


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		failures.append(label)
		print("FAIL: ", label)


func make(mode: String, warmup: int = 30):
	var node = Living.new()
	root.add_child(node)
	var config: Dictionary = Living.default_config(mode, 7183)
	config.warmup_ticks = warmup
	check(node.configure(config), "Configure %s" % mode)
	return node


func finite_state(node) -> bool:
	if node.deposit.size() != 1024 or node.scars.size() != 1024 or node.world.organisms.size() > 192:
		return false
	for field in [node.deposit, node.scars, node.world.resource, node.world.signal_field]:
		for value in field:
			if not is_finite(float(value)) or value < 0.0 or value > 1.000001:
				return false
	for organism in node.world.organisms:
		if not organism.p.is_finite() or not organism.v.is_finite() or organism.segments.size() > 160 or organism.trail.size() > 28:
			return false
	return node.segment_count <= Living.MAX_SEGMENTS and node.stem_count <= 192 and node.canopy_count <= 192


## Unassisted numerical campaign, not a GPU or full-application witness.
## Retain every adverse seed: actual extinction is a valid ecological outcome.
func natural_recovery_campaign(seed_value: int, recovery: bool, feedback: bool, wind) -> Dictionary:
	var node = Living.new()
	root.add_child(node)
	var cfg: Dictionary = Living.default_config("colony_front", seed_value)
	cfg.warmup_ticks = 180
	cfg.recovery = recovery
	cfg.habitat_feedback = feedback
	var configured: bool = node.configure(cfg)
	check(configured, "Natural recovery campaign configures: %d/%s/%s" % [seed_value, recovery, feedback])
	if not configured:
		node.free()
		return {}
	# Fixed resolved Estuary-like inputs; no planting, feeding, disturbance,
	# population edits, resource fills, forced seasons or presentation uploads.
	node.parameters.merge({"growth": 0.65, "density": 0.6, "memory": 0.82,
		"coupling": 0.95, "flow": 1.2}, true)
	var initial_tick: int = node._numerical_ticks
	var plants: Array = node.world.config.plants.duplicate(true)
	var sources: Array = node.world.config.sources.duplicate(true)
	var samples: Array = []
	var valid := true
	var previous_population := -1
	var zero_to_positive := 0
	var peak := 0
	var ticks := 90 * 30
	for tick in range(ticks + 1):
		if tick % 30 == 0:
			var population: int = node.world.organisms.size()
			peak = maxi(peak, population)
			if previous_population == 0 and population > 0:
				zero_to_positive += 1
			previous_population = population
			var cells := {}
			for record in node.propagules:
				var cell_index: int = int(record.cell)
				var age: int = node._numerical_ticks - int(record.born)
				if cells.has(cell_index) or cell_index < 0 or cell_index >= 1024 or age < 0 or age >= Living.PROPAGULE_LIFETIME:
					valid = false
				cells[cell_index] = true
			if not finite_state(node) or node.propagules.size() > Living.MAX_PROPAGULES:
				valid = false
			if node.propagules_created != node.propagules.size() + node.propagules_germinated + node.propagules_lost:
				valid = false
			if not recovery and (not node.propagules.is_empty() or node.propagules_created != 0):
				valid = false
			samples.append({"second": tick / 30, "population": population,
				"dormant": node.propagules.size(), "created": node.propagules_created,
				"germinated": node.propagules_germinated, "lost": node.propagules_lost})
		if tick < ticks:
			node._step(wind)
	check(valid, "Natural trajectory finite, bounded and bank-balanced: %d/%s/%s" % [seed_value, recovery, feedback])
	check(node._numerical_ticks == initial_tick + ticks and node.authored_operations.is_empty()
		and node.world.config.plants == plants and node.world.config.sources == sources,
		"Natural trajectory completes without authored intervention: %d/%s/%s" % [seed_value, recovery, feedback])
	var report := {"seed": seed_value, "recovery": recovery, "habitat_feedback": feedback,
		"measured_ticks": ticks, "warmup_ticks": initial_tick, "samples": samples,
		"peak_population": peak, "zero_to_positive_samples": zero_to_positive,
		"extinct_at_end": previous_population == 0, "state_digest": node.state_digest()}
	node.free()
	return report


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wind := Wind.new()
	_living_world_contracts(wind)
	var mode_digests: Array = []
	for mode in Living.MODES:
		var node = make(mode)
		var a: String = node.state_digest()
		node.reset()
		check(node.state_digest() == a, "Reset preserves same seeded numerical state: %s" % mode)
		for step in range(120):
			node.advance(1.0 / 30.0, {"growth": 0.72, "density": 0.62, "coupling": 0.85}, wind)
		check(node.state_digest() != a, "Temporal state evolves: %s" % mode)
		check(finite_state(node), "Finite bounded state, topology and pools: %s" % mode)
		check(node.metrics().geometry_builds == 3 and node.metrics().transport_steps == 20, "Persistent geometry and exact weather transport cadence: %s" % mode)
		check(node.coupling_observation().deposition > 0.0, "Actual organisms deposit optical history: %s" % mode)
		check(node.coupling_observation(true).sample_deposition is Callable, "Optics receives a spatial sampler: %s" % mode)
		mode_digests.append(node.state_digest())
		receipts.append(node.metrics())
		node.free()
	check(mode_digests[0] != mode_digests[1] and mode_digests[1] != mode_digests[2] and mode_digests[2] != mode_digests[3], "Four behaviors have different numerical histories")

	var digests: Array = []
	var signatures: Array = []
	for rate in [30, 60, 120]:
		var node = make("glass_mycelium", 0)
		for step in range(rate * 3):
			node.advance(1.0 / rate, {"growth": 0.62, "coupling": 0.8, "tier": rate / 60}, wind)
		digests.append(node.state_digest())
		signatures.append(node.metrics())
		check(node.metrics().numerical_ticks == 90, "Fixed numerical count at %d presentation Hz" % rate)
		check(node.metrics().instance_uploads == 31 and node.metrics().texture_uploads == 31, "10 Hz bounded uploads independent of %d Hz presentation" % rate)
		node.free()
	check(digests[0] == digests[1] and digests[1] == digests[2], "Equal-tick replay invariant across presentation cadence and tier for fixed resolved input")
	receipts.append({"cadence_profiles": signatures})

	var calm = make("glass_mycelium", 60)
	var storm = make("glass_mycelium", 60)
	for step in range(90):
		calm.advance(1.0 / 30.0, {"coupling": 0.8})
		storm.advance(1.0 / 30.0, {"coupling": 0.8}, wind)
	check(calm.state_digest() != storm.state_digest(), "Weather affects living numerical state")
	check(calm.world.resource != storm.world.resource and calm.world.signal_field != storm.world.signal_field, "Weather transports actual resources and signals")
	check(calm.world.spatial_digest() != storm.world.spatial_digest(), "Weather entrains moving organisms")
	calm.free()
	storm.free()

	var subject = make("dendritic_tide", 120)
	var before: String = subject.state_digest()
	var resource_ids := [subject._strands.get_instance_id(), subject._terrain.mesh.get_instance_id(), subject._state_texture.get_instance_id()]
	subject.advance(0.0, {"growth": 1.0}, wind)
	subject.advance(-1.0, {"growth": 1.0}, wind)
	check(subject.state_digest() == before, "Pause and reverse freeze stateful living history")
	var bad: Dictionary = subject.config.duplicate(true)
	bad.mode = "unsupported"
	check(not subject.configure(bad) and subject.state_digest() == before, "Unknown mode rejects before mutation")
	bad = subject.config.duplicate(true)
	bad.extent = [NAN, 8.0]
	check(not subject.configure(bad) and subject.state_digest() == before, "Nonfinite extent rejects before mutation")
	check(not subject.disturb(Vector3(INF, 0, 0)), "Nonfinite interaction rejected")
	var p: Vector3 = subject.domain_point(subject.world.organisms[0].p)
	var memory_before: float = subject.sample_deposition(p)
	var structure_before: int = subject.world.metrics().segments
	check(subject.erase(p), "Carve a persistent scar")
	check(subject.sample_deposition(p) < memory_before and subject.sample_scar(p) > 0.1, "Erasure reduces built matter and records spatial history")
	check(subject.world.metrics().segments < structure_before, "Carving removes actual persistent branch segments, not only surface colour")
	var scar_before: float = subject.sample_scar(p)
	for step in range(120):
		subject.advance(1.0 / 30.0, {"growth": 0.9})
	check(subject.sample_scar(p) < scar_before, "Growth heals scars over time")
	var count: int = subject.world.organisms.size()
	check(subject.plant(Vector3(-1.3, 0.7, 0.0)) and subject.world.organisms.size() == count + 1, "Planting creates a real numerical organism")
	check(subject.inject_resource(Vector3(1.6, -0.4, 0.0), 0.8), "Resource intervention adds a real continuing source")
	check(subject.disturb(Vector3(0, 0, 0), 0.7), "Direct disturbance enters signal/deposition state")
	var authored: Dictionary = JSON.parse_string(JSON.stringify(subject.authored_snapshot()))
	var restored = Living.new()
	root.add_child(restored)
	check(restored.restore_authored(authored), "Authored scene survives JSON save/recall")
	subject.reset()
	check(restored.state_digest() == subject.state_digest(), "Recall restores the same authored start, including interventions")
	var rejected := authored.duplicate(true)
	rejected.operations.append({"kind": "plant", "point": [1.2, 0.5], "amount": 0})
	before = subject.state_digest()
	check(not subject.restore_authored(rejected) and subject.state_digest() == before, "Malformed persisted interaction rejects before mutation")
	check(resource_ids == [subject._strands.get_instance_id(), subject._terrain.mesh.get_instance_id(), subject._state_texture.get_instance_id()], "Reset and interaction retain meshes, buffers and texture identities")
	before = subject.state_digest()
	subject.set_tier(0)
	subject.set_tier(2)
	check(subject.state_digest() == before and subject.metrics().geometry_builds == 3, "Explicit presentation tier changes preserve living history and geometry")
	var writes_before: int = subject.metrics().instance_transform_writes
	var colours_before: int = subject.metrics().instance_custom_writes
	subject._upload_geometry()
	check(subject.metrics().instance_transform_writes == writes_before and subject.metrics().instance_custom_writes == colours_before, "Unchanged presentation avoids redundant persistent-buffer uploads")
	restored.free()
	for step in range(900):
		subject.advance(1.0 / 30.0, {"growth": 1.0, "density": 0.9, "memory": 0.95}, wind)
	check(finite_state(subject) and subject.world.history.size() <= 240, "30-second dense growth soak remains bounded")
	check(subject.metrics().geometry_builds == 3, "Long growth and modulation never reconstruct mesh topology")
	check(subject.metrics().upload_bytes > 0 and subject.metrics().peak_step_usec > 0, "Actual CPU and upload costs measured")
	receipts.append(subject.metrics())
	subject.free()

	var seasonal = make("dendritic_tide", 0)
	var seasons: Array = []
	for step in range(1800):
		seasonal._step(null)
		if step + 1 in [450, 1200, 1650]:
			seasons.append({"tick": step + 1, "segments": seasonal.world.metrics().segments,
				"energy": seasonal.world.metrics().energy_mean, "deposition": seasonal.coupling_observation().deposition})
	check(seasons[0].segments > seasons[1].segments and seasons[2].segments > seasons[1].segments, "Resource seasons cause actual structural retreat and regrowth")
	check(seasons[1].deposition > 0.05 and seasons[1].energy < seasons[0].energy, "Deposited landscape retains memory through the living population's low-energy season")
	receipts.append({"seasonal_transitions": seasons})
	seasonal.free()

	var prairie = make("signal_prairie", 0)
	var centre: Vector3 = prairie.domain_point(prairie.world.organisms[70].p)
	check(prairie.disturb(centre), "LAB excitation can be directly triggered")
	var excited := 0
	for organism in prairie.world.organisms:
		if organism.excited > 0.2:
			excited += 1
	check(excited > 0, "LAB trigger excites actual refractory organisms")
	for step in range(45):
		prairie.advance(1.0 / 30.0, {"storm": 0.85, "coupling": 0.85})
	check(prairie.coupling_observation().deposition > 0 and finite_state(prairie), "Excitable medium leaves bounded historical traces")
	receipts.append(prairie.metrics())
	prairie.free()
	# Controlled ecological witnesses: a real donor lineage invests energy in
	# dormant propagules. Removing the live population is a deliberate fixture,
	# not a claim that the uncontrolled Estuary follows this trajectory.
	var recovered = Living.new()
	root.add_child(recovered)
	var cfg: Dictionary = Living.default_config("colony_front", 7183)
	cfg.warmup_ticks = 0
	cfg.recovery = true
	check(recovered.configure(cfg), "Recovery-enabled recipe configures")
	for organism in recovered.world.organisms:
		organism.age = 90
		organism.energy = 0.9
	recovered.world.resource.fill(0.9)
	recovered._evolve_recovery(1.0)
	check(recovered.propagules.size() > 0 and recovered.propagules.size() <= 8, "Healthy donor lineages fund bounded propagules")
	var bank: int = recovered.propagules.size()
	var lineage: int = int(recovered.propagules[0].parent.lineage)
	var cell_index: int = int(recovered.propagules[0].cell)
	var authored_plants: int = recovered.world.config.plants.size()
	recovered.world.organisms.clear()
	recovered._evolve_recovery(1.0)
	check(recovered.world.organisms.is_empty() and recovered.propagules.size() == bank, "Dormancy prevents immediate recolonization")
	recovered._numerical_ticks = Living.PROPAGULE_DORMANCY
	recovered.world.resource.fill(0.2)
	recovered._evolve_recovery(1.0)
	check(recovered.world.organisms.is_empty(), "Resource-poor habitat prevents germination")
	recovered.world.resource.fill(0.9)
	recovered._evolve_recovery(0.1)
	check(recovered.world.organisms.is_empty(), "Unfavourable season prevents germination")
	recovered._evolve_recovery(1.0)
	check(recovered.world.organisms.size() > 0 and recovered.world.organisms.size() <= 4, "Vacant fertile habitat germinates stored lineages without a population floor")
	if not recovered.world.organisms.is_empty():
		check(int(recovered.world.organisms[0].lineage) == lineage, "Germination inherits the original lineage")
	check(recovered.world.config.plants.size() == authored_plants and recovered.propagules_germinated > 0, "Numerical germination leaves manual planting budget untouched")
	check(is_equal_approx(float(recovered.world.resource[cell_index]), 0.72), "Germination debits local nutrient availability")
	check(recovered.propagules_created == recovered.propagules.size() + recovered.propagules_germinated + recovered.propagules_lost, "Bank custody balances")
	recovered.world.organisms.clear()
	recovered._numerical_ticks = Living.PROPAGULE_LIFETIME
	recovered._evolve_recovery(1.0)
	check(recovered.world.organisms.is_empty() and recovered.propagules.is_empty(), "Expired bank permits genuine extinction")
	var snapshot: Dictionary = recovered.authored_snapshot()
	recovered.reset()
	var recovery_digest: String = recovered.state_digest()
	check(recovered.restore_authored(snapshot) and recovered.state_digest() == recovery_digest, "Recovery config and initial seeded history reconstruct")
	receipts.append({"recovery_fixture": recovered.metrics(), "initial_bank": bank})
	recovered.free()

	var extinct = make("colony_front", 0)
	extinct.world.organisms.clear()
	for i in range(240):
		extinct._step(null)
	check(extinct.world.organisms.is_empty() and extinct.propagules.is_empty(), "Legacy extinction-permitting mode never injects organisms")
	extinct.free()

	var drag = make("glass_mycelium", 0)
	var reference = make("glass_mycelium", 0)
	drag.config.habitat_feedback = true
	for node in [drag, reference]:
		node.deposit.fill(1.0)
		for i in range(1024):
			node.world.resource[i] = float(i % 32) / 31.0
	var original: PackedFloat32Array = drag.world.resource.duplicate()
	drag._transport_fields(wind)
	reference._transport_fields(wind)
	check(drag.world.resource != reference.world.resource, "Persistent matter reduces resource transport under shared wind")
	var drag_error := 0.0
	var reference_error := 0.0
	for i in range(1024):
		drag_error += absf(drag.world.resource[i] - original[i])
		reference_error += absf(reference.world.resource[i] - original[i])
	check(drag_error < reference_error, "Deposited habitat retains more of the original gradient")
	drag.reset()
	reference.reset()
	drag.parameters.coupling = 0.0
	reference.parameters.coupling = 0.0
	for i in range(60):
		drag._step(wind)
		reference._step(wind)
	check(drag.state_digest() == reference.state_digest(), "Zero coupling removes habitat mobility feedback")
	drag.free()
	reference.free()

	# Paired seeds, matched fixed inputs, and an independent repeat. Recovery
	# frequency is a reported outcome, never a forced pass threshold.
	var natural: Array = []
	for seed_value in [7183, 7184, 7185]:
		natural.append(natural_recovery_campaign(seed_value, true, true, wind))
		natural.append(natural_recovery_campaign(seed_value, false, true, wind))
	natural.append(natural_recovery_campaign(7183, true, false, wind))
	var repeated: Dictionary = natural_recovery_campaign(7183, true, true, wind)
	check(not repeated.is_empty() and repeated == natural[0], "Natural seeded trajectory and complete bank ledger replay exactly")
	receipts.append({"natural_recovery": natural, "repeat": repeated,
		"scope": "90 simulated seconds per seed after 180-tick warmup; constant analytic wind and resolved inputs; no interventions or presentation uploads. Not the full Estuary scene."})

	var report := {"schema": "xenovection.phenomena.life.contracts.v1", "passed": passed, "failed": failed,
		"failures": failures, "scope": "Headless numerical/resource contracts; not GPU or owner visual acceptance", "receipts": receipts}
	print("PHENOMENA_LIFE_RESULT ", JSON.stringify(report))
	quit(0 if failed == 0 else 1)



# Matched frozen-field and full numerical controls. These are scheduled
# qualification assertions, not claimed execution results.
func _living_world_contracts(wind) -> void:
	var r := PackedFloat32Array()
	var s := PackedFloat32Array()
	var d := PackedFloat32Array()
	var winds := PackedVector2Array()
	r.resize(1024)
	s.resize(1024)
	d.resize(1024)
	winds.resize(64)
	winds.fill(Vector2(0.2, 0.0))
	r[528] = 0.8
	s[528] = 0.6
	var initial_r := Flux.total(r)
	var initial_s := Flux.total(s)
	var zero_r := r.duplicate()
	var zero_s := s.duplicate()
	var zero: Dictionary = Flux.transport(zero_r, zero_s, d, winds, 32, 0.0, true)
	check(zero_r == r and zero_s == s and zero.resource_moved == 0.0, "Zero conservative transport is exact identity")
	var drag_r := r.duplicate()
	var drag_s := s.duplicate()
	d.fill(1.0)
	var drag: Dictionary = Flux.transport(drag_r, drag_s, d, winds, 32, 1.0, true)
	var free_flow: Dictionary = Flux.transport(r, s, d, winds, 32, 1.0, false)
	check(r[529] > 0.0 and s[529] > 0.0 and r[527] == 0.0, "Positive analytical wind transfers resource and signal downstream")
	check(absf(Flux.total(r) - initial_r) < 0.00001 and absf(Flux.total(s) - initial_s) < 0.00001, "Closed boundary face transfers conserve both transported scalars")
	check(drag.resource_moved < free_flow.resource_moved and drag.signal_moved < free_flow.signal_moved, "Deposited habitat reduces actual flux")
	winds.fill(Vector2(0.3, -0.3))
	r.fill(0.99)
	s.fill(0.01)
	var dense_r := Flux.total(r)
	var dense_s := Flux.total(s)
	for i in range(20):
		Flux.transport(r, s, d, winds, 32, 10.0, false)
	var bounded := true
	for values in [r, s]:
		for value in values:
			bounded = bounded and is_finite(float(value)) and value >= 0.0 and value <= 1.0
	check(bounded and absf(Flux.total(r) - dense_r) < 0.002 and absf(Flux.total(s) - dense_s) < 0.002, "Saturated 20-sweep transport retains bounds and scalar budgets")
	var digests: Array = []
	for repeat in range(2):
		var node = Living.new()
		root.add_child(node)
		var cfg: Dictionary = Living.default_config("colony_front", 7183)
		cfg.world_profile = "estuary"
		cfg.warmup_ticks = 0
		cfg.recovery = true
		cfg.habitat_feedback = true
		check(node.configure(cfg) and node.world.config.reproduce, "New profile enables real numerical life cycle")
		for step in range(300):
			node._step(wind)
		var ledger: Dictionary = node.world_ledger
		check(finite_state(node) and ledger.flux_steps == 50 and ledger.resource_moved > 0.0, "Profile executes bounded actual transport")
		check(ledger.max_resource_error < 0.0001 and ledger.max_signal_error < 0.0001, "Every profile flux sweep has bounded roundoff")
		check(ledger.deposit_decay > 0.0 and ledger.recycle_accepted > 0.0 and absf(ledger.recycle_accepted + ledger.recycle_rejected - ledger.recycle_potential - ledger.recycle_roundoff) < 0.00001, "Recycling source, saturation and Float32 rounding are accounted")
		digests.append(node.state_digest())
		receipts.append({"living_world_profile": cfg.world_profile, "ledger": ledger.duplicate(true), "state_digest": node.state_digest()})
		node.free()
	check(digests[0] == digests[1], "New profile repeats numerical and accounting histories")
	# Long natural trajectories: no painting or resource injection during the run.
	# Survival, extinction and lack of zero-to-positive transition are all outcomes.
	for seed in [7183, 7184]:
		for recover in [false, true]:
			var node = Living.new()
			root.add_child(node)
			var cfg: Dictionary = Living.default_config("colony_front", seed)
			cfg.world_profile = "basin"
			cfg.recovery = recover
			cfg.habitat_feedback = true
			cfg.warmup_ticks = 0
			check(node.configure(cfg), "Natural basin campaign configures")
			var samples: Array = []
			var valid := true
			for step in range(2700):
				node._step(wind)
				if step % 150 == 149:
					var state: Dictionary = node.world.metrics()
					valid = valid and finite_state(node)
					samples.append({"tick": node.world.tick, "active": state.population,
						"dormant": node.propagules.size(), "resource": state.resource_mean,
						"births": state.births, "deaths": state.deaths,
						"season": node.world_ledger.season})
			check(valid and node.world.tick == 2700 and node.authored_operations.is_empty(), "Basin fixed 90s unassisted trajectory")
			check(node.propagules_created == node.propagules_germinated + node.propagules_lost + node.propagules.size(), "Basin dormant bank accounts for every propagule")
			receipts.append({"living_world_profile": "basin", "seed": seed, "recovery": recover,
				"unassisted": true, "samples": samples, "ledger": node.world_ledger.duplicate(true),
				"state_digest": node.state_digest()})
			node.free()
