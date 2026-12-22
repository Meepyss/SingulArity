class_name Campus
extends Node3D
## O mundo 3D do jogo: desenha a PlantaCampus, move as pessoas e diz em quem ou
## em que lugar o jogador clicou. Só lê a Simulation; as ações saem da interface.
##
## Tudo é MultiMesh por tipo de peça. Quem anda atualiza só a própria cópia.

## Clique: exatamente um dos dois vem preenchido.
signal clicou(pessoa: String, zona: Dictionary)
signal clicou_movel(id: String)

const PASSO := 1.6                 # metros por segundo, na velocidade 1x
const RITMO := [1.0, 1.7, 2.6]     # as pessoas apressam com o relógio, sem acompanhar os dias
const FOLGA := 4.0                 # segundos que alguém fica no quadro ou na planta
const ALTURA_AVISO := 2.0
const ALTURA_CABECA := 1.75
const RAIO_CLIQUE := 0.6
const SURGIR := 0.35              # segundos do salto de um móvel recém-colocado
const LETREIRO_LARGURA := 2.9     # metros que o nome pode ocupar
const FORA := Vector3(0, -50, 0)   # esconde uma cópia sem refazer o MultiMesh

var camera: CameraCampus
var planta := {}
var selecionada := ""
var apontada := ""                 # pessoa embaixo do cursor
var zona_apontada := {}
var cursor := Vector2.ZERO         # último ponto da tela em que o mouse esteve sobre o mundo

var _pecas: Node3D
var _gente_no: Node3D
var _gente := {}                   # id -> estado de movimento
var _malhas := {}                  # peça -> MultiMesh das pessoas
var _avisos: Array = []            # [{id, peca, indice}]
var _malhas_pecas := {}            # peça -> MultiMesh do que é fixo
var _surgindo := {}                # id do móvel -> segundos que faltam
var _letreiro: Label3D
var _previa := {}                  # {item_id, rot, movendo, x, z, erro}
var _previa_no: Node3D
var _assinatura := ""
var _sorteio := RandomNumberGenerator.new()  # só enfeite: não usa o RNG da partida
var _ate_passeio := 3.0


func _ready() -> void:
	_ambiente()
	_pecas = Node3D.new()
	add_child(_pecas)
	_gente_no = Node3D.new()
	add_child(_gente_no)
	_previa_no = Node3D.new()
	add_child(_previa_no)
	_letreiro = Label3D.new()
	_letreiro.font = UIKit.heading_font
	_letreiro.font_size = 96
	_letreiro.outline_size = 0
	_letreiro.double_sided = false
	_letreiro.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_letreiro)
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
	soltar()
	_surgindo.clear()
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
	var antes := {}
	for m in planta.get("moveis", []):
		antes[m.id] = m.area
	planta = PlantaCampus.montar(GameState.sim, camera.giro)
	camera.limites = planta.limites
	var assinatura := str(hash(planta.pecas))
	if assinatura != _assinatura:
		_assinatura = assinatura
		_limpar(_pecas)
		_malhas_pecas.clear()
		for nome in planta.pecas:
			var no := Pecas.varias(nome, planta.pecas[nome].onde, planta.pecas[nome].dados)
			_pecas.add_child(no)
			_malhas_pecas[nome] = no.multimesh
	if not primeira:
		for m in planta.moveis:
			if antes.get(m.id) != m.area:
				_surgindo[m.id] = SURGIR
	_pintar()
	_atualizar_gente(primeira)
	_esconder_movido()


## Cores e nome do lab. O texto do letreiro encolhe para caber na placa.
func _pintar() -> void:
	var sim := GameState.sim
	var marca := Color(str(CampusSystem.style_of(sim, "color").hex))
	Pecas.pintar(marca, Color(str(CampusSystem.style_of(sim, "wall").hex)))
	_letreiro.text = planta.letreiro.texto
	_letreiro.position = planta.letreiro.onde
	_letreiro.modulate = Color("20160a") if marca.get_luminance() > 0.45 else Color("fffdf7")
	var pixels := UIKit.heading_font.get_string_size(_letreiro.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _letreiro.font_size).x
	_letreiro.pixel_size = minf(0.006, LETREIRO_LARGURA / maxf(pixels, 1.0))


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
				g.rota = _rota(g.pos, novo.lugar)
		elif g.info.posto == novo.posto:
			# O prédio cresceu ou a fila andou: a pessoa vai junto, sem caminhada.
			if g.info.lugar != novo.lugar:
				g.merge({"pos": novo.lugar, "giro": novo.giro, "rota": [], "volta": 0.0}, true)
		else:
			g.rota = _rota(g.pos, novo.lugar)
			g.volta = 0.0
		g.info = novo
	_montar_gente()


