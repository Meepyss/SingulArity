class_name Campus
extends Node3D
## O mundo 3D do jogo: desenha a PlantaCampus, move as pessoas e diz em quem ou
## em que lugar o jogador clicou. Só lê a Simulation; as ações saem da interface.
##
## Tudo é MultiMesh por tipo de peça. Quem anda atualiza só a própria cópia.

## Clique: exatamente um dos dois vem preenchido.
signal clicou(pessoa: String, zona: Dictionary)
signal clicou_movel(id: String)
signal clicou_sala(id: String)
signal clicou_vazio                # só no modo construção

const PASSO := 2.0                 # metros por segundo, na velocidade 1x
const RITMO := [1.0, 2.0, 2.6]     # as pessoas apressam com o relógio, sem acompanhar os dias
const PRESSA := 0.5                # caminho que comeria mais que isto da atividade vira salto
const PASSADA := 1.25              # metros por ciclo de duas pernas
const LUZ_SUAVE := 1.5             # quão depressa as lâmpadas acendem e apagam
const CONVERSA := 0.35             # parte das pausas que é na mesa de um colega
const ALTURA_AVISO := 2.0
const ALTURA_CABECA := 1.75
const RAIO_CLIQUE := 0.6
const SURGIR := 0.35              # segundos do salto de um móvel recém-colocado
const LETREIRO_LARGURA := 2.9     # metros que o nome pode ocupar
const PROPS := ["caneca", "refeicao"]  # o que a pessoa segura ou come
const ALTURA_MAO := 0.32          # metros que o móvel na mão flutua acima do chão
const DESLIZE := 16.0             # quão depressa ele alcança o lugar sob o cursor
const RECUSA := 0.35              # segundos da sacudida de quem não cabe
const COR_APONTADO := Color("fffdf7")
const COR_ESCOLHIDO := Color("ffb000")
const COR_CABE := Color("8be36b")
const COR_NAO_CABE := Color("ff6a4d")
const FORA := Vector3(0, -50, 0)   # esconde um aviso ou móvel sem refazer o MultiMesh

var camera: CameraCampus
var planta := {}
var lugar := SiteSystem.HOME        # o campus ou um terreno fora dele (ver SiteSystem)
var selecionada := ""
var apontada := ""                 # pessoa embaixo do cursor
var zona_apontada := {}
var obra := false                  # modo construção: o clique é dos móveis, não das pessoas
var movel_apontado := ""           # só no modo construção
var movel_escolhido := ""          # o que está com a ficha aberta
var sala_apontada := ""
var clicavel := true               # a interface desliga enquanto há uma aba aberta
var cursor := Vector2.ZERO         # último ponto da tela em que o mouse esteve sobre o mundo

var _pecas: Node3D
var _gente_no: Node3D
var _gente := {}                   # id -> estado de movimento
var _malhas := {}                  # peça -> MultiMesh das pessoas
var _donos := {}                   # peça -> quem ocupa cada cópia à vista, em ordem
var _avisos: Array = []            # [{id, peca, indice}]
var _malhas_pecas := {}            # peça -> MultiMesh do que é fixo
var _surgindo := {}                # id do móvel -> segundos que faltam
var _pousando := {}                # os que já existiam e só trocaram de lugar
var _letreiro: Label3D
var _previa := {}                  # {item_id, rot, movendo, dc, x, z, erro}; `dc` só em peça de datacenter
var _previa_no: Node3D
var _mao: Node3D                   # o móvel na mão, que flutua e desliza até a prévia
var _mao_onde := Vector3.ZERO
var _mao_altura := 0.0
var _recusa := 0.0                 # segundos que faltam da sacudida
var _realces := {}                 # "apontado", "escolhido" e "mao" -> Realce
var _realcado := {}                # chave -> o que o realce está vestindo
var _sala_no: Node3D
var _calor := false                 # camada de calor à vista
var _calor_no: Node3D
var _ruido := false                 # salas e ruído à vista
var _ruido_no: Node3D
var _assinatura := ""
var _ceu: Ceu
var _tempo := 0.0                  # segundos de gesto; para na pausa
var _lampadas := 0.0
var _agora := -1.0                 # tempo visível do quadro anterior


func _ready() -> void:
	_ceu = Ceu.new()
	add_child(_ceu)
	_pecas = Node3D.new()
	add_child(_pecas)
	_gente_no = Node3D.new()
	add_child(_gente_no)
	_previa_no = Node3D.new()
	add_child(_previa_no)
	_sala_no = Node3D.new()
	add_child(_sala_no)
	for chave in ["apontado", "escolhido"]:
		_realces[chave] = Realce.new()
		add_child(_realces[chave])
	_calor_no = Node3D.new()
	add_child(_calor_no)
	_ruido_no = Node3D.new()
	add_child(_ruido_no)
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


# --- Estado -----------------------------------------------------------------------

## Partida nova ou carregada: todo mundo já aparece no lugar.
func reiniciar() -> void:
	soltar()
	_surgindo.clear()
	_pousando.clear()
	movel_escolhido = ""
	_gente.clear()
	_assinatura = ""
	selecionada = ""
	apontada = ""
	_agora = -1.0
	atualizar()
	_iluminar(-1.0)


## Leva a vista para o campus ou para um terreno do lab. Quem chama enquadra.
func ir_para(id: String) -> void:
	if id == lugar:
		return
	lugar = id
	camera.mexida = false
	reiniciar()


