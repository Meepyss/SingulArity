class_name Frente
extends Button
## Uma frente do lab no Painel: ícone e nome, o que está acontecendo, uma barra
## e o prazo. Clicar abre a aba onde ela se resolve.
##
## O controle nasce uma vez e só troca textos: refeito a cada dia de jogo, ele
## perderia o clique de quem está com o botão do mouse apertado.

var _valor: Label
var _barra: ProgressBar
var _detalhe: Label
var _parte: Label


func _init(nome: String, icone: String, aba: String) -> void:
	focus_mode = Control.FOCUS_NONE
	tooltip_text = "Abrir %s" % aba
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pressed.connect(func():
		if GamePanel.abridor.is_valid():
			GamePanel.abridor.call(aba))
	add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	add_theme_stylebox_override("hover", UIKit.control_box(UIKit.CARD_HOVER, UIKit.CARD_HOVER, 0))
	add_theme_stylebox_override("pressed", UIKit.control_box(UIKit.CARD_HOVER, UIKit.BORDER, 0))
	var margem := MarginContainer.new()
	margem.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right"]:
		margem.add_theme_constant_override("margin_" + lado, 10)
	for lado in ["top", "bottom"]:
		margem.add_theme_constant_override("margin_" + lado, 6)
	add_child(margem)
	var caixa := UIKit.vbox(6)
	margem.add_child(caixa)

	var topo := UIKit.hbox(6)
	topo.add_child(Icones.novo(icone, UIKit.MUTED, 16))
	var rotulo := UIKit.muted(UIKit.heading_text(nome), 12)
	topo.add_child(rotulo)
	caixa.add_child(topo)
	_valor = UIKit.nome("")
	_valor.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caixa.add_child(_valor)
	_barra = UIKit.progress(0.0, 1.0)
	_barra.custom_minimum_size = Vector2(60, 10)
	caixa.add_child(_barra)
	var pe := UIKit.hbox(8)
	_detalhe = UIKit.muted("", 13)
	_detalhe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detalhe.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pe.add_child(_detalhe)
	_parte = UIKit.label("", 13)
	pe.add_child(_parte)
	caixa.add_child(pe)
	for c in [margem, caixa, topo, rotulo, _valor, _barra, pe, _detalhe, _parte]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Um Button não cresce com os filhos.
	margem.minimum_size_changed.connect(func(): custom_minimum_size.y = margem.get_combined_minimum_size().y)


## `parte` de 0 a 1 enche a barra; -1 é frente parada, com a barra apagada.
func mostrar(valor: String, detalhe: String, parte: float, ao_lado: String = "", ruim: bool = false) -> void:
	_valor.text = valor
	_valor.add_theme_color_override("font_color", UIKit.BAD if ruim else UIKit.MUTED if parte < 0.0 else UIKit.TITLE)
	_detalhe.text = detalhe
	_barra.value = maxf(parte, 0.0)
	_barra.modulate.a = 0.5 if parte < 0.0 else 1.0
	_parte.text = ao_lado if ao_lado != "" or parte < 0.0 else UIKit.pct(parte, 0)
