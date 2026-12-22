extends SceneTree
## Benchmark descartável da Fase 4: mede o custo de N avatares e M racks de GPU
## no renderer em uso. Não depende da simulação.
##
## Uso (precisa de janela; no Linux sem tela, xvfb-run):
##   godot -s prototipos/mundo3d/bench.gd --rendering-method gl_compatibility -- --avatars=200 --racks=2000
##   godot -s prototipos/mundo3d/bench.gd --rendering-method forward_plus -- --avatars=200 --racks=2000 --mode=multimesh
## Opções: --avatars=N --racks=M --mode=nodes|multimesh --shadows=0|1 --seconds=S
##   --pecas=1 troca as primitivas pelas peças do Blender (com --mode=multimesh)
##   nodes: cada avatar é um Node3D com NavigationAgent3D e Label3D (como no protótipo)
##   multimesh: avatares desenhados por MultiMesh e caminhos pedidos ao NavigationServer3D

const AvatarScript := preload("res://prototipos/mundo3d/avatar.gd")
const AREA := 60.0
const WARMUP_S := 2.0

var opts := {"avatars": 200, "racks": 2000, "mode": "nodes", "shadows": 1, "seconds": 6.0, "pecas": 0}
var _world: Node3D
var _nav: NavigationRegion3D
var _avatars: Array = []          # modo nodes
var _mm_body: MultiMesh           # modo multimesh
var _mm_head: MultiMesh
var _paths: Array = []            # modo multimesh: [{pos, path, i}]
var _rng := RandomNumberGenerator.new()
var _t0 := 0
var _last := 0
var _frames: Array = []
var _proc_us: Array = []
var _draw_calls := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.trim_prefix("--").split("=")
		if kv.size() == 2 and opts.has(kv[0]):
			opts[kv[0]] = kv[1] if kv[0] == "mode" else float(kv[1])
	_rng.seed = 42
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_world = Node3D.new()
	root.add_child.call_deferred(_world)


func _build() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.8)
	_world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = int(opts.shadows) == 1
	_world.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 110.0
	cam.far = 500.0
	_world.add_child(cam)
	cam.look_at_from_position(Vector3(AREA, 80, AREA + 80), Vector3(AREA, 0, AREA / 2.0), Vector3.UP)

	# Escritório: chão + 120 mesas como obstáculos, malha baked em código.
	_nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.25
	nm.cell_size = 0.25
	nm.cell_height = 0.1
	nm.agent_max_climb = 0.2
	_nav.navigation_mesh = nm
	NavigationServer3D.map_set_cell_height(_world.get_world_3d().navigation_map, 0.1)
	_world.add_child(_nav)
	var source := NavigationMeshSourceGeometryData3D.new()
	_add_box(source, Vector3(AREA, 0.1, AREA), Vector3(AREA / 2.0, -0.05, AREA / 2.0), Color(0.5, 0.53, 0.58))
	for i in 120:
		var p := Vector3(3 + (i % 12) * 4.6, 0.375, 3 + (i / 12) * 5.5)
		_add_box(source, Vector3(2, 0.75, 0.9), p, Color(0.62, 0.48, 0.34))
	var t := Time.get_ticks_usec()
	NavigationServer3D.bake_from_source_geometry_data(nm, source)
	_nav.navigation_mesh = nm
	print("bake da malha (60x60 m, 120 mesas): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))

	# Racks no "datacenter" ao lado, sempre por MultiMesh.
	var racks := int(opts.racks)
	if racks > 0 and int(opts.pecas) == 1:
		var onde := []
		for i in racks:
			onde.append(Transform3D(Basis(), Vector3(AREA + 5 + (i % 50) * 1.0, 0.0, (i / 50) * 1.6)))
		_world.add_child(Pecas.varias("rack", onde))
	elif racks > 0:
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var b := BoxMesh.new()
		b.size = Vector3(0.6, 2.0, 1.1)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.22, 0.26)
		b.material = mat
		mm.mesh = b
		mm.instance_count = racks
		var per_row := 50
		for i in racks:
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(AREA + 5 + (i % per_row) * 0.8, 1.0, (i / per_row) * 1.6)))
		mmi.multimesh = mm
		_world.add_child(mmi)

	var n := int(opts.avatars)
	if opts.mode == "multimesh" and int(opts.pecas) == 1:
		var zero := []
		zero.resize(n)
		zero.fill(Transform3D())
		var corpo := Pecas.varias("avatar_em_pe", zero)
		# O rosto é parte do custo da pessoa; fica parado na origem.
		_world.add_child(Pecas.varias("rosto_oval", zero))
		var cabelo := Pecas.varias("cabelo_curto", zero)
		_world.add_child(corpo)
		_world.add_child(cabelo)
		_mm_body = corpo.multimesh
		_mm_head = cabelo.multimesh
		for i in n:
			_paths.append({"pos": _random_point(), "path": PackedVector3Array(), "i": 0})
	elif opts.mode == "multimesh":
		_mm_body = _make_mm(CapsuleMesh.new(), Color(0.25, 0.55, 0.95), n)
		_mm_head = _make_mm(SphereMesh.new(), Color(0.93, 0.8, 0.68), n)
		for i in n:
			_paths.append({"pos": _random_point(), "path": PackedVector3Array(), "i": 0})
	else:
		for i in n:
			var a: Node3D = AvatarScript.new()
			_world.add_child(a)
			a.global_position = _random_point()
			a.apply_employee({"id": str(i), "team": "research", "morale": 30.0 if i % 7 == 0 else 70.0}, "normal", true)
			_avatars.append(a)