## Refaz o que mudou no estado. Barato quando nada mudou.
func atualizar() -> void:
	if not GameState.has_game():
		return
	var primeira := _gente.is_empty()
	var antes := {}
	for m in planta.get("moveis", []):
		antes[m.id] = m.area
	if lugar != SiteSystem.HOME and SiteSystem.owned(GameState.sim, lugar).is_empty():
		lugar = SiteSystem.HOME  # o terreno foi vendido ou a partida é outra
	planta = PlantaCampus.montar(GameState.sim, camera.giro, lugar)
	camera.limites = planta.limites
	var assinatura := str(hash([planta.pecas, LogoSystem.logo_of(GameState.sim, "player"), GameState.sim.state.company_name.left(1)]))
	var mudou := assinatura != _assinatura
	if mudou:
		_assinatura = assinatura
		_limpar(_pecas)
		_malhas_pecas.clear()
		for nome in planta.pecas:
			var no := Pecas.varias(nome, planta.pecas[nome].onde, planta.pecas[nome].dados)
			_pecas.add_child(no)
			_malhas_pecas[nome] = no.multimesh
		for id in _gente:
			_gente[id].tela = -1  # as mesas voltaram acesas: confere de novo
	if not primeira:
		for m in planta.moveis:
			if antes.get(m.id) != m.area:
				_surgindo[m.id] = SURGIR
				if antes.has(m.id):
					_pousando[m.id] = true
	_pintar()
	_atualizar_gente(primeira)
	if mudou:
		_refazer_rotas()
	if _previa.get("movendo", "") != "" and _movel(_previa.movendo).is_empty():
		soltar()  # foi vendido enquanto estava na mão
	_esconder_movido()
	_realcado.clear()
	_desenhar_calor()
	_desenhar_ruido()
	if construindo():
		_previa.desenho = ""  # o que cabia pode não caber mais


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
	for id in planta.pessoas:
		var novo: Dictionary = planta.pessoas[id]
		var g: Dictionary = _gente.get(id, {})
		if g.is_empty():
			# Quem ainda não estava no campus vem da rua.
			g = {"id": id, "pos": _esquina(id), "giro": 0.0, "rota": [], "fazer": Rotina.CASA, "alvo": {}, "longe": true, "andou": 0.0, "tela": -1}
			_gente[id] = g
		elif g.info.posto == novo.posto and g.fazer == Rotina.TRABALHO and g.info.lugar != novo.lugar:
			# O prédio cresceu ou a fila andou: a pessoa vai junto, sem caminhada.
			g.merge({"pos": novo.lugar, "giro": novo.giro, "rota": [], "alvo": novo}, true)
		g.info = novo
		g.agenda = []  # contratação, ritmo de trabalho e móveis mudam o dia
	_montar_gente()
	_seguir_agendas(primeira)
	for id in _gente:
		_posicionar(_gente[id])


## Quem estava no meio do caminho desvia do móvel novo em vez de atravessá-lo.
func _refazer_rotas() -> void:
	for g in _gente.values():
		if not g.rota.is_empty():
			g.rota = _rota(g.pos, g.alvo.lugar)


# --- Rotina -----------------------------------------------------------------------

## Confere quem precisa mudar de atividade nesta hora. `direto` põe todo mundo já
## no lugar, sem caminhada: partida aberta agora. Com o relógio parado ninguém
## anda, então quem recebe uma ordem (contratação, mesa nova) também aparece direto
## no lugar. Quem já estava a caminho fica onde parou.
func _seguir_agendas(direto: bool = false) -> void:
	var relogio := GameState.sim.clock
	var tempo := relogio.visible_time()
	var dia := int(tempo)
	var hora := relogio.hour()
	for id in _gente:
		var g: Dictionary = _gente[id]
		if g.agenda.is_empty() or g.dia != dia:
			g.dia = dia
			g.agenda = Rotina.agenda(id, dia, Rotina.jornada(GameState.sim), g.info.candidato, _vagas_abriram_hoje())
			g.ate = -1.0
		if hora < g.ate and not direto:
			continue
		var a := Rotina.agora(g.agenda, hora)
		g.ate = a.ate
		if a.fazer == g.fazer and _alvo_vale(g):
			continue
		g.fazer = a.fazer
		if relogio.paused and not direto and a.fazer == Rotina.CASA and not g.longe:
			# Contratar antes do expediente faria a pessoa sumir da tela: ela espera
			# no posto e só vai para casa quando o tempo andar.
			g.fazer = Rotina.TRABALHO
			g.ate = -1.0
		g.alvo = _alvo(g)
		if g.longe and g.alvo.has("rua"):
			continue
		var rota := _rota(g.pos, g.alvo.lugar)
		var resta := relogio.seconds_between(hora, minf(a.ate, relogio.day_start + SimClock.HOURS))
		if direto or relogio.paused or _demora(g.pos, rota) > resta * PRESSA:
			_chegar(g)
		else:
			g.rota = rota
			g.longe = false
	_agora = tempo


func _vagas_abriram_hoje() -> bool:
	var c := GameState.sim.clock
	var quando := SimDate.from_iso(str(GameState.sim.state.jobs.get("since", "")))
	if quando == null or c.date.months_since(quando) != 0:
		return false
	return (quando.day - 1) * c.visible_days / SimDate.days_in_month(quando.year, quando.month) + 1 == c.visible_day()


func _alvo_vale(g: Dictionary) -> bool:
	match g.fazer:
		Rotina.TRABALHO:
			return g.alvo.get("lugar") == g.info.lugar
		Rotina.CASA:
			return g.alvo.has("rua")
	return g.alvo.has("rua") or g.alvo.has("colega") or planta.vagas.has(g.alvo)


## Para onde a pessoa vai fazer o que a agenda manda.
func _alvo(g: Dictionary) -> Dictionary:
	if g.fazer == Rotina.TRABALHO:
		return g.info
	var rua := {"lugar": _esquina(g.id), "giro": 0.0, "sentado": false, "gesto": Pecas.Gesto.PARADO, "rua": true}
	if g.fazer == Rotina.CASA:
		return rua
	var comer: bool = g.fazer == Rotina.REFEICAO
	var h := hash([g.id, g.dia, g.fazer, int(g.ate)])
	if not comer and h % 100 < CONVERSA * 100.0:
		var mesa := _mesa_de_colega(g, h)
		if not mesa.is_empty():
			return mesa
	var ocupadas := {}
	for outro in _gente.values():
		if outro != g and outro.alvo.has("prato"):
			ocupadas[outro.alvo.lugar] = true
	var livres: Array = planta.vagas.filter(func(v): return (v.come or not comer) and not ocupadas.has(v.lugar))
	if not livres.is_empty():
		return livres[h / 100 % livres.size()]
	# Sem onde comer no campus, almoça fora. Sem o que fazer na pausa, fica na mesa.
	return rua if comer else g.info


