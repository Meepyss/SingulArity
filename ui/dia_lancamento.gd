class_name DiaLancamento
extends Control
## Dia do lançamento: a cena, só de interface, que conta o que um modelo novo
## causou. Cinco atos em tela cheia: abertura, testes, ranking, veredito e balanço.
##
## Nada aqui muda a partida: tudo já aconteceu na simulação e vem no `relatorio`
## (ver LaunchSystem). Por isso pular a cena não custa nada ao jogador.
##
## A cena é uma lista de passos com hora marcada, e alguns abrem um ato. Pular roda
## os que faltam de uma vez, com as animações já no fim e sem som, então o balanço é
## sempre o mesmo.

signal terminou(aba: String)  # "" = voltar ao campus

const AREA := Vector2(1120, 620)   # cabe em 1600 x 900 com a interface em 125%
const ABERTURA := 3.2
const POR_TESTE := 0.95
const POR_DEGRAU := 0.3
const DEGRAU_CURTO := 0.18         # com muito rival para passar
const POR_FALA := 0.8
const LINHA := 52.0                # do ranking, com a folga
const LARGURA_RANKING := 780.0
const TOPO := 72.0                 # onde começa o conteúdo, sob o cabeçalho
const NA_TROCA := 0.25
## Um lançamento comum corre mais: são uns 15 por partida.
const RITMO_COMUM := 1.5
const NOMES_EIXO := {"public": "Público", "scientific": "Ciência", "government": "Governo"}

var relatorio: Dictionary
var pronto := false

var _palco: Control
var _pagina: Control
var _fundo := FundoLancamento.new()
var _confete := Confete.new()
var _pular: Button
var _passos: Array = []       # [[segundos, Callable, abre um ato?]], em ordem
var _tempo := 0.0
var _ritmo := 1.0
var _direto := false          # pulando: sem som, e a animação já nasce no fim
var _anims: Array[Tween] = [] # as que ainda podem estar rodando, na ordem em que nasceram


func _init(r: Dictionary) -> void:
	relatorio = r
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_fundo.abertura = 0.0
	add_child(_fundo)
	_palco = Control.new()
	_palco.mouse_filter = MOUSE_FILTER_IGNORE
	_palco.set_anchors_preset(PRESET_CENTER)
	_palco.offset_left = -AREA.x / 2.0
	_palco.offset_right = AREA.x / 2.0
	_palco.offset_top = -AREA.y / 2.0
	_palco.offset_bottom = AREA.y / 2.0
	add_child(_palco)
	add_child(_confete)
	_pular = UIKit.button("Pular", pular, "Esc")
	_pular.focus_mode = FOCUS_NONE
	_pular.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 24)
	add_child(_pular)
	_ritmo = 1.0 if festa(r) else RITMO_COMUM
	_montar_passos()


func _exit_tree() -> void:
	get_tree().root.disable_3d = false


func _process(delta: float) -> void:
	_tempo += delta * _ritmo
	while not _passos.is_empty() and _passos[0][0] <= _tempo:
		_rodar(_passos.pop_front())


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if event.keycode in [KEY_SPACE, KEY_ENTER]:
		get_viewport().set_input_as_handled()
		avancar()
	elif event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if pronto:
			terminou.emit("")
		else:
			pular()


func _gui_input(event: InputEvent) -> void:
	# Com o balanço na tela, clique fora dos botões não faz nada: sair sem querer o esconderia.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not pronto:
		avancar()


## Vai para o próximo ato; com o balanço na tela, volta ao campus.
func avancar() -> void:
	if pronto:
		terminou.emit("")
		return
	_correr_ate(func(passo): return passo[2])
	if not _passos.is_empty():
		_tempo = _passos[0][0]


## Direto para o balanço.
func pular() -> void:
	_correr_ate(func(_passo): return false)


func _correr_ate(para: Callable) -> void:
	Sons.calar()
	_direto = true
	_terminar_animacoes()
	while not _passos.is_empty() and not para.call(_passos[0]):
		_rodar(_passos.pop_front())
	_direto = false


func _rodar(passo: Array) -> void:
	passo[1].call()
	if _direto:
		_terminar_animacoes()


