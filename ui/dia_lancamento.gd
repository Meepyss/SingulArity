class_name DiaLancamento
extends Control
## Dia do lançamento: a cena que conta o que um modelo novo causou. O campus mostra
## o palco e a equipe; o painel à direita revela os testes um a um, a posição no
## ranking, a imprensa, os rivais e o balanço.
##
## Nada aqui muda a partida: tudo já aconteceu na simulação e vem no `relatorio`
## (ver LaunchSystem). Por isso pular a cena não custa nada ao jogador.
##
## A cena é uma lista de passos com hora marcada. Pular roda os que faltam de uma
## vez, sem som nem animação, então o fim é sempre o mesmo.

signal terminou(aba: String)  # "" = voltar ao campus

const LARGURA := 480.0
const MARGEM := 24.0
const ENTRADA := 0.25
const ABERTURA := 2.0          # a equipe chega
const POR_TESTE := 0.85
const VEREDITO := 2.2
const POR_FALA := 0.7
## Lançamento que não é o primeiro nem recorde do próprio lab passa mais rápido.
const RITMO_COMUM := 1.6
const NOMES_EIXO := {"public": "Público", "scientific": "Ciência", "government": "Governo"}

var relatorio: Dictionary
var pronto := false

var _campus: Campus
var _corpo: VBoxContainer
var _pular: Button
var _passos: Array = []  # [[segundos, Callable]], em ordem
var _tempo := 0.0
var _ritmo := 1.0
var _direto := false     # pulando: sem som nem animação


func _init(r: Dictionary, campus: Campus) -> void:
	relatorio = r
	_campus = campus
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var painel := PanelContainer.new()
	painel.add_theme_stylebox_override("panel", Janela.moldura())
	painel.set_anchors_preset(PRESET_CENTER_RIGHT)
	painel.grow_horizontal = GROW_DIRECTION_BEGIN
	painel.grow_vertical = GROW_DIRECTION_BOTH
	painel.offset_right = -MARGEM
	painel.offset_left = -MARGEM - LARGURA
	painel.custom_minimum_size.x = LARGURA
	painel.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(painel)
	var margem := MarginContainer.new()
	margem.mouse_filter = MOUSE_FILTER_IGNORE
	for lado in ["left", "right", "top", "bottom"]:
		margem.add_theme_constant_override("margin_" + lado, 12)
	painel.add_child(margem)
	var caixa := UIKit.vbox(14)
	margem.add_child(caixa)
	caixa.add_child(UIKit.label("Dia do lançamento", 14, UIKit.ACCENT))
	var nome := UIKit.nome(relatorio.modelo.name, 26)
	nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caixa.add_child(nome)
	_corpo = UIKit.vbox(14)
	caixa.add_child(_corpo)
	_pular = UIKit.button("Pular", avancar, "Espaço")
	_pular.focus_mode = FOCUS_NONE
	_pular.size_flags_horizontal = SIZE_SHRINK_END
	caixa.add_child(_pular)
	_ritmo = 1.0 if relatorio.primeiro or relatorio.recorde or relatorio.recorde_seu or not relatorio.marcos.is_empty() else RITMO_COMUM
	_montar_passos()


func _ready() -> void:
	var tela := get_viewport_rect().size
	_campus.subir_palco(relatorio.modelo.name, Rect2(0, 0, tela.x - LARGURA - MARGEM * 2, tela.y))
	Sons.tocar("abertura")


func _process(delta: float) -> void:
	_tempo += delta * _ritmo
	while not _passos.is_empty() and _passos[0][0] <= _tempo:
		_passos.pop_front()[1].call()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		avancar()


func _gui_input(event: InputEvent) -> void:
	# Clique fora dos botões só pula: sair sem querer esconderia o balanço.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not pronto:
		avancar()


## Pula para o balanço; com ele na tela, volta ao campus.
func avancar() -> void:
	if pronto:
		terminou.emit("")
		return
	Sons.calar()
	_direto = true
	while not _passos.is_empty():
		_passos.pop_front()[1].call()
	_direto = false


# --- Roteiro ----------------------------------------------------------------------

