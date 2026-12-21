extends SceneTree
## ESTUDO DESCARTÁVEL do guia visual do 3D (ver docs/guia-visual.md): uma sala e
## um corredor de racks montados com primitivas, só para ver a paleta e as formas
## no renderer Compatibility. Nada aqui deve ser importado por sim/ ou ui/.
##
## Uso: xvfb-run -s "-screen 0 1600x900x24" godot -s prototipos/arte3d/estudo.gd -- --screenshot=/tmp/estudo.png

const FUNDO := Color("0b0a07")
const PISO := Color("4a4436")
const PISO_LINHA := Color("5a5342")
const PISO_DC := Color("2f2d28")
const PAREDE := Color("b8a98a")
const PAREDE_TOPO := Color("efe3c4")
const MADEIRA := Color("8a6a42")
const METAL := Color("3b3930")
const TELA := Color("ffb000")
const RACK := Color("1d1b16")
const PLANTA := Color("5f9a4a")
const VASO := Color("a5583c")
const CABELOS := [Color("2a2019"), Color("6b4526"), Color("c9a15a"), Color("8c8578")]
const PELES := [Color("f0cfae"), Color("c68e63"), Color("8a5a3c"), Color("5c3b28")]
const EQUIPES := {"pesquisa": Color("9f7dff"), "treino": Color("e87bb0"), "produto": Color("43bbc5"), "sem_equipe": Color("a0957d")}

var _root: Node3D
var _frames := 0
var _shot := "estudo.png"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_shot = arg.trim_prefix("--screenshot=")
	_root = Node3D.new()
	root.add_child(_root)
	root.msaa_3d = Viewport.MSAA_4X
	_ambiente()
	_escritorio()
	_datacenter()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	root.get_texture().get_image().save_png(_shot)
	return true


func _ambiente() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FUNDO
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfc6e0")  # sombra levemente fria contra a luz quente
	env.ambient_light_energy = 0.38
	we.environment = env
	_root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe9c4")
	sun.light_energy = 0.62
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.rotation_degrees = Vector3(-52, 25, 0)
	_root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 16.0
	_root.add_child(cam)
	cam.look_at_from_position(Vector3(10.4, 0, 4.6) + Vector3(20, 20, 20), Vector3(10.4, 0, 4.6))


func _caixa(tam: Vector3, pos: Vector3, cor: Color, luminoso: bool = false, pai: Node3D = null) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = tam
	return _peca(m, pos, cor, luminoso, pai)


