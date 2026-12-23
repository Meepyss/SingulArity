class_name Historia
extends PanelContainer
## A história aberta: a cena que pede uma escolha, ou a volta dela meses depois.
##
## Cena: retrato de quem está nela, a situação em duas linhas e as escolhas. Cada
## escolha mostra o que muda na hora e, se ela volta, quando, com que chance, do que
## a chance depende e o que está em jogo. O que acontece na volta fica em segredo.
##
## Volta: a linha do tempo liga a escolha ao dia de hoje. É ela que mostra a causa.
##
## Não decide nada: avisa a tela principal, que chama a Simulation.

signal escolheu(id: String)
signal seguiu
signal adiou

const LARGURA := 980.0
const RETRATO := Vector2(190, 240)
const RETRATO_DUPLA := Vector2(125, 180)

## Tela que abre a história a partir da aba Mundo e da lista de pendências.
static var abridor: Callable

var _sim: Simulation
var _texto: VBoxContainer
var _entradas: Array[Control] = []


static func cena(sim: Simulation, p: Dictionary) -> Historia:
	var h := Historia.new(sim, p)
	h._montar_cena(p)
	return h


static func volta(sim: Simulation, n: Dictionary) -> Historia:
	var h := Historia.new(sim, n)
	h._montar_volta(n)
	return h


func _init(sim: Simulation, dados: Dictionary) -> void:
	_sim = sim
	custom_minimum_size.x = LARGURA
	add_theme_stylebox_override("panel", UIKit.control_box(UIKit.BG, UIKit.BORDER, 24))
	var linha := UIKit.hbox(24)
	add_child(linha)
	linha.add_child(_elenco(dados.cast))
	_texto = UIKit.vbox(10)
	_texto.size_flags_horizontal = SIZE_EXPAND_FILL
	linha.add_child(_texto)


## O que entra em sequência, de cima para baixo, com o retrato antes de tudo.
func _ready() -> void:
	for i in _entradas.size():
		var no := _entradas[i]
		no.modulate.a = 0.0
		var a := no.create_tween()
		a.tween_property(no, "modulate:a", 1.0, 0.22).set_delay(0.12 + 0.07 * i)


func _por(no: Control) -> void:
	_texto.add_child(no)
	_entradas.append(no)


# --- Quem está na história ----------------------------------------------------------

func _elenco(cast: Dictionary) -> Control:
	var coluna := UIKit.vbox(8)
	coluna.alignment = BoxContainer.ALIGNMENT_CENTER
	var lado_a_lado := UIKit.hbox(6)
	coluna.add_child(lado_a_lado)
	var pessoas := cast.values().filter(func(c): return c.kind == "person")
	var tamanho := RETRATO if pessoas.size() < 2 else RETRATO_DUPLA
	for c in pessoas:
		var e := _sim.state.find_by_id(_sim.state.employees, c.id)
		var retrato := Retrato.new(tamanho, false)
		retrato.mostrar_equipe(c.id, str(e.get("team", "")))
		var um := UIKit.vbox(8)
		um.add_child(retrato)
		um.add_child(_legenda(c.name if pessoas.size() < 2 else c.name.replace(" ", "\n"), "Saiu do lab" if e.is_empty() else TeamSystem.team_name(_sim, e.team) if e.team != "" else "Sem equipe"))
		lado_a_lado.add_child(um)
	if pessoas.is_empty():
		var rival := cast.has("r")
		var logo := LogoLab.do_lab(cast.r.id if rival else SpotlightSystem.PLAYER, 150)
		logo.size_flags_horizontal = SIZE_SHRINK_CENTER
		coluna.add_child(logo)
		coluna.add_child(_legenda(cast.r.name if rival else _sim.state.company_name, "Rival" if rival else "O seu lab"))
	coluna.custom_minimum_size.x = RETRATO.x
	return coluna