## Leva ao fim tudo o que está se mexendo, para quem pula não ver animação pela metade.
func _terminar_animacoes() -> void:
	var rodando := _anims
	_anims = []
	for a in rodando:
		if a.is_valid():
			a.custom_step(99.0)


# --- Ferramentas ------------------------------------------------------------------

## Animação que segue o ritmo da cena e termina na hora quando se pula.
func _anima(no: Node) -> Tween:
	var a := no.create_tween().set_speed_scale(_ritmo)
	_anims = _anims.filter(func(x): return x.is_valid())
	_anims.append(a)
	return a


func _som(nome: String, tom: float = 1.0) -> void:
	if not _direto:
		Sons.tocar(nome, tom)


func _onda(no: Control, raio: float) -> void:
	if not _direto:
		_fundo.onda(no.global_position - global_position + no.pivot_offset, raio)


## Tira a página anterior e abre a próxima no lugar.
func _virar(com_cabecalho: String = "") -> void:
	if _pagina != null:
		if _direto:
			_pagina.queue_free()
			_pagina.visible = false
		else:
			var saindo := _pagina
			var a := saindo.create_tween().set_speed_scale(_ritmo).set_parallel()
			a.tween_property(saindo, "modulate:a", 0.0, NA_TROCA)
			a.tween_property(saindo, "position:x", -60.0, NA_TROCA).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			a.chain().tween_callback(saindo.queue_free)
	_pagina = Control.new()
	_pagina.size = AREA
	_pagina.mouse_filter = MOUSE_FILTER_IGNORE
	_palco.add_child(_pagina)
	if com_cabecalho == "":
		return
	var logo := LogoLab.do_lab("player", 44)
	_pagina.add_child(logo)
	_por(UIKit.nome(relatorio.modelo.name, 26), Vector2(58, 2))
	var ato := _por(UIKit.nome(com_cabecalho, 20, UIKit.MUTED), Vector2(AREA.x - 400, 8))
	ato.size.x = 400
	ato.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _por(no: Control, onde: Vector2, pai: Control = null) -> Control:
	(pai if pai != null else _pagina).add_child(no)
	no.position = onde
	return no


## Texto de uma ou mais linhas no meio da página.
func _no_meio(l: Label, y: float) -> Label:
	_por(l, Vector2(0, y))
	l.size.x = AREA.x
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Onde começa uma lista de `alto` pixels: um pouco acima do meio do espaço livre.
static func _inicio(alto: float) -> float:
	return TOPO + maxf(0.0, AREA.y - TOPO - alto) * 0.35


## Aparece subindo um pouco.
func _surgir(no: Control, espera: float = 0.0) -> void:
	var fim := no.position.y
	no.modulate.a = 0.0
	no.position.y = fim + 18.0
	var a := _anima(no).set_parallel()
	a.tween_property(no, "modulate:a", 1.0, 0.25).set_delay(espera)
	a.tween_property(no, "position:y", fim, 0.35).set_delay(espera).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## Cresce do nada, passa um pouco do tamanho e assenta.
func _estourar(no: Control, espera: float = 0.0, dura: float = 0.45) -> Tween:
	no.scale = Vector2.ZERO
	var a := _anima(no)
	a.tween_property(no, "scale", Vector2.ONE, dura).set_delay(espera).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	return a


func _logo_no_meio(lado: int, y: float) -> LogoLab:
	var logo := LogoLab.do_lab("player", lado)
	_por(logo, Vector2((AREA.x - lado) / 2.0, y))
	logo.pivot_offset = Vector2(lado, lado) / 2.0
	return logo


func _letreiro(texto: String, tamanho: int, cor: Color, y: float, espera: float) -> void:
	var l := LetreiroAnimado.new(texto, tamanho, cor, Vector2(AREA.x, 110))
	l.t = 0.0
	_por(l, Vector2(0, y))
	_anima(l).tween_property(l, "t", 1.0, 0.8).set_delay(espera)


# --- Roteiro ----------------------------------------------------------------------