## Caminho pelo grid, desviando dos móveis. Se o jogador fechou a passagem, a
## pessoa vai até onde dá e segue reto: ninguém fica preso.
func _rota(de: Vector3, ate: Vector3) -> Array:
	var grade: AStarGrid2D = planta.grade
	var r := []
	for c in grade.get_id_path(_celula(de), _celula(ate), true):
		r.append(Vector3(c.x + 0.5, ate.y, c.y + 0.5))
	if not r.is_empty() and grade.region.has_point(Vector2i(floori(de.x), floori(de.z))):
		r.pop_front()
	if not r.is_empty():
		r.pop_back()
	r.append(ate)
	return r


func _celula(p: Vector3) -> Vector2i:
	var fim: Vector2i = planta.grade.region.size - Vector2i.ONE
	return Vector2i(floori(p.x), floori(p.z)).clamp(Vector2i.ZERO, fim)


# --- Pessoas ----------------------------------------------------------------------

func _montar_gente() -> void:
	_limpar(_gente_no)
	_malhas.clear()
	_avisos.clear()
	var dados := {}
	for id in _gente:
		var g: Dictionary = _gente[id]
		var h := hash(id)
		# Camadas sobre o avatar: só o cabelo, ou o visual que o jogador montou.
		g.camadas = [Pecas.CABELOS[h % 3]]
		var cor := Pecas.variacao(Pecas.EQUIPES[g.info.equipe], h / 3 % 4, h / 12 % 4)
		if id == PlantaCampus.FUNDADOR:
			var look: Dictionary = GameState.sim.state.founder.look
			g.camadas = Pecas.do_fundador(look)
			cor = Pecas.cor_fundador(look)
		g.indices = {}
		for peca in ["avatar_em_pe", "avatar_sentado"] + g.camadas:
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
	for peca in g.camadas:
		_malhas[peca].set_instance_transform(g.indices[peca], t.translated(Vector3(0, 0.03 if sentado else 0.0, 0)))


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
	# Aviso com tamanho constante na tela e de frente para a câmera.
	var frente := Basis(Vector3.UP, camera.camera.global_rotation.y)
	var escala := camera.camera.size / 17.0
	for a in _avisos:
		var pos: Vector3 = _gente[a.id].pos + Vector3(0, ALTURA_AVISO + 0.25 * (escala - 1.0), 0)
		_malhas[a.peca].set_instance_transform(a.indice, Transform3D(frente.scaled(Vector3.ONE * escala), pos))
	_animar_moveis(delta)
	_atualizar_previa()
	_apontar()


func _mover(g: Dictionary, tempo: float) -> void:
	if g.rota.is_empty():
		if g.volta > 0.0:
			g.volta -= tempo
			if g.volta <= 0.0:
				g.rota = _rota(g.pos, g.info.lugar)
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


## De vez em quando alguém levanta, vai até um móvel (café, sofá, quadro) e volta.
func _passear() -> void:
	var sentados := _gente.values().filter(func(g): return g.info.sentado and g.rota.is_empty() and g.volta <= 0.0)
	var fora: int = _gente.values().filter(func(g): return g.info.sentado).size() - sentados.size()
	if planta.descanso.is_empty() or sentados.size() < 2 or fora > sentados.size() / 8:
		return
	var g: Dictionary = sentados[_sorteio.randi() % sentados.size()]
	var destino: Vector3 = planta.descanso[_sorteio.randi() % planta.descanso.size()]
	g.rota = _rota(g.pos, destino)
	g.volta = FOLGA


# --- Construção -------------------------------------------------------------------

## Móvel recém-colocado cresce com um pequeno salto.
func _animar_moveis(delta: float) -> void:
	for id in _surgindo.keys():
		_surgindo[id] = maxf(0.0, _surgindo[id] - delta)
		var t: float = 1.0 - _surgindo[id] / SURGIR
		var m := _movel(id)
		if m.is_empty() or t >= 1.0:
			_surgindo.erase(id)
		if not m.is_empty() and _previa.get("movendo", "") != id:
			var escala := 1.0 if t >= 1.0 else 0.4 + 0.6 * t + 0.35 * sin(t * PI)
			_escalar(m, escala)


