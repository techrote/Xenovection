extends SceneTree
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
var app
var checks := 0
var failures: Array = []
var receipts: Array = []
var temporary: Array = []
func _initialize(): _run.call_deferred()
func check(value: bool,label: String):
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ",label)
func _run():
	var base: Dictionary = Runtime.prepare_timeline_file("res://../tests/fixtures/living-worlds-004-linux.json").data
	var maximum := base.duplicate(true)
	maximum.initial.gestures = []
	maximum.final.gestures = []
	maximum.events = []
	for stroke in range(Runtime.MAX_GESTURES):
		var points: Array = []
		for sample in range(Runtime.MAX_STROKE_POINTS):
			var point := [float(sample%29)*0.25-3.5,float(stroke%16)*0.3-2.4,0.0]
			points.append(point)
			maximum.events.append({"kind":"gesture","index":stroke,"extend":sample>0,"gesture":{"tool":"disturb","point":point,"points":[point],"strength":0.7}})
		maximum.final.gestures.append({"tool":"disturb","point":points[0],"points":points,"strength":0.7})
	maximum.ticks = Timeline.MAX_EVENTS-maximum.events.size()
	while maximum.events.size()<Timeline.MAX_EVENTS: maximum.events.append(base.events[0].duplicate(true))
	maximum = Timeline.seal(maximum)
	var file_path := "user://max-import-probe.json"
	temporary.append(file_path)
	check(Timeline.write(file_path,maximum).ok,"Maximum envelope writes actual JSON")
	var target = Runtime.new()
	root.add_child(target)
	target.configure(Timeline.recipe_for("estuary_succession"))
	var started := Time.get_ticks_usec()
	var prepared: Dictionary = Runtime.prepare_timeline_file(file_path)
	var prepared_usec := Time.get_ticks_usec()-started
	started = Time.get_ticks_usec()
	var imported: bool = target.import_prepared_timeline(prepared.data)
	var imported_usec := Time.get_ticks_usec()-started
	started = Time.get_ticks_usec()
	var replayed: bool = target.replay_timeline()
	var replay_usec := Time.get_ticks_usec()-started
	check(prepared.ok and imported and replayed,"Maximum envelope passes every public import/replay boundary")
	receipts.append({"case":"isolated-public-chain","bytes":FileAccess.get_file_as_bytes(file_path).size(),"prepare_usec":prepared_usec,"import_usec":imported_usec,"replay_setup_usec":replay_usec,"sum_usec":prepared_usec+imported_usec+replay_usec,"events":maximum.events.size()})
	target.cancel_timeline()
	target.free()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.bus.paused = true
	app.phenomena.begin_timeline()
	app.phenomena.step({},app.bus,true)
	app.phenomena.stop_timeline()
	app.phenomena_panel.timeline_saving = false
	for adverse in ["malformed","oversized","long-engine"]:
		var path: String = "user://import-probe-"+adverse+".json"
		temporary.append(path)
		var file := FileAccess.open(path,FileAccess.WRITE)
		if adverse == "malformed": file.store_string("{\"schema\": broken}")
		elif adverse == "oversized":
			file.seek(Timeline.MAX_BYTES)
			file.store_8(32)
		else:
			var invalid := base.duplicate(true)
			invalid.engine = "x".repeat(4096)
			file.store_string(JSON.stringify(invalid,"",false,true))
		file.close()
		var before := {"preset":app.preset_index,"numerical":app.phenomena.timeline_digest(),"authored":app.phenomena.authored_snapshot(),"tape":app.phenomena.timeline_data.duplicate(true),"paused":app.bus.paused}
		started = Time.get_ticks_usec()
		app.phenomena_panel._timeline_file_selected(path)
		var elapsed := Time.get_ticks_usec()-started
		await process_frame
		await process_frame
		check(app.preset_index==before.preset and app.phenomena.timeline_digest()==before.numerical and app.phenomena.authored_snapshot()==before.authored and app.phenomena.timeline_data==before.tape and app.bus.paused==before.paused,"Refused file retains current world,tape and transport: "+adverse)
		receipts.append({"case":adverse,"callback_usec":elapsed,"error_characters":app.phenomena.timeline_error.length(),"toast_characters":app.ui.toast_label.text.length(),"note_height":app.phenomena_panel.timeline_note.size.y})
	started = Time.get_ticks_usec()
	app.phenomena_panel._timeline_file_selected(file_path)
	var callback_usec := Time.get_ticks_usec()-started
	check(app.phenomena.timeline_replaying and app.phenomena.recipe.id=="estuary_succession" and app.bus.paused,"Production panel callback opens maximum valid tape and starts paused replay")
	receipts.append({"case":"production-panel-callback","callback_usec":callback_usec,"events":app.phenomena.timeline_data.events.size(),"cursor":app.phenomena.timeline_cursor,"scene_prepare_usec":app.scene_prepare_usec,"scope":"Full production file-selection callback including read,three validation boundaries,scene switch,and replay setup. Synthetic digest not executed."})
	app.phenomena.cancel_timeline()
	for path in temporary: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("TIMELINE_IMPORT_ENVELOPE_REVIEW ",JSON.stringify({"checks":checks,"failures":failures,"receipts":receipts}))
	app.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