func _montar_passos() -> void:
	var r := relatorio
	_passos.append([0.0, _abertura, true])
	var t := ABERTURA
	_passos.append([t, _abrir_testes, true])
	t += 0.4
	for i in r.benchmarks.size():
		_passos.append([t, _correr_teste.bind(i), false])
		t += POR_TESTE
	t += 1.0
	if not r.ranking.is_empty():
		_passos.append([t, _subir_no_ranking, true])
		t += 0.9 + _degraus() * _por_degrau() + 1.4
	_passos.append([t, _veredito, true])
	t += 3.4 if festa(r) else 2.4
	_passos.append([t, _abrir_balanco, true])
	t += 0.4
	if not r.manchetes.is_empty():
		_passos.append([t, _jornal, false])
		t += 1.1
	for i in r.reacoes.size():
		_passos.append([t, _fala.bind(i), false])
		t += POR_FALA
	_passos.append([t + 0.2, _numeros, false])


## Lançamento que merece confete e o ritmo mais lento.
static func festa(r: Dictionary) -> bool:
	return r.recorde or r.primeiro or not r.marcos.is_empty()


## Quantos rivais o modelo deixa para trás.
func _degraus() -> int:
	return relatorio.labs - relatorio.posicao


func _por_degrau() -> float:
	return POR_DEGRAU if _degraus() <= 4 else DEGRAU_CURTO


# --- Ato 1: abertura --------------------------------------------------------------

func _abertura() -> void:
	_virar()
	_som("abertura")
	var papel := _anima(_fundo)
	papel.tween_property(_fundo, "abertura", 1.0, 0.7).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	papel.tween_callback(func(): get_tree().root.disable_3d = true)  # o campus está coberto: não gasta vídeo
	_anima(_fundo).tween_property(_fundo, "ligada", 1.0, 1.8).set_delay(0.5)
	var logo := _logo_no_meio(150, 90)
	_estourar(logo, 0.6, 0.6).parallel().tween_callback(func():
		_som("batida")
		_onda(logo, 460.0)).set_delay(0.75)
	_surgir(_no_meio(UIKit.nome("%s apresenta" % GameState.sim.state.company_name, 20, UIKit.MUTED), 268), 1.1)
	_letreiro(relatorio.modelo.name, 96, UIKit.TITLE, 310, 1.35)
	_anima(_pagina).tween_callback(func():
		_som("batida")
		_fundo.pulsar()).set_delay(1.9)
	_surgir(_no_meio(UIKit.label("%s%s" % [_hoje(), " · pesos abertos" if relatorio.aberto else ""], 16, UIKit.MUTED), 436), 2.1)


func _hoje() -> String:
	return UIKit.date_br(GameState.sim.clock.date.to_iso())


# --- Ato 2: testes ----------------------------------------------------------------

func _abrir_testes() -> void:
	_virar("Testes")
	_anima(_fundo).tween_property(_fundo, "brilho", 0.28, 0.4)


