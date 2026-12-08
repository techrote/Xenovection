extends SceneTree
## Actual shared-application contracts: routes, histories, cadence and isolation.
const Main = preload("res://main.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const EcoAudio = preload("res://phenomena/ecological_audio.gd")
const Scenes = preload("res://phenomena/scenes.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
const Store = preload("res://convergence/composition_store.gd")
var app
var checks := 0
var failures: Array = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func scene(id: String) -> void:
	app.apply_preset(Catalogue.index_of(app.presets, "phenomena." + id))
	app._process(0.0)

func digest() -> Array:
	var p = app.phenomena
	return [p.field.state_digest() if is_instance_valid(p.field) else "",
		p.living.state_digest() if is_instance_valid(p.living) else "",
		p.optics.state_digest() if is_instance_valid(p.optics) else ""]

func builds() -> Array:
	var p = app.phenomena
	return [p.field.geometry_builds if is_instance_valid(p.field) else 0,
		p.living.geometry_builds if is_instance_valid(p.living) else 0,
		p.optics.geometry_builds if is_instance_valid(p.optics) else 0]

func run_frames(count: int, delta: float) -> void:
	for i in range(count): app._process(delta)

func _run() -> void:
	app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	var source: String = app.dataset.manifest.revision
	var shared_bus: int = app.bus.get_instance_id()
	check(app.presets.size() == 45 and Catalogue.validate(app.presets).ok, "All37 predecessors plus8 living worlds have unique stable identities")
	check(app.bus.targets.size() <= 256, "Shared typed registry remains within inherited256-target bound")
	for id in Scenes.IDS:
		scene(id)
		check(app.phenomena.active and app.phenomena.recipe.id == id, "Authored phenomenon opens: " + id)
		check(app.bus.get_instance_id() == shared_bus and app.synth.patch.preset_id == "phenomena." + id, "Existing graph and bus own phenomenon: " + id)
		var before := builds()
		app.synth.set_manual("FLOW", 0.4)
		app.synth.set_manual("STORM", -0.2)
		app.synth.trigger("strike")
		run_frames(60, 1.0 / 60.0)
		check(app.phenomena.ticks == 30 and app.synth.ticks == 120, "Phenomenon samples shared fourth graph boundary: " + id)
		check(app.synth.missing_targets.is_empty() and app.synth.patch.routes.size() == 9, "Editable typed performance routes remain valid: " + id)
		check(builds() == before, "Continuous macro performance preserves all topology: " + id)
		check(source == app.dataset.manifest.revision, "Synthetic presentation cannot mutate exact source: " + id)
		receipts.append({"id": id, "ticks": app.phenomena.ticks, "builds": builds(), "domains": app.phenomena.enabled.duplicate()})

	# Audio contracts: actual deterministic PCM, finite bounds, causal variation,
	# queue ownership and pause/scene lifecycle. Headless does not prove a device.
	var oscillator = EcoAudio.new()
	var repeat_oscillator = EcoAudio.new()
	var control_oscillator = EcoAudio.new()
	var input := {"population": 0.6, "resource": 0.4, "growth": 0.7, "excitation": 0.8,
		"weather": 0.5, "flux": 0.25, "territory": 0.4, "optical": 0.8, "events": 1.0, "pan": 0.75}
	var first: PackedVector2Array = oscillator.render(input, 1.0)
	var repeated: PackedVector2Array = repeat_oscillator.render(input, 1.0)
	var silent: PackedVector2Array = control_oscillator.render(input, 0.0)
	var valid := first.size() == EcoAudio.BLOCK
	var peak := 0.0
	for frame in first:
		valid = valid and frame.is_finite() and absf(frame.x) <= EcoAudio.PEAK_LIMIT + 0.000001 and absf(frame.y) <= EcoAudio.PEAK_LIMIT + 0.000001
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	check(valid and peak > 0.001 and first == repeated, "Ecological stereo PCM is bounded, nonzero and deterministic")
	check(silent.count(Vector2.ZERO) == EcoAudio.BLOCK, "Zero initial gain is exact silence")
	var altered: Dictionary = input.duplicate()
	altered.resource = 0.9
	check(oscillator.render(altered, 1.0) != repeat_oscillator.render(input, 1.0), "Resource observations causally change equal-history PCM")
	scene("estuary_succession")
	app.phenomena.set_audio_enabled(true)
	run_frames(30, 1.0 / 30.0)
	check(app.phenomena.audio_available() and app.phenomena.audio_blocks == 30 and app.phenomena.audio_queue.size() <= Runtime.AUDIO_QUEUE_CAP, "Living world produces one bounded PCM block per shared tick")
	app.bus.paused = true
	run_frames(2, 1.0 / 30.0)
	check(app.phenomena.audio_blocks == 30 and app.phenomena.audio_queue.is_empty(), "Pause clears PCM queue and stops generation")
	app.bus.paused = false
	scene("vortex_lattice")
	check(not app.phenomena.audio_available() and app.phenomena.audio_queue.is_empty(), "Changing to an inherited scene releases PCM history")
	app.phenomena.set_audio_enabled(false)
	# Record actual effective macro values, clock deltas and accepted intervention
	# samples in order; replay the same three numerical domains from the seed.
	scene("estuary_succession")
	check(app.phenomena.begin_timeline(), "Living-world timeline starts at reproducible authored reset")
	run_frames(4, 1.0 / 30.0)
	check(app.phenomena.perform("resource", Vector3(2, -1, 0), 0.7), "Timed resource intervention is accepted")
	check(app.phenomena.begin_stroke("disturb", Vector3(-2, 1, 0), 0.7), "Timed stroke starts")
	check(app.phenomena.extend_stroke(Vector3(-1, 1, 0)), "Timed stroke records another sample")
	app.phenomena.end_stroke()
	app.set_parameter("phenomena.flow", 1.1)
	run_frames(12, 1.0 / 30.0)
	var timeline_expected := digest()
	check(app.phenomena.stop_timeline() and app.phenomena.timeline_data.events.size() == 19, "Timeline contains sixteen ticks and three accepted samples")
	check(app.phenomena.replay_timeline(), "Same-recipe numerical timeline replay starts")
	# A loaded machine may spend its per-frame CPU budget on one event. The
	# numerical outcome is invariant; a fixed four-event batch is not required.
	for batch in range(app.phenomena.timeline_data.events.size() + 1):
		if app.phenomena.present_timeline(): break
	check(app.phenomena.timeline_result == "match" and digest() == timeline_expected, "Timed interventions and macro inputs reproduce all three numerical digests")
	check(app.phenomena.gestures.size() == 2 and app.phenomena.authored_point_count() == 3, "Timeline restores final authored stroke identities")
	# Changing render cadence and tier cannot change equal-tick shared observations.
	var cadences: Array = []
	for hz in [30, 60, 120]:
		scene("luminous_estuary")
		app.phenomena.set_tier([30,60,120].find(hz))
		run_frames(hz * 2, 1.0 / hz)
		cadences.append(digest())
	check(cadences[0] == cadences[1] and cadences[1] == cadences[2], "Equal shared graph ticks reproduce field, living and optical histories across30/60/120Hz and tiers")
	var before := digest()
	app.phenomena.set_tier(2)
	check(digest() == before, "Live EXCESS tier retains irreversible numerical histories")
	app.bus.paused = true
	run_frames(20, 1.0 / 60.0)
	check(digest() == before, "Global pause freezes all three phenotype histories")
	app.bus.paused = false
	app.handle_action("reverse")
	run_frames(20, 1.0 / 60.0)
	check(digest() == before, "Reverse explicitly freezes irreversible histories without fabricated rewind")
	app.handle_action("reverse")
	app.phenomena.frozen.living = true
	run_frames(20, 1.0 / 60.0)
	var after := digest()
	check(before[1] == after[1] and before[0] != after[0], "Independent Life freeze preserves ecology while analytical weather continues")
	app.phenomena.frozen.living = false
	app.phenomena.select_domain("field")
	app.phenomena.set_isolated(true)
	before = digest()
	run_frames(20, 1.0 / 60.0)
	check(digest()[1] != before[1] and not app.phenomena.living.visible, "Isolation changes presentation without pausing hidden living state")

	# Spatial authoring and persistence retain explicit restart semantics.
	scene("luminous_estuary")
	check(app.phenomena.perform("plant", Vector3(-2,1,0)), "Spatial planting reaches the living donor")
	check(app.phenomena.perform("resource", Vector3(2,-1,0)), "Resource painting reaches actual numerical fields")
	check(app.phenomena.perform("carve", Vector3.ZERO), "Carving changes persistent scars and optical memory")
	check(app.phenomena.perform("disturb", Vector3(1,1,0)), "One spatial wake reaches all three domains")
	check(app.phenomena.gestures.size() == 4, "Authored gestures have one bounded shared history")
	app.phenomena.undo()
	check(app.phenomena.gestures.size() == 3 and not app.phenomena.redo_history.is_empty(), "Undo edits authored gestures and preserves redo")
	app.phenomena.undo(true)
	check(app.phenomena.gestures.size() == 4, "Redo reconstructs the authored initial intervention")
	app.phenomena.set_tier(0)
	app.phenomena.select_domain("living")
	app.phenomena.set_isolated(true)
	app.phenomena.frozen.optical = true
	app.set_parameter("phenomena.memory", 0.91)
	var saved_state: Dictionary = app.phenomena.authored_snapshot()
	var path := "user://phenomena-contract.json"
	app.save_scene(path)
	var saved: Dictionary = Store.read(path)
	check(saved.phenomena == JSON.parse_string(JSON.stringify(saved_state, "", false, true)) and saved.preset_id == "phenomena.luminous_estuary", "Whole-scene save binds exact phenomenon identity, gestures and settings")
	app.apply_preset(0)
	check(not app.phenomena.active and app.phenomena.get_child_count() == 0, "Returning to inherited instrument releases procedural resources")
	check(app.load_scene(path), "Whole-scene recall restores phenomenon after unrelated source scene")
	check(app.phenomena.authored_snapshot() == saved_state and is_equal_approx(float(app.bus.get_base("phenomena.memory")),0.91), "Recall preserves macros, tier, freeze, isolation and authored gestures")
	var expected: Array = digest()
	app.phenomena.restart()
	check(digest() == expected, "Restart repeats authored initial state instead of arbitrary runtime history")
	var malformed: Dictionary = saved.duplicate(true)
	malformed.phenomena.gestures[0].point[0] = 1.0e10
	Store.write("user://phenomena-invalid.json", malformed)
	before = digest()
	check(not app.load_scene("user://phenomena-invalid.json") and digest() == before, "Out-of-domain gestures are rejected atomically before mutation")
	malformed = saved.duplicate(true)
	malformed.phenomena = [1,2,3]
	Store.write("user://phenomena-invalid.json", malformed)
	check(not app.load_scene("user://phenomena-invalid.json") and digest() == before, "Malformed phenomenon type is refused without partial state changes")

	app.scientific = true
	app._process(0.0)
	before = digest()
	run_frames(12, 1.0 / 60.0)
	check(not app.phenomena.visible and digest() == before and app.dataset.manifest.revision == source, "Scientific mode suppresses and freezes synthetic phenomena while preserving specimen")
	app.scientific = false
	scene("vortex_lattice")
	check(not app.phenomena.perform("plant",Vector3.ZERO) and app.phenomena.gestures.is_empty(), "Unavailable living tool refuses a no-op without recording history")
	for i in range(Runtime.MAX_GESTURES): app.phenomena.perform("disturb", Vector3(float(i % 8) - 3.5,0,0))
	check(app.phenomena.gestures.size() == Runtime.MAX_GESTURES and not app.phenomena.perform("disturb",Vector3.ZERO), "Gesture capacity refuses overflow without dropping authored history")
	check(not app.phenomena.perform("disturb",Vector3(NAN,0,0)), "Nonfinite spatial input is refused")

	# Controlled field-to-life-to-optics coupling is causal, not decorative naming.
	var coupled: Array = []
	for amount in [0.0, 1.0]:
		scene("luminous_estuary")
		app.stop_synth()
		app.bus.enabled = false
		app.set_parameter("phenomena.coupling", amount)
		run_frames(90, 1.0 / 30.0)
		coupled.append(digest())
	check(coupled[0][1] != coupled[1][1] and coupled[0][2] != coupled[1][2], "Disabling coupling changes living transport and optical deposition at equal ticks")
	check(app.bus.get_instance_id() == shared_bus, "All recalls and experiments preserve authoritative modulation registry identity")
	root.remove_child(app)
	app.free()
	print("PHENOMENA_APPLICATION ", JSON.stringify({"checks":checks,"failures":failures,"scenes":receipts,"cadence_digests":cadences}))
	quit(0 if failures.is_empty() else 1)
