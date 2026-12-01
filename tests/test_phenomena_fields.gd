extends SceneTree
const Fields = preload("res://phenomena/field_dynamics.gd")
var failures: Array = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition: failures.append(description)
	print("PASS " if condition else "FAIL ", description)

func _run() -> void:
	var a = Fields.new()
	var b = Fields.new()
	root.add_child(a)
	root.add_child(b)
	a.configure({"kind":0,"seed":319,"tier":0})
	b.configure({"kind":0,"seed":319,"tier":1})
	check(a.state_digest() == b.state_digest(), "Presentation tiers preserve identical initial field state")
	check(a.line_count < b.line_count and a.vertex_count < b.vertex_count, "Quality tiers have bounded distinct geometry budgets")
	var mesh_id: int = a.lines.mesh.get_instance_id()
	var surface_id: int = a.membrane.mesh.get_instance_id()
	var builds: int = a.geometry_builds
	for i in range(480):
		var values := {"flow":0.6+sin(float(i)*0.01)*0.5,"storm":0.3+cos(float(i)*0.013)*0.2}
		a.advance(1.0/30.0,values)
		b.advance(1.0/30.0,values)
	check(a.state_digest() == b.state_digest(), "Equal numerical ticks stay deterministic across GPU presentation tiers")
	check(a.geometry_builds == builds and a.lines.mesh.get_instance_id() == mesh_id and a.membrane.mesh.get_instance_id() == surface_id,
		"Modulation and weather advance retain persistent meshes without geometry uploads")
	check(a.sample_field(Vector3(1,0.5,0.2)) == b.sample_field(Vector3(1,0.5,0.2)), "Coupling samples ignore presentation detail")
	var distinct: Array = []
	for family in range(4):
		a.configure({"kind":family,"seed":319,"tier":0})
		var bounded := true
		for x in range(-7,8):
			for y in range(-4,5):
				var p := Vector3(x,y,float(x-y)*0.2)
				var velocity: Vector3 = a.sample_field(p)
				var pressure: float = a.sample_pressure(p)
				bounded = bounded and velocity.is_finite() and velocity.length() <= 4.00001 and is_finite(pressure) and absf(pressure) <= 3.0
		check(bounded, "Finite bounded flow and pressure over complete interaction domain: %s" % Fields.KINDS[family])
		distinct.append(a.sample_field(Vector3(1.7,-0.4,0.2)))
		check(a.membrane.visible == (family == 2), "Surface cost enabled only by pressure recipe: %s" % Fields.KINDS[family])
	check(distinct[0] != distinct[1] and distinct[1] != distinct[2] and distinct[2] != distinct[3], "The four recipes supply distinct transport fields")
	a.configure({"kind":2,"seed":319,"tier":0})
	var point := Vector3(1.0,0.2,0.0)
	var original_pressure: float = a.sample_pressure(point)
	var original_velocity: Vector3 = a.sample_field(point+Vector3(0.5,0.5,0))
	a.disturb(point,1.0)
	check(a.sample_pressure(point) > original_pressure+0.99, "Pointer disturbance injects pressure at its spatial position")
	check(a.sample_field(point+Vector3(0.5,0.5,0)) != original_velocity, "The same disturbance changes transported coupling flow")
	check(a.impulses.size() == 1 and a.line_material.get_shader_parameter("source_count") == 1,
		"Disturbance is simultaneously represented in CPU coupling and GPU surface")
	var initial_amplitude: float = a.impulses[0].amplitude
	for i in range(120): a.advance(1.0/30.0)
	check(a.impulses.size() == 1 and a.impulses[0].age > 3.9 and a.impulses[0].amplitude < initial_amplitude,
		"Disturbance propagates and retains decaying temporal memory")
	var frozen: String = a.state_digest()
	a.advance(0.0)
	a.advance(-1.0)
	a.advance(NAN)
	check(a.state_digest() == frozen, "Pause, reverse and invalid time cannot mutate irreversible memory")
	a.disturb(Vector3(NAN,0,0),1.0)
	a.disturb(point,NAN)
	check(a.state_digest() == frozen, "Non-finite spatial input rejected before mutation")
	for i in range(30): a.disturb(Vector3(i,0,0),1.0)
	check(a.impulses.size() == Fields.MAX_IMPULSES, "Thirty interventions retain exactly eight bounded disturbance sources")
	var clamped := true
	for impulse in a.impulses: clamped = clamped and impulse.position.x <= Fields.LIMIT.x
	check(clamped, "Out-of-domain spatial input clamps to documented interaction extent")
	a.reset(319)
	b.configure({"kind":2,"seed":319,"tier":1})
	check(a.state_digest() == b.state_digest() and a.impulses.is_empty(), "Reset restores initial authored field and clears memory")
	a.disturb(point,1.0)
	b.disturb(point,1.0)
	for i in range(90):
		a.advance(1.0/30.0,{"memory":1.0,"decay":0.0})
		b.advance(1.0/30.0,{"memory":0.0,"decay":1.0})
	check(a.impulses[0].amplitude > b.impulses[0].amplitude*5.0, "MEMORY and DECAY change actual recovery lifetime")
	a.reset(17)
	b.reset(19)
	check(a.sample_pressure(point) != b.sample_pressure(point), "Seed selects distinct coherent pressure initialization")
	a.advance(0.0,{"flow":100.0,"storm":-10.0,"tension":NAN})
	check(a.parameters.flow == 2.0 and a.parameters.storm == 0.0 and a.parameters.tension == Fields.DEFAULTS.tension,
		"Continuous controls clamp and non-finite values recover to explicit defaults")
	a.configure({"kind":0,"tier":0})
	var centers_before: Vector3 = a.vortex_center(0)
	for i in range(1800): a.advance(1.0/30.0)
	check(a.vortex_center(0) != centers_before and a.elapsed > 59.9, "Vortex constellation has its own slow evolution rather than static loops")
	check(a.geometry_builds <= 2 and a.lines.mesh.get_instance_id() == mesh_id,
		"Recipe changes and sixty-second weather soak retain matching topology")
	var report: Dictionary = a.metrics()
	check(not report.screen_copy and not report.depth_copy and report.draw_calls_estimate == 1,
		"Filament recipe declares one draw with no screen or depth texture copies")
	a.disturb(Vector3(1,0,0),0.8)
	var before_quality: String = a.state_digest()
	a.set_tier(2)
	check(a.state_digest() == before_quality and a.line_count == 280 and a.segments == 128,
		"Live quality change increases bounded GPU detail without changing numerical history")
	a.queue_free()
	b.queue_free()
	await process_frame
	print("PHENOMENA_FIELDS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"metrics":report}))
	quit(0 if failures.is_empty() else 1)