static func _legenda(nome: String, papel: String) -> Control:
	var caixa := UIKit.vbox(0)
	for l in [UIKit.nome(nome, 16), UIKit.muted(papel, 13)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caixa.add_child(l)
	return caixa


# --- Cena ---------------------------------------------------------------------------

func _montar_cena(p: Dictionary) -> void:
	var def := StorySystem.def_of(_sim, p.story_id)
	_por(UIKit.heading(def.name, 26))
	_por(UIKit.wrap(StorySystem.fill(def.text, p.cast), 16, UIKit.TEXT))
	for c in def.choices:
		_por(_escolha(p, c, c.id == def.default_choice))
	var pe := UIKit.hbox(10)
	pe.add_child(UIKit.muted("Decida até %s." % UIKit.date_br(p.deadline), 13))
	pe.add_child(UIKit.spacer())
	pe.add_child(UIKit.button("Decidir depois", adiou.emit, "Esc. Fica em \"Precisa de você\"."))
	_por(pe)


func _escolha(p: Dictionary, c: Dictionary, padrao: bool) -> Control:
	var bloqueio := StorySystem.choice_blocked(_sim, p, c)
	var b := Button.new()
	b.disabled = bloqueio != ""
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(func(): escolheu.emit(c.id))
	var caixa := UIKit.vbox(5)
	caixa.mouse_filter = MOUSE_FILTER_IGNORE
	var cima := UIKit.hbox(8)
	cima.mouse_filter = MOUSE_FILTER_IGNORE
	cima.add_child(UIKit.nome(StorySystem.fill(c.name, p.cast), 16, UIKit.TITLE if bloqueio == "" else UIKit.MUTED))
	cima.add_child(UIKit.spacer())
	if bloqueio != "" or padrao:
		cima.add_child(UIKit.muted(bloqueio if bloqueio != "" else "vale esta se o prazo vencer", 13))
	caixa.add_child(cima)
	var agora := StorySystem.describe(c.get("effects", {}), p)
	var custo := StorySystem.cost_of(p, c)
	if custo > 0:
		agora.push_front({"text": "-%s" % UIKit.money_short(custo), "good": false})
	if not agora.is_empty():
		caixa.add_child(_linha("Agora", etiquetas(agora)))
	if c.has("later"):
		caixa.add_child(_linha("Depois", _depois(p, c.later)))
	_encher(b, caixa)
	return b


## Um Button não cresce com os filhos: a margem de dentro dita a altura dele.
static func _encher(b: Button, dentro: Control) -> void:
	var margem := MarginContainer.new()
	margem.set_anchors_preset(PRESET_FULL_RECT)
	margem.mouse_filter = MOUSE_FILTER_IGNORE
	for lado in ["left", "right", "top", "bottom"]:
		margem.add_theme_constant_override("margin_" + lado, 14 if lado in ["left", "right"] else 9)
	margem.add_child(dentro)
	b.add_child(margem)
	margem.minimum_size_changed.connect(func(): b.custom_minimum_size.y = margem.get_combined_minimum_size().y)


static func _linha(quando: String, o_que: Control) -> Control:
	var linha := UIKit.hbox(8)
	linha.mouse_filter = MOUSE_FILTER_IGNORE
	var l := UIKit.muted(quando, 13)
	l.custom_minimum_size.x = 48
	l.size_flags_vertical = SIZE_SHRINK_BEGIN
	linha.add_child(l)
	o_que.size_flags_horizontal = SIZE_EXPAND_FILL
	linha.add_child(o_que)
	return linha


## Prazo, chance de hoje, do que ela depende e o que pode mudar.
func _depois(p: Dictionary, later: Dictionary) -> Control:
	var caixa := UIKit.vbox(3)
	caixa.mouse_filter = MOUSE_FILTER_IGNORE
	var chance := StorySystem.chance_of(_sim, later, p.cast)
	var eixo := StorySystem.axis_text(later.chance, p.cast)
	var cima := UIKit.hbox(8)
	cima.mouse_filter = MOUSE_FILTER_IGNORE
	var barra := UIKit.progress(chance, 1.0)
	barra.custom_minimum_size.x = 90
	barra.size_flags_horizontal = SIZE_SHRINK_BEGIN
	barra.size_flags_vertical = SIZE_SHRINK_CENTER
	barra.mouse_filter = MOUSE_FILTER_IGNORE
	cima.add_child(barra)
	cima.add_child(UIKit.label("%s de acabar bem" % UIKit.pct(chance, 0), 13))
	cima.add_child(UIKit.muted("%s · em %s" % ["%s: hoje %d" % [eixo, int(roundf(StorySystem.axis_value(_sim, later.chance, p.cast)))] if eixo != "" else "pura sorte", prazo(later.months)], 13))
	caixa.add_child(cima)
	var jogo := StorySystem.stakes(later, p.cast)
	var baixo := []
	if not jogo.items.is_empty():
		baixo.append({"text": "Em jogo: %s" % ", ".join(jogo.items), "good": null})
	for nome in jogo.leaves:
		baixo.append({"text": "%s pode sair do lab" % nome, "good": false})
	caixa.add_child(etiquetas(baixo))
	return caixa


static func prazo(meses: Array) -> String:
	return "%d a %d meses" % [int(meses[0]), int(meses[1])]


## Mudanças lado a lado. A cor nunca vem sozinha: o texto já traz o sinal.
static func etiquetas(lista: Array) -> Control:
	var fluxo := HFlowContainer.new()
	fluxo.mouse_filter = MOUSE_FILTER_IGNORE
	fluxo.add_theme_constant_override("h_separation", 14)
	fluxo.add_theme_constant_override("v_separation", 2)
	for x in lista:
		fluxo.add_child(UIKit.label(x.text, 14, UIKit.MUTED if x.good == null else (UIKit.GOOD if x.good else UIKit.BAD)))
	return fluxo


# --- Volta --------------------------------------------------------------------------

func _montar_volta(n: Dictionary) -> void:
	var def := StorySystem.def_of(_sim, n.story_id)
	var escolha := StorySystem.choice_of(_sim, n.story_id, n.choice_id)
	var lado: Dictionary = escolha.later["good" if n.good else "bad"]
	_por(UIKit.heading(def.name, 26))
	_por(_linha_do_tempo(n, StorySystem.fill(escolha.name, n.cast)))
	var texto := UIKit.wrap(StorySystem.fill(lado.text, n.cast), 20, UIKit.TITLE)
	_por(texto)
	if not n.changes.is_empty():
		_por(etiquetas(n.changes))
	_por(UIKit.wrap(porque(n, escolha.later), 13))
	var pe := UIKit.hbox(10)
	pe.add_child(UIKit.spacer())
	pe.add_child(UIKit.button("Seguir", seguiu.emit, "Enter"))
	_por(pe)


static func porque(n: Dictionary, later: Dictionary) -> String:
	var eixo := StorySystem.axis_text(later.chance, n.cast)
	var chance := "a chance de acabar bem era de %s" % UIKit.pct(float(n.chance), 0)
	if eixo == "":
		return "Pura sorte: %s." % chance
	return "Com %s em %d, %s." % [eixo, int(roundf(float(n.value))), chance]


## A escolha de antes, o tempo que passou e o dia de hoje.
func _linha_do_tempo(n: Dictionary, escolha: String) -> Control:
	var cor := UIKit.GOOD if n.good else UIKit.BAD
	var faixa := UIKit.hbox(12)
	var antes := UIKit.vbox(0)
	antes.add_child(UIKit.muted(UIKit.date_br(n.decided), 13))
	antes.add_child(UIKit.nome("Você: %s" % escolha, 16))
	faixa.add_child(antes)
	var dias := SimDate.from_iso(n.date).to_days() - SimDate.from_iso(n.decided).to_days()
	var meses := maxi(roundi(dias / 30.4), 1)
	faixa.add_child(Fio.new("1 mês" if meses == 1 else "%d meses" % meses, cor))
	var hoje := UIKit.vbox(0)
	hoje.add_child(UIKit.muted(UIKit.date_br(n.date), 13))
	hoje.add_child(UIKit.nome("▲ Acabou bem" if n.good else "▼ Acabou mal", 16, cor))
	faixa.add_child(hoje)
	return faixa


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_SPACE] and seguiu.has_connections():
		get_viewport().set_input_as_handled()
		seguiu.emit()