func _montar_passos() -> void:
	var t := ABERTURA
	var linhas := UIKit.vbox(10)
	_corpo.add_child(linhas)
	var vitorias := 0
	for b in relatorio.benchmarks:
		_passos.append([t, _revelar_teste.bind(linhas, b, vitorias)])
		if b.venceu:
			vitorias += 1
		t += POR_TESTE
	t += 0.35
	_passos.append([t, _veredito])
	t += VEREDITO
	_passos.append([t, _virar])
	t += 0.3
	for m in relatorio.manchetes:
		_passos.append([t, _manchete.bind(m)])
		t += POR_FALA
	for r in relatorio.reacoes:
		_passos.append([t, _fala.bind(r)])
		t += POR_FALA
	_passos.append([t, _balanco])


func _revelar_teste(linhas: VBoxContainer, b: Dictionary, vitorias: int) -> void:
	var linha := UIKit.vbox(3)
	var topo := UIKit.hbox(8)
	topo.add_child(UIKit.label(b.nome, 16))
	topo.add_child(UIKit.spacer())
	var nota := UIKit.label("", 20)
	nota.add_theme_font_override("font", UIKit.number_font)
	topo.add_child(nota)
	linha.add_child(topo)
	var barra := BarraNota.new(b.rival)
	linha.add_child(barra)
	var contra := UIKit.hbox(6)
	if b.rival < 0.0:
		contra.add_child(UIKit.muted("Nenhum rival fez este teste"))
	else:
		if b.venceu:
			contra.add_child(UIKit.level_mark("success"))
		contra.add_child(UIKit.muted("%s %s, com %s" % ["Passou o melhor rival:" if b.venceu else "Melhor rival:", b.rival_nome, UIKit.num(b.rival)]))
	linha.add_child(contra)
	linhas.add_child(linha)
	var mostrar := func(v: float):
		nota.text = UIKit.num(v)
		barra.valor = v
	if _direto:
		mostrar.call(b.nota)
		return
	_entrar(linha)
	contra.modulate.a = 0.0
	mostrar.call(0.0)
	var anim := linha.create_tween()
	anim.tween_method(mostrar, 0.0, float(b.nota), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	anim.tween_property(contra, "modulate:a", 1.0, 0.12)
	anim.parallel().tween_callback(func():
		if b.venceu:
			Sons.tocar("nota", Sons.degrau(vitorias))
			_campus.comemorar(0.35, 0.6)
		else:
			Sons.tocar("nota_baixa"))


func _veredito() -> void:
	var r := relatorio
	var festa: bool = r.recorde or r.primeiro or not r.marcos.is_empty()
	var frase := frase_do_veredito(r)
	var caixa := UIKit.vbox(2)
	caixa.add_child(HSeparator.new())
	caixa.add_child(UIKit.heading(frase[0], 26, UIKit.GOOD if r.recorde else UIKit.TITLE))
	caixa.add_child(UIKit.wrap(frase[1], 14, UIKit.TEXT))
	for m in r.marcos:
		caixa.add_child(UIKit.wrap("Marco histórico: %s" % m.name, 14, UIKit.ACCENT))
	_corpo.add_child(caixa)
	_campus.telao(r.modelo.name, frase[0])
	if _direto:
		return
	_entrar(caixa)
	Sons.tocar("fanfarra" if festa else "acorde")
	Sons.tocar("palmas")
	_campus.comemorar(1.0 if festa else 0.5, 4.0 if festa else 1.6, festa)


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


## Troca os testes pela segunda página, com o resumo deles numa linha.
func _virar() -> void:
	for c in _corpo.get_children():
		_corpo.remove_child(c)
		c.queue_free()
	var frase := frase_do_veredito(relatorio)
	var testes: Array = relatorio.benchmarks
	var com_rival := testes.filter(func(b): return b.rival >= 0.0)
	var resumo := UIKit.vbox(2)
	resumo.add_child(UIKit.nome(frase[0], 20, UIKit.GOOD if relatorio.recorde else UIKit.TITLE))
	if not com_rival.is_empty():
		var venceu := com_rival.filter(func(b): return b.venceu).size()
		resumo.add_child(UIKit.muted("Abaixo do melhor rival em todos os testes" if venceu == 0 else "Melhor que os rivais em %d de %d testes" % [venceu, com_rival.size()], 14))
	for m in relatorio.marcos:
		resumo.add_child(UIKit.wrap("Marco histórico: %s" % m.name, 14, UIKit.ACCENT))
	_corpo.add_child(resumo)
	_campus.telao(relatorio.modelo.name, frase[0])


func _manchete(m: Dictionary) -> void:
	var linha := UIKit.vbox(1)
	linha.add_child(UIKit.muted("Imprensa", 12))
	linha.add_child(UIKit.wrap(m.text, 16, UIKit.TEXT))
	_mostrar(linha)


func _fala(r: Dictionary) -> void:
	var linha := UIKit.vbox(1)
	linha.add_child(UIKit.lab_tag(r.lab, r.lab_id, 13))
	linha.add_child(UIKit.wrap("“%s”" % r.texto, 16, UIKit.TEXT))
	if r.data != "":
		var aviso := UIKit.hbox(6)
		aviso.add_child(UIKit.level_mark("warning"))
		aviso.add_child(UIKit.label("Antecipou o próximo modelo para %s" % UIKit.month_br(r.data.left(7)), 13))
		linha.add_child(aviso)
	_mostrar(linha)


func _mostrar(linha: Control) -> void:
	_corpo.add_child(linha)
	if not _direto:
		_entrar(linha)
		Sons.tocar("carta")


## O que mudou no lab, e para onde ir agora.
func _balanco() -> void:
	pronto = true
	var caixa := UIKit.vbox(10)
	caixa.add_child(HSeparator.new())
	var numeros := UIKit.hbox(24)
	for item in mudancas(relatorio):
		var par := UIKit.vbox(-2)
		par.add_child(UIKit.muted(item[0], 13))
		var v := UIKit.label("%s%s" % ["+" if item[1] > 0.0 else "", UIKit.num(item[1])], 20, UIKit.GOOD if item[1] > 0.0 else UIKit.BAD)
		v.add_theme_font_override("font", UIKit.number_font)
		par.add_child(v)
		numeros.add_child(par)
	if numeros.get_child_count() > 0:
		caixa.add_child(numeros)
	var pe := UIKit.hbox(12)
	pe.add_child(UIKit.button("Definir o preço", func(): terminou.emit("Mercado"), "Abre a aba Mercado"))
	pe.add_child(UIKit.spacer())
	pe.add_child(UIKit.button("Voltar ao campus", func(): terminou.emit(""), "Espaço"))
	for b in pe.get_children():
		b.focus_mode = FOCUS_NONE
	caixa.add_child(pe)
	_corpo.add_child(caixa)
	_pular.visible = false
	if not _direto:
		_entrar(caixa)


## [[nome, delta]] do que o lançamento mexeu. O que não mudou não aparece.
static func mudancas(r: Dictionary) -> Array:
	var out := [["Holofote", float(r.holofote)]]
	for eixo in NOMES_EIXO:
		out.append([NOMES_EIXO[eixo], float(r.reputacao[eixo])])
	return out.filter(func(i): return absf(i[1]) >= 0.05)


func _entrar(no: Control) -> void:
	no.modulate.a = 0.0
	no.create_tween().tween_property(no, "modulate:a", 1.0, ENTRADA).set_ease(Tween.EASE_OUT)


## Nota de 0 a 100, com um traço na nota do melhor rival.
class BarraNota:
	extends Control

	var valor := 0.0:
		set(v):
			valor = v
			queue_redraw()
	var _rival: float

	func _init(rival: float) -> void:
		_rival = rival
		custom_minimum_size.y = 14
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var trilho := Rect2(0, 3, size.x, size.y - 6)
		draw_rect(trilho, UIKit.LINE)
		draw_rect(Rect2(trilho.position, Vector2(size.x * valor / 100.0, trilho.size.y)), UIKit.lab_color("player"))
		if _rival >= 0.0:
			draw_rect(Rect2(size.x * _rival / 100.0 - 1.5, 0, 3, size.y), UIKit.TEXT)