func _peca(malha: Mesh, pos: Vector3, cor: Color, luminoso: bool = false, pai: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	if luminoso:
		# Sem sombreamento, a cor na tela é a do token; emissão somada estourava
		# o âmbar para amarelo.
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.position = pos
	(pai if pai != null else _root).add_child(mi)
	return mi


func _escritorio() -> void:
	_caixa(Vector3(12, 0.2, 10), Vector3(6, -0.1, 5), PISO)
	for i in range(1, 12):
		_caixa(Vector3(0.03, 0.01, 10), Vector3(i, 0.005, 5), PISO_LINHA)
	for i in range(1, 10):
		_caixa(Vector3(12, 0.01, 0.03), Vector3(6, 0.005, i), PISO_LINHA)
	_parede(Vector3(12.2, 1.4, 0.2), Vector3(6, 0.7, -0.1))
	_parede(Vector3(0.2, 1.4, 10.2), Vector3(-0.1, 0.7, 5))
	_parede(Vector3(0.2, 0.35, 10.2), Vector3(12.1, 0.175, 5))
	_parede(Vector3(12.2, 0.35, 0.2), Vector3(6, 0.175, 10.1))
	var ids := EQUIPES.keys()
	var k := 0
	for linha in 3:
		for col in 3:
			var pos := Vector3(2.4 + col * 3.0, 0, 2.2 + linha * 2.7)
			# Fileiras alternadas: numa se vê o rosto, na outra a tela.
			var lado := -1.0 if linha != 1 else 1.0
			_mesa(pos, lado)
			if k != 7:
				_pessoa(pos + Vector3(0, 0, 0.75 * lado), EQUIPES[ids[linha]], k, true)
			k += 1
	_pessoa(Vector3(10.9, 0, 6.2), EQUIPES.sem_equipe, 1, false)
	_aviso(Vector3(10.9, 2.0, 6.2), Color("ffe066"))
	_aviso(Vector3(5.4, 1.75, 5.65), Color("ff6a4d"))
	for p in [Vector3(0.6, 0, 0.6), Vector3(11.4, 0, 0.6), Vector3(0.6, 0, 9.3)]:
		_planta(p)
	# Quadro de métricas: a mesma linguagem da interface, na parede.
	_caixa(Vector3(3.0, 0.9, 0.06), Vector3(7.5, 0.8, 0.04), RACK)
	for i in 8:
		var h := 0.12 + 0.07 * i
		_caixa(Vector3(0.22, h, 0.03), Vector3(6.35 + i * 0.33, 0.42 + h / 2.0, 0.09), TELA, true)


func _parede(tam: Vector3, pos: Vector3) -> void:
	_caixa(tam, pos, PAREDE)
	_caixa(Vector3(tam.x, 0.05, tam.z), pos + Vector3(0, tam.y / 2.0 + 0.025, 0), PAREDE_TOPO)


func _mesa(pos: Vector3, lado: float) -> void:
	_caixa(Vector3(1.8, 0.08, 0.85), pos + Vector3(0, 0.72, 0), MADEIRA)
	for x in [-0.8, 0.8]:
		_caixa(Vector3(0.08, 0.7, 0.75), pos + Vector3(x, 0.35, 0), METAL)
	_caixa(Vector3(0.75, 0.46, 0.05), pos + Vector3(0, 1.08, -0.15 * lado), RACK)
	_caixa(Vector3(0.67, 0.38, 0.02), pos + Vector3(0, 1.08, -0.12 * lado), TELA, true)
	_caixa(Vector3(0.2, 0.1, 0.15), pos + Vector3(0, 0.81, -0.17 * lado), RACK)
	_caixa(Vector3(0.5, 0.03, 0.18), pos + Vector3(0, 0.775, 0.2 * lado), RACK)
	_caixa(Vector3(0.5, 0.08, 0.5), pos + Vector3(0, 0.45, 0.75 * lado), METAL)
	_caixa(Vector3(0.5, 0.5, 0.08), pos + Vector3(0, 0.75, 1.0 * lado), METAL)


func _pessoa(pos: Vector3, cor: Color, i: int, sentada: bool) -> void:
	var n := Node3D.new()
	n.position = pos + Vector3(0, 0.0 if not sentada else -0.1, 0)
	_root.add_child(n)
	if not sentada:
		_caixa(Vector3(0.36, 0.5, 0.24), Vector3(0, 0.25, 0), METAL, false, n)
	var tronco := CylinderMesh.new()
	tronco.top_radius = 0.19
	tronco.bottom_radius = 0.26
	tronco.height = 0.62
	tronco.radial_segments = 8
	_peca(tronco, Vector3(0, 0.82, 0), cor, false, n)
	var cabeca := SphereMesh.new()
	cabeca.radius = 0.2
	cabeca.height = 0.4
	cabeca.radial_segments = 10
	cabeca.rings = 5
	_peca(cabeca, Vector3(0, 1.32, 0), PELES[i % 4], false, n)
	var cabelo := SphereMesh.new()
	cabelo.radius = 0.22
	cabelo.height = 0.24
	cabelo.is_hemisphere = true
	cabelo.radial_segments = 10
	cabelo.rings = 3
	_peca(cabelo, Vector3(0, 1.35, 0), CABELOS[(i * 3 + 1) % 4], false, n)


func _aviso(pos: Vector3, cor: Color) -> void:
	var losango := SphereMesh.new()
	losango.radius = 0.17
	losango.height = 0.46
	losango.radial_segments = 4
	losango.rings = 1
	_peca(losango, pos, cor, true)


func _planta(pos: Vector3) -> void:
	_caixa(Vector3(0.42, 0.4, 0.42), pos + Vector3(0, 0.2, 0), VASO)
	for t in [[0.42, 0.65], [0.3, 1.0]]:
		var folha := CylinderMesh.new()
		folha.bottom_radius = t[0]
		folha.top_radius = 0.02
		folha.height = 0.6
		folha.radial_segments = 6
		_peca(folha, pos + Vector3(0, t[1], 0), PLANTA)


func _datacenter() -> void:
	_caixa(Vector3(8, 0.2, 10), Vector3(17.5, -0.1, 5), PISO_DC)
	_parede(Vector3(8.2, 1.4, 0.2), Vector3(17.5, 0.7, -0.1))
	for fileira in 3:
		var x := 15.0 + fileira * 2.5
		_caixa(Vector3(0.12, 0.02, 8.6), Vector3(x + 0.85, 0.01, 5), TELA, true)
		for r in 8:
			var z := 1.2 + r * 1.05
			_caixa(Vector3(0.9, 1.9, 0.95), Vector3(x, 0.95, z), RACK)
			_caixa(Vector3(0.92, 0.06, 0.97), Vector3(x, 1.93, z), METAL)
			for led in 6:
				var cor := TELA
				if fileira == 1 and r == 3:
					cor = Color("ff6a4d")
				elif (led + r) % 4 == 0:
					cor = Color("8be36b")
				_caixa(Vector3(0.02, 0.05, 0.6), Vector3(x + 0.46, 0.35 + led * 0.27, z), cor, true)
