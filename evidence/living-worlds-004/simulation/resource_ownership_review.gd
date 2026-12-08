extends SceneTree
## Scoped ownership/boundedness review. Headless results do not explain native RSS.
const Main = preload("res://main.gd")
const Catalogue = preload("res://convergence/composition_catalogue.gd")
const Source = preload("res://core/source_model.gd")
const Graph = preload("res://core/synth_graph.gd")
const Examples = preload("res://core/synth_examples.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []
var released := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func add_ref(refs: Dictionary, label: String, target) -> void:
	if is_instance_valid(target):
		var id: int = target.get_instance_id()
		if not refs.has(id): refs[id] = {"label": label, "ref": weakref(target)}

func add_properties(refs: Dictionary, label: String, target, names: Array) -> void:
	if not is_instance_valid(target): return
	add_ref(refs, label, target)
	for name in names: add_ref(refs, label + "." + name, target.get(name))

func add_geometry(refs: Dictionary, label: String, target) -> void:
	if not is_instance_valid(target): return
	add_ref(refs, label, target)
	if target is MeshInstance3D:
		add_ref(refs, label + ".mesh", target.mesh)
	elif target is MultiMeshInstance3D:
		add_ref(refs, label + ".multimesh", target.multimesh)
		if target.multimesh != null: add_ref(refs, label + ".mesh", target.multimesh.mesh)

func scene_refs(app) -> Dictionary:
	var refs: Dictionary = {}
	add_ref(refs, "SynthGraph", app.synth)
	add_ref(refs, "EcologicalAudio", app.phenomena.audio_model)
	var domain = app.phenomena.field
	if is_instance_valid(domain):
		add_properties(refs, "Field", domain, ["line_material", "membrane_material"])
		add_geometry(refs, "Field.lines", domain.lines)
		add_geometry(refs, "Field.membrane", domain.membrane)
	domain = app.phenomena.living
	if is_instance_valid(domain):
		add_properties(refs, "Living", domain, ["world", "_flux", "_state_texture", "_state_image",
			"_fiber_material", "_film_material", "_canopy_material"])
		add_ref(refs, "Living.world.rng", domain.world.rng)
		for name in ["_strands", "_stems", "_canopies", "_terrain"]:
			add_geometry(refs, "Living." + name, domain.get(name))
	domain = app.phenomena.optics
	if is_instance_valid(domain):
		add_properties(refs, "OpticalEnvironment", domain, ["film_material", "volume_material",
			"history_image", "field_image", "history_texture", "field_texture"])
		add_geometry(refs, "OpticalEnvironment.volume", domain.volume)
		for i in range(domain.films.size()): add_geometry(refs, "OpticalEnvironment.film%d" % i, domain.films[i])
	return refs

func verify_released(refs: Dictionary, label: String) -> int:
	var retained := 0
	for record in refs.values():
		var is_released: bool = record.ref.get_ref() == null
		check(is_released, label + ": discarded " + record.label + " is released")
		if is_released: released += 1
		else: retained += 1
	return retained

func snapshot_counts(app) -> Dictionary:
	return {"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"engine_static_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"source_nodes": app.dataset.nodes.size(), "source_edges": app.dataset.edges.size(),
		"source_id": app.dataset.manifest.source_id}

func source_checks(app, label: String) -> void:
	check(is_same(app.dataset, app.source.get_dataset()) and is_same(app.dataset, app.optical._dataset)
		and is_same(app.dataset, app.selection._dataset), label + ": current immutable source is shared by Main/Source/Optical/Selection")
	check(not is_same(app.dataset, app.filaments._dataset) and app.dataset == app.filaments._dataset,
		label + ": Filament owns exactly its current equal private snapshot")
	check(app.dataset.is_read_only() and app.dataset.nodes.is_read_only() and app.dataset.edges.is_read_only(),
		label + ": canonical source containers remain immutable")
	check(app.source._node_lookup.size() == app.dataset.nodes.size() and app.source._edge_lookup.size() == app.dataset.edges.size()
		and app.selection._nodes.size() == app.dataset.nodes.size() and app.selection._edges.size() == app.dataset.edges.size()
		and app.optical._node_by_id.size() == app.dataset.nodes.size() and app.optical._edge_by_id.size() == app.dataset.edges.size(),
		label + ": source lookup cardinalities contain only the current snapshot")
	check(app.filaments._source_node_ids.size() == app.dataset.nodes.size()
		and app.filaments._source_edge_ids.size() == app.dataset.edges.size()
		and app.filaments._edge_transforms.size() == app.dataset.edges.size()
		and app.filaments._edge_seeds.size() == app.dataset.edges.size(), label + ": current filament arrays replace previous allocations")
	check(app.replay._samples.size() <= app.replay.MAX_SAMPLES and app.replay._streams.size() <= app.replay.MAX_STREAMS
		and app.replay.source_id == app.dataset.manifest.source_id and app.replay.source_revision == app.dataset.manifest.revision,
		label + ": generated replay remains bounded and source-matched")
	check(Source._historical_reference.nodes.size() == 288 and Source._historical_reference.edges.size() == 11520
		and Source._historical_reference.is_read_only(), label + ": one intentional static verified historical snapshot stays bounded")

func _run() -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.phenomena.set_process(false)
	app.phenomena_panel.set_process(false)
	app.synth_panel.set_process(false)
	await process_frame
	await process_frame
	check(app.presets.size() == 45, "Review covers the expected complete 45-scene catalogue")
	for index in range(app.presets.size()):
		var old := scene_refs(app)
		app.apply_preset(index)
		# Actually populate the instance-owned numerical caches before discarding.
		if app.phenomena.active:
			for tick in range(3): app.phenomena.step(app.bus.get_parameters(), app.bus, true)
		await process_frame
		await process_frame
		var label: String = Catalogue.stable_id(app.presets[index])
		var retained := verify_released(old, label)
		source_checks(app, label)
		check(app.scene_prepare_samples.size() <= 128 and app.transition_samples.size() <= 128,
			label + ": scene timing histories remain bounded")
		var receipt := snapshot_counts(app)
		receipt.merge({"case": "catalogue", "index": index, "scene": label,
			"obsolete_objects": old.size(), "retained_obsolete_objects": retained})
		receipts.append(receipt)
		print("OWNERSHIP_SCENE ", JSON.stringify(receipt))
	await selection_history(app)
	await synth_history(app)
	var final_refs := scene_refs(app)
	for name in ["source", "selection", "bus", "recorder", "probe", "replay", "instrument_clock"]:
		add_ref(final_refs, "Main." + name, app.get(name))
	add_ref(final_refs, "Ecology.world", app.ecology.world)
	add_ref(final_refs, "Ecology.world.rng", app.ecology.world.rng)
	add_ref(final_refs, "Main", app)
	app.free()
	await process_frame
	await process_frame
	verify_released(final_refs, "Final Main destruction")
	print("RESOURCE_OWNERSHIP_REVIEW_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "released_object_observations": released, "receipts": receipts,
		"engine": Engine.get_version_info(), "headless": DisplayServer.get_name() == "headless",
		"scope": "One complete actual Main catalogue sweep, explicit obsolete-object weak references, current source cardinalities and bounded Selection/Synth histories. No process RSS, GPU, allocator-cause or long-duration soak claim."}))
	quit(0 if failures.is_empty() else 1)

