extends SceneTree
var app
var prefix := "/tmp/xeno-pointer-cancel"
var checks := []
var failures := []
var events := 0
var observations := {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-prefix="): prefix=arg.trim_prefix("--output-prefix=")
	_run.call_deferred()

func frames(count:=2) -> void:
	for i in range(count): await process_frame

func check(ok: bool,label: String) -> void:
	checks.append({"ok":ok,"label":label})
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)

func motion(point: Vector2, relative:=Vector2.ZERO, buttons:=0) -> void:
	var event:=InputEventMouseMotion.new()
	event.window_id=root.get_window_id()
	event.position=point
	event.global_position=point
	event.relative=relative
	event.button_mask=buttons
	Input.parse_input_event(event);events+=1
	await frames(1)

func button(point: Vector2, code: MouseButton, pressed: bool, buttons: int) -> void:
	var event:=InputEventMouseButton.new()
	event.window_id=root.get_window_id()
	event.position=point
	event.global_position=point
	event.button_index=code
	event.pressed=pressed
	event.button_mask=buttons
	Input.parse_input_event(event);events+=1
	await frames(2)

func key(code: Key) -> void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.window_id=root.get_window_id()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=pressed
		Input.parse_input_event(event);events+=1
		await frames(1)

func state() -> Dictionary:
	return {"painting":app._painting_phenomena,"stroke":app.phenomena.is_stroke_active(),"flying":app.camera._flying,"orbiting":app.camera._orbiting,"panning":app.camera._panning,"mouse_mode":Input.mouse_mode,"left_held":Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),"right_held":Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),"gestures":app.phenomena.gestures.size(),"samples":app.phenomena.authored_point_count(),"history":app.phenomena.history.size(),"digest":app.phenomena.timeline_digest(),"camera":app.camera.get_pose()}

func _run() -> void:
	root.gui_embed_subwindows=true
	root.size=Vector2i(1000,650)
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.bus.paused=true
	root.grab_focus()
	await frames(5)
	var revision:String=app.dataset.manifest.revision
	var point:Vector2=app.camera.unproject_position(Vector3(-1.5,0.4,0))
	check(app.phenomena.active and app.phenomena.tool=="disturb" and not app.ui.owns_point(point),"Fixture starts on a paused phenomenon with an unobstructed disturbance point")
	await motion(point)
	await button(point,MOUSE_BUTTON_LEFT,true,MOUSE_BUTTON_MASK_LEFT)
	check(app._painting_phenomena and app.phenomena.is_stroke_active(),"Actual LMB starts a paint stroke")
	await button(point,MOUSE_BUTTON_RIGHT,true,MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT)
	observations.before_escape=state()
	check(app.camera._flying and app._painting_phenomena and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"Actual RMB starts flight while the LMB stroke is still active")
	await key(KEY_ESCAPE)
	observations.after_escape=state()
	check(not app.camera.is_navigating() and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED,"Escape releases captured camera navigation")
	check(not app._painting_phenomena and not app.phenomena.is_stroke_active(),"Escape also ends the simultaneously held paint stroke")
	var after_escape:PackedByteArray=var_to_bytes([app.phenomena.gestures,app.phenomena.timeline_digest(),app.phenomena.history.size()])
	await button(point,MOUSE_BUTTON_RIGHT,false,MOUSE_BUTTON_MASK_LEFT)
	await create_timer(0.13).timeout
	await motion(point+Vector2(50,24),Vector2(50,24),MOUSE_BUTTON_MASK_LEFT)
	observations.after_held_motion=state()
	check(var_to_bytes([app.phenomena.gestures,app.phenomena.timeline_digest(),app.phenomena.history.size()])==after_escape,"Continued held LMB motion after Escape adds no intervention or numerical change")
	await button(point+Vector2(50,24),MOUSE_BUTTON_LEFT,false,0)
	check(not app._painting_phenomena and not app.phenomena.is_stroke_active(),"Final LMB release relinquishes any remaining authoring ownership")
	# Nearby production modal path: B explicitly releases both owners before opening.
	await motion(point)
	await button(point,MOUSE_BUTTON_LEFT,true,MOUSE_BUTTON_MASK_LEFT)
	await button(point,MOUSE_BUTTON_RIGHT,true,MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT)
	check(app._painting_phenomena and app.camera._flying,"A second actual simultaneous-button gesture starts for the catalogue control")
	await key(KEY_B)
	observations.after_browse=state()
	check(app.scene_browser.visible and not app.camera.is_navigating() and not app._painting_phenomena and not app.phenomena.is_stroke_active() and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED,"Opening Browse ends both authoring and camera capture")
	await button(point,MOUSE_BUTTON_RIGHT,false,MOUSE_BUTTON_MASK_LEFT)
	await button(point,MOUSE_BUTTON_LEFT,false,0)
	app.scene_browser.hide()
	await frames(2)
	check(app.dataset.manifest.revision==revision,"The targeted pointer sequences preserve the immutable source")
	var receipt:={"suite":"native-simultaneous-pointer-cancel","status":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"input_events":events,"observations":observations,"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name(),"scope":"Two targeted actual input sequences on the frozen application: Escape during simultaneous LMB painting/RMB flight, and Browse release control. No source changes; paused numerical domain."}
	var file:=FileAccess.open(prefix+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt,"\t",true,true));file.close()
	print("POINTER_CANCEL_RESULT ",JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)
