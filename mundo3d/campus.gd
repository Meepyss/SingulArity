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
const RITMO := [1.0, 2.0, 5.0]     # as pessoas apressam com o relógio, sem acompanhar os dias
const FOLGA := 0.5                 # parte da atividade que o caminho pode tomar
const PRESSA := [1.5, 2.0, 2.0]    # quanto alguém aperta o passo para caber nessa parte, por velocidade
const PASSADA := 1.25              # metros por ciclo de duas pernas
const PASSADA_MAX := 6.0           # m/s a partir dos quais as pernas não aceleram mais
const SAIDAS := 0.5                # horas em que as saídas de casa se espalham quando não há tempo de sobra
const VOLTA := 1.25                # caminho de verdade sobre a linha reta, para saber a que horas sair de casa
const ORCAMENTO := 3000            # microssegundos por quadro para achar caminhos
const PASSO_MAX := 0.15           # metros por vez, para o desvio enxergar quem está no meio
const MEIA_PORTA := 0.24          # do meio da porta até o meio de cada lado dela
const ENTRE_PASSAGENS := 1.35     # metros que quem foi antes anda até o próximo ir
const DESVIO := 0.35               # metros que cada um anda fora da linha dos outros
const SENTAR := 0.35               # segundos para sentar ou levantar
const ACENO := 1.3
const ALCANCE_ACENO := 7.0         # a que distância da porta alguém responde ao bom-dia
const MOCHILA_CHAO := Vector3(0.62, -0.555, 0.12)  # ao lado da cadeira, no espaço de quem senta
const PRATO_NA_MESA := Vector3(0.0, 0.75, 0.42)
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
var pensamentos: Pensamentos
var cursor := Vector2.ZERO         # último ponto da tela em que o mouse esteve sobre o mundo

var _pecas: Node3D
var _gente_no: Node3D
var _gente := {}                   # id -> estado de movimento
var _ordem: Array = []             # ids na ordem do dia, para a vez na porta não ser sempre dos mesmos
var _dia_da_ordem := -1
var _multidao := Multidao.new()
var _passagens := {}               # [vem da rua, lado] -> `_tempo` em que o próximo pode ir
var _malhas := {}                  # peça -> MultiMesh das pessoas
var _donos := {}                   # peça -> quem ocupa cada cópia à vista, em ordem
var _avisos: Array = []            # [{id, peca, indice}]
var _malhas_pecas := {}            # peça -> MultiMesh do que é fixo
var _surgindo := {}                # id do móvel -> segundos que faltam
var _pousando := {}                # os que já existiam e só trocaram de lugar
var _letreiro: Label3D
var _previa := {}                  # {item_id, rot, movendo, guardado, dc, x, z, erro}; `dc` só em peça de datacenter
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
	pensamentos = Pensamentos.new()
	add_child(pensamentos)
	camera.girou.connect(atualizar)


# --- Estado -----------------------------------------------------------------------

## Partida nova ou carregada: todo mundo já aparece no lugar.
func reiniciar() -> void:
	soltar()
	_surgindo.clear()
	_pousando.clear()
	movel_escolhido = ""
	_gente.clear()
	pensamentos.limpar()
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
	pensamentos.conferir()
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
			g = {"id": id, "pos": _esquina(id), "giro": 0.0, "rota": [], "fazer": Rotina.CASA, "alvo": {}, "longe": true, "andou": 0.0, "tela": -1,
				"passo": 1.0, "espera": 0.0, "acena": 0.0, "mochila": true, "levando": false, "visita": "", "vindo": false, "entrada": 0.0,
				"fora": false, "cede": 0.0, "parado": 0.0, "quieto": 0.0, "vai": Vector3.ZERO, "na_vez": false}
			_gente[id] = g
		elif g.info.posto == novo.posto and g.fazer == Rotina.TRABALHO and g.info.lugar != novo.lugar:
			# O prédio cresceu ou a fila andou: a pessoa vai junto, sem caminhada.
			g.merge({"pos": novo.lugar, "giro": novo.giro, "rota": [], "alvo": novo}, true)
		if g.has("info") and g.info.posto != novo.posto:
			g.na_vez = false  # contratado ou com mesa nova: na pausa, aparece no lugar
		g.info = novo
		g.agenda = []  # contratação, ritmo de trabalho e móveis mudam o dia
	_dia_da_ordem = -1
	_montar_gente()
	_seguir_agendas(primeira)
	for id in _gente:
		_posicionar(_gente[id])