## Ao lado de alguém que está na mesa, virado para a pessoa.
func _mesa_de_colega(g: Dictionary, h: int) -> Dictionary:
	var sentados := _gente.values().filter(func(o): return o != g and o.info.sentado and o.fazer == Rotina.TRABALHO and o.rota.is_empty() and not o.longe)
	if sentados.is_empty():
		return {}
	var o: Dictionary = sentados[h / 100 % sentados.size()]
	for lado in [Vector3(0.85, 0, -0.1), Vector3(-0.85, 0, -0.1)]:
		var onde: Vector3 = o.info.lugar + Basis(Vector3.UP, deg_to_rad(o.info.giro)) * lado
		var visita := _gente.values().any(func(v): return v != g and v.alvo.get("lugar") == onde)
		if PlantaCampus.livre_em(planta, onde) and not planta.grade.separa(_celula(onde), _celula(o.info.lugar)) and not visita:
			var d: Vector3 = o.info.lugar - onde
			return {"lugar": onde, "giro": rad_to_deg(atan2(d.x, d.z)), "sentado": false, "gesto": Pecas.Gesto.PARADO, "colega": o.id}
	return {}


## Ponto da calçada em que a pessoa some de vista, sempre do mesmo lado.
func _esquina(id: String) -> Vector3:
	var h := hash(id)
	return planta.porta + Vector3((PlantaCampus.ESQUINA + h / 2 % 5) * (1.0 if h % 2 == 0 else -1.0), 0, 0.5 + h / 16 % 3 * 0.5)


func _chegar(g: Dictionary) -> void:
	g.rota = []
	g.pos = g.alvo.lugar
	g.giro = g.alvo.giro
	g.longe = g.alvo.has("rua")


func _demora(de: Vector3, rota: Array) -> float:
	var total := 0.0
	for ponto in rota:
		total += de.distance_to(ponto)
		de = ponto
	return total / _velocidade()


func _velocidade() -> float:
	return PASSO * RITMO[clampi(GameState.sim.clock.speed_index, 0, RITMO.size() - 1)]


## O que a pessoa está fazendo, para a plaquinha com o nome. "" se não há o que dizer.
func fazendo(id: String) -> String:
	var g: Dictionary = _gente.get(id, {})
	if g.is_empty() or g.info.candidato:
		return ""
	if g.alvo.has("colega") and _gente.has(g.alvo.colega):
		return "conversando com colega"
	if g.fazer == Rotina.TRABALHO and not g.rota.is_empty():
		return "indo para a mesa" if g.info.sentado else ""
	if g.fazer == Rotina.TRABALHO and not g.info.sentado:
		return ""
	if g.fazer == Rotina.REFEICAO and GameState.sim.clock.hour() > 17.0:
		return "jantando"
	if g.fazer == Rotina.REFEICAO and g.alvo.has("rua"):
		return "saindo para almoçar"
	return Rotina.FRASES[g.fazer]


## Caminho até um ponto. Entre a rua e o escritório, passa pela porta.
func _rota(de: Vector3, ate: Vector3) -> Array:
	var dentro_de := _dentro(de)
	var dentro_ate := _dentro(ate)
	if dentro_de and dentro_ate:
		return _pelo_grid(de, ate)
	if dentro_ate:
		return [planta.porta] + _pelo_grid(planta.porta, ate)
	if dentro_de:
		return _pelo_grid(de, planta.porta) + [ate]
	return [ate]


func _dentro(p: Vector3) -> bool:
	return planta.escritorio.has_point(Vector2(p.x, p.z))


## Desvia dos móveis. Se o jogador fechou a passagem, a pessoa vai até onde dá e
## segue reto: ninguém fica preso.
func _pelo_grid(de: Vector3, ate: Vector3) -> Array:
	var grade: GradeCampus = planta.grade
	var r := []
	for c in grade.get_id_path(_celula(de), _celula(ate), true):
		r.append(Vector3(c.x + 0.5, 0.01, c.y + 0.5))
	if not r.is_empty() and _dentro(de):
		r.pop_front()
	if not r.is_empty() and _dentro(ate):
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
	_donos.clear()
	_avisos.clear()
	var dados := {}
	for id in _gente:
		var g: Dictionary = _gente[id]
		# Camadas sobre o corpo: rosto, cabelo e o que mais a pessoa usa.
		g.camadas = Pecas.da_equipe(id)
		var cor := Pecas.cor_da_equipe(id, g.info.equipe)
		if id == PlantaCampus.FUNDADOR:
			var look: Dictionary = GameState.sim.state.founder.look
			g.camadas = Pecas.do_fundador(look)
			cor = Pecas.cor_fundador(look)
		g.cor = cor
		g.copias = {}
		for peca in ["avatar_em_pe", "avatar_sentado"] + g.camadas + PROPS.filter(Pecas.existe):
			_reservar(dados, peca, cor)
		if g.info.aviso != "":
			_avisos.append({"id": id, "peca": g.info.aviso, "indice": _reservar(dados, g.info.aviso, cor)})
	for peca in dados:
		var no := Pecas.varias(peca, dados[peca].map(func(_c): return Transform3D(Basis(), FORA)), dados[peca])
		_gente_no.add_child(no)
		_malhas[peca] = no.multimesh
		_donos[peca] = []
		if not peca.begins_with("aviso") and peca != "insignia_lider":
			no.multimesh.visible_instance_count = 0