func selection_history(app) -> void:
	app.load_density(4)
	app.selection.clear()
	for i in range(160):
		app.selection.select_node(app.dataset.nodes[i % app.dataset.nodes.size()].id, false)
		check(app.selection._undo.size() + app.selection._redo.size() <= 48, "Selection history bounded after edit %d" % i)
	check(app.selection._undo.size() == 48 and app.selection._redo.is_empty(), "Selection edits fill the intended 48-entry history")
	var undone := 0
	while app.selection.undo():
		undone += 1
		check(app.selection._undo.size() + app.selection._redo.size() == 48, "Undo transfers rather than duplicates Selection history")
	check(undone == 48 and not app.selection.undo(), "Selection undo terminates at the retained boundary")
	var redone := 0
	while app.selection.redo():
		redone += 1
		check(app.selection._undo.size() + app.selection._redo.size() == 48, "Redo transfers rather than duplicates Selection history")
	check(redone == 48 and not app.selection.redo(), "Selection redo terminates at the retained boundary")
	app.selection.undo()
	app.selection.undo()
	app.selection.set_isolated(not app.selection._state.isolate)
	check(app.selection._redo.is_empty() and app.selection._undo.size() <= 48, "A divergent Selection edit disposes its redo branch")
	app.load_density(8)
	check(app.selection._undo.is_empty() and app.selection._redo.is_empty() and app.selection._state.node_ids.is_empty(),
		"Replacing the source revision disposes Selection history and stale membership")
	source_checks(app, "Selection/source replacement")
	receipts.append({"case": "selection-history", "edits": 160, "undo_count": undone, "redo_count": redone,
		"history_limit": 48, "source_replaced": true})
	await process_frame
	await process_frame

