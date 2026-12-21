class_name Campus
extends Node3D
## O mundo 3D do jogo: desenha a PlantaCampus, move as pessoas e diz em quem ou
## em que lugar o jogador clicou. Só lê a Simulation; as ações saem da interface.
##
## Tudo é MultiMesh por tipo de peça. Quem anda atualiza só a própria cópia.

## Clique: exatamente um dos dois vem preenchido.
signal clicou(pessoa: String, zona: Dictionary)

const PASSO := 1.6                 # metros por segundo, na velocidade 1x
const RITMO := [1.0, 1.7, 2.6]     # as pessoas apressam com o relógio, sem acompanhar os dias
const FOLGA := 4.0                 # segundos que alguém fica no quadro ou na planta
const ALTURA_AVISO := 2.0
const ALTURA_CABECA := 1.75
const RAIO_CLIQUE := 0.6
const FORA := Vector3(0, -50, 0)   # esconde uma cópia sem refazer o MultiMesh

var camera: CameraCampus
var planta := {}
var selecionada := ""
var apontada := ""                 # pessoa embaixo do cursor
var zona_apontada := {}

var _pecas: Node3D
var _gente_no: Node3D
var _gente := {}                   # id -> estado de movimento
var _malhas := {}                  # peça -> MultiMesh das pessoas
var _avisos: Array = []            # [{id, peca, indice}]
var _lugares := {}
var _assinatura := ""
var _sorteio := RandomNumberGenerator.new()  # só enfeite: não usa o RNG da partida
var _ate_passeio := 3.0


func _ready() -> void:
	_ambiente()
	_pecas = Node3D.new()
	add_child(_pecas)
	_gente_no = Node3D.new()
	add_child(_gente_no)
	camera = CameraCampus.new()
	add_child(camera)
	camera.girou.connect(atualizar)


func _ambiente() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("93ad72")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6ea")
	env.ambient_light_energy = 0.34
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.light_color = Color("fff1d6")
	sol.light_energy = 0.5
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 180.0
	sol.rotation_degrees = Vector3(-52, 25, 0)
	add_child(sol)


# --- Estado -----------------------------------------------------------------------

## Partida nova ou carregada: todo mundo já aparece no lugar.
func reiniciar() -> void:
	_lugares.clear()
	_gente.clear()
	_assinatura = ""
	selecionada = ""
	apontada = ""
	atualizar()


## Refaz o que mudou no estado. Barato quando nada mudou.
func atualizar() -> void:
	if not GameState.has_game():
		return
	var primeira := _gente.is_empty()
	planta = PlantaCampus.montar(GameState.sim, camera.giro, _lugares)
	camera.limites = planta.limites
	var assinatura := str(hash(planta.pecas))
	if assinatura != _assinatura:
		_assinatura = assinatura
		_limpar(_pecas)
		for nome in planta.pecas:
			_pecas.add_child(Pecas.varias(nome, planta.pecas[nome].onde, planta.pecas[nome].dados))
	_atualizar_gente(primeira)


func _limpar(no: Node) -> void:
	for c in no.get_children():
		no.remove_child(c)
		c.queue_free()


func _atualizar_gente(primeira: bool) -> void:
	for id in _gente.keys():
		if not planta.pessoas.has(id):
			_gente.erase(id)
	var fila := 0.0  # quem chega junto entra um atrás do outro
	for id in planta.pessoas:
		var novo: Dictionary = planta.pessoas[id]
		var g: Dictionary = _gente.get(id, {})
		if g.is_empty():
			# Candidato aparece na recepção; contratado sem passar por lá entra pela porta.
			var no_lugar: bool = primeira or novo.candidato
			g = {"pos": novo.lugar if no_lugar else planta.porta + Vector3(0, 0, fila), "giro": novo.giro, "rota": [], "volta": 0.0}
			_gente[id] = g
			if not no_lugar:
				fila += 0.9
				g.rota = _rota(g.pos, g.pos.z, novo.lugar, novo.passagem)
		elif g.info.posto == novo.posto:
			# O prédio cresceu ou a fila andou: a pessoa vai junto, sem caminhada.
			if g.info.lugar != novo.lugar:
				g.merge({"pos": novo.lugar, "giro": novo.giro, "rota": [], "volta": 0.0}, true)
		else:
			g.rota = _rota(g.pos, g.info.passagem if g.rota.is_empty() else g.pos.z, novo.lugar, novo.passagem)
			g.volta = 0.0
		g.info = novo
	_montar_gente()


## Caminho em ângulo reto: sai para a passagem, vai ao corredor e chega pela
## passagem do destino. As fileiras são regulares, então não precisa de malha de
## navegação.
func _rota(de: Vector3, passagem_de: float, ate: Vector3, passagem_ate: float) -> Array:
	var y := ate.y
	var r := [Vector3(de.x, y, passagem_de)]
	if not is_equal_approx(passagem_de, passagem_ate):
		r.append(Vector3(planta.corredor, y, passagem_de))
		r.append(Vector3(planta.corredor, y, passagem_ate))
	r.append(Vector3(ate.x, y, passagem_ate))
	r.append(ate)
	return r


# --- Pessoas ----------------------------------------------------------------------

func _montar_gente() -> void:
	_limpar(_gente_no)
	_malhas.clear()
	_avisos.clear()
	var dados := {}
	for id in _gente:
		var g: Dictionary = _gente[id]
		var h := hash(id)
		g.cabelo = Pecas.CABELOS[h % 3]
		var cor := Pecas.variacao(Pecas.EQUIPES[g.info.equipe], h / 3 % 4, h / 12 % 4)
		g.indices = {}
		for peca in ["avatar_em_pe", "avatar_sentado", g.cabelo]:
			g.indices[peca] = _reservar(dados, peca, cor)
		if g.info.aviso != "":
			_avisos.append({"id": id, "peca": g.info.aviso, "indice": _reservar(dados, g.info.aviso, cor)})
	for peca in dados:
		var no := Pecas.varias(peca, dados[peca].map(func(_c): return Transform3D(Basis(), FORA)), dados[peca])
		_gente_no.add_child(no)
		_malhas[peca] = no.multimesh
	for id in _gente:
		_posicionar(_gente[id])