func _reservar(dados: Dictionary, peca: String, cor: Color) -> int:
	if not dados.has(peca):
		dados[peca] = []
	dados[peca].append(cor)
	return dados[peca].size() - 1


## Põe o corpo, as camadas e o que a pessoa segura no lugar, com o gesto certo.
func _posicionar(g: Dictionary) -> void:
	var andando: bool = not g.rota.is_empty()
	var sentado: bool = not andando and not g.longe and g.alvo.get("sentado", false)
	var gesto := Pecas.Gesto.PARADO
	var fase: float = hash(g.id) % 100 / 100.0
	if andando:
		gesto = Pecas.Gesto.ANDAR
		fase = fmod(g.andou / PASSADA, 1.0)
	elif g.fazer == Rotina.TRABALHO or not g.alvo.has("gesto"):
		gesto = Pecas.Gesto.DIGITAR if sentado else Pecas.Gesto.PARADO
	else:
		gesto = g.alvo.gesto
	var pulo := absf(sin(fase * TAU)) * -0.02 if andando else 0.0
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(g.giro)), g.pos + Vector3(0, pulo, 0))
	var dados := Pecas.com_gesto(g.cor, gesto, fase)
	var aqui: bool = not g.longe and not _na_mesa_movida(g)
	_mostrar(g, "avatar_em_pe", aqui and not sentado, t, dados)
	_mostrar(g, "avatar_sentado", aqui and sentado, t, dados)
	for peca in g.camadas:
		_mostrar(g, peca, aqui, t.translated_local(Vector3(0, 0.03 if sentado else 0.0, 0)), g.cor)
	if _malhas.has("caneca"):
		_mostrar(g, "caneca", aqui and gesto == Pecas.Gesto.CANECA, t, dados)
	if _malhas.has("refeicao"):
		var come: bool = sentado and g.fazer == Rotina.REFEICAO and g.alvo.has("prato")
		_mostrar(g, "refeicao", come, Transform3D(t.basis, g.alvo.prato) if come else t, g.cor)
	_acender_tela(g, sentado and g.fazer == Rotina.TRABALHO)


## Põe à vista, move ou tira a cópia de uma peça que é desta pessoa. As cópias à
## vista ficam no começo do MultiMesh e só elas são desenhadas: a pose que a
## pessoa não está usando não custa nada.
func _mostrar(g: Dictionary, peca: String, visivel: bool, t: Transform3D, dados: Color) -> void:
	var malha: MultiMesh = _malhas[peca]
	var donos: Array = _donos[peca]
	if visivel:
		if not g.copias.has(peca):
			g.copias[peca] = {"indice": donos.size()}
			donos.append(g)
			malha.visible_instance_count = donos.size()
		g.copias[peca].merge({"t": t, "dados": dados}, true)
		_gravar(malha, g.copias[peca])
	elif g.copias.has(peca):
		# A última cópia ocupa o buraco.
		var indice: int = g.copias[peca].indice
		g.copias.erase(peca)
		var ultimo: Dictionary = donos.pop_back()
		if ultimo.id != g.id:
			donos[indice] = ultimo
			ultimo.copias[peca].indice = indice
			_gravar(malha, ultimo.copias[peca])
		malha.visible_instance_count = donos.size()


func _gravar(malha: MultiMesh, copia: Dictionary) -> void:
	malha.set_instance_transform(copia.indice, copia.t)
	malha.set_instance_custom_data(copia.indice, copia.dados)


## A tela da mesa fica acesa só com a pessoa sentada nela.
func _acender_tela(g: Dictionary, acesa: bool) -> void:
	if not g.info.has("tela") or g.tela == int(acesa):
		return
	g.tela = int(acesa)
	_malhas_pecas[g.info.tela[0]].set_instance_custom_data(g.info.tela[1], Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA if acesa else Pecas.Luz.APAGADA))


func _process(delta: float) -> void:
	if planta.is_empty():
		return
	if GameState.sim.clock.visible_time() != _agora:
		_seguir_agendas()
	# Na pausa o mundo congela: gente, gestos e luz. Câmera, prévia e o salto do
	# móvel recém-colocado seguem, porque respondem ao jogador.
	var passou := 0.0 if GameClock.is_paused() else delta
	_tempo += passou
	var falta := _velocidade() * passou
	for id in _gente:
		_mover(_gente[id], falta)
	_iluminar(passou)
	# Aviso com tamanho constante na tela e de frente para a câmera.
	var frente := Basis(Vector3.UP, camera.camera.global_rotation.y)
	var escala := camera.camera.size / 17.0
	for a in _avisos:
		var g: Dictionary = _gente[a.id]
		var pos: Vector3 = FORA if g.longe or _na_mesa_movida(g) else g.pos + Vector3(0, ALTURA_AVISO + 0.25 * (escala - 1.0), 0)
		_malhas[a.peca].set_instance_transform(a.indice, Transform3D(frente.scaled(Vector3.ONE * escala), pos))
	_animar_moveis(delta)
	_atualizar_previa()
	_mover_mao(delta)
	_apontar()
	_realcar()


func _mover(g: Dictionary, falta: float) -> void:
	if g.rota.is_empty():
		# Chegou por salto ou mudou de atividade parado: falta mostrar.
		if g.get("mostrado") != [g.pos, g.fazer, g.longe]:
			g.mostrado = [g.pos, g.fazer, g.longe]
			_posicionar(g)
		return
	g.andou += falta
	while falta > 0.0 and not g.rota.is_empty():
		var d: Vector3 = g.rota[0] - g.pos
		if d.length() <= falta:
			falta -= d.length()
			g.pos = g.rota.pop_front()
		else:
			g.pos += d.normalized() * falta
			g.giro = rad_to_deg(atan2(d.x, d.z))
			falta = 0.0
	if g.rota.is_empty():
		_chegar(g)
	_posicionar(g)