func _correr_teste(i: int) -> void:
	var teste: Dictionary = relatorio.benchmarks[i]
	var pista := PistaTeste.new(teste, AREA.x)
	_por(pista, Vector2(0, _inicio(relatorio.benchmarks.size() * PistaTeste.ALTURA) + i * PistaTeste.ALTURA))
	_surgir(pista)
	pista.contra.modulate.a = 0.0
	if pista.rival != null:
		pista.ultrapassou.connect(_tombar.bind(pista.rival))
	var a := _anima(pista)
	a.tween_property(pista, "valor", float(teste.nota), 0.9).set_delay(0.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	a.tween_callback(func():
		if teste.venceu:
			_som("nota", Sons.degrau(relatorio.benchmarks.slice(0, i).filter(func(b): return b.venceu).size()))
			if not _direto:
				_fundo.pulsar()
		else:
			_som("nota_baixa"))
	a.tween_property(pista.contra, "modulate:a", 1.0, 0.15)


func _tombar(rival: Control) -> void:
	var a := _anima(rival).set_parallel()
	a.tween_property(rival, "rotation_degrees", -28.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	a.tween_property(rival, "modulate:a", 0.45, 0.35)


# --- Ato 3: ranking ---------------------------------------------------------------

## O modelo entra por baixo e troca de lugar com cada rival que passou.
func _subir_no_ranking() -> void:
	_virar("Ranking dos labs")
	var x := (AREA.x - LARGURA_RANKING) / 2.0
	var linhas: Array[LinhaRanking] = []
	var rivais: Array = relatorio.ranking
	var y := _inicio((rivais.size() + 1) * LINHA)
	var maior := maxf(float(relatorio.modelo.capability), rivais[0].nota)
	for i in rivais.size():
		var l := LinhaRanking.new(rivais[i].lab_id, rivais[i].lab, rivais[i].nota, maior)
		_por(l, Vector2(x, y + i * LINHA))
		l.lugar = i + 1
		_surgir(l, i * 0.05)
		linhas.append(l)
	var seu := LinhaRanking.new("player", relatorio.modelo.name, float(relatorio.modelo.capability), maior)
	_por(seu, Vector2(x, y + rivais.size() * LINHA))
	seu.lugar = rivais.size() + 1
	seu.z_index = 1
	seu.modulate.a = 0.0
	var a := _anima(seu)
	a.tween_property(seu, "modulate:a", 1.0, 0.25).set_delay(0.45)
	a.tween_interval(0.2)
	var dura := _por_degrau()
	for k in _degraus():
		var lugar := rivais.size() - 1 - k
		a.tween_callback(func():
			_som("nota", Sons.degrau(k))
			seu.lugar = lugar + 1
			linhas[lugar].lugar = lugar + 2
			linhas[lugar].passado = true)
		a.tween_property(seu, "position:y", y + lugar * LINHA, dura).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		a.parallel().tween_property(linhas[lugar], "position:y", y + (lugar + 1) * LINHA, dura).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if _degraus() == 0:
		# Tenta passar o de cima e volta: o último lugar também tem o seu movimento.
		a.tween_property(seu, "position:y", seu.position.y - 16.0, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		a.tween_callback(_som.bind("nota_baixa"))
		a.tween_property(seu, "position:y", seu.position.y, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	else:
		a.tween_callback(func():
			_som("batida")
			_onda(seu, 520.0)
			if not _direto:
				_fundo.pulsar())
	a.tween_property(seu, "scale", Vector2(1.04, 1.04), 0.1)
	a.tween_property(seu, "scale", Vector2.ONE, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


# --- Ato 4: veredito --------------------------------------------------------------

func _veredito() -> void:
	_virar()
	var r := relatorio
	var alegre := festa(r)
	_anima(_fundo).tween_property(_fundo, "brilho", 0.6, 0.3)
	if alegre:
		_fundo.centro = Vector2(0.5, 0.5 - (AREA.y / 2.0 - 160.0) / maxf(size.y, 1.0))
		_anima(_fundo).tween_property(_fundo, "raios", 1.0, 0.6)
	var logo := _logo_no_meio(140, 90)
	_estourar(logo, 0.1)
	var frase := frase_do_veredito(r)
	_letreiro(frase[0], 80, UIKit.GOOD if r.recorde else UIKit.TITLE, 250, 0.3)
	_surgir(_no_meio(UIKit.label(frase[1], 20), 372), 0.9)
	var medalhas := CenterContainer.new()
	medalhas.size = Vector2(AREA.x, 60)
	medalhas.mouse_filter = MOUSE_FILTER_IGNORE
	_por(medalhas, Vector2(0, 430))
	medalhas.pivot_offset = medalhas.size / 2.0
	var fila := UIKit.hbox(14)
	medalhas.add_child(fila)
	for m in r.marcos:
		var placa := PanelContainer.new()
		placa.add_theme_stylebox_override("panel", UIKit.card_box())
		placa.add_child(UIKit.nome("Marco histórico: %s" % m.name, 16, UIKit.ACCENT))
		fila.add_child(placa)
	_estourar(medalhas, 1.2)
	_anima(_pagina).tween_callback(func():
		_som("fanfarra" if alegre else "acorde")
		_som("palmas")
		_onda(logo, 640.0 if alegre else 380.0)
		if alegre and not _direto:
			_fundo.pulsar()
			_confete.soltar()).set_delay(0.45)


## [título, linha de baixo] sobre a posição do modelo entre os labs.
static func frase_do_veredito(r: Dictionary) -> Array:
	if r.recorde:
		return ["Novo recorde", "O modelo mais capaz do mundo, à frente de %s." % ("outro lab" if r.labs == 2 else "outros %d labs" % (r.labs - 1))]
	if r.labs == 1:
		return ["O primeiro do ranking", "Nenhum outro lab publicou um modelo ainda."]
	var lugar := "%dº entre %d labs" % [r.posicao, r.labs]
	if r.primeiro:
		return ["O primeiro modelo do lab", "Estreia em %s." % lugar]
	return [lugar, "É o melhor modelo que o lab já fez." if r.recorde_seu else "Menos capaz que outro modelo seu."]


# --- Ato 5: balanço ---------------------------------------------------------------

const BALAO_X := 500.0
const BALAO_ALTO := 122.0

func _abrir_balanco() -> void:
	_virar(frase_do_veredito(relatorio)[0])
	var a := _anima(_fundo).set_parallel()
	a.tween_property(_fundo, "brilho", 0.28, 0.4)
	a.tween_property(_fundo, "raios", 0.0, 0.4)
	var com_rival: Array = relatorio.benchmarks.filter(func(b): return b.rival >= 0.0)
	if not com_rival.is_empty():
		var venceu := com_rival.filter(func(b): return b.venceu).size()
		var l := _por(UIKit.muted("Abaixo do melhor rival em todos os testes" if venceu == 0 else "Melhor que os rivais em %d de %d testes" % [venceu, com_rival.size()], 14), Vector2(AREA.x - 500, 40))
		l.size.x = 500
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## O jornal chega girando e para meio torto.
func _jornal() -> void:
	var j := Jornal.new(relatorio.manchetes, _hoje())
	_por(j, Vector2(6, TOPO + 24.0))
	_som("giro")
	j.scale = Vector2(0.05, 0.05)
	j.rotation = -TAU * 2.0
	var a := _anima(j)
	a.tween_property(j, "scale", Vector2.ONE, 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	a.parallel().tween_property(j, "rotation", deg_to_rad(-2.5), 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	a.tween_callback(func(): _som("batida"))


## O rival digita e responde.
func _fala(i: int) -> void:
	var r: Dictionary = relatorio.reacoes[i]
	var y := TOPO + 14.0 + i * BALAO_ALTO
	var logo := _por(LogoLab.do_lab(r.lab_id, 44), Vector2(BALAO_X, y))
	logo.pivot_offset = Vector2(22, 22)
	_estourar(logo, 0.0, 0.3)
	var balao := PanelContainer.new()
	balao.add_theme_stylebox_override("panel", UIKit.card_box())
	var dentro := UIKit.vbox(0)
	balao.add_child(dentro)
	dentro.add_child(UIKit.muted(r.lab, 13))
	dentro.add_child(UIKit.wrap("“%s”" % r.texto, 16, UIKit.TEXT))
	if r.data != "":
		var aviso := UIKit.hbox(6)
		aviso.add_child(UIKit.level_mark("warning"))
		aviso.add_child(UIKit.label("Antecipou o próximo modelo para %s" % UIKit.month_br(r.data.left(7)), 13))
		dentro.add_child(aviso)
	_por(balao, Vector2(BALAO_X + 58.0, y))
	# O texto só sabe quantas linhas ocupa depois de ter largura; aí o balão encolhe.
	var largura := AREA.x - balao.position.x
	balao.size = Vector2(largura, 0)
	dentro.minimum_size_changed.connect(func(): balao.set_deferred("size", Vector2(largura, 0)))
	balao.pivot_offset = Vector2(0, 22)
	var pontos := Digitando.new()
	_por(pontos, balao.position)
	_estourar(pontos, 0.1, 0.2)
	_estourar(balao, 0.6, 0.3)
	_anima(pontos).tween_callback(func():
		pontos.visible = false
		_som("carta")).set_delay(0.6)


## O que mudou no lab, e para onde ir agora.
func _numeros() -> void:
	pronto = true
	_pular.visible = false
	var y := AREA.y - 116.0
	var traco := _por(HSeparator.new(), Vector2(0, y))
	traco.size.x = AREA.x
	_surgir(traco)
	var itens := mudancas(relatorio)
	for i in itens.size():
		var par := Control.new()
		_por(par, Vector2(i * 150.0, y + 14.0))
		_por(UIKit.muted(itens[i][0], 14), Vector2.ZERO, par)
		var v: Label = _por(UIKit.nome("", 26, UIKit.GOOD if itens[i][1] > 0.0 else UIKit.BAD), Vector2(0, 20), par)
		var contar := func(x: float): v.text = "%s%s" % ["+" if itens[i][1] > 0.0 else "", UIKit.num(x)]
		contar.call(0.0)
		_surgir(par, i * 0.12)
		_anima(v).tween_method(contar, 0.0, float(itens[i][1]), 0.7).set_delay(i * 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var pe := UIKit.hbox(12)
	pe.alignment = BoxContainer.ALIGNMENT_END
	pe.add_child(UIKit.button("Definir o preço", func(): terminou.emit("Mercado"), "Abre a aba Mercado"))
	pe.add_child(UIKit.button("Voltar ao campus", func(): terminou.emit(""), "Espaço"))
	for b in pe.get_children():
		b.focus_mode = FOCUS_NONE
	_por(pe, Vector2(AREA.x - 420, y + 28.0))
	pe.size.x = 420
	_surgir(pe, 0.2)


## [[nome, delta]] do que o lançamento mexeu. O que não mudou não aparece.
static func mudancas(r: Dictionary) -> Array:
	var out := [["Holofote", float(r.holofote)]]
	for eixo in NOMES_EIXO:
		out.append([NOMES_EIXO[eixo], float(r.reputacao[eixo])])
	return out.filter(func(i): return absf(i[1]) >= 0.05)


## Uma linha do ranking: lugar, logo, nome e capacidade em barra e número.
class LinhaRanking:
	extends Control

	const ALTO := 44.0
	const BARRA_X := 330.0
	const NUMERO := 90.0

	var lugar := 0:
		set(v):
			lugar = v
			_lugar.text = "%dº" % v
	var passado := false:
		set(v):
			passado = v
			queue_redraw()
	var _lab: String
	var _parte: float
	var _lugar := UIKit.nome("", 20)

	func _init(lab_id: String, nome: String, nota: float, maior: float) -> void:
		_lab = lab_id
		_parte = nota / maxf(maior, 1.0)
		size = Vector2(LARGURA_RANKING, ALTO)
		pivot_offset = size / 2.0
		mouse_filter = MOUSE_FILTER_IGNORE
		_dentro(_lugar, 14, 40)
		var logo := LogoLab.do_lab(lab_id, 30)
		add_child(logo)
		logo.position = Vector2(58, (ALTO - 30.0) / 2.0)
		var l := UIKit.nome(nome, 20, UIKit.ACCENT if lab_id == "player" else UIKit.TEXT)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_dentro(l, 100, BARRA_X - 112.0)
		var n := UIKit.nome(UIKit.num(nota), 20)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_dentro(n, LARGURA_RANKING - NUMERO - 14.0, NUMERO)

	func _dentro(l: Label, x: float, largura: float) -> void:
		add_child(l)
		l.position = Vector2(x, 0)
		l.size = Vector2(largura, ALTO)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	func _draw() -> void:
		var caixa := UIKit.card_box()
		if _lab == "player":
			caixa.border_color = UIKit.lab_color("player")
			caixa.set_border_width_all(2)
		draw_style_box(caixa, Rect2(Vector2.ZERO, size))
		var barra := Rect2(BARRA_X, ALTO / 2.0 - 5.0, LARGURA_RANKING - BARRA_X - NUMERO - 28.0, 10.0)
		draw_rect(barra, UIKit.LINE)
		draw_rect(Rect2(barra.position, Vector2(barra.size.x * _parte, barra.size.y)), Color(UIKit.lab_color(_lab), 0.5 if passado else 1.0))


## Três pontos de quem está escrevendo.
class Digitando:
	extends Control

	var _t := 0.0

	func _init() -> void:
		size = Vector2(76, 44)
		pivot_offset = Vector2(0, 22)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		draw_style_box(UIKit.card_box(), Rect2(Vector2.ZERO, size))
		for i in 3:
			draw_circle(Vector2(22 + i * 16, 22 - 4.0 * maxf(0.0, sin(_t * 9.0 - i * 0.9))), 4.0, UIKit.MUTED, true, -1.0, true)