func _reservar(dados: Dictionary, peca: String, cor: Color) -> int:
	if not dados.has(peca):
		dados[peca] = []
	dados[peca].append(cor)
	return dados[peca].size() - 1


func _posicionar(g: Dictionary) -> void:
	var sentado: bool = g.info.sentado and g.rota.is_empty() and g.volta <= 0.0
	var pulo := absf(sin(g.pos.x * 5.0 + g.pos.z * 5.0)) * 0.05 if not g.rota.is_empty() else 0.0
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(g.giro)), g.pos + Vector3(0, pulo, 0))
	var longe := Transform3D(Basis(), FORA)
	_malhas["avatar_em_pe"].set_instance_transform(g.indices["avatar_em_pe"], longe if sentado else t)
	_malhas["avatar_sentado"].set_instance_transform(g.indices["avatar_sentado"], t if sentado else longe)
	_malhas[g.cabelo].set_instance_transform(g.indices[g.cabelo], t.translated(Vector3(0, 0.03 if sentado else 0.0, 0)))


func _process(delta: float) -> void:
	if planta.is_empty():
		return
	# Com o relógio parado, quem já saiu do lugar termina o caminho: contratar na
	# pausa precisa mostrar a pessoa indo para a mesa.
	var parado := GameClock.is_paused()
	var tempo: float = delta * (1.0 if parado else RITMO[clampi(GameState.sim.clock.speed_index, 0, RITMO.size() - 1)])
	for id in _gente:
		_mover(_gente[id], tempo)
	if not parado:
		_ate_passeio -= tempo
		if _ate_passeio <= 0.0:
			_ate_passeio = _sorteio.randf_range(1.5, 5.0)
			_passear()
	# Aviso com tamanho constante na tela, em qualquer zoom.
	var escala := camera.camera.size / 17.0
	for a in _avisos:
		var pos: Vector3 = _gente[a.id].pos + Vector3(0, ALTURA_AVISO + 0.25 * (escala - 1.0), 0)
		_malhas[a.peca].set_instance_transform(a.indice, Transform3D(Basis.from_scale(Vector3.ONE * escala), pos))
	_apontar()


func _mover(g: Dictionary, tempo: float) -> void:
	if g.rota.is_empty():
		if g.volta > 0.0:
			g.volta -= tempo
			if g.volta <= 0.0:
				g.rota = _rota(g.pos, g.pos.z, g.info.lugar, g.info.passagem)
		return
	var falta := PASSO * tempo
	while falta > 0.0 and not g.rota.is_empty():
		var d: Vector3 = g.rota[0] - g.pos
		if d.length() <= falta:
			falta -= d.length()
			g.pos = g.rota.pop_front()
		else:
			g.pos += d.normalized() * falta
			g.giro = rad_to_deg(atan2(d.x, d.z))
			falta = 0.0
	if g.rota.is_empty() and g.pos.is_equal_approx(g.info.lugar):
		g.giro = g.info.giro
	_posicionar(g)


## De vez em quando alguém levanta, vai ao quadro ou à planta e volta.
func _passear() -> void:
	var sentados := _gente.values().filter(func(g): return g.info.sentado and g.rota.is_empty() and g.volta <= 0.0)
	var fora: int = _gente.values().filter(func(g): return g.info.sentado).size() - sentados.size()
	if sentados.size() < 2 or fora > sentados.size() / 8:
		return
	var g: Dictionary = sentados[_sorteio.randi() % sentados.size()]
	var destino: Vector3 = planta.descanso[_sorteio.randi() % planta.descanso.size()]
	g.rota = _rota(g.pos, g.info.passagem, destino, destino.z)
	g.volta = FOLGA


# --- Mouse ------------------------------------------------------------------------

func pessoa_em(tela: Vector2) -> String:
	var melhor := ""
	var menor := maxf(16.0, RAIO_CLIQUE * camera.pixels_por_metro())
	for id in _gente:
		var d := camera.na_tela(_gente[id].pos + Vector3(0, 0.8, 0)).distance_to(tela)
		if d < menor:
			menor = d
			melhor = id
	return melhor


func zona_em(tela: Vector2) -> Dictionary:
	var p := camera.ponto_no_chao(tela)
	for z in planta.zonas:
		if z.area.has_point(Vector2(p.x, p.z)):
			return z
	return {}


func _apontar() -> void:
	apontada = ""
	zona_apontada = {}
	if get_viewport().gui_get_hovered_control() == null:
		var mouse := get_viewport().get_mouse_position()
		apontada = pessoa_em(mouse)
		if apontada == "":
			zona_apontada = zona_em(mouse)


func clicar(tela: Vector2) -> void:
	var id := pessoa_em(tela)
	if id != "":
		clicou.emit(id, {})
		return
	var z := zona_em(tela)
	if not z.is_empty():
		clicou.emit("", z)


## Onde fica, na tela, o topo da cabeça de alguém. INF se a pessoa saiu.
func cabeca_na_tela(id: String) -> Vector2:
	return camera.na_tela(_gente[id].pos + Vector3(0, ALTURA_CABECA, 0)) if _gente.has(id) else Vector2.INF


func enquadrar(livre: Rect2) -> void:
	if not planta.is_empty():
		camera.enquadrar(planta.limites, livre)