## Linha que se desenha da escolha até hoje, com o tempo no meio.
class Fio extends Control:
	var _texto: String
	var _cor: Color
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()

	func _init(texto: String, cor: Color) -> void:
		_texto = texto
		_cor = cor
		custom_minimum_size = Vector2(120, 40)
		size_flags_horizontal = SIZE_EXPAND_FILL

	func _ready() -> void:
		create_tween().tween_property(self, "t", 1.0, 0.7).set_delay(0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

	func _draw() -> void:
		var y := size.y - 11.0
		draw_circle(Vector2(5, y), 5, UIKit.MUTED)
		draw_line(Vector2(5, y), Vector2(lerpf(5, size.x - 5, t), y), _cor, 2.0, true)
		if t >= 1.0:
			draw_circle(Vector2(size.x - 6, y), 6, _cor)
		var fonte := get_theme_default_font()
		var corpo := UIKit.font_size(13)
		draw_string(fonte, Vector2(0, y - 10), _texto, HORIZONTAL_ALIGNMENT_CENTER, size.x, corpo, UIKit.MUTED)


# --- Aba Mundo ------------------------------------------------------------------------

## Histórias abertas, as que ainda vão voltar e as que já acabaram.
static func cartao(sim: Simulation) -> Control:
	var caixa := Glossary.title(UIKit.card("Histórias do lab"), "historia")
	var st := sim.state.stories
	for p in st.pending:
		var linha := UIKit.hbox(10)
		linha.add_child(UIKit.nome(StorySystem.def_of(sim, p.story_id).name, 16))
		linha.add_child(UIKit.muted("decida até %s" % UIKit.date_br(p.deadline), 13))
		linha.add_child(UIKit.spacer())
		var key: String = p.key
		linha.add_child(UIKit.button("Abrir", func(): abridor.call(key)))
		caixa.add_child(linha)
	for l in st.later:
		var c := StorySystem.choice_of(sim, l.story_id, l.choice_id)
		if c.is_empty():
			continue
		var eixo := StorySystem.axis_text(c.later.chance, l.cast)
		caixa.add_child(UIKit.wrap("%s · %s · %s de acabar bem%s" % [StorySystem.def_of(sim, l.story_id).name, StorySystem.fill(c.name, l.cast),
			UIKit.pct(StorySystem.chance_of(sim, c.later, l.cast), 0), ", conforme a " + eixo if eixo != "" else ""], 14, UIKit.TEXT))
	var log: Array = st.log
	var sinais := {"good": ["▲ ", UIKit.GOOD], "bad": ["▼ ", UIKit.BAD]}
	for i in range(log.size() - 1, maxi(log.size() - 5, -1), -1):
		var l: Dictionary = log[i]
		var c := StorySystem.choice_of(sim, l.story_id, l.choice_id)
		var fim: String = c.later[l.side].text if l.side in sinais and c.has("later") else c.get("name", "")
		caixa.add_child(UIKit.wrap("%s%s · %s: %s" % [sinais.get(l.side, ["", null])[0], UIKit.date_br(l.date), StorySystem.def_of(sim, l.story_id).get("name", l.story_id),
			StorySystem.fill(fim, l.cast)], 13, sinais.get(l.side, ["", UIKit.MUTED])[1]))
	if st.pending.is_empty() and st.later.is_empty() and log.is_empty():
		caixa.add_child(UIKit.muted("Nenhuma história ainda.", 13))
	return caixa.get_parent()
