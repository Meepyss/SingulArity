class_name AvisoConquista
extends PanelContainer
## Aviso de conquista, abaixo da barra do topo. Uma por vez, em fila; clicar
## abre a aba. Não para o relógio nem cobre o mundo.

signal clicado
signal exibida

const DURACAO := 5.0
const DURACAO_COM_FILA := 2.5
const ENTRADA := 0.25
const DESCIDA := 24.0
const LARGURA := 460.0

var _fila: Array = []  # [{def, nova}]
var _resta := 0.0
var _anim: Tween
var _atual := {}
var _segurando := false


func _init() -> void:
	visible = false
	z_index = 5  # também aparece por cima da tela de fim de jogo
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size.x = LARGURA
	add_theme_stylebox_override("panel", UIKit.control_box(UIKit.CARD, UIKit.ACCENT, 14))
	# A altura do texto quebrado só vale depois que a largura foi repartida.
	minimum_size_changed.connect(reset_size, CONNECT_DEFERRED)


## `nova`: primeira vez em qualquer partida.
func mostrar(def: Dictionary, nova: bool) -> void:
	_fila.append({"def": def, "nova": nova})
	if not visible and not _segurando:
		_proxima()


## Guarda os avisos enquanto uma cena corre, para não contar o fim dela. O que
## estava na tela volta para a fila.
func segurar(sim: bool) -> void:
	if sim == _segurando:
		return
	_segurando = sim
	if sim and visible:
		_fila.push_front(_atual)
		visible = false
	elif not sim and not _fila.is_empty():
		_proxima()


func limpar() -> void:
	_fila.clear()
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	# O mesmo aviso, de volta depois de segurado, termina com a altura mínima de
	# antes: o sinal não dispara e ele ficaria com a altura do texto sem largura.
	if size.y > get_combined_minimum_size().y:
		reset_size()
	_resta -= delta
	if _resta <= 0.0 or (not _fila.is_empty() and _resta <= DURACAO - DURACAO_COM_FILA):
		_proxima()


func _proxima() -> void:
	if _fila.is_empty() or not GameState.has_game():
		visible = false
		return
	var item: Dictionary = _fila.pop_front()
	_atual = item
	var def: Dictionary = item.def
	UIKit.clear(self)
	var linha := UIKit.hbox(12)
	var badge := Conquistas.emblema(def.id, true)
	linha.add_child(badge)
	var sparks := Centelha.new(true)
	sparks.position = Vector2.ONE * Conquistas.LADO_EMBLEMA / 2.0
	badge.add_child(sparks)
	exibida.emit()
	var textos := UIKit.vbox(2)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	textos.add_child(UIKit.label("Conquista %s%s" % ["★".repeat(int(def.level)), "  ·  nova na coleção" if item.nova else ""], 12, UIKit.ACCENT))
	var nome := UIKit.nome(def.name)
	nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	textos.add_child(nome)
	textos.add_child(UIKit.wrap(def.description, 13))
	if def.has("item"):
		textos.add_child(UIKit.wrap("Para o escritório: %s" % GameState.sim.data.get_item("campus_item", def.item).name, 13, UIKit.TEXT))
	linha.add_child(textos)
	add_child(linha)
	for c in find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resta = DURACAO
	visible = true
	reset_size()
	move_to_front()
	if _anim != null:
		_anim.kill()
	modulate.a = 0.0
	pivot_offset = Vector2(LARGURA / 2.0, -DESCIDA)
	scale = Vector2.ONE * 0.94
	_anim = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_anim.tween_property(self, "scale", Vector2.ONE, ENTRADA)
	_anim.tween_property(self, "modulate:a", 1.0, ENTRADA).set_trans(Tween.TRANS_QUAD)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		limpar()
		clicado.emit()
