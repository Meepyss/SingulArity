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

const PASSO := 2.0                 # metros por segundo, na velocidade 1x
const RITMO := [1.0, 2.0, 4.0]     # as pessoas apressam com o relógio, sem acompanhar os dias
const FOLGA := 0.5                 # parte da atividade que o caminho pode tomar
const PRESSA := [1.5, 2.0, 2.0]    # quanto alguém aperta o passo para caber nessa parte, por velocidade
const PASSADA := 1.25              # metros por ciclo de duas pernas
const PASSADA_MAX := 6.0           # m/s a partir dos quais as pernas não aceleram mais
const SAIDAS := 0.5                # horas em que as saídas de casa se espalham quando não há tempo de sobra
const VOLTA := 1.25                # caminho de verdade sobre a linha reta, para saber a que horas sair de casa
const DESVIO := 0.22               # metros que cada um anda fora do meio da célula
const SENTAR := 0.35               # segundos para sentar ou levantar
const ACENO := 1.3
const ALCANCE_ACENO := 7.0         # a que distância da porta alguém responde ao bom-dia
const MOCHILA_CHAO := Vector3(0.62, -0.555, 0.12)  # ao lado da cadeira, no espaço de quem senta
const PRATO_NA_MESA := Vector3(0.0, 0.75, 0.42)
const CANECA_EM_PE := Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(-0.22, 0.765, 1.02))  # a peça vem deitada, na mão
const VIRAR := 40.0                # graus que alguém sentado vira para a visita
const VIRADA := 14.0               # quão depressa o corpo segue a curva
const LUZ_SUAVE := 1.5             # quão depressa as lâmpadas acendem e apagam
const CONVERSA := 0.35             # parte das pausas que é na mesa de um colega
const ALTURA_AVISO := 2.0
const ALTURA_CABECA := 1.75
const RAIO_CLIQUE := 0.6
const SURGIR := 0.35              # segundos do salto de um móvel recém-colocado
const LETREIRO_LARGURA := 2.9     # metros que o nome pode ocupar
const PROPS := ["caneca", "refeicao", "mochila"]  # o que a pessoa segura, come ou leva
const FORA := Vector3(0, -50, 0)   # esconde um aviso ou móvel sem refazer o MultiMesh

var camera: CameraCampus
var planta := {}
var selecionada := ""
var apontada := ""                 # pessoa embaixo do cursor
var zona_apontada := {}
var clicavel := true               # a interface desliga enquanto há uma aba aberta
var pensamentos: Pensamentos
var cursor := Vector2.ZERO         # último ponto da tela em que o mouse esteve sobre o mundo

var _pecas: Node3D
var _gente_no: Node3D
var _gente := {}                   # id -> estado de movimento
var _malhas := {}                  # peça -> MultiMesh das pessoas
var _donos := {}                   # peça -> quem ocupa cada cópia à vista, em ordem
var _avisos: Array = []            # [{id, peca, indice}]
var _malhas_pecas := {}            # peça -> MultiMesh do que é fixo
var _surgindo := {}                # id do móvel -> segundos que faltam
var _letreiro: Label3D
var _previa := {}                  # {item_id, rot, movendo, dc, x, z, erro}; `dc` só em peça de datacenter
var _previa_no: Node3D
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
	pensamentos = Pensamentos.new()
	add_child(pensamentos)
	camera.girou.connect(atualizar)


# --- Estado -----------------------------------------------------------------------

