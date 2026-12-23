class_name CartaoFoto
extends RefCounted
## Cartão de escolha com foto: a imagem conta o que é, uma linha diz a situação e
## poucos números curtos comparam. O resto da explicação fica na dica e no guia.

const ALTURA_FOTO := 118.0


## `numeros` = [[rótulo, valor, cor]]; `acao` é o botão do pé, ou null. Clicar no
## cartão chama `escolher`, e `marcado` põe a borda âmbar.
static func montar(foto: Texture2D, titulo: String, situacao: Control, numeros: Array, acao: Control, marcado: bool, escolher: Callable, dica: String = "") -> Control:
	var cartao := PanelContainer.new()
	var caixa := UIKit.card_box()
	caixa.set_border_width_all(3 if marcado else 1)
	caixa.set_content_margin_all(8.0 if marcado else 10.0)
	if marcado:
		caixa.border_color = UIKit.ACCENT
	cartao.add_theme_stylebox_override("panel", caixa)
	cartao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cartao.tooltip_text = Glossary.wrap_text(dica)
	cartao.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cartao.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			escolher.call())
	var c := UIKit.vbox(6)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cartao.add_child(c)
	var imagem := TextureRect.new()
	imagem.texture = foto
	imagem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	imagem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	imagem.custom_minimum_size.y = ALTURA_FOTO
	imagem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(imagem)
	c.add_child(UIKit.heading(titulo, 16))
	if situacao != null:
		c.add_child(situacao)
	for n in numeros:
		var linha := UIKit.hbox(6)
		linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
		linha.add_child(UIKit.muted(n[0], 13))
		linha.add_child(UIKit.spacer())
		linha.add_child(UIKit.label(n[1], 14, n[2]))
		c.add_child(linha)
	if acao != null:
		c.add_child(UIKit.no_pe(acao))
	return cartao
