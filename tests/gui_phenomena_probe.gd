extends SceneTree
## Real pointer/keyboard authoring, shared clocks and authored recall. No action
## handler or domain mutation is called in place of production input dispatch.
var app
var checks := 0
var failures: Array[String] = []
var prefix := "user://gui-phenomena"
var input_events := 0
var interaction_trace: Array = []
var previous_files: Dictionary = {}
var last_click_hold_usec := 0

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-prefix="): prefix = argument.trim_prefix("--output-prefix=")
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: ",label)
	else:
		print("PASS: ",label)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Phenomena input qualification requires a real graphical display")
		quit(2)
		return
	for path in ["user://scene.json", "user://scene.json.bak"]:
		previous_files[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	root.grab_focus()
	await frames(6)
	var source_revision: String = app.dataset.manifest.revision
	await key(KEY_F8)
	check(app.ui.tabs.current_tab == app.ui.tabs.get_node("Phenomena").get_index(), "F8 opens the production Phenomena rail")
	check(RenderingServer.get_current_rendering_method() == "forward_plus", "Actual input witness uses native Forward+ rendering")
	if not await choose(app.phenomena_panel.gallery,2):
		await finish(source_revision)
		return
	check(app.phenomena.active and app.phenomena.recipe.id == "pressure_garden", "Gallery pointer and native popup keyboard select Pressure Garden")
	check(is_instance_valid(app.phenomena.field) and is_instance_valid(app.phenomena.living) and is_instance_valid(app.phenomena.optics),
		"The selected composition contains interacting field, living and optical domains")
	if not app.bus.paused: await key(KEY_SPACE)
	check(app.bus.paused, "Space pauses the shared transport")
	var camera_before: Transform3D = app.camera.global_transform
	var field_digest: String = app.phenomena.field.state_digest()
	await choose(app.phenomena_panel.quality,0)
	check(app.phenomena.tier == 0 and app.phenomena.field.state_digest() == field_digest,
		"Actual PERFORMANCE selection changes presentation without resetting weather")
	var builds: int = app.phenomena.field.geometry_builds
	await slide_target("phenomena.storm",0.84)
	var storm_value: float = app.bus.get_base("phenomena.storm")
	check(storm_value > 0.72 and storm_value < 0.94, "Actual STORM slider authors the bounded shared macro")
	check(app.phenomena.field.geometry_builds == builds and app.phenomena.gestures.is_empty(),
		"Macro authoring neither rebuilds field topology nor paints through the rail")
	check(app.camera.global_transform.is_equal_approx(camera_before), "Pointer authoring and rail scrolling preserve the camera")
	await choose(app.phenomena_panel.tools,1)
	var viewport_point: Vector2 = app.camera.unproject_position(Vector3(0.6,0.2,0.0))
	check(not app.ui.owns_point(viewport_point), "Projected interaction point is inside the unobstructed world")
	var living_before_disturbance: String = app.phenomena.living.state_digest()
	await click(viewport_point)
	check(app.phenomena.gestures.size() == 1 and app.phenomena.gestures[0].tool == "disturb",
		"Actual viewport click records one spatial disturbance")
	check(app.phenomena.field.impulses.size() == 1 and app.phenomena.living.state_digest() != living_before_disturbance,
		"The actual disturbance reaches field memory and living numerical state")
	check(app.camera.global_transform.is_equal_approx(camera_before), "World painting does not orbit or pan the camera")
	var before_drag: int = app.phenomena.gestures.size()
	var history_before_drag: int = app.phenomena.history.size()
	var gestures_before_drag: Array = app.phenomena.gestures.duplicate(true)
	await motion(viewport_point)
	mouse_event(viewport_point,MOUSE_BUTTON_LEFT,true)
	await frames(2)
	for i in range(3):
		await wall_time(110)
		await motion(viewport_point+Vector2(24+i*24,12+i*10),Vector2(24,10),MOUSE_BUTTON_MASK_LEFT)
		await frames(2)
	mouse_event(viewport_point+Vector2(72,32),MOUSE_BUTTON_LEFT,false)
	await frames(2)
	check(app.phenomena.gestures.size() == before_drag+1 and app.phenomena.gestures[-1].get("points",[]).size() > 1 and not app._painting_phenomena,
		"Held pointer drag records one sampled spatial stroke and releases capture")
	var gestures_after_drag: Array = app.phenomena.gestures.duplicate(true)
	check(app.phenomena.history.size() == history_before_drag+1,
		"One continuous pointer stroke creates exactly one undo entry")
	await key(KEY_Z,true)
	check(app.phenomena.gestures == gestures_before_drag,
		"Ctrl+Z removes the entire dragged stroke while retaining the earlier click")
	await key(KEY_Z,true,true)
	check(app.phenomena.gestures == gestures_after_drag,
		"Ctrl+Shift+Z restores every sampled point of the dragged stroke")
	# Keep the physical button held across Escape and later motion: mouse-up
	# must not be what actually ends this stroke.
	var before_cancel: int = app.phenomena.gestures.size()
	await motion(viewport_point)
	mouse_event(viewport_point,MOUSE_BUTTON_LEFT,true)
	await frames(2)
	await wall_time(110)
	await motion(viewport_point+Vector2(24,10),Vector2(24,10),MOUSE_BUTTON_MASK_LEFT)
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and app._painting_phenomena and app.phenomena.is_stroke_active()
		and app.phenomena.gestures.size() == before_cancel+1 and app.phenomena.gestures[-1].get("points",[]).size() > 1,
		"Cancellation regression starts with an actual held, sampled spatial stroke")
	var cancelled_gestures: Array = app.phenomena.gestures.duplicate(true)
	var cancelled_history: int = app.phenomena.history.size()
	var cancelled_field: String = app.phenomena.field.state_digest()
	var cancelled_living: String = app.phenomena.living.state_digest()
	await key(KEY_ESCAPE)
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not app._painting_phenomena and not app.phenomena.is_stroke_active(),
		"Escape ends authoring capture and the runtime stroke before left-button release")
	for i in range(2):
		await wall_time(110)
		await motion(viewport_point+Vector2(48+i*24,20+i*10),Vector2(24,10),MOUSE_BUTTON_MASK_LEFT)
	check(app.phenomena.gestures == cancelled_gestures and app.phenomena.history.size() == cancelled_history
		and app.phenomena.field.state_digest() == cancelled_field and app.phenomena.living.state_digest() == cancelled_living,
		"Continued held motion after Escape adds no samples, history or numerical interventions")
	mouse_event(viewport_point+Vector2(72,30),MOUSE_BUTTON_LEFT,false)
	await frames(2)
	check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not app._painting_phenomena and not app.phenomena.is_stroke_active()
		and app.phenomena.gestures == cancelled_gestures,
		"Delayed mouse release preserves the completed stroke and leaves authoring inactive")
	interaction_trace.append({"event":"escape_during_held_stroke","gestures_before":before_cancel,
		"gestures_after":app.phenomena.gestures.size(),"points":app.phenomena.gestures[-1].get("points",[]).size(),
		"history_before_escape":cancelled_history,"history_after_release":app.phenomena.history.size(),
		"stroke_active":app.phenomena.is_stroke_active(),"painting_active":app._painting_phenomena})
	await choose(app.phenomena_panel.tools,3)
	var population_before: int = app.phenomena.living.world.organisms.size()
	var gestures_before: int = app.phenomena.gestures.size()
	await click(app.camera.unproject_position(Vector3(-1.5,0.8,0.0)))
	check(app.phenomena.living.world.organisms.size() == population_before+1 and app.phenomena.gestures.size() == gestures_before+1,
		"Plant tool creates an actual organism through viewport input")
	await choose(app.phenomena_panel.tools,4)
	var sources_before: int = app.phenomena.living.world.config.sources.size()
	await click(app.camera.unproject_position(Vector3(1.2,-0.8,0.0)))
	check(app.phenomena.living.world.config.sources.size() == sources_before+1,
		"Feed tool authors a continuing numerical resource source")
	await choose(app.phenomena_panel.tools,5)
	var scar_point := Vector3(-0.8,-0.4,0.0)
	await click(app.camera.unproject_position(scar_point))
	check(app.phenomena.living.sample_scar(scar_point) > 0.1,
		"Carve tool creates persistent living damage at its spatial hit")
	await toggle_target("phenomena.freeze.field",true)
	var frozen_time: float = app.phenomena.field.elapsed
	var living_tick: int = app.phenomena.living.world.tick
	await key(KEY_SPACE)
	await frames(7)
	await key(KEY_SPACE)
	check(app.bus.paused and app.phenomena.field.elapsed == frozen_time and app.phenomena.living.world.tick > living_tick,
		"Independent Wind freeze holds weather while living history continues")
	await toggle_target("phenomena.freeze.field",false)
	var ticks_before: int = app.phenomena.ticks
	var field_time_before: float = app.phenomena.field.elapsed
	await click_button("Step")
	check(app.phenomena.ticks == ticks_before+1 and is_equal_approx(app.phenomena.field.elapsed,field_time_before+1.0/30.0),
		"Actual Step advances exactly one shared 30 Hz boundary while paused")
	await choose(app.phenomena_panel.domain,1)
	await toggle_target("phenomena.isolate",true)
	check(app.phenomena.living.visible and not app.phenomena.field.visible and not app.phenomena.optics.visible,
		"Living isolation changes only the selected visible domain")
	var hidden_time: float = app.phenomena.field.elapsed
	await key(KEY_SPACE)
	await frames(5)
	await key(KEY_SPACE)
	check(app.phenomena.field.elapsed > hidden_time and not app.phenomena.field.visible,
		"Hidden weather continues evolving during presentation isolation")
	await toggle_target("phenomena.isolate",false)
	var digests := [app.phenomena.field.state_digest(),app.phenomena.living.state_digest(),app.phenomena.optics.state_digest()]
	await choose(app.phenomena_panel.quality,2)
	check(app.phenomena.tier == 2 and digests == [app.phenomena.field.state_digest(),app.phenomena.living.state_digest(),app.phenomena.optics.state_digest()],
		"Actual EXCESS selection preserves all three numerical histories")
	await choose(app.phenomena_panel.quality,0)
	var authored_count: int = app.phenomena.gestures.size()
	await click_button("Restart evolution")
	check(app.phenomena.ticks == 0 and app.phenomena.gestures.size() == authored_count,
		"Restart evolution retains authored interventions and resets running history")
	var authored: Dictionary = app.phenomena.authored_snapshot()
	await key(KEY_F5)
	check(FileAccess.file_exists("user://scene.json"), "F5 saves the complete authored phenomenon")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://scene.json"))
	check(saved is Dictionary and saved.get("phenomena",{}).get("gestures",[]).size() == authored_count,
		"Whole-scene persistence retains bounded authored gestures")
	await choose(app.phenomena_panel.gallery,0)
	check(app.phenomena.recipe.id == "vortex_lattice", "Gallery changes to a different phenomenon before recall")
	await key(KEY_F6)
	await frames(3)
	interaction_trace.append({"event":"authored_recall","before":authored,"after":app.phenomena.authored_snapshot(),"recipe":app.phenomena.recipe.id})
	check(app.phenomena.recipe.id == "pressure_garden" and same_authored(app.phenomena.authored_snapshot(),authored),
		"F6 recalls recipe, gestures, tools, tier, isolation and subsystem settings")
	check(is_equal_approx(float(app.bus.get_base("phenomena.storm")),storm_value) and app.bus.paused,
		"F6 recalls the edited macro and transport pause")
	check(app.dataset.manifest.revision == source_revision,
		"Phenomena edits and whole-scene recall preserve exact source identity")
	var authored_before_navigation: int = app.phenomena.gestures.size()
	var navigation_before: Transform3D = app.camera.global_transform
	viewport_point = app.camera.unproject_position(Vector3.ZERO)
	await motion(viewport_point)
	mouse_event(viewport_point,MOUSE_BUTTON_MIDDLE,true)
	await frames(1)
	await motion(viewport_point+Vector2(30,15),Vector2(30,15),MOUSE_BUTTON_MASK_MIDDLE)
	mouse_event(viewport_point+Vector2(30,15),MOUSE_BUTTON_MIDDLE,false)
	await frames(2)
	check(not app.camera.global_transform.is_equal_approx(navigation_before) and app.phenomena.gestures.size() == authored_before_navigation,
		"Actual middle-drag orbits without authoring a gesture")
	await key(KEY_ESCAPE)
	check(not app.camera._orbiting and not app.camera._flying, "Escape leaves navigation capture released")
	await key(KEY_R)
	check(app.phenomena.gestures.is_empty(), "R resets the phenomenon to its authored recipe")
	await key(KEY_F6)
	await key(KEY_F8)
	await capture(prefix+"-authoring.png")
	await key(KEY_H)
	await frames(3)
	var image: Image = await capture(prefix+"-world.png")
	check(visible_samples(image) > 80, "Clean composition capture contains substantial visible phenomenon")
	await key(KEY_G)
	await frames(2)
	check(app.scientific and not app.phenomena.visible and app.dataset.manifest.revision == source_revision,
		"Scientific mode excludes generated phenomena while retaining the source")
	await key(KEY_G)
	await frames(2)
	check(not app.scientific and app.phenomena.visible, "Returning from Scientific restores the phenomenon")
	await finish(source_revision)