## Partida nova ou carregada: todo mundo já aparece no lugar.
func reiniciar() -> void:
	soltar()
	_surgindo.clear()
	_gente.clear()
	pensamentos.limpar()
	_assinatura = ""
	selecionada = ""
	apontada = ""
	_agora = -1.0
	atualizar()
	_iluminar(-1.0)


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
	_pintar()
	_atualizar_gente(primeira)
	if mudou:
		_refazer_rotas()
	pensamentos.conferir()
	_esconder_movido()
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
			g = {"id": id, "pos": _esquina(id), "giro": 0.0, "rota": [], "fazer": Rotina.CASA, "alvo": {}, "longe": true, "andou": 0.0, "tela": -1,
				"passo": 1.0, "espera": 0.0, "acena": 0.0, "mochila": true, "caneca": -1, "levando": false, "visita": "", "vindo": false, "entrada": 0.0}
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
			g.rota = _rota(g.pos, g.alvo.lugar, g.id)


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
			_sair_cedo(g)
			g.ate = -1.0
		if hora < g.ate and not direto:
			continue
		var a := Rotina.agora(g.agenda, hora)
		g.ate = a.ate
		if a.fazer == g.fazer and _alvo_vale(g):
			continue
		if a.fazer in [Rotina.PAUSA, Rotina.REFEICAO] and not direto and (g.longe or _chegando(g)):
			continue  # atrasou: vai primeiro para a mesa
		if a.fazer == Rotina.TRABALHO and hora < g.entrada and (direto or (relogio.paused and g.longe)):
			# Partida aberta cedo: a equipe ainda está em casa, e vem a pé quando o tempo andar.
			a = {"fazer": Rotina.CASA, "ate": -1.0}
			g.ate = -1.0
		var antes: String = g.fazer
		g.fazer = a.fazer
		if relogio.paused and not direto and a.fazer == Rotina.CASA and not g.longe:
			# Contratar antes do expediente faria a pessoa sumir da tela: ela espera
			# no posto e só vai para casa quando o tempo andar.
			g.fazer = Rotina.TRABALHO
			g.ate = -1.0
		var alvo := _alvo(g)
		if g.longe and alvo.has("rua"):
			g.alvo = alvo
			continue
		var rota := _rota(g.pos, alvo.lugar, g.id)
		var tempo_livre := relogio.seconds_between(hora, minf(a.ate, relogio.day_start + SimClock.HOURS)) * FOLGA
		if g.longe and hora < g.entrada:
			tempo_livre = relogio.seconds_between(hora, g.entrada)
		var passo := _demora(g.pos, rota) / maxf(tempo_livre, 0.001)
		var pressa: float = PRESSA[clampi(relogio.speed_index, 0, PRESSA.size() - 1)]
		if a.fazer in [Rotina.PAUSA, Rotina.REFEICAO] and passo > pressa and not direto:
			# Não dá tempo de ir e voltar. O café fica para depois; o almoço é na mesa.
			alvo = _comer_na_mesa(g) if a.fazer == Rotina.REFEICAO and g.info.sentado else g.info
			rota = [alvo.lugar]
			if alvo == g.info:
				g.fazer = Rotina.TRABALHO
		_deixar_colega(g)
		var levanta: bool = g.alvo.get("sentado", false) and g.rota.is_empty() and not g.longe
		var com_caneca: bool = g.alvo.get("gesto", -1) == Pecas.Gesto.CANECA and g.rota.is_empty() and g.fazer == Rotina.TRABALHO
		g.alvo = alvo
		if direto or relogio.paused:
			_chegar(g)
			g.espera = 0.0
		elif g.pos.is_equal_approx(alvo.lugar):
			g.rota = []
		else:
			if g.longe and antes == Rotina.CASA or a.fazer == Rotina.CASA:
				g.mochila = true
			g.vindo = g.longe and antes == Rotina.CASA
			g.levando = com_caneca
			if com_caneca:
				g.caneca = g.dia
			g.rota = rota
			g.passo = clampf(passo, 1.0, pressa)
			g.espera = SENTAR if levanta else 0.0
			g.longe = false
	_agora = tempo


## Sai de casa a tempo de estar no posto na hora de entrar. Quem mora longe demais
## para isso sai assim que o dia começa e chega um pouco atrasado.
func _sair_cedo(g: Dictionary) -> void:
	var relogio := GameState.sim.clock
	var entrada: float = g.agenda[0][0]
	g.entrada = entrada
	if entrada <= relogio.day_start:
		return
	var rua := _esquina(g.id)
	var caminho: float = (rua.distance_to(planta.porta) + planta.porta.distance_to(g.info.lugar)) * VOLTA
	var por_hora := relogio.seconds_between(relogio.day_start, relogio.day_start + 1.0)
	g.agenda[0][0] = minf(entrada, maxf(relogio.day_start + Rotina._parte(g.id, 4) * SAIDAS, entrada - caminho / _velocidade() / por_hora))


## A caminho do posto, vindo da rua.
func _chegando(g: Dictionary) -> bool:
	return g.vindo and not g.rota.is_empty()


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
	return g.alvo.has("rua") or g.alvo.has("colega") or planta.vagas.has(g.alvo) or (g.alvo.has("na_mesa") and g.alvo.lugar == g.info.lugar)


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
	# Sem onde comer no campus, almoça fora, ou na mesa se não der tempo. Sem o que fazer na pausa, fica na mesa.
	return rua if comer else g.info