func _add_box(source: NavigationMeshSourceGeometryData3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	b.material = mat
	m.mesh = b
	m.position = pos
	_nav.add_child(m)
	source.add_mesh_array(b.get_mesh_arrays(), Transform3D(Basis(), pos))


func _make_mm(mesh: PrimitiveMesh, color: Color, n: int) -> MultiMesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	if mesh is CapsuleMesh:
		mesh.radius = 0.22
		mesh.height = 1.1
		mesh.radial_segments = 8
		mesh.rings = 2
	else:
		mesh.radius = 0.17
		mesh.height = 0.34
		mesh.radial_segments = 8
		mesh.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	_world.add_child(mmi)
	return mm


func _random_point() -> Vector3:
	return Vector3(_rng.randf_range(1, AREA - 1), 0, _rng.randf_range(1, AREA - 1))


func _process(delta: float) -> bool:
	if _t0 == 0:
		if not _world.is_inside_tree():
			return false
		_build()
		_t0 = Time.get_ticks_usec()
		_last = _t0
		return false
	var now := Time.get_ticks_usec()
	var t := (now - _t0) / 1e6
	var p0 := Time.get_ticks_usec()
	_update_avatars(delta)
	var proc := Time.get_ticks_usec() - p0
	if t > WARMUP_S:
		_draw_calls = maxi(_draw_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_frames.append(now - _last)
		_proc_us.append(proc)
	_last = now
	if t > WARMUP_S + float(opts.seconds):
		_report()
		return true
	return false


func _update_avatars(delta: float) -> void:
	if opts.mode == "multimesh":
		var map := _world.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			return
		var dt := delta  # mesmo tempo real dos avatares-nó, qualquer que seja o FPS
		for k in _paths.size():
			var a: Dictionary = _paths[k]
			if a.i >= a.path.size():
				a.path = NavigationServer3D.map_get_path(map, a.pos, _random_point(), true)
				a.i = 0
				if a.path.is_empty():
					continue
			var target: Vector3 = a.path[a.i]
			var dir: Vector3 = target - a.pos
			dir.y = 0.0
			if dir.length() < 0.2:
				a.i += 1
			else:
				a.pos += dir.normalized() * 1.6 * dt
			# A origem das peças do Blender é no chão; a das primitivas, no centro.
			var pecas := int(opts.pecas) == 1
			var xf := Transform3D(Basis(), a.pos + Vector3(0, 0.0 if pecas else 0.55, 0))
			_mm_body.set_instance_transform(k, xf)
			_mm_head.set_instance_transform(k, xf if pecas else xf.translated(Vector3(0, 0.73, 0)))
	else:
		for a in _avatars:
			if not a.has_target or a.sitting:
				a.go_to(_random_point(), Vector3.ZERO, true)


func _report() -> void:
	var f := _frames.duplicate()
	f.sort()
	var total := 0.0
	for x in f:
		total += x
	var avg_ms := total / f.size() / 1000.0
	var p95_ms: float = f[int(f.size() * 0.95)] / 1000.0
	var proc_total := 0.0
	for x in _proc_us:
		proc_total += x
	var result := {
		"renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"mode": opts.mode, "avatars": int(opts.avatars), "racks": int(opts.racks), "shadows": int(opts.shadows), "pecas": int(opts.pecas),
		"triangulos": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"frames": f.size(), "fps_avg": snappedf(1000.0 / avg_ms, 0.1), "frame_ms_avg": snappedf(avg_ms, 0.01),
		"frame_ms_p95": snappedf(p95_ms, 0.01), "script_avatares_ms": snappedf(proc_total / _proc_us.size() / 1000.0, 0.01),
		"draw_calls": _draw_calls,
		"physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
	}
	print("BENCH " + JSON.stringify(result))
	_world.queue_free()