func finish(source_revision: String) -> void:
	var receipt := {"suite":"graphical-phenomena-authoring","status":"PASS" if failures.is_empty() else "FAIL",
		"checks":checks,"passed":checks-failures.size(),"failures":failures,"input_events":input_events,
		"interaction_trace":interaction_trace,"source_revision":source_revision,
		"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name(),
		"platform":OS.get_name(),"phenomena":app.phenomena.metrics(),"build":app._build,
		"scope":"Actual native graphical input and software rendering; no physical owner acceptance"}
	var file := FileAccess.open(prefix+".json",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(receipt,"\t",true,true))
		file.close()
	for path in previous_files:
		if previous_files[path] == null:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var restore := FileAccess.open(path,FileAccess.WRITE)
			restore.store_buffer(previous_files[path])
			restore.close()
	print("PHENOMENA_GUI_RESULT ",JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func same_authored(a: Dictionary, b: Dictionary) -> bool:
	# Spatial hits originate as Vector3 (float32). Godot's JSON parser can move
	# their serialized float64 representation by one ULP. Compare the exact
	# reconstructed Vector3 used by runtime; every other authored field remains
	# strictly equal. This is not a visual or approximate-position tolerance.
	var left := a.duplicate(true)
	var right := b.duplicate(true)
	for snapshot in [left,right]:
		if not snapshot.get("gestures") is Array: return false
		for gesture in snapshot.gestures:
			if not gesture is Dictionary or not gesture.get("point") is Array or gesture.point.size() != 3: return false
			var point: Array = gesture.point
			gesture.point = Vector3(point[0],point[1],point[2])
			if gesture.has("points"):
				if not gesture.points is Array: return false
				for i in range(gesture.points.size()):
					var sample: Variant = gesture.points[i]
					if not sample is Array or sample.size() != 3: return false
					gesture.points[i] = Vector3(sample[0],sample[1],sample[2])
	return left == right

func target_control(target: String) -> Control:
	if app.ui._controls.has(target): return app.ui._controls[target].input
	return find_target(app.ui,target)

func find_target(node: Node, target: String) -> Control:
	if node is Control and str(node.get_meta("target","")) == target: return node
	for child in node.get_children():
		var found := find_target(child,target)
		if found != null: return found
	return null

func find_button(node: Node, label: String) -> Button:
	if node is Button and node.text == label and node.is_visible_in_tree(): return node
	for child in node.get_children():
		var found := find_button(child,label)
		if found != null: return found
	return null

func expose(control: Control) -> bool:
	var parent: Node = control.get_parent()
	while parent != null and not parent is ScrollContainer: parent = parent.get_parent()
	if not parent is ScrollContainer: return control.is_visible_in_tree()
	var scroll: ScrollContainer = parent
	for attempt in range(80):
		var area := scroll.get_global_rect().grow(-8.0)
		var point := control.get_global_rect().get_center()
		if area.has_point(point): return true
		var position := Vector2(scroll.get_global_rect().end.x-4.0,area.get_center().y)
		var direction := MOUSE_BUTTON_WHEEL_DOWN if point.y>area.end.y else MOUSE_BUTTON_WHEEL_UP
		await motion(position)
		mouse_event(position,direction,true,4.0 if absf(point.y-area.get_center().y)>350 else 1.0)
		mouse_event(position,direction,false)
		await frames(1)
	return false

func choose(control: OptionButton, index: int) -> bool:
	check(index >= 0 and index < control.item_count,"Requested menu option exists")
	if index < 0 or index >= control.item_count: return false
	var visible_control := await expose(control)
	check(visible_control,"Actual wheel input exposes option control")
	if not visible_control: return false
	await click(control.get_global_rect().get_center())
	var popup := control.get_popup()
	check(popup.visible,"Actual pointer opens option popup")
	interaction_trace.append({"target":control.get_meta("target",""),"requested":index,
		"popup_visible":popup.visible,"click_hold_usec":last_click_hold_usec,"rect":str(control.get_global_rect())})
	if not popup.visible:
		await capture(prefix+"-menu-failure.png")
		return false
	for attempt in range(control.item_count+3):
		if popup.get_focused_item() == index: break
		await key(KEY_DOWN if popup.get_focused_item()<index else KEY_UP)
	await key(KEY_ENTER)
	await frames(2)
	check(control.selected == index,"Actual keyboard commits option selection")
	return control.selected == index

func click_button(label: String) -> void:
	var control := find_button(app,label)
	check(control != null,"Action button exists: "+label)
	if control == null: return
	check(await expose(control),"Actual wheel input exposes action: "+label)
	await click(control.get_global_rect().get_center())

func slide_target(target: String, fraction: float) -> void:
	var control := target_control(target)
	check(control is HSlider,"Typed macro slider exists: "+target)
	if not control is HSlider: return
	check(await expose(control),"Actual wheel input exposes macro: "+target)
	var rect := control.get_global_rect()
	await click(Vector2(lerpf(rect.position.x+1,rect.end.x-1,fraction),rect.get_center().y))
	await frames(2)

func toggle_target(target: String, desired: bool) -> void:
	var control := target_control(target)
	check(control is BaseButton,"Subsystem toggle exists: "+target)
	if not control is BaseButton: return
	check(await expose(control),"Actual wheel input exposes subsystem toggle")
	if control.button_pressed != desired: await click(control.get_global_rect().get_center())
	await frames(2)
	check(control.button_pressed == desired,"Actual toggle state: "+target)

func key(code: Key, control: bool = false, shift: bool = false) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = control
		event.shift_pressed = shift
		event.pressed = pressed
		Input.parse_input_event(event)
		input_events += 1
		await frames(1)

func motion(point: Vector2, relative: Vector2 = Vector2.ZERO, buttons: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_screen_transform()*point
	event.global_position = event.position
	event.relative = relative
	event.button_mask = buttons
	Input.parse_input_event(event)
	input_events += 1
	await frames(1)

func mouse_event(point: Vector2, code: MouseButton, pressed: bool, factor: float = 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.get_screen_transform()*point
	event.global_position = event.position
	event.button_index = code
	event.pressed = pressed
	event.factor = factor
	event.button_mask = (MOUSE_BUTTON_MASK_LEFT if code == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_MIDDLE if code == MOUSE_BUTTON_MIDDLE else 0) if pressed else 0
	Input.parse_input_event(event)
	input_events += 1

func click(point: Vector2) -> void:
	await motion(point)
	var start := Time.get_ticks_usec()
	mouse_event(point,MOUSE_BUTTON_LEFT,true)
	mouse_event(point,MOUSE_BUTTON_LEFT,false)
	last_click_hold_usec = Time.get_ticks_usec()-start
	await frames(2)

func wall_time(milliseconds: int) -> void:
	# Gesture sampling uses elapsed real time, even under hosted fixed-fps runs.
	var deadline := Time.get_ticks_msec()+milliseconds
	while Time.get_ticks_msec() < deadline: await process_frame

func frames(count: int) -> void:
	for i in range(count): await process_frame

func capture(path: String) -> Image:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(not image.is_empty() and image.save_png(path) == OK,"Graphical evidence saved: "+path.get_file())
	return image

func visible_samples(image: Image) -> int:
	var lit := 0
	for y in range(0,image.get_height(),8):
		for x in range(0,image.get_width(),8):
			var c := image.get_pixel(x,y)
			lit += int(maxf(c.r,maxf(c.g,c.b))>0.06)
	return lit