## Céu conforme a hora, e lâmpadas acesas à noite enquanto houver alguém dentro.
## delta < 0 vai direto, sem transição.
func _iluminar(delta: float) -> void:
	var relogio := GameState.sim.clock
	_ceu.atualizar(relogio.hour(), relogio.day_seconds / relogio.speeds[relogio.speed_index], delta)
	var alguem: bool = _gente.values().any(func(g): return not g.longe and _dentro(g.pos))
	var alvo := _ceu.noite if alguem else 0.0
	_lampadas = alvo if delta < 0.0 else lerpf(_lampadas, alvo, minf(1.0, delta * LUZ_SUAVE))
	Pecas.ambiente(_tempo, planta.escritorio.grow(0.05), _lampadas)  # pega a face de dentro das paredes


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
			if t >= 1.0:
				_escalar(m, Vector3.ONE)
			elif m.id in _pousando:
				# Trocou de lugar: amassa ao tocar o chão e volta.
				var peso := sin(t * PI) * (1.0 - t)
				_escalar(m, Vector3(1.0 + 0.14 * peso, 1.0 - 0.3 * peso, 1.0 + 0.14 * peso))
			else:
				_escalar(m, Vector3.ONE * (0.4 + 0.6 * t + 0.35 * sin(t * PI)))
		if t >= 1.0:
			_pousando.erase(id)


func _escalar(m: Dictionary, escala: Vector3) -> void:
	var c: Vector2 = m.area.get_center()
	var em_volta := Transform3D(Basis.from_scale(escala), Vector3(c.x, 0, c.y) * (Vector3.ONE - escala))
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


## Põe um item na mão. `movendo` é o id do móvel que está mudando de lugar. Com
## `pelo_cursor`, ele continua preso no ponto em que o jogador o pegou.
func segurar(item_id: String, rot: int = 0, movendo: String = "", pelo_cursor: bool = false) -> void:
	soltar()
	_previa = {"item_id": item_id, "rot": rot, "movendo": movendo, "x": 0, "z": 0, "dc": "", "erro": "", "desenho": "", "pega": Vector2.ZERO}
	var m := _movel(movendo)
	if not m.is_empty():
		var c: Vector2 = m.area.get_center()
		if pelo_cursor:
			var chao := camera.ponto_no_chao(cursor)
			_previa.pega = c - Vector2(chao.x, chao.z)
		_previa.origem = m.area
	_encher_mao(m)
	_esconder_movido()
	_mostrar_sentado(movendo)


## Monta o móvel na mão, com o contorno. Sai do lugar em que estava ou, se é
## compra, do ponto em que o cursor está.
func _encher_mao(m: Dictionary) -> void:
	var sim := GameState.sim
	var def := _def_na_mao()
	var meio := CampusSystem.footprint(def, 0, 0, 0).size / 2.0
	_mao = Node3D.new()
	add_child(_mao)
	var pecas := []
	_mao_altura = 0.0
	for peca in PlantaCampus.pecas_do_movel(sim, def, 0, 0, 0, true):
		var onde: Transform3D = Transform3D(Basis(), Vector3(-meio.x, 0, -meio.y)) * peca[1]
		_mao.add_child(Pecas.varias(peca[0], [onde], [peca[2]]))
		pecas.append([peca[0], onde])
		_mao_altura = maxf(_mao_altura, (onde * Pecas.malha(peca[0]).get_aabb()).end.y)
	var realce := Realce.new()
	realce.vestir(pecas)
	_mao.add_child(realce)
	_realces.mao = realce
	_mao.rotation.y = _previa.rot * PI / 2.0
	if not m.is_empty():
		_mao_onde = Vector3(m.area.get_center().x, 0, m.area.get_center().y)
	else:
		_mao_onde = camera.ponto_no_chao(cursor)
	_mao.position = _mao_onde
	_recusa = 0.0


## O móvel na mão sacode: aqui ele não fica. O motivo já está escrito em cima dele.
func recusar() -> void:
	_recusa = RECUSA


func _def_na_mao() -> Dictionary:
	var def := GameState.sim.data.get_item("campus_item", _previa.item_id)
	return def if not def.is_empty() else RackSystem.def_of(GameState.sim, _previa.item_id)


## O móvel flutua até o lugar da prévia em vez de pular de célula em célula.
func _mover_mao(delta: float) -> void:
	if _mao == null or not _previa.has("centro"):
		return
	var peso := 1.0 - exp(-delta * DESLIZE)
	_mao_onde = _mao_onde.lerp(_previa.centro + Vector3(0, ALTURA_MAO, 0), peso)
	_recusa = maxf(0.0, _recusa - delta)
	var direita := camera.camera.global_basis.x
	_mao.position = _mao_onde + direita * sin(_recusa * 50.0) * 0.12 * _recusa / RECUSA
	_mao.rotation.y = lerp_angle(_mao.rotation.y, _previa.rot * PI / 2.0, peso)
	var cabe: bool = _previa.erro == ""
	_realces.mao.pintar(COR_CABE if cabe else COR_NAO_CABE, 0.0 if cabe else 0.4)


## Marca uma sala no chão. `rot` é quantos lugares a porta anda a partir do melhor.
func segurar_sala(funcao: String) -> void:
	soltar()
	_previa = {"item_id": "sala:" + funcao, "sala": funcao, "rot": 0, "movendo": "", "inicio": null, "area": Rect2i(), "dc": "", "erro": "", "desenho": ""}


func marcando_sala() -> bool:
	return _previa.has("sala")


## Primeira quina da sala. Vale até a sala ficar pronta ou o jogador soltar.
func comecar_sala() -> void:
	if _previa.inicio == null:
		_previa.inicio = _celula_do_cursor()
		_previa.rot = 0


## O jogador já saiu da célula em que começou?
func sala_marcada() -> bool:
	return _previa.inicio != null and _previa.inicio != _celula_do_cursor()


