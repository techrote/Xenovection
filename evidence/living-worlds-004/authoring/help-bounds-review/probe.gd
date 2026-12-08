extends SceneTree
var app
var checks := []
var failures := []
var output := "/tmp/xeno-help-bounds"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-prefix="): output = arg.trim_prefix("--output-prefix=")
	_run.call_deferred()

func frames(count := 2) -> void:
	for i in range(count): await process_frame

func check(ok: bool, label: String) -> void:
	checks.append({"label":label,"ok":ok})
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)

func box(value: Rect2) -> Array:
	return [value.position.x,value.position.y,value.size.x,value.size.y]

func geom(node: Control) -> Dictionary:
	return {"rect":box(node.get_global_rect()),"minimum":[node.get_combined_minimum_size().x,node.get_combined_minimum_size().y],"clip_contents":node.clip_contents}

func freeze(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1000,650)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.bus.paused = true
	app.set_workspace("planar")
	app.ecology.paused = true
	await frames(5)
	app.instrument_help.open(app.ui.root.theme,"planar")
	await frames(5)
	freeze(app)
	var help = app.instrument_help
	var scroll: ScrollContainer = help._scroll
	var guide: RichTextLabel = help._guide
	var local_popup := Rect2(Vector2.ZERO,Vector2(help.size))
	var guide_rect := guide.get_global_rect()
	var scroll_rect := scroll.get_global_rect()
	var report := {"suite":"native-help-bounds","requested_window":[1000,650],"actual_window":[root.size.x,root.size.y],"logical_viewport":box(root.get_visible_rect()),"popup_position":[help.position.x,help.position.y],"popup_size":[help.size.x,help.size.y],"scroll":geom(scroll),"guide":geom(guide),"heading":geom(help._heading),"popup_screen_transform":str(help.get_screen_transform()),"root_screen_transform":str(root.get_screen_transform()),"guide_content_width":guide.get_content_width(),"guide_content_height":guide.get_content_height(),"autowrap_mode":guide.autowrap_mode,"scroll_horizontal":scroll.scroll_horizontal,"scroll_vertical":scroll.scroll_vertical,"horizontal_scroll_mode":scroll.horizontal_scroll_mode,"paragraphs":guide.get_paragraph_count(),"lines":guide.get_line_count(),"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name()}
	check(local_popup.encloses(scroll_rect),"Scroll bounds are enclosed by the popup")
	check(guide_rect.position.x >= scroll_rect.position.x and guide_rect.end.x <= scroll_rect.end.x,"RichTextLabel width is enclosed by the scroll viewport")
	check(guide.get_content_width() <= guide.size.x,"Laid-out text content width does not exceed its label")
	check(guide.autowrap_mode != TextServer.AUTOWRAP_OFF and scroll.clip_contents,"Text wraps and the scroll viewport clips its children")
	await RenderingServer.frame_post_draw
	var visible_image: Image = root.get_texture().get_image()
	visible_image.save_png(output+"-visible.png")
	report.image_pixels=[visible_image.get_width(),visible_image.get_height()]
	var popup_pixel := Rect2(Vector2(help.position),Vector2(help.size))
	var scale := Vector2(visible_image.get_width(),visible_image.get_height())/root.get_visible_rect().size
	popup_pixel.position *= scale
	popup_pixel.size *= scale
	report.popup_image_rect=box(popup_pixel)
	var guide_pixel := guide_rect
	guide_pixel.position += Vector2(help.position)
	guide_pixel.position *= scale
	guide_pixel.size *= scale
	report.guide_image_rect=box(guide_pixel)
	var before_popup: Vector2i = help.size
	guide.visible=false
	await frames(3)
	await RenderingServer.frame_post_draw
	var hidden_image: Image = root.get_texture().get_image()
	hidden_image.save_png(output+"-guide-hidden.png")
	check(help.size==before_popup and scroll.get_global_rect()==scroll_rect,"Hiding only guide text leaves popup and scroll geometry fixed")
	var changed_inside := 0
	var changed_outside := 0
	var changed_guide := 0
	var rightmost_change := -1
	var leftmost_change := visible_image.get_width()
	var a:=visible_image.get_data()
	var b:=hidden_image.get_data()
	var bytes_per_pixel := a.size()/(visible_image.get_width()*visible_image.get_height())
	for y in range(visible_image.get_height()):
		for x in range(visible_image.get_width()):
			var offset: int = (y*visible_image.get_width()+x)*bytes_per_pixel
			var changed := false
			for channel in range(bytes_per_pixel):
				if a[offset+channel]!=b[offset+channel]: changed=true; break
			if changed:
				leftmost_change=mini(leftmost_change,x)
				rightmost_change=maxi(rightmost_change,x)
				if popup_pixel.has_point(Vector2(x+0.5,y+0.5)): changed_inside+=1
				else: changed_outside+=1
				if guide_pixel.has_point(Vector2(x+0.5,y+0.5)): changed_guide+=1
	report.pixel_comparison={"inside_popup":changed_inside,"outside_popup":changed_outside,"inside_guide":changed_guide,"leftmost_changed_x":leftmost_change,"rightmost_changed_x":rightmost_change,"format":visible_image.get_format(),"bytes_per_pixel":bytes_per_pixel}
	check(changed_inside>1000,"Guide visibility produces a meaningful text-pixel positive control")
	check(changed_outside==0,"No pixels outside the popup change when only Help body text is hidden")
	report.status="PASS" if failures.is_empty() else "FAIL"
	report.checks=checks
	report.failures=failures
	var file:=FileAccess.open(output+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t",true,true));file.close()
	print("HELP_BOUNDS_RESULT ",JSON.stringify(report))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)
