extends SceneTree
## ESTUDO DESCARTÁVEL do guia visual (ver docs/guia-visual.md): o campus montado
## com as peças do Blender, para ver cor, luz e proporção no Compatibility.
##   --lotado    andar com 200 pessoas, para testar a leitura de longe
##   --vitrine   uma peça de cada, de perto
##
## Uso: xvfb-run -s "-screen 0 1600x900x24" godot -s prototipos/arte3d/campus.gd -- --screenshot=/tmp/campus.png

const GRAMADO := Color("93ad72")
const CAMINHO := Color("d9cfb8")

var _root := Node3D.new()
var _frames := 0
var _shot := "campus.png"
var _modo := ""
var _onde := {}   # peça -> [Transform3D]
var _dados := {}  # peça -> [Color]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_shot = arg.trim_prefix("--screenshot=")
		elif arg in ["--lotado", "--vitrine"]:
			_modo = arg.trim_prefix("--")
	root.add_child(_root)
	root.msaa_3d = Viewport.MSAA_4X
	match _modo:
		"lotado":
			_andar_lotado()
			_ambiente(Vector3(18, 0, 13), 36.0)
		"vitrine":
			_vitrine()
			_ambiente(Vector3(4.0, 0.6, 2.0), 7.6)
		_:
			_escritorio()
			_datacenter()
			_entorno()
			_ambiente(Vector3(10.0, 0, 4.2), 17.0)
	var triangulos := 0
	for nome in _onde:
		_root.add_child(Pecas.varias(nome, _onde[nome], _dados[nome]))
		var indices: PackedInt32Array = Pecas.malha(nome).surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		triangulos += indices.size() / 3 * _onde[nome].size()
	print("CAMPUS %d tipos de peça, %d triângulos" % [_onde.size(), triangulos])


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	print("CAMPUS %d chamadas de desenho" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	root.get_texture().get_image().save_png(_shot)
	return true


func _ambiente(alvo: Vector3, altura: float) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = CAMINHO
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6ea")
	env.ambient_light_energy = 0.34
	we.environment = env
	_root.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.light_color = Color("fff1d6")
	sol.light_energy = 0.5
	sol.shadow_enabled = true
	# Sombra em cascata (padrão). O mapa único foi testado: deixou faixas nas
	# paredes, borrou a sombra e não economizou chamadas de desenho.
	sol.directional_shadow_max_distance = 80.0
	sol.rotation_degrees = Vector3(-52, 25, 0)
	_root.add_child(sol)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = altura
	_root.add_child(cam)
	cam.look_at_from_position(alvo + Vector3(24, 24, 24), alvo)


func _por(nome: String, pos: Vector3, giro: float = 0.0, dados: Color = Pecas.variacao()) -> void:
	if not _onde.has(nome):
		_onde[nome] = []
		_dados[nome] = []
	_onde[nome].append(Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), pos))
	_dados[nome].append(dados)


func _pessoa(pos: Vector3, giro: float, equipe: int, k: int, sentada: bool) -> void:
	var d := Pecas.variacao(equipe, (k * 7 + k / 4) % 4, (k * 5 + k / 3) % 4)
	_por("avatar_sentado" if sentada else "avatar_em_pe", pos, giro, d)
	for peca in Pecas.da_equipe("pessoa_%d" % k):
		_por(peca, pos + Vector3(0, 0.03 if sentada else 0.0, 0), giro, d)


## Mesa com cadeira; giro 0 deixa a pessoa em +Z, olhando para -Z.
func _posto(pos: Vector3, giro: float, equipe: int, k: int, ocupado: bool = true) -> void:
	var luz := Pecas.Luz.LIGADA if ocupado else Pecas.Luz.APAGADA
	_por("mesa", pos, giro, Pecas.variacao(3, 0, 0, luz))
	var assento := pos + Vector3(0, 0, 0.72).rotated(Vector3.UP, deg_to_rad(giro))
	_por("cadeira", assento, giro + 180.0)
	if ocupado:
		_pessoa(assento, giro + 180.0, equipe, k, true)


func _chao(tam: Vector2, centro: Vector3, cor: Color) -> void:
	var m := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = tam
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	p.material = mat
	m.mesh = p
	m.position = centro
	_root.add_child(m)


## Sala retangular: paredes altas no fundo e, se `frente`, baixas na frente.
func _sala(x0: int, z0: int, larg: int, prof: int, piso: String, janelas: Array = [], frente: bool = true) -> void:
	for x in larg:
		for z in prof:
			_por(piso, Vector3(x0 + x + 0.5, 0.01, z0 + z + 0.5))
	for x in larg:
		_por("parede_janela" if ["x", x] in janelas else "parede", Vector3(x0 + x + 0.5, 0, z0 - 0.1))
		if frente:
			_por("parede_baixa", Vector3(x0 + x + 0.5, 0, z0 + prof + 0.1))
	for z in prof:
		_por("parede_janela" if ["z", z] in janelas else "parede", Vector3(x0 - 0.1, 0, z0 + z + 0.5), 90)
		if frente:
			_por("parede_baixa", Vector3(x0 + larg + 0.1, 0, z0 + z + 0.5), 90)
	_por("coluna", Vector3(x0 - 0.1, 0, z0 - 0.1))
	_por("coluna", Vector3(x0 + larg + 0.1, 0, z0 - 0.1))
	_por("coluna", Vector3(x0 - 0.1, 0, z0 + prof + 0.1))
	if frente:
		_por("coluna_baixa", Vector3(x0 + larg + 0.1, 0, z0 + prof + 0.1))