func recomecar_sala() -> void:
	_previa.inicio = null


func _celula_do_cursor() -> Vector2i:
	var chao := camera.ponto_no_chao(cursor)
	return Vector2i(floori(chao.x), floori(chao.z))


## O que aparece ao lado do cursor com algo na mão.
func dica_da_mao() -> String:
	if _previa.is_empty():
		return _dica_do_apontado()
	var sim := GameState.sim
	if marcando_sala():
		if _previa.inicio == null:
			return "Arraste para marcar a sala"
		var t: Vector2i = _previa.area.size
		return "%d x %d m · %s" % [t.x, t.y, UIKit.money(RoomSystem.cost(sim, _previa.area)) if _previa.erro == "" else "✕ " + _previa.erro]
	if _previa.erro != "":
		return "✕ " + _previa.erro
	var def := _def_na_mao()
	var partes := []
	if _previa.movendo == "" and int(def.price) > 0:
		partes.append(UIKit.money(def.price))
	if not def.has("serves"):
		return " · ".join(partes)
	var perto := RoomSystem.served_at(sim, Rect2(CampusSystem.footprint(def, _previa.x, _previa.z, _previa.rot)).get_center())
	partes.append("atende %d de %d pessoas" % [mini(perto, int(def.serves)), sim.state.employees.size()])
	return " · ".join(partes)


## Onde escrever a dica: em cima do móvel na mão ou apontado, para não o cobrir.
func lugar_da_dica() -> Vector2:
	var m := _movel(movel_apontado) if _mao == null and movel_apontado != "" else {}
	if not m.is_empty():
		var topo := 0.0
		for par in m.pecas:
			topo = maxf(topo, (planta.pecas[par[0]].onde[par[1]] * Pecas.malha(par[0]).get_aabb()).end.y)
		return camera.na_tela(Vector3(m.area.get_center().x, topo, m.area.get_center().y)) - Vector2(0, 8)
	if _mao == null:
		return cursor - Vector2(0, 14)
	return camera.na_tela(_mao.position + Vector3(0, _mao_altura, 0)) - Vector2(0, 8)


## Nome do que está sob o cursor: diz o que o clique vai pegar.
func _dica_do_apontado() -> String:
	var sim := GameState.sim
	if movel_apontado != "":
		var it := CampusSystem.find_item(sim, movel_apontado)
		if not it.is_empty():
			return CampusSystem.def_of(sim, it).name
		return RackSystem.def_of(sim, RackSystem.find_item(sim, movel_apontado).item_id).name
	if sala_apontada != "":
		return RoomSystem.kind_of(sim, RoomSystem.find(sim, sala_apontada)).name
	return ""


func soltar() -> void:
	var id: String = _previa.get("movendo", "")
	_previa = {}
	_limpar(_previa_no)
	if _mao != null:
		_realces.erase("mao")
		_mao.queue_free()
		_mao = null
	_desenhar_calor()
	_desenhar_ruido()
	if id != "" and not _movel(id).is_empty():
		_escalar(_movel(id), Vector3.ONE)
		_mostrar_sentado(id)


func girar_previa() -> void:
	if construindo():
		_previa.rot = int(_previa.rot) + 1 if marcando_sala() else (int(_previa.rot) + 1) % 4


## Onde a prévia está e por que não serve ("" = serve). Lido no clique.
func previa() -> Dictionary:
	_atualizar_previa()
	return _previa


## Quem trabalha na mesa que está na mão some até ela voltar ao chão.
func _na_mesa_movida(g: Dictionary) -> bool:
	var id: String = _previa.get("movendo", "")
	return id != "" and g.info.sentado and g.rota.is_empty() and g.fazer == Rotina.TRABALHO and CampusSystem.find_item(GameState.sim, id).get("person", "") == g.id


func _mostrar_sentado(movel: String) -> void:
	var pessoa: String = CampusSystem.find_item(GameState.sim, movel).get("person", "") if movel != "" else ""
	if _gente.has(pessoa):
		_posicionar(_gente[pessoa])


func _esconder_movido() -> void:
	var m := _movel(_previa.get("movendo", ""))
	if not m.is_empty():
		for par in m.pecas:
			_malhas_pecas[par[0]].set_instance_transform(par[1], Transform3D(Basis(), FORA))


## O móvel segue o cursor, preso ao grid, com as células em verde ou vermelho.
## Peça de datacenter usa a grade do prédio embaixo do cursor.
func _atualizar_previa() -> void:
	if _previa.is_empty():
		return
	if marcando_sala():
		_atualizar_previa_sala()
		return
	var sim := GameState.sim
	var def := _def_na_mao()
	var chao := camera.ponto_no_chao(cursor) + Vector3(_previa.pega.x, 0, _previa.pega.y)
	var origem := Vector2.ZERO
	_previa.dc = ""
	if RackSystem.is_dc_item(sim, _previa.item_id):
		for predio in planta.predios:
			if predio.area.has_point(Vector2(chao.x, chao.z)):
				origem = predio.area.position
				_previa.dc = predio.id
	var tamanho := CampusSystem.footprint(def, 0, 0, _previa.rot).size
	_previa.x = roundi(chao.x - origem.x - tamanho.x / 2.0)
	_previa.z = roundi(chao.z - origem.y - tamanho.y / 2.0)
	_previa.centro = Vector3(origem.x + _previa.x + tamanho.x / 2.0, 0, origem.y + _previa.z + tamanho.y / 2.0)
	if RackSystem.is_dc_item(sim, _previa.item_id):
		_previa.erro = RackSystem.block_reason(sim, _previa.item_id) if _previa.movendo == "" else ""
		if _previa.erro == "":
			_previa.erro = RackSystem.placement_error(sim, RackSystem.dc_by_id(sim, _previa.dc), _previa.item_id, _previa.x, _previa.z, _previa.rot, _previa.movendo)
	else:
		_previa.erro = CampusSystem.placement_error(sim, _previa.item_id, _previa.x, _previa.z, _previa.rot, _previa.movendo)
		if _previa.erro == "" and _previa.movendo == "":
			_previa.erro = CampusSystem.block_reason(sim, _previa.item_id)
	var desenho := "%s %d %d %d %s" % [_previa.dc, _previa.x, _previa.z, _previa.rot, _previa.erro]
	if desenho == _previa.desenho:
		return
	_previa.desenho = desenho
	_limpar(_previa_no)
	var desloca := Vector3(origem.x, 0, origem.y)
	_desenhar_grade()
	# A seta fica na borda da frente e gira com o móvel.
	var frente := CampusSystem.footprint(def, 0, 0, 0).size.y / 2.0
	_previa_no.add_child(Pecas.varias("seta_frente", [Transform3D(Basis(Vector3.UP, _previa.rot * PI / 2.0), _previa.centro) * Transform3D(Basis(), Vector3(0, 0, frente))]))
	if _previa.has("origem"):
		_previa_no.add_child(Pecas.varias("celula_origem", _celulas_de(_previa.origem)))
	var celulas := []
	for x in tamanho.x:
		for z in tamanho.y:
			celulas.append(Transform3D(Basis(), Vector3(_previa.x + x + 0.5, 0.0, _previa.z + z + 0.5) + desloca))
	_previa_no.add_child(Pecas.varias("celula_ok" if _previa.erro == "" else "celula_ruim", celulas))
	_desenhar_calor()


