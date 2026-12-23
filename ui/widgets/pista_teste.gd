class_name PistaTeste
extends Control
## Um benchmark como corrida: a logo do lab corre de 0 até a nota, e a do melhor
## rival espera na nota dele. Quando a do lab passa, a do rival tomba.

signal ultrapassou

const ALTURA := 100.0
const PISTA_X := 230.0
const FOLGA_NOTA := 130.0
const MEIO := 54.0
const LOGO := 40
const LOGO_RIVAL := 28

var valor := 0.0:
	set(v):
		valor = v
		_nota.text = UIKit.num(v)
		_corredor.position = Vector2(_x(v) - LOGO / 2.0, MEIO - LOGO / 2.0)
		if _teste.rival >= 0.0 and v > _teste.rival and not _passou:
			_passou = true
			ultrapassou.emit()
		queue_redraw()

var contra: Label          # o resultado contra o rival, embaixo da pista
var rival: LogoLab         # nulo quando nenhum rival fez o teste
var _teste: Dictionary
var _nota: Label
var _corredor: LogoLab
var _passou := false


func _init(teste: Dictionary, largura: float) -> void:
	_teste = teste
	size = Vector2(largura, ALTURA)
	mouse_filter = MOUSE_FILTER_IGNORE
	var nome := UIKit.nome(teste.nome, 20)
	nome.size = Vector2(PISTA_X - 24.0, 30)
	nome.position = Vector2(0, MEIO - 15.0)
	nome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(nome)
	_nota = UIKit.nome("", 26)
	_nota.size = Vector2(FOLGA_NOTA - 30.0, 40)
	_nota.position = Vector2(largura - _nota.size.x, MEIO - 20.0)
	_nota.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_nota.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_nota)
	var texto := "Nenhum rival fez este teste"
	if teste.rival >= 0.0:
		texto = "%s %s, com %s" % ["✓ Passou o melhor rival:" if teste.venceu else "Melhor rival:", teste.rival_nome, UIKit.num(teste.rival)]
	contra = UIKit.label(texto, 14, UIKit.GOOD if teste.venceu and teste.rival >= 0.0 else UIKit.MUTED)
	contra.position = Vector2(PISTA_X, MEIO + 22.0)
	add_child(contra)
	if teste.rival >= 0.0:
		rival = LogoLab.do_lab(teste.rival_id, LOGO_RIVAL)
		rival.position = Vector2(_x(teste.rival) - LOGO_RIVAL / 2.0, MEIO - 24.0 - LOGO_RIVAL)
		rival.pivot_offset = Vector2(LOGO_RIVAL / 2.0, LOGO_RIVAL)
		add_child(rival)
	_corredor = LogoLab.do_lab("player", LOGO)
	add_child(_corredor)
	valor = 0.0


func _x(nota: float) -> float:
	return PISTA_X + (size.x - PISTA_X - FOLGA_NOTA) * clampf(nota, 0.0, 100.0) / 100.0


func _draw() -> void:
	var trilho := Rect2(PISTA_X, MEIO - 5.0, _x(100.0) - PISTA_X, 10.0)
	draw_rect(trilho, UIKit.LINE)
	draw_rect(Rect2(trilho.position, Vector2(_x(valor) - PISTA_X, trilho.size.y)), UIKit.lab_color("player"))
	if _teste.rival >= 0.0:
		draw_rect(Rect2(_x(_teste.rival) - 1.5, MEIO - 24.0, 3.0, 34.0), UIKit.TEXT)