func _comer_na_mesa(g: Dictionary) -> Dictionary:
	return {"lugar": g.info.lugar, "giro": g.info.giro, "sentado": true, "gesto": Pecas.Gesto.COMER, "na_mesa": true,
		"prato": g.info.lugar + Basis(Vector3.UP, deg_to_rad(g.info.giro)) * PRATO_NA_MESA}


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
			return {"lugar": onde, "giro": rad_to_deg(atan2(d.x, d.z)), "sentado": false, "gesto": Pecas.Gesto.CONVERSAR, "colega": o.id}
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
	g.passo = 1.0
	g.vindo = false
	g.levando = false
	g.erase("mostrado")
	if g.fazer != Rotina.CASA:
		g.mochila = not g.info.sentado  # quem não tem mesa não tem onde deixar
	g.espera = SENTAR if g.alvo.get("sentado", false) else 0.0
	var colega: Dictionary = _gente.get(g.alvo.get("colega", ""), {})
	if not colega.is_empty():
		colega.visita = g.id
		colega.erase("mostrado")


## Quem estava de visita na mesa de um colega vai embora, e ele volta ao trabalho.
func _deixar_colega(g: Dictionary) -> void:
	var colega: Dictionary = _gente.get(g.alvo.get("colega", ""), {})
	if colega.get("visita", "") == g.id:
		colega.visita = ""
		colega.erase("mostrado")


## Bom-dia na porta: acena para quem estiver por perto, e a pessoa responde.
func _cumprimentar(g: Dictionary) -> void:
	for o in _gente.values():
		if o != g and not o.longe and o.rota.is_empty() and o.pos.distance_to(g.pos) < ALCANCE_ACENO:
			g.acena = ACENO
			if o.fazer == Rotina.TRABALHO and o.info.sentado:
				o.acena = ACENO
				o.erase("mostrado")
			return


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
	if _chegando(g):
		return "chegando ao trabalho"
	if g.alvo.has("na_mesa"):
		return "almoçando na mesa" if GameState.sim.clock.hour() < 17.0 else "jantando na mesa"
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
func _rota(de: Vector3, ate: Vector3, id: String) -> Array:
	var dentro_de := _dentro(de)
	var dentro_ate := _dentro(ate)
	# Cada um anda um pouco fora do meio da célula: a equipe não vira fila indiana.
	var desvio := Vector3(Rotina._parte(id, 20) - 0.5, 0, Rotina._parte(id, 21) - 0.5) * 2.0 * DESVIO
	if dentro_de and dentro_ate:
		return _pelo_grid(de, ate, desvio)
	if dentro_ate:
		return [planta.porta] + _pelo_grid(planta.porta, ate, desvio)
	if dentro_de:
		return _pelo_grid(de, planta.porta, desvio) + [ate]
	return [ate]


func _dentro(p: Vector3) -> bool:
	return planta.escritorio.has_point(Vector2(p.x, p.z))


## Desvia dos móveis. Se o jogador fechou a passagem, a pessoa vai até onde dá e
## segue reto: ninguém fica preso.
func _pelo_grid(de: Vector3, ate: Vector3, desvio: Vector3 = Vector3.ZERO) -> Array:
	var grade: GradeCampus = planta.grade
	var r := []
	for c in grade.get_id_path(_celula(de), _celula(ate), true):
		r.append(Vector3(c.x + 0.5, 0.01, c.y + 0.5) + desvio)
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
	var levantando: bool = g.espera > 0.0 and not g.rota.is_empty()
	var andando: bool = not g.rota.is_empty() and not levantando
	var sentado: bool = g.rota.is_empty() and not g.longe and g.alvo.get("sentado", false)
	var altura := 0.0
	if sentado and g.espera > 0.0:
		# Metade do tempo em pé diante da cadeira, metade descendo.
		var parte: float = 1.0 - g.espera / SENTAR
		sentado = parte > 0.4
		altura = 0.12 * (1.0 - parte) / 0.6 if sentado else 0.0
	var gesto := _gesto(g, andando, sentado)
	var fase: float = fmod(g.andou / PASSADA, 1.0) if andando else hash(g.id) % 100 / 100.0
	if andando:
		altura = absf(sin(fase * TAU)) * -0.02
	var base := Basis(Vector3.UP, deg_to_rad(_giro(g)))
	var t := Transform3D(base, g.pos + Vector3(0, altura, 0))
	var dados := Pecas.com_gesto(g.cor, gesto, fase)
	var aqui: bool = not g.longe
	_mostrar(g, "avatar_em_pe", aqui and not sentado, t, dados)
	_mostrar(g, "avatar_sentado", aqui and sentado, t, dados)
	for peca in g.camadas:
		_mostrar(g, peca, aqui, t.translated_local(Vector3(0, 0.03 if sentado else 0.0, 0)), g.cor)
	var posto := Transform3D(Basis(Vector3.UP, deg_to_rad(g.info.giro)), g.info.lugar)
	if _malhas.has("caneca"):
		# Na mão, ou esquecida na mesa até a pessoa ir embora.
		var na_mao: bool = gesto == Pecas.Gesto.CANECA or gesto == Pecas.Gesto.CARREGAR
		var na_mesa: bool = g.caneca == g.dia and g.info.sentado and not na_mao and g.fazer != Rotina.CASA and not g.levando
		_mostrar(g, "caneca", aqui and (na_mao or na_mesa), posto * CANECA_EM_PE if na_mesa else t, g.cor if na_mesa else dados)
	if _malhas.has("refeicao"):
		var come: bool = sentado and g.fazer == Rotina.REFEICAO and g.alvo.has("prato")
		_mostrar(g, "refeicao", come, Transform3D(t.basis, g.alvo.prato) if come else t, g.cor)
	if _malhas.has("mochila"):
		_mostrar(g, "mochila", aqui, t if g.mochila else posto.translated_local(MOCHILA_CHAO), g.cor)
	_acender_tela(g, sentado and g.fazer == Rotina.TRABALHO)