func _escritorio() -> void:
	_sala(0, 0, 12, 10, "piso_escritorio", [["x", 1], ["x", 2], ["x", 4], ["x", 5],
		["z", 1], ["z", 2], ["z", 4], ["z", 5], ["z", 7], ["z", 8]])
	var k := 0
	for linha in 3:
		for col in 3:
			var pos := Vector3(2.4 + col * 3.0, 0.01, 2.2 + linha * 2.7)
			_posto(pos, 0.0 if linha == 1 else 180.0, linha, k, k != 7)
			k += 1
	_pessoa(Vector3(10.9, 0.01, 6.2), 40, 3, 10, false)
	_por("aviso_atencao", Vector3(10.9, 2.0, 6.2))
	_por("aviso_grave", Vector3(5.4, 2.0, 5.62))
	for p in [Vector3(0.6, 0, 0.6), Vector3(11.4, 0, 0.6), Vector3(0.6, 0, 9.3)]:
		_por("planta", p, p.z * 40)
	_por("quadro", Vector3(8.6, 0, 0.0))


func _datacenter() -> void:
	_sala(14, 0, 8, 9, "piso_datacenter", [], false)
	for fila in 3:
		for i in 7:
			var luz := Pecas.Luz.FALHA if fila == 1 and i == 4 else Pecas.Luz.LIGADA
			_por("rack", Vector3(14.9 + i * 1.0, 0.01, 1.4 + fila * 2.8), 0, Pecas.variacao(3, 0, 0, luz))


func _entorno() -> void:
	_chao(Vector2(120, 120), Vector3(10, -0.04, 4), GRAMADO)
	_chao(Vector2(120, 2.4), Vector3(10, -0.02, 12.6), CAMINHO)
	_chao(Vector2(1.7, 120), Vector3(13.0, -0.02, 4), CAMINHO)
	var i := 0
	for p in [Vector3(-2.6, 0, 1.5), Vector3(-2.6, 0, 6.5), Vector3(2.5, 0, -2.6), Vector3(8.5, 0, -2.6),
			Vector3(16, 0, -2.6), Vector3(21, 0, -2.6), Vector3(4, 0, 15.4), Vector3(10, 0, 15.4),
			Vector3(17, 0, 15.4), Vector3(-2.6, 0, 15.4), Vector3(24.4, 0, 3), Vector3(24.4, 0, 8)]:
		_por("arvore", p, i * 67.0)
		i += 1


## 200 pessoas em 20 ilhas de 10, uma equipe por bloco, com 1 em cada 12 em
## estado fora do normal.
func _andar_lotado() -> void:
	_chao(Vector2(120, 120), Vector3(17, -0.04, 13), GRAMADO)
	_sala(0, 0, 36, 27, "piso_escritorio")
	var equipes := [0, 0, 1, 1, 2]
	var k := 0
	for bloco in 5:
		for ilha in 4:
			for lugar in 10:
				var frente := lugar >= 5
				var pos := Vector3(1.1 + ilha * 8.8 + (lugar % 5) * 1.8, 0.01, 2.4 + bloco * 5.2 + (0.45 if frente else -0.45))
				_posto(pos, 0.0 if frente else 180.0, equipes[bloco], k)
				if k % 12 == 5:
					var aviso := "aviso_grave" if k % 24 == 5 else "aviso_atencao"
					_por(aviso, pos + Vector3(0, 2.25, 0.72 if frente else -0.72))
					# Tamanho constante na tela: dobra porque a câmera vê o dobro.
					_onde[aviso][-1] = _onde[aviso][-1].scaled_local(Vector3.ONE * 2.0)
				k += 1


func _vitrine() -> void:
	_chao(Vector2(120, 120), Vector3(0, -0.04, 0), CAMINHO)
	_posto(Vector3(1.2, 0, 1.2), 0, 0, 1)
	_por("mesa", Vector3(3.6, 0, 1.2), 0, Pecas.variacao(3, 0, 0, Pecas.Luz.APAGADA))
	_por("cadeira", Vector3(3.6, 0, 2.2), 205)
	for i in 3:
		_por("rack", Vector3(5.6 + i, 0, 0.4), 0, Pecas.variacao(3, 0, 0, [Pecas.Luz.LIGADA, Pecas.Luz.FALHA, Pecas.Luz.APAGADA][i]))
	for i in 4:
		var d := Pecas.variacao(i, i, i)
		var p := Vector3(2.6 + i * 1.0, 0, 4.0 - i * 0.2)
		_por("avatar_em_pe", p, 45, d)
		for peca in [Pecas.ROSTOS[i], Pecas.CABELOS[i]]:
			_por(peca, p, 45, d)
	_por("aviso_grave", Vector3(2.6, 1.95, 4.0))
	_por("aviso_atencao", Vector3(5.6, 1.95, 3.4))
	_por("planta", Vector3(6.9, 0, 2.6))
	_por("arvore", Vector3(-0.9, 0, -0.3))
	_por("estacao_agentes", Vector3(9.0, 0, 1.2), 0, Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA))
	_por("mesa_supervisao", Vector3(9.0, 0, 3.6), 0, Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA))
