class_name Jornal
extends Control
## A primeira página do dia seguinte: a manchete do lançamento, a logo do lab na
## foto e, embaixo, as outras notícias que ele causou.

const TAMANHO := Vector2(450, 344)
const MARGEM := 20.0
const FOTO := Rect2(20, 186, 150, 92)

var _linhas: Array[Rect2] = []  # texto de mentira ao lado da foto


func _init(manchetes: Array, dia: String) -> void:
	size = TAMANHO
	pivot_offset = TAMANHO / 2.0
	mouse_filter = MOUSE_FILTER_IGNORE
	var largura := TAMANHO.x - MARGEM * 2.0
	_texto(UIKit.nome("Diário da IA", 26), Rect2(MARGEM, 10, largura, 36), HORIZONTAL_ALIGNMENT_CENTER)
	_texto(UIKit.muted(dia, 12), Rect2(MARGEM, 48, largura, 18), HORIZONTAL_ALIGNMENT_CENTER)
	var manchete := UIKit.nome(manchetes[0].text, 20)
	manchete.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	manchete.max_lines_visible = 3
	_texto(manchete, Rect2(MARGEM, 78, largura, 100), HORIZONTAL_ALIGNMENT_LEFT)
	manchete.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var logo := LogoLab.do_lab("player", 68)
	logo.position = FOTO.get_center() - Vector2(34, 34)
	add_child(logo)
	for i in 6:
		_linhas.append(Rect2(FOTO.end.x + 16.0, FOTO.position.y + 4.0 + i * 15.0, (TAMANHO.x - MARGEM - FOTO.end.x - 16.0) * (0.55 if i == 5 else 1.0), 6.0))
	if manchetes.size() > 1:
		var outra := UIKit.label("Também hoje: %s" % manchetes[1].text, 13)
		outra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		outra.max_lines_visible = 2
		_texto(outra, Rect2(MARGEM, 290, largura, 44), HORIZONTAL_ALIGNMENT_LEFT)


func _texto(l: Label, onde: Rect2, alinhar: HorizontalAlignment) -> void:
	l.horizontal_alignment = alinhar
	l.position = onde.position
	add_child(l)
	l.size = onde.size


func _draw() -> void:
	draw_rect(Rect2(Vector2(5, 7), TAMANHO), Color(UIKit.OVERLAY, 0.18))
	draw_rect(Rect2(Vector2.ZERO, TAMANHO), UIKit.CARD)
	draw_rect(Rect2(Vector2.ZERO, TAMANHO), UIKit.BORDER, false, 1.0)
	for y in [68.0, 72.0]:
		draw_line(Vector2(MARGEM, y), Vector2(TAMANHO.x - MARGEM, y), UIKit.TITLE, 1.0)
	draw_rect(FOTO, UIKit.BG)
	draw_rect(FOTO, UIKit.BORDER, false, 1.0)
	for l in _linhas:
		draw_rect(l, UIKit.LINE)