static func _celulas_de(area: Rect2) -> Array:
	var r := []
	for x in range(roundi(area.position.x), roundi(area.end.x)):
		for z in range(roundi(area.position.y), roundi(area.end.y)):
			r.append(Transform3D(Basis(), Vector3(x + 0.5, 0, z + 0.5)))
	return r


## As células de onde se pode construir. Só com algo na mão: fora disso o piso
## fica limpo.
func _desenhar_grade() -> void:
	var areas := [Rect2(CampusSystem.build_area(GameState.sim))]
	if RackSystem.is_dc_item(GameState.sim, _previa.item_id):
		areas = planta.predios.map(func(p): return p.area)
	var celulas := []
	for a in areas:
		celulas.append_array(_celulas_de(a))
	if not celulas.is_empty():
		_previa_no.add_child(Pecas.varias("celula_grade", celulas))


func _atualizar_previa_sala() -> void:
	var sim := GameState.sim
	var fim := _celula_do_cursor()
	var de: Vector2i = _previa.inicio if _previa.inicio != null else fim
	var area := Rect2i(de, Vector2i.ZERO).expand(fim)
	area.size += Vector2i.ONE
	# O arrasto para fora do prédio para na parede.
	if _previa.inicio != null:
		area = area.intersection(CampusSystem.build_area(sim))
	var desenho := "%s %d %s" % [area, _previa.rot, _previa.inicio != null]
	if desenho == _previa.desenho:
		return
	_previa.desenho = desenho
	_previa.area = area
	_previa.erro = RoomSystem.build_error(sim, _previa.sala, area, _previa.rot)
	_limpar(_previa_no)
	_desenhar_grade()
	var dentro := CampusSystem.build_area(sim).encloses(area) and area.has_area()
	var celulas := []
	for x in range(area.position.x, area.end.x):
		for z in range(area.position.y, area.end.y):
			celulas.append(Transform3D(Basis(), Vector3(x + 0.5, 0.0, z + 0.5)))
	if not celulas.is_empty():
		var boa: bool = _previa.erro == "" or (_previa.inicio == null and dentro and PlantaCampus.sala_em(planta, Vector3(fim.x, 0, fim.y)) == "")
		_previa_no.add_child(Pecas.varias("celula_ok" if boa else "celula_ruim", celulas))
	var porta := RoomSystem.door_for(sim, area, _previa.rot) if _previa.inicio != null and dentro else []
	if not porta.is_empty():
		var sala := {"kind": _previa.sala, "x": area.position.x, "z": area.position.y, "w": area.size.x, "d": area.size.y, "door": porta}
		var antes := RoomSystem.walls(sim)
		var novas := RoomSystem.walls(sim, [sala])
		for e in novas.keys():
			if antes.get(e) == novas[e]:
				novas.erase(e)
		var pecas := PlantaCampus.divisorias(novas, [sala], sim)
		for peca in pecas:
			_previa_no.add_child(Pecas.varias(peca, pecas[peca]))
	_desenhar_ruido()


## Liga ou desliga as marcas de ruído do escritório.
func mostrar_ruido(ligada: bool) -> void:
	if _ruido != ligada:
		_ruido = ligada
		_desenhar_ruido()


## Com uma sala marcada, mostra como o ruído ficaria com ela pronta.
func _desenhar_ruido() -> void:
	_limpar(_ruido_no)
	if not _ruido or planta.is_empty():
		return
	var nova: Rect2i = _previa.area if marcando_sala() and _previa.inicio != null and _previa.erro == "" else Rect2i()
	var camada := PlantaCampus.camada_de_ruido(GameState.sim, nova)
	for peca in camada:
		_ruido_no.add_child(Pecas.varias(peca, camada[peca]))


## Liga ou desliga a camada de calor dos datacenters.
func mostrar_calor(ligada: bool) -> void:
	if _calor == ligada:
		return
	_calor = ligada
	_desenhar_calor()