func _gesto(g: Dictionary, andando: bool, sentado: bool) -> Pecas.Gesto:
	if andando:
		if g.acena > 0.0:
			return Pecas.Gesto.ACENAR
		return Pecas.Gesto.CARREGAR if g.caneca == g.dia and g.levando else Pecas.Gesto.ANDAR
	if not g.rota.is_empty() or (g.alvo.get("sentado", false) and not sentado):
		return Pecas.Gesto.PARADO  # sentando ou levantando
	if g.fazer != Rotina.TRABALHO and g.alvo.has("gesto"):
		return g.alvo.gesto
	if not sentado:
		return Pecas.Gesto.PARADO
	if g.acena > 0.0:
		return Pecas.Gesto.ACENAR_SENTADO
	return Pecas.Gesto.PARADO if _gente.has(g.visita) else Pecas.Gesto.DIGITAR


## Para onde o corpo aponta. Quem recebe visita na mesa vira um pouco para ela.
func _giro(g: Dictionary) -> float:
	var visita: Dictionary = _gente.get(g.visita, {})
	if visita.is_empty() or not g.rota.is_empty() or g.fazer != Rotina.TRABALHO:
		return g.giro
	var d: Vector3 = visita.pos - g.pos
	return g.giro + clampf(rad_to_deg(angle_difference(deg_to_rad(g.giro), atan2(d.x, d.z))), -VIRAR, VIRAR)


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
		var copia: Dictionary = g.copias[peca]
		copia.t = t
		copia.dados = dados
		_gravar(malha, copia)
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
		var pos: Vector3 = FORA if g.longe else g.pos + Vector3(0, ALTURA_AVISO + 0.25 * (escala - 1.0), 0)
		_malhas[a.peca].set_instance_transform(a.indice, Transform3D(frente.scaled(Vector3.ONE * escala), pos))
	pensamentos.passar(self, passou)
	_animar_moveis(delta)
	_atualizar_previa()
	_apontar()


## `falta` é quanto alguém no passo normal anda neste quadro.
func _mover(g: Dictionary, falta: float) -> void:
	var passou := falta / _velocidade()
	if g.acena > 0.0 and passou > 0.0:
		g.acena -= passou
		if g.acena <= 0.0:
			g.erase("mostrado")
	if g.espera > 0.0:
		if passou > 0.0 or not g.has("mostrado"):
			g.espera = maxf(0.0, g.espera - passou)
			g.mostrado = []
			_posicionar(g)
		return
	if g.rota.is_empty():
		# Chegou por salto ou mudou de atividade parado: falta mostrar.
		if g.get("mostrado") != [g.pos, g.fazer, g.longe]:
			g.mostrado = [g.pos, g.fazer, g.longe]
			_posicionar(g)
		return
	falta *= g.passo
	g.andou += minf(falta, PASSADA_MAX * passou)
	while falta > 0.0 and not g.rota.is_empty():
		var d: Vector3 = g.rota[0] - g.pos
		if d.length() <= falta:
			falta -= d.length()
			g.pos = g.rota.pop_front()
			if g.pos == planta.porta and _chegando(g):
				_cumprimentar(g)
		else:
			g.pos += d.normalized() * falta
			g.giro = rad_to_deg(lerp_angle(deg_to_rad(g.giro), atan2(d.x, d.z), 1.0 - exp(-VIRADA * passou * RITMO[clampi(GameState.sim.clock.speed_index, 0, 2)])))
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
	_previa = {"item_id": item_id, "rot": rot, "movendo": movendo, "x": 0, "z": 0, "dc": "", "erro": "", "desenho": ""}
	_esconder_movido()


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
	if _previa.is_empty() or _previa.get("dc", "") != "":
		return ""
	var sim := GameState.sim
	if marcando_sala():
		if _previa.inicio == null:
			return "Arraste para marcar a sala"
		var t: Vector2i = _previa.area.size
		return "%d x %d m · %s" % [t.x, t.y, UIKit.money(RoomSystem.cost(sim, _previa.area)) if _previa.erro == "" else _previa.erro]
	var def := sim.data.get_item("campus_item", _previa.item_id)
	if not def.has("serves") or _previa.erro != "":
		return ""
	var perto := RoomSystem.served_at(sim, Rect2(CampusSystem.footprint(def, _previa.x, _previa.z, _previa.rot)).get_center())
	return "atende %d de %d pessoas" % [mini(perto, int(def.serves)), sim.state.employees.size()]