func _escalar(m: Dictionary, escala: float) -> void:
	var c: Vector2 = m.area.get_center()
	var em_volta := Transform3D(Basis.from_scale(Vector3.ONE * escala), Vector3(c.x, 0, c.y) * (1.0 - escala))
	for par in m.pecas:
		_malhas_pecas[par[0]].set_instance_transform(par[1], em_volta * planta.pecas[par[0]].onde[par[1]])


func _movel(id: String) -> Dictionary:
	for m in planta.moveis:
		if m.id == id:
			return m
	return {}


func construindo() -> bool:
	return not _previa.is_empty()


func item_na_mao() -> String:
	return _previa.get("item_id", "")


## Põe um item na mão. `movendo` é o id do móvel que está mudando de lugar.
func segurar(item_id: String, rot: int = 0, movendo: String = "") -> void:
	soltar()
	_previa = {"item_id": item_id, "rot": rot, "movendo": movendo, "x": 0, "z": 0, "erro": "", "desenho": ""}
	_esconder_movido()


func soltar() -> void:
	var id: String = _previa.get("movendo", "")
	_previa = {}
	_limpar(_previa_no)
	if id != "" and not _movel(id).is_empty():
		_escalar(_movel(id), 1.0)


func girar_previa() -> void:
	if construindo():
		_previa.rot = (int(_previa.rot) + 1) % 4


## Onde a prévia está e por que não serve ("" = serve). Lido no clique.
func previa() -> Dictionary:
	_atualizar_previa()
	return _previa


func _esconder_movido() -> void:
	var m := _movel(_previa.get("movendo", ""))
	if not m.is_empty():
		for par in m.pecas:
			_malhas_pecas[par[0]].set_instance_transform(par[1], Transform3D(Basis(), FORA))


## O móvel segue o cursor, preso ao grid, com as células em verde ou vermelho.
func _atualizar_previa() -> void:
	if _previa.is_empty():
		return
	var sim := GameState.sim
	var def := sim.data.get_item("campus_item", _previa.item_id)
	var chao := camera.ponto_no_chao(cursor)
	var tamanho := CampusSystem.footprint(def, 0, 0, _previa.rot).size
	_previa.x = roundi(chao.x - tamanho.x / 2.0)
	_previa.z = roundi(chao.z - tamanho.y / 2.0)
	_previa.erro = CampusSystem.placement_error(sim, _previa.item_id, _previa.x, _previa.z, _previa.rot, _previa.movendo)
	if _previa.erro == "" and _previa.movendo == "":
		_previa.erro = CampusSystem.block_reason(sim, _previa.item_id)
	var desenho := "%d %d %d %s" % [_previa.x, _previa.z, _previa.rot, _previa.erro]
	if desenho == _previa.desenho:
		return
	_previa.desenho = desenho
	_limpar(_previa_no)
	for peca in PlantaCampus.pecas_do_movel(sim, def, _previa.x, _previa.z, _previa.rot, true):
		_previa_no.add_child(Pecas.varias(peca[0], [peca[1]], [peca[2]]))
	var celulas := []
	for x in tamanho.x:
		for z in tamanho.y:
			celulas.append(Transform3D(Basis(), Vector3(_previa.x + x + 0.5, 0.0, _previa.z + z + 0.5)))
	_previa_no.add_child(Pecas.varias("celula_ok" if _previa.erro == "" else "celula_ruim", celulas))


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


## Móvel embaixo do cursor. Tapete só se não houver outro por cima.
func movel_em(tela: Vector2) -> String:
	var p := camera.ponto_no_chao(tela)
	var achado := ""
	for m in planta.moveis:
		if m.area.has_point(Vector2(p.x, p.z)) and (achado == "" or not m.tapete):
			achado = m.id
	return achado


func _apontar() -> void:
	apontada = ""
	zona_apontada = {}
	if not construindo() and get_viewport().gui_get_hovered_control() == null:
		var mouse := get_viewport().get_mouse_position()
		apontada = pessoa_em(mouse)
		if apontada == "":
			zona_apontada = zona_em(mouse)


func clicar(tela: Vector2) -> void:
	var id := pessoa_em(tela)
	if id != "":
		clicou.emit(id, {})
		return
	var movel := movel_em(tela)
	if movel != "":
		clicou_movel.emit(movel)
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