## Quem estava no meio do caminho desvia do móvel novo em vez de atravessá-lo.
func _refazer_rotas() -> void:
	for g in _gente.values():
		g.refazer = not g.rota.is_empty()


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
	var inicio := Time.get_ticks_usec()
	if dia != _dia_da_ordem or _ordem.size() != _gente.size():
		_ordenar(dia)
	for id in _ordem:
		if not direto and not relogio.paused and Time.get_ticks_usec() - inicio > ORCAMENTO:
			break  # o resto da equipe decide no próximo quadro
		var g: Dictionary = _gente[id]
		if g.get("refazer", false):
			g.refazer = false
			if not g.rota.is_empty():
				g.rota = _rota(g.pos, g.alvo.lugar, g.id)
				g.fora = false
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
		if g.longe != (a.fazer == Rotina.CASA) and not direto:
			# Uma pausa no meio da chegada não põe na mesa quem ainda espera a vez em casa.
			g.na_vez = g.na_vez if relogio.paused else not _vez_de_passar(g)
			if g.na_vez:
				g.ate = -1.0
				continue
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
			g.rota = rota
			g.fora = false
			if g.longe:
				_multidao.entrar(g)
			g.passo = pressa if a.fazer == Rotina.CASA else clampf(passo, 1.0, pressa)
			g.espera = SENTAR if levanta else 0.0
			g.longe = false
	_agora = tempo


func _ordenar(dia: int) -> void:
	_dia_da_ordem = dia
	_ordem = _gente.keys()
	_ordem.sort_custom(func(a, b): return Rotina._parte(a, -1 - dia) < Rotina._parte(b, -1 - dia))


## De manhã e no fim do dia, um de cada vez por lado da porta: ela dá conta, e a
## equipe não vira multidão. Quem espera ainda está em casa, ou na mesa.
func _vez_de_passar(g: Dictionary) -> bool:
	var chave := [g.longe, signf(_esquina(g.id).x - planta.porta.x)]
	if _tempo < _passagens.get(chave, 0.0):
		return false
	var espera: float = ENTRE_PASSAGENS / _velocidade() / PRESSA[clampi(GameState.sim.clock.speed_index, 0, PRESSA.size() - 1)]
	# Conta da vez marcada, não do quadro em que ela foi vista: em 3x a sobra dobraria a fila.
	_passagens[chave] = maxf(_passagens.get(chave, 0.0), _tempo - espera) + espera
	return true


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
	g.agenda[0][0] = minf(entrada, maxf(relogio.day_start + Rotina._parte(g.id, -1 - int(g.dia)) * SAIDAS, entrada - caminho / _velocidade() / por_hora))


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
	for i in livres.size():
		var v: Dictionary = livres[(h / 100 + i) % livres.size()]
		if planta.caminhos.chega(v.lugar):
			return v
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
		if planta.caminhos.livre(onde) and PlantaCampus.sala_em(planta, onde) == PlantaCampus.sala_em(planta, o.info.lugar) and not visita:
			var d: Vector3 = o.info.lugar - onde
			return {"lugar": onde, "giro": rad_to_deg(atan2(d.x, d.z)), "sentado": false, "gesto": Pecas.Gesto.CONVERSAR, "colega": o.id}
	return {}


## Ponto da calçada em que a pessoa some de vista, sempre do mesmo lado.
func _esquina(id: String) -> Vector3:
	var h := hash(id)
	return planta.porta + Vector3(PlantaCampus.ESQUINA * (1.0 if h % 2 == 0 else -1.0), 0, 0.3 + h / 100 % 4 * 0.5)