func soltar() -> void:
	var id: String = _previa.get("movendo", "")
	_previa = {}
	_limpar(_previa_no)
	_desenhar_calor()
	_desenhar_ruido()
	if id != "" and not _movel(id).is_empty():
		_escalar(_movel(id), 1.0)


func girar_previa() -> void:
	if construindo():
		_previa.rot = int(_previa.rot) + 1 if marcando_sala() else (int(_previa.rot) + 1) % 4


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
## Peça de datacenter usa a grade do prédio embaixo do cursor.
func _atualizar_previa() -> void:
	if _previa.is_empty():
		return
	if marcando_sala():
		_atualizar_previa_sala()
		return
	var sim := GameState.sim
	var def := sim.data.get_item("campus_item", _previa.item_id)
	var chao := camera.ponto_no_chao(cursor)
	var origem := Vector2.ZERO
	_previa.dc = ""
	if def.is_empty():
		def = RackSystem.def_of(sim, _previa.item_id)
		for predio in planta.predios:
			if predio.area.has_point(Vector2(chao.x, chao.z)):
				origem = predio.area.position
				_previa.dc = predio.id
	var tamanho := CampusSystem.footprint(def, 0, 0, _previa.rot).size
	_previa.x = roundi(chao.x - origem.x - tamanho.x / 2.0)
	_previa.z = roundi(chao.z - origem.y - tamanho.y / 2.0)
	if sim.data.get_item("campus_item", _previa.item_id).is_empty():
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
	for peca in PlantaCampus.pecas_do_movel(sim, def, _previa.x, _previa.z, _previa.rot, true):
		_previa_no.add_child(Pecas.varias(peca[0], [peca[1].translated(desloca)], [peca[2]]))
	var celulas := []
	for x in tamanho.x:
		for z in tamanho.y:
			celulas.append(Transform3D(Basis(), Vector3(_previa.x + x + 0.5, 0.0, _previa.z + z + 0.5) + desloca))
	_previa_no.add_child(Pecas.varias("celula_ok" if _previa.erro == "" else "celula_ruim", celulas))
	_desenhar_calor()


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
		var camada := PlantaCampus.camada_de_calor(GameState.sim, predio.area.position, items)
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
	if clicavel and not construindo() and get_viewport().gui_get_hovered_control() == null:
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
	var sala := PlantaCampus.sala_em(planta, camera.ponto_no_chao(tela))
	if _ruido and sala != "":
		clicou_sala.emit(sala)
		return
	var z := zona_em(tela)
	if not z.is_empty():
		clicou.emit("", z)


## Onde fica, na tela, o topo da cabeça de alguém. INF se a pessoa não está no campus.
func cabeca_na_tela(id: String) -> Vector2:
	return camera.na_tela(_gente[id].pos + Vector3(0, ALTURA_CABECA, 0)) if _gente.has(id) and not _gente[id].longe else Vector2.INF


## Onde a pessoa está, para pôr algo sobre ela. INF se não está no campus.
func onde_esta(id: String) -> Vector3:
	return _gente[id].pos if _gente.has(id) and not _gente[id].longe else Vector3.INF


## Quem da equipe está no campus agora.
func presentes() -> Array:
	return _gente.values().filter(func(g): return not g.longe and not g.info.candidato and g.id != PlantaCampus.FUNDADOR)


func enquadrar(livre: Rect2) -> void:
	if not planta.is_empty():
		camera.enquadrar(planta.limites, livre)
