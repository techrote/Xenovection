extends SceneTree
const Optics = preload("res://phenomena/optical_environment.gd")
const Field = preload("res://phenomena/field_dynamics.gd")
const Recorder = preload("res://diagnostics/frame_recorder.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
    root.size = Vector2i(1000,650)
    var world := Node3D.new()
    root.add_child(world)
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color(0.003,0.007,0.014)
    world.add_child(environment)
    var camera := Camera3D.new()
    world.add_child(camera)
    camera.position = Vector3(0,0,14)
    camera.fov = 48.0
    camera.look_at(Vector3.ZERO)
    var optical := Optics.new()
    var field := Field.new()
    world.add_child(field)
    world.add_child(optical)
    field.configure({"kind":0,"seed":831})
    field.hide()
    optical.configure({"film":false,"volume":true,"volume_mode":1,"volume_gain":1.2})
    for i in range(90):
        field.advance(1.0/30.0,{"flow":0.8,"storm":0.5})
        optical.advance(1.0/30.0,{"density":0.75,"coupling":0.8},field)
    var recorder := Recorder.new()
    recorder.setup(root)
    for tier in [-1,0,1,2]:
        optical.volume.visible = tier >= 0
        if tier >= 0: optical.set_tier(tier)
        for i in range(6):
            await process_frame
            await RenderingServer.frame_post_draw
        recorder.reset()
        for i in range(45):
            await process_frame
            await RenderingServer.frame_post_draw
            recorder.sample(0)
        recorder.save("/tmp/xeno-optical-visual/volume-tier-%d.json"%tier,{"optical":optical.metrics(),"state_digest":optical.state_digest(),"screen_width":root.size.x,"screen_height":root.size.y})
        root.get_texture().get_image().save_png("/tmp/xeno-optical-visual/volume-tier-%d.png"%tier)
    var ball := MeshInstance3D.new()
    ball.mesh = SphereMesh.new()
    ball.mesh.radius = 1.0
    ball.mesh.height = 2.0
    ball.position = Vector3(0,0,5)
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = Color(0.65,0.06,0.025)
    ball.material_override = material
    world.add_child(ball)
    var captures := []
    for enabled in [false,true]:
        optical.volume.visible = enabled
        for i in range(4):
            await process_frame
            await RenderingServer.frame_post_draw
        var picture := root.get_texture().get_image()
        captures.append(picture)
        picture.save_png("/tmp/xeno-optical-visual/occlusion-%s.png"%str(enabled))
    var error := 0.0
    for y in range(290,330):
        for x in range(480,520):
            var a:Color = captures[0].get_pixel(x,y)
            var b:Color = captures[1].get_pixel(x,y)
            error += absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
    print("OPTICAL_DEPTH_WITNESS ",JSON.stringify({"foreground_pixels":1600,"sum_absolute_rgb_difference":error,"pass":error<0.01}))
    ball.hide()
    camera.position = Vector3(0,0,1)
    camera.look_at(Vector3(-2,0,-2))
    for i in range(5):
        await process_frame
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png("/tmp/xeno-optical-visual/inside-volume.png")
    world.queue_free()
    await process_frame
    quit(0 if error<0.01 else 1)
