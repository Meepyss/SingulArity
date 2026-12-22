class_name TelaVertices
extends Control
## Grade em que o jogador desenha a forma ou o símbolo da logo, vértice por
## vértice. Trabalha numa cópia e avisa a cada mudança válida; uma mudança que o
## LogoSystem recusa simplesmente não acontece.

signal mudou(logo: Dictionary)
signal selecao_mudou

const RAIO := 6.0
## Folga do clique em volta de um ponto.
const ALCANCE := 11.0
const DESFAZER_MAX := 60

var _data: DataRegistry
var _logo: Dictionary
var _chave: String
var _lado: float
var _partes: Array
var _parte := 0
var _ponto := -1
var _passado: Array = []
## O que o mouse segura: "", "ponto" ou "parte".
var _arrasto := ""
var _pego := Vector2.ZERO        # posição na grade de onde a parte foi pega
var _antes: Array                # partes no começo do arrasto


func _init(data: DataRegistry, logo: Dictionary, chave: String, lado: int) -> void:
	_data = data
	_logo = logo
	_chave = chave
	_lado = lado
	_partes = LogoSystem.parts_of(data, logo, chave)
	custom_minimum_size = Vector2(lado, lado)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_CROSS


# --- Posições: desenho, grade de 48 e tela -------------------------------------

## Do desenho para a grade. A forma já está nela; o símbolo tem tamanho e giro.
func _para_grade() -> Transform2D:
	return Transform2D.IDENTITY if _chave == "shape" else LogoLab.posicao_do_simbolo(_data, _logo)


func _na_tela(p: Vector2) -> Vector2:
	return _para_grade() * p * _lado / LogoSystem.SIDE


## Onde o cursor cai na grade, preso às linhas e ao quadro.
func _na_grade(tela: Vector2) -> Vector2:
	return (tela * LogoSystem.SIDE / _lado).round().clamp(Vector2.ZERO, Vector2.ONE * LogoSystem.SIDE)


func _para_desenho(grade: Vector2) -> Vector2:
	return (_para_grade().affine_inverse() * grade).snappedf(0.01)


static func _pos(v: Array) -> Vector2:
	return Vector2(v[0], v[1])


func _contorno(parte: Array) -> PackedVector2Array:
	return PackedVector2Array(parte.map(func(v): return _na_tela(_pos(v))))


## O + no meio do lado que sai do vértice i.
func _meio(parte: Array, i: int) -> Vector2:
	return (_na_tela(_pos(parte[i])) + _na_tela(_pos(parte[(i + 1) % parte.size()]))) / 2.0


# --- Mudanças --------------------------------------------------------------------

func _aplicar(novas: Array) -> bool:
	if LogoSystem.drawing_error(_data, _chave, novas) != "":
		return false
	_partes = novas
	_logo = LogoSystem.with_parts(_logo, _chave, novas)
	mudou.emit(_logo)
	selecao_mudou.emit()
	queue_redraw()
	return true


func _lembrar(partes: Array) -> void:
	_passado.append(partes.duplicate(true))
	if _passado.size() > DESFAZER_MAX:
		_passado.pop_front()


## Uma mudança inteira, com volta.
func _mudar(novas: Array) -> bool:
	var antes := _partes
	if not _aplicar(novas):
		return false
	_lembrar(antes)
	selecao_mudou.emit()
	return true


func _escolher(parte: int, ponto: int) -> void:
	_parte = parte
	_ponto = ponto
	selecao_mudou.emit()
	queue_redraw()


func pode(acao: String) -> bool:
	match acao:
		"curva":
			return _ponto >= 0
		"apagar":
			return _ponto >= 0 and _partes[_parte].size() > 3
		"parte":
			return _partes.size() < int(LogoSystem.cfg(_data).max_parts)
		"sem_parte":
			return _partes.size() > 1
	return not _passado.is_empty()


func em_curva() -> bool:
	return _ponto >= 0 and _partes[_parte][_ponto][2] > 0.5


func alternar_curva() -> void:
	if pode("curva"):
		var novas := _partes.duplicate(true)
		novas[_parte][_ponto][2] = 0.0 if em_curva() else 1.0
		_mudar(novas)


func apagar_ponto() -> void:
	if pode("apagar"):
		var novas := _partes.duplicate(true)
		novas[_parte].remove_at(_ponto)
		if _mudar(novas):
			_escolher(_parte, -1)


## Um quadrado no centro, pronto para puxar.
func nova_parte() -> void:
	if not pode("parte"):
		return
	var novas := _partes.duplicate(true)
	novas.append([Vector2(20, 20), Vector2(28, 20), Vector2(28, 28), Vector2(20, 28)].map(func(g):
		var p := _para_desenho(g)
		return [p.x, p.y, 0.0]))
	if _mudar(novas):
		_escolher(novas.size() - 1, -1)


func apagar_parte() -> void:
	if pode("sem_parte"):
		var novas := _partes.duplicate(true)
		novas.remove_at(_parte)
		if _mudar(novas):
			_escolher(0, -1)


func desfazer() -> void:
	if _passado.is_empty():
		return
	var antes: Array = _passado.pop_back()
	_parte = mini(_parte, antes.size() - 1)
	_ponto = -1
	_aplicar(antes)


# --- Mouse e teclado ---------------------------------------------------------------