func synth_history(app) -> void:
	var panel = app.synth_panel
	panel.undo_stack.clear()
	panel.redo_stack.clear()
	for i in range(72):
		var old: Dictionary = {}
		add_ref(old, "SynthGraph", app.synth)
		for child in panel.perform_controls.get_children(): add_ref(old, "performance-control", child)
		var candidate := Graph.blank(app.preset_index)
		candidate.preset_id = Catalogue.stable_id(app.presets[app.preset_index])
		var id := "bounded_manual_%03d" % i
		candidate.sources = [Examples.node(id, "manual", {"value": float(i % 17) / 16.0})]
		candidate.routes = [Examples.route("bounded_route_%03d" % i, id, "filament.opacity", 0.1)]
		candidate.xy = [id, ""]
		check(panel._edit(candidate), "Actual Synth panel accepts bounded edit %d" % i)
		await process_frame
		await process_frame
		verify_released(old, "Synth edit %d" % i)
		check(panel.undo_stack.size() + panel.redo_stack.size() <= 32, "Synth history bounded after edit %d" % i)
		var owned_sources := 0
		var owned_routes := 0
		for key in app.bus.sources:
			if str(key).begins_with(Graph.PREFIX): owned_sources += 1
		for route in app.bus.routes:
			if str(route.id).begins_with(Graph.PREFIX): owned_routes += 1
		check(owned_sources == 1 and owned_routes == 1 and app.synth.nodes.size() == 1 and app.synth.route_by_id.size() == 1,
			"Synth replacement removes prior source/route identities %d" % i)
	check(panel.undo_stack.size() == 32 and panel.redo_stack.is_empty(), "Synth edits fill the intended 32-entry history")
	for i in range(32):
		panel._undo()
		check(panel.undo_stack.size() + panel.redo_stack.size() == 32, "Synth Undo transfers its bounded history %d" % i)
		await process_frame
		await process_frame
	check(panel.undo_stack.is_empty() and panel.redo_stack.size() == 32, "Synth Undo reaches its retained boundary")
	for i in range(32):
		panel._redo()
		check(panel.undo_stack.size() + panel.redo_stack.size() == 32, "Synth Redo transfers its bounded history %d" % i)
		await process_frame
		await process_frame
	check(panel.redo_stack.is_empty() and panel.undo_stack.size() == 32, "Synth Redo reaches its retained boundary")
	for i in range(2500): app.synth.advance(app.bus, 1.0 / 120.0)
	check(app.synth.samples.size() == 1024 and app.synth.sample_cursor == (2500 - 1024) % 1024,
		"Synth timing samples overwrite the intended 1024-entry ring")
	check(app.synth.state.size() <= Graph.MAX_NODES and app.synth.values.size() == 1 and app.synth.fade_from.is_empty(),
		"Continued graph evolution holds only current bounded node state")
	receipts.append({"case": "synth-history", "edits": 72, "undo_count": 32, "redo_count": 32,
		"history_limit": 32, "sample_calls": 2500, "sample_capacity": 1024,
		"final_sources": app.bus.sources.size(), "final_routes": app.bus.routes.size(),
		"final_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))})
