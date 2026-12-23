class_name ListaEscolha
extends VBoxContainer
## Lista em que cada linha inteira se clica para ver o detalhe ao lado. As
## colunas têm largura fixa (0 = ocupa o que sobra), então cabeçalho e linhas se
## alinham sem depender uma da outra. A escolhida tem traço âmbar e fundo.

## [[título (texto ou Control), largura, números à direita], ...]
var colunas: Array
var _ao_escolher: Callable


func _init(p_colunas: Array, ao_escolher: Callable) -> void:
	colunas = p_colunas
	_ao_escolher = ao_escolher
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_linha(colunas.map(func(c): return c[0] if c[0] is Control else UIKit.muted(c[0])), _fundo(Color.TRANSPARENT, false, UIKit.BORDER)))


## Título de um grupo de linhas.
func grupo(texto: String) -> void:
	var l := UIKit.label(texto, 13, UIKit.MUTED)
	l.add_theme_stylebox_override("normal", _fundo(Color.TRANSPARENT, false, UIKit.BORDER))
	add_child(l)


func linha(id: String, celulas: Array, escolhida: bool, dica: String = "") -> void:
	var normal := _fundo(UIKit.CARD_HOVER if escolhida else Color.TRANSPARENT, escolhida)
	var l := _linha(celulas, normal)
	l.name = "linha_" + id.validate_node_name()
	l.tooltip_text = dica
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	if not escolhida:
		l.mouse_entered.connect(func(): l.add_theme_stylebox_override("panel", _fundo(UIKit.CARD_HOVER, false)))
		l.mouse_exited.connect(func(): l.add_theme_stylebox_override("panel", normal))
	l.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_ao_escolher.call(id))
	add_child(l)


func _linha(celulas: Array, fundo: StyleBox) -> PanelContainer:
	var painel := PanelContainer.new()
	painel.add_theme_stylebox_override("panel", fundo)
	var h := UIKit.hbox(14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in celulas.size():
		var c: Control = celulas[i] if celulas[i] is Control else UIKit.label(str(celulas[i]), 14)
		var largura := float(colunas[i][1])
		if largura > 0.0:
			c.custom_minimum_size.x = largura
		else:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if colunas[i].size() > 2 and colunas[i][2]:
			if c is Label:
				c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			elif c is BoxContainer:
				c.alignment = BoxContainer.ALIGNMENT_END
		# O clique é da linha: uma barra no meio dela não pode segurá-lo.
		for filho in [c] + c.find_children("*", "Control", true, false):
			if filho.mouse_filter == Control.MOUSE_FILTER_STOP and not filho is BaseButton and not filho is Label:
				filho.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(c)
	painel.add_child(h)
	return painel


func _fundo(cor: Color, escolhida: bool, traco: Color = UIKit.LINE) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.bg_color = cor
	f.border_color = UIKit.PRESSED if escolhida else traco
	f.border_width_left = 4 if escolhida else 0
	f.border_width_bottom = 0 if escolhida else 1
	f.content_margin_left = 10
	f.content_margin_right = 10
	f.content_margin_top = 8
	f.content_margin_bottom = 8
	return f


## Lista à esquerda, detalhe da linha escolhida à direita.
static func com_detalhe(lista: Control, detalhe: Control, largura: float = 400.0) -> Control:
	var h := UIKit.hbox(12)
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	detalhe.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	detalhe.custom_minimum_size.x = largura
	h.add_child(lista)
	h.add_child(detalhe)
	return h


## "Nome ........ valor", para o detalhe.
static func par(nome: String, valor: String, cor: Color = UIKit.TEXT, forte: bool = false) -> Control:
	var h := UIKit.hbox(12)
	h.add_child(UIKit.muted(nome, 14))
	h.add_child(UIKit.spacer())
	h.add_child(UIKit.nome(valor, 20, cor) if forte else UIKit.label(valor, 14, cor))
	return h


## Título de um trecho dentro do detalhe.
static func trecho(texto: String) -> Control:
	var v := UIKit.vbox(6)
	v.add_child(HSeparator.new())
	v.add_child(UIKit.nome(texto, 16))
	return v