func _gui_input(evento: InputEvent) -> void:
	if evento is InputEventMouseButton:
		if evento.button_index == MOUSE_BUTTON_LEFT:
			if evento.pressed:
				_pegar(evento.position)
			else:
				_soltar()
			accept_event()
		elif evento.button_index == MOUSE_BUTTON_RIGHT and evento.pressed and _arrasto == "":
			if _achar_ponto(evento.position):
				apagar_ponto()
			accept_event()
	elif evento is InputEventMouseMotion and _arrasto != "":
		_arrastar(evento.position)
		accept_event()
	elif evento is InputEventKey and evento.pressed and _arrasto == "":
		if evento.keycode in [KEY_DELETE, KEY_BACKSPACE]:
			apagar_ponto()
			accept_event()
		elif evento.keycode == KEY_Z and evento.is_command_or_control_pressed():
			desfazer()
			accept_event()


## Escolhe o vértice sob o cursor, começando pela parte já escolhida.
func _achar_ponto(tela: Vector2) -> bool:
	for p in [_parte] + range(_partes.size()):
		for i in _partes[p].size():
			if _na_tela(_pos(_partes[p][i])).distance_to(tela) <= ALCANCE:
				_escolher(p, i)
				return true
	return false


func _pegar(tela: Vector2) -> void:
	grab_focus()
	_antes = _partes.duplicate(true)
	if _achar_ponto(tela):
		_arrasto = "ponto"
		return
	var parte: Array = _partes[_parte]
	for i in parte.size():
		if _meio(parte, i).distance_to(tela) <= ALCANCE:
			var novas := _partes.duplicate(true)
			var p := _para_desenho(_na_grade(tela))
			novas[_parte].insert(i + 1, [p.x, p.y, 0.0])
			if _aplicar(novas):
				_escolher(_parte, i + 1)
				_arrasto = "ponto"
			return
	for p in [_parte] + range(_partes.size()):
		if Geometry2D.is_point_in_polygon(tela, _contorno(_partes[p])):
			_escolher(p, -1)
			_arrasto = "parte"
			_pego = _na_grade(tela)
			return
	_escolher(_parte, -1)


func _arrastar(tela: Vector2) -> void:
	var novas := _partes.duplicate(true)
	if _arrasto == "ponto":
		var p := _para_desenho(_na_grade(tela))
		novas[_parte][_ponto][0] = p.x
		novas[_parte][_ponto][1] = p.y
	else:
		var passo := _na_grade(tela) - _pego
		for i in novas[_parte].size():
			var g := _para_grade() * _pos(_antes[_parte][i]) + passo
			if g != g.clamp(Vector2.ONE * -1.5, Vector2.ONE * (LogoSystem.SIDE + 1.5)):
				return
			var p := _para_desenho(g)
			novas[_parte][i][0] = p.x
			novas[_parte][i][1] = p.y
	if novas != _partes:
		_aplicar(novas)


func _soltar() -> void:
	if _arrasto != "" and _antes != _partes:
		_lembrar(_antes)
		selecao_mudou.emit()
	_arrasto = ""
	queue_redraw()


# --- Desenho -------------------------------------------------------------------------

func _draw() -> void:
	var quadro := Rect2(Vector2.ZERO, custom_minimum_size)
	draw_rect(quadro, UIKit.BG)
	draw_texture_rect(LogoLab.textura(_data, _logo, UIKit.lab_color("player"), int(_lado)), quadro, false)
	for i in range(0, int(LogoSystem.SIDE) + 1, 4):
		var t := i * _lado / LogoSystem.SIDE
		var cor := Color(UIKit.MUTED, 0.45 if i == int(LogoSystem.SIDE / 2.0) else 0.16)
		draw_line(Vector2(t, 0), Vector2(t, _lado), cor)
		draw_line(Vector2(0, t), Vector2(_lado, t), cor)
	for p in _partes.size():
		if p != _parte:
			for v in _partes[p]:
				_marca(_na_tela(_pos(v)), 2.5, UIKit.CARD, v[2] > 0.5)
	var parte: Array = _partes[_parte]
	var linha := _contorno(parte)
	linha.append(linha[0])
	# Duas linhas, clara e escura: uma delas se lê sobre qualquer cor.
	draw_polyline(linha, UIKit.CARD, 3.0, true)
	draw_polyline(linha, UIKit.TEXT, 1.0, true)
	if _arrasto == "" and parte.size() < int(LogoSystem.cfg(_data).max_points):
		for i in parte.size():
			if linha[i].distance_to(linha[i + 1]) >= RAIO * 4.0:
				var m := _meio(parte, i)
				_marca(m, 5.0, UIKit.CARD, true)
				draw_line(m - Vector2(3, 0), m + Vector2(3, 0), UIKit.TEXT)
				draw_line(m - Vector2(0, 3), m + Vector2(0, 3), UIKit.TEXT)
	for i in parte.size():
		_marca(linha[i], RAIO, UIKit.ACCENT if i == _ponto else UIKit.CARD, parte[i][2] > 0.5)


## Quadrado é canto reto, círculo é curva.
func _marca(onde: Vector2, raio: float, cor: Color, redonda: bool) -> void:
	if redonda:
		draw_circle(onde, raio + 1.0, UIKit.TEXT, true, -1.0, true)
		draw_circle(onde, raio, cor, true, -1.0, true)
	else:
		draw_rect(Rect2(onde - Vector2.ONE * (raio + 1.0), Vector2.ONE * (raio + 1.0) * 2.0), UIKit.TEXT)
		draw_rect(Rect2(onde - Vector2.ONE * raio, Vector2.ONE * raio * 2.0), cor)