## Com uma peça na mão, mostra como o prédio ficaria se ela fosse solta ali.
func _desenhar_calor() -> void:
	_limpar(_calor_no)
	if not _calor or planta.is_empty():
		return
	for predio in planta.predios:
		var items: Array = RackSystem.dc_by_id(GameState.sim, predio.id).items
		if not _previa.is_empty() and _previa.erro == "" and _previa.get("dc", "") != "":
			items = items.filter(func(it): return it.id != _previa.movendo)
			if _previa.dc == predio.id:
				var rack: bool = RackSystem.def_of(GameState.sim, _previa.item_id).get("rack", false)
				items.append({"item_id": _previa.item_id, "x": _previa.x, "z": _previa.z, "rot": _previa.rot, "lot": "previa" if rack else ""})
		var camada := PlantaCampus.camada_de_calor(GameState.sim, predio.area.position, items, RackSystem.climate_of(GameState.sim, RackSystem.dc_by_id(GameState.sim, predio.id)))
		for peca in camada:
			_calor_no.add_child(Pecas.varias(peca, camada[peca]))


# --- Mouse ------------------------------------------------------------------------

func pessoa_em(tela: Vector2) -> String:
	var melhor := ""
	var menor := maxf(16.0, RAIO_CLIQUE * camera.pixels_por_metro())
	for id in _gente:
		if _gente[id].longe:
			continue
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


## Móvel embaixo do cursor: o primeiro que a vista toca, para clicar no encosto
## do sofá pegar o sofá e não o que está atrás. Senão, o dono da célula no chão.
func movel_em(tela: Vector2) -> String:
	var de := camera.camera.project_ray_origin(tela)
	var rumo := camera.camera.project_ray_normal(tela)
	var achado := ""
	var menor := INF
	for m in planta.moveis:
		for par in m.pecas:
			var onde: Transform3D = planta.pecas[par[0]].onde[par[1]].affine_inverse()
			var toque: Variant = Pecas.malha(par[0]).get_aabb().intersects_ray(onde * de, onde.basis * rumo)
			if toque != null:
				var d: float = (onde * de).distance_to(toque)
				if d < menor:
					menor = d
					achado = m.id
	if achado != "":
		return achado
	var p := camera.ponto_no_chao(tela)
	for m in planta.moveis:
		if m.area.has_point(Vector2(p.x, p.z)) and (achado == "" or not m.tapete):
			achado = m.id
	return achado


func _apontar() -> void:
	apontada = ""
	zona_apontada = {}
	movel_apontado = ""
	sala_apontada = ""
	if not clicavel or construindo() or get_viewport().gui_get_hovered_control() != null:
		return
	if obra:
		movel_apontado = movel_em(cursor)
		if movel_apontado == "" and _ruido:
			sala_apontada = PlantaCampus.sala_em(planta, camera.ponto_no_chao(cursor))
		return
	var mouse := get_viewport().get_mouse_position()
	apontada = pessoa_em(mouse)
	if apontada == "":
		zona_apontada = zona_em(mouse)


## Contorno claro no que está sob o cursor e âmbar no que está escolhido.
func _realcar() -> void:
	var escolhido := movel_escolhido if obra and movel_escolhido != _previa.get("movendo", "") else ""
	_vestir_realce("escolhido", escolhido, COR_ESCOLHIDO, 0.0, 3.5)
	_vestir_realce("apontado", movel_apontado if movel_apontado != escolhido else "", COR_APONTADO, 0.16, 3.0)


func _vestir_realce(chave: String, id: String, cor: Color, forca: float, grossura: float) -> void:
	if _realcado.get(chave, "") == id:
		return
	_realcado[chave] = id
	var m := _movel(id) if id != "" else {}
	if m.is_empty():
		_realces[chave].despir()
		return
	_realces[chave].vestir(m.pecas.map(func(par): return [par[0], planta.pecas[par[0]].onde[par[1]]]))
	_realces[chave].pintar(cor, forca, grossura)


## Moldura no chão da sala com a ficha aberta. "" apaga.
func marcar_sala(id: String) -> void:
	_limpar(_sala_no)
	var r := RoomSystem.find(GameState.sim, id) if id != "" else {}
	if not r.is_empty():
		_sala_no.add_child(Pecas.varias("celula_origem", _celulas_de(Rect2(RoomSystem.rect_of(r)))))


## Entra ou sai do modo construção.
func modo_obra(ligado: bool) -> void:
	obra = ligado
	if not ligado:
		movel_escolhido = ""
		marcar_sala("")


## Na obra o clique é do móvel e da sala: gente sentada não tapa a mesa.
func clicar(tela: Vector2) -> void:
	if not obra:
		var id := pessoa_em(tela)
		if id != "":
			clicou.emit(id, {})
			return
	var movel := movel_em(tela)
	if movel != "":
		clicou_movel.emit(movel)
		return
	var sala := PlantaCampus.sala_em(planta, camera.ponto_no_chao(tela))
	if _ruido and sala != "":
		clicou_sala.emit(sala)
		return
	if obra:
		clicou_vazio.emit()
		return
	var z := zona_em(tela)
	if not z.is_empty():
		clicou.emit("", z)


## Onde fica, na tela, o topo da cabeça de alguém. INF se a pessoa não está no campus.
func cabeca_na_tela(id: String) -> Vector2:
	return camera.na_tela(_gente[id].pos + Vector3(0, ALTURA_CABECA, 0)) if _gente.has(id) and not _gente[id].longe else Vector2.INF


func enquadrar(livre: Rect2, suave: bool = false) -> void:
	if not planta.is_empty():
		var tudo: Rect2 = planta.limites
		if lugar != SiteSystem.HOME:
			tudo = tudo.grow_individual(2, 7, 0, 0)  # a paisagem, que fica ao fundo
		camera.enquadrar(_area_da_obra() if obra else tudo, livre, suave)


## Na obra a vista chega perto do que se edita: o escritório ou, com a camada de
## calor à vista, os datacenters.
func _area_da_obra() -> Rect2:
	if lugar != SiteSystem.HOME and planta.predios.is_empty():
		return planta.limites
	if not _calor or planta.predios.is_empty():
		return planta.escritorio.grow(0.5)
	return planta.predios.map(func(p): return p.area).reduce(func(a, b): return a.merge(b)).grow(1.0)