func _chegar(g: Dictionary) -> void:
	g.rota = []
	g.pos = g.alvo.lugar
	g.giro = g.alvo.giro
	g.longe = g.alvo.has("rua")
	g.passo = 1.0
	g.merge({"fora": false, "cede": 0.0, "parado": 0.0, "quieto": 0.0, "vai": Vector3.ZERO}, true)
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
	if not dentro_de and not dentro_ate:
		return [ate]
	# Quem vem ou vai pela direita usa a direita da porta: cabem dois por vez.
	var porta: Vector3 = planta.porta + Vector3(MEIA_PORTA * signf((ate if dentro_de else de).x - planta.porta.x), 0, 0)
	var r := _desviando(de if dentro_de else porta, ate if dentro_ate else porta, id)
	if not dentro_de:
		r.push_front(porta)
	if not dentro_ate:
		r.append(ate)
	return r


func _dentro(p: Vector3) -> bool:
	return planta.escritorio.has_point(Vector2(p.x, p.z))


## Cada um anda um pouco fora da linha dos outros: a equipe não vira fila indiana.
func _desviando(de: Vector3, ate: Vector3, id: String) -> Array:
	return planta.caminhos.rota(de, ate, Vector3(Rotina._parte(id, 20) - 0.5, 0, Rotina._parte(id, 21) - 0.5) * 2.0 * DESVIO)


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
	var andando: bool = not g.rota.is_empty() and not levantando and g.quieto < 0.15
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
	var aqui: bool = not g.longe and not _na_mesa_movida(g)
	_mostrar(g, "avatar_em_pe", aqui and not sentado, t, dados)
	_mostrar(g, "avatar_sentado", aqui and sentado, t, dados)
	for peca in g.camadas:
		_mostrar(g, peca, aqui, t.translated_local(Vector3(0, 0.03 if sentado else 0.0, 0)), g.cor)
	if _malhas.has("caneca"):
		_mostrar(g, "caneca", aqui and gesto in [Pecas.Gesto.CANECA, Pecas.Gesto.CARREGAR], t, dados)
	if _malhas.has("refeicao"):
		var come: bool = sentado and g.fazer == Rotina.REFEICAO and g.alvo.has("prato")
		_mostrar(g, "refeicao", come, Transform3D(t.basis, g.alvo.prato) if come else t, g.cor)
	if _malhas.has("mochila"):
		var posto := Transform3D(Basis(Vector3.UP, deg_to_rad(g.info.giro)), g.info.lugar)
		_mostrar(g, "mochila", aqui, t if g.mochila else posto.translated_local(MOCHILA_CHAO), g.cor)
	_acender_tela(g, sentado and g.fazer == Rotina.TRABALHO)


func _gesto(g: Dictionary, andando: bool, sentado: bool) -> Pecas.Gesto:
	if andando:
		if g.acena > 0.0:
			return Pecas.Gesto.ACENAR
		return Pecas.Gesto.CARREGAR if g.levando else Pecas.Gesto.ANDAR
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
	if passou > 0.0:
		_multidao.situar(_gente)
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
	pensamentos.passar(self, passou)
	_animar_moveis(delta)
	_atualizar_previa()
	_mover_mao(delta)
	_apontar()
	_realcar()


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
	# No 3x um quadro vale quase meio metro: em passos menores ninguém pula por cima de ninguém.
	var partes := ceili(falta / PASSO_MAX)
	var antes: Vector3 = g.pos
	for i in partes:
		_dar_passo(g, falta / partes, passou / partes)
		if g.rota.is_empty():
			break
	var d: Vector3 = g.pos - antes
	d.y = 0.0
	g.andou += minf(d.length(), PASSADA_MAX * passou)
	g.quieto = 0.0 if d.length() > falta * 0.2 else g.quieto + passou
	if d.length() > falta * 0.2:
		g.giro = rad_to_deg(lerp_angle(deg_to_rad(g.giro), atan2(d.x, d.z), 1.0 - exp(-VIRADA * passou * RITMO[clampi(GameState.sim.clock.speed_index, 0, 2)])))
	if g.rota.is_empty():
		_chegar(g)
	_posicionar(g)


