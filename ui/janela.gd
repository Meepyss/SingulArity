class_name Janela
extends PanelContainer
## Janela flutuante: arrasta pela barra de título, vem para a frente ao clicar,
## redimensiona pelo canto e nunca sai da área livre entre as barras.

signal fechada

const MINIMO := Vector2(280, 120)

var corpo: VBoxContainer
var titulo: Label
## O jogador tirou a janela do lugar: ela não volta sozinha para o canto.
var movida := false
## Área em que a janela pode ficar, em coordenadas do pai.
var area := Rect2(0, 0, 1600, 900)

var _arrasto := Vector2.INF
var _barra: HBoxContainer


func _init(nome: String, icone: String, redimensiona: bool = false) -> void:
	add_theme_stylebox_override("panel", moldura(UIKit.BG if redimensiona else UIKit.CARD))
	var caixa := UIKit.vbox(12)
	add_child(caixa)
	UIKit.linha_sob_titulo(caixa, 12)
	_barra = UIKit.hbox(8)
	_barra.mouse_filter = Control.MOUSE_FILTER_STOP
	_barra.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_barra.gui_input.connect(_ao_arrastar)
	_barra.add_child(Icones.novo(icone, UIKit.MUTED, 18))
	titulo = UIKit.heading(nome, 16)
	_barra.add_child(titulo)
	_barra.add_child(UIKit.spacer())
	_barra.add_child(_botao("fechar", fechar, "Fechar"))
	caixa.add_child(_barra)
	corpo = UIKit.vbox(8)
	corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caixa.add_child(corpo)
	if UIKit.scanlines() > 0.0:
		add_child(_linhas_de_tela())
	if redimensiona:
		var alca := Icones.novo("canto", UIKit.MUTED, 14)
		alca.size_flags_horizontal = Control.SIZE_SHRINK_END
		alca.mouse_filter = Control.MOUSE_FILTER_STOP
		alca.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
		alca.gui_input.connect(_ao_redimensionar)
		caixa.add_child(alca)


## Botão "?" na barra de título.
func com_ajuda(acao: Callable) -> void:
	var b := _botao("ajuda", acao, "Como esta janela funciona")
	_barra.add_child(b)
	_barra.move_child(b, -2)


## Presa no lugar: não se arrasta. `itens` vão na barra, depois do título, e
## `sair` troca o X por um botão com nome.
func fixar(itens: Control, sair: Button) -> void:
	_barra.gui_input.disconnect(_ao_arrastar)
	_barra.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_barra.get_child(titulo.get_index() + 1).visible = false  # o espaço livre passa a ser dos itens
	_barra.add_child(itens)
	_barra.move_child(itens, titulo.get_index() + 1)
	var x := _barra.get_child(-1)
	_barra.remove_child(x)
	x.queue_free()
	_barra.add_child(sair)


## Botão só de ícone: sem moldura, para a barra ter um título e não três caixas.
static func _botao(icone: String, acao: Callable, dica: String) -> Button:
	var b := UIKit.button("", acao, dica)
	b.focus_mode = Control.FOCUS_NONE
	b.icon = Icones.textura(icone)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(28, 28)
	b.add_theme_color_override("icon_normal_color", UIKit.MUTED)
	b.add_theme_color_override("icon_hover_color", UIKit.TEXT)
	b.add_theme_stylebox_override("normal", UIKit.control_box(Color.TRANSPARENT, Color.TRANSPARENT, 5))
	return b


## Linhas de monitor antigo, uma imagem de 1 x 4 px repetida. Só nas janelas: o
## mundo fica limpo.
func _linhas_de_tela() -> Control:
	var img := Image.create_empty(1, 4, false, Image.FORMAT_RGBA8)
	for y in 2:
		img.set_pixel(0, y, Color(0, 0, 0, UIKit.scanlines()))
	var r := TextureRect.new()
	r.texture = ImageTexture.create_from_image(img)
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Fundo opaco e sombra: sem a sombra a janela gruda no piso claro do campus.
static func moldura(fundo: Color = UIKit.CARD) -> StyleBoxFlat:
	var s := UIKit.control_box(fundo, UIKit.BORDER, 12)
	s.set_corner_radius_all(int(UIKit.card_box().corner_radius_top_left))
	s.content_margin_top = 8
	s.content_margin_bottom = 10
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 4)
	return s


func fechar() -> void:
	visible = false
	fechada.emit()


func _input(event: InputEvent) -> void:
	# Em _input, e não em gui_input: um clique num botão de dentro também traz
	# a janela para a frente.
	if is_visible_in_tree() and event is InputEventMouseButton and event.pressed and _sou_a_de_cima(event.position):
		move_to_front()


func _sou_a_de_cima(ponto: Vector2) -> bool:
	if not get_global_rect().has_point(ponto):
		return false
	for i in range(get_index() + 1, get_parent().get_child_count()):
		var outra := get_parent().get_child(i) as Control
		if outra.visible and outra.get_global_rect().has_point(ponto):
			return false
	return true


func _ao_arrastar(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_arrasto = event.global_position - global_position if event.pressed else Vector2.INF
	elif event is InputEventMouseMotion and _arrasto != Vector2.INF:
		global_position = event.global_position - _arrasto
		movida = true
		encaixar()


func _ao_redimensionar(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		movida = true
		size = (size + event.relative).clamp(MINIMO, area.end - position)


func encaixar() -> void:
	position = position.clamp(area.position, (area.end - size).max(area.position))