## Um passo rumo ao próximo ponto da rota, desviando de quem estiver no caminho.
func _dar_passo(g: Dictionary, falta: float, passou: float) -> void:
	if g.rota.size() > 1 and _ja_passou(g):
		_proximo_ponto(g)
	g.pos = _multidao.passo(g, falta, passou, falta / maxf(passou, 0.0001), planta.caminhos)
	if g.pos.is_equal_approx(g.rota[0]):
		_proximo_ponto(g)
	elif g.fora and not planta.caminhos.tapado(g.rota[0]) and not planta.caminhos.desimpedido(g.pos, g.rota[0]):
		g.refazer = true  # o desvio pôs um móvel entre a pessoa e a rota


func _proximo_ponto(g: Dictionary) -> void:
	var ponto: Vector3 = g.rota.pop_front()
	g.fora = g.pos != ponto
	if is_equal_approx(ponto.z, planta.porta.z) and _chegando(g):
		_cumprimentar(g)


## Quem desviou de alguém não precisa voltar para pisar na quina da rota.
func _ja_passou(g: Dictionary) -> bool:
	var quina: Vector3 = g.rota[0]
	if g.pos.distance_to(quina) > 1.2 or (g.rota.size() == 2 and planta.caminhos.tapado(g.rota[1])):
		return false
	return (g.pos.distance_to(quina) < 0.5 or (g.pos - quina).dot(g.rota[1] - quina) > 0.0) and planta.caminhos.desimpedido(g.pos, g.rota[1])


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


## Id do móvel do inventário que está na mão, ou "".
func guardado_na_mao() -> String:
	return _previa.get("guardado", "")


## Põe um item na mão. `movendo` é o id do móvel que está mudando de lugar. Com
## `pelo_cursor`, ele continua preso no ponto em que o jogador o pegou.
func segurar(item_id: String, rot: int = 0, movendo: String = "", pelo_cursor: bool = false) -> void:
	soltar()
	_previa = {"item_id": item_id, "rot": rot, "movendo": movendo, "x": 0, "z": 0, "dc": "", "erro": "", "desenho": "", "pega": Vector2.ZERO, "guardado": ""}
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


## Põe na mão um móvel do inventário: não custa nada e não é compra.
func segurar_guardado(it: Dictionary, rot: int = 0) -> void:
	segurar(it.item_id, rot)
	_previa.guardado = it.id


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
	_previa = {"item_id": "sala:" + funcao, "sala": funcao, "rot": 0, "movendo": "", "guardado": "", "inicio": null, "area": Rect2i(), "dc": "", "erro": "", "desenho": ""}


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
	if _previa.movendo == "" and _previa.guardado == "" and int(def.price) > 0:
		partes.append(UIKit.money(def.price))
	if not def.has("serves"):
		return " · ".join(partes + ["R gira"])
	var perto := RoomSystem.served_at(sim, Rect2(CampusSystem.footprint(def, _previa.x, _previa.z, _previa.rot)).get_center())
	partes.append("atende %d de %d" % [mini(perto, int(def.serves)), sim.state.employees.size()])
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
		if _previa.erro == "" and _previa.movendo == "" and _previa.guardado == "":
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


## Onde a pessoa está, para pôr algo sobre ela. INF se não está no campus.
func onde_esta(id: String) -> Vector3:
	return _gente[id].pos if _gente.has(id) and not _gente[id].longe else Vector3.INF


## Quem da equipe está no campus agora.
func presentes() -> Array:
	return _gente.values().filter(func(g): return not g.longe and not g.info.candidato and g.id != PlantaCampus.FUNDADOR)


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
