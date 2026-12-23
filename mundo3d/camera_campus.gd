class_name CameraCampus
extends Node3D
## Câmera do campus: ortográfica, olhando de cima em ângulo. Este nó é o ponto
## do chão para onde ela olha. Gira em passos de 90 graus.

signal girou

const INCLINACAO := -35.0
const DISTANCIA := 90.0
const ZOOM_MIN := 7.0
const ZOOM_MAX := 60.0
const VELOCIDADE := 14.0
const PASSO_ZOOM := 1.12

var camera: Camera3D
var giro := 45.0
var limites := Rect2(-10, -10, 40, 40)
## O jogador já mexeu: o enquadramento automático deixa a câmera em paz.
var mexida := false

var _zoom := 18.0
var _destino := Vector3.INF         # para onde desliza; INF quando parada


func _ready() -> void:
	rotation_degrees.y = giro
	var haste := Node3D.new()
	haste.rotation_degrees.x = INCLINACAO
	add_child(haste)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = _zoom
	camera.position.z = DISTANCIA
	camera.far = 260.0
	haste.add_child(camera)
	camera.make_current()


func _process(delta: float) -> void:
	var peso := minf(1.0, delta * 12.0)
	rotation.y = lerp_angle(rotation.y, deg_to_rad(giro), peso)
	camera.size = lerpf(camera.size, _zoom, peso)
	if _destino != Vector3.INF:
		position = position.lerp(_destino, peso)
		if position.distance_to(_destino) < 0.01:
			_destino = Vector3.INF
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var d := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if d != Vector2.ZERO:
		_andar(d.normalized() * VELOCIDADE * delta * camera.size / 18.0)


func _andar(d: Vector2) -> void:
	mexida = true
	_destino = Vector3.INF
	position += Basis(Vector3.UP, rotation.y) * Vector3(d.x, 0, d.y)
	position.x = clampf(position.x, limites.position.x, limites.end.x)
	position.z = clampf(position.z, limites.position.y, limites.end.y)


## Arrasto do mouse, em pixels da interface: o chão acompanha o cursor.
func arrastar(pixels: Vector2) -> void:
	var escala := camera.size / get_viewport().get_visible_rect().size.y
	_andar(Vector2(-pixels.x, -pixels.y / sin(deg_to_rad(-INCLINACAO))) * escala)


func aproximar(passos: int) -> void:
	mexida = true
	_zoom = clampf(_zoom * pow(PASSO_ZOOM, -passos), ZOOM_MIN, ZOOM_MAX)


func girar(passos: int) -> void:
	giro = wrapf(giro + 90.0 * passos, 0.0, 360.0)
	girou.emit()


## Mostra a área inteira dentro do retângulo livre da tela (sem barras e cards).
## `suave` desliza até lá em vez de cortar.
func enquadrar(area: Rect2, livre: Rect2, suave: bool = false) -> void:
	var tela := get_viewport().get_visible_rect().size
	var direita := Vector2(cos(deg_to_rad(giro)), -sin(deg_to_rad(giro)))
	var fundo := Vector2(sin(deg_to_rad(giro)), cos(deg_to_rad(giro)))
	var largura := absf(direita.x) * area.size.x + absf(direita.y) * area.size.y
	var altura := (absf(fundo.x) * area.size.x + absf(fundo.y) * area.size.y) * sin(deg_to_rad(-INCLINACAO)) + 2.0
	_zoom = clampf(maxf(altura / livre.size.y, largura / livre.size.x) * tela.y, ZOOM_MIN, ZOOM_MAX)
	if not suave:
		camera.size = _zoom
		rotation.y = deg_to_rad(giro)
	var metros := _zoom / tela.y
	var desvio := (tela / 2.0 - livre.get_center()) * metros
	var c := area.get_center() + direita * desvio.x + fundo * desvio.y / sin(deg_to_rad(-INCLINACAO))
	_destino = Vector3(c.x, 0, c.y)
	if not suave:
		position = _destino
		_destino = Vector3.INF
	mexida = false


func ponto_no_chao(tela: Vector2) -> Vector3:
	var p: Variant = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(tela), camera.project_ray_normal(tela))
	return p if p != null else Vector3.INF


func na_tela(ponto: Vector3) -> Vector2:
	return camera.unproject_position(ponto)


func pixels_por_metro() -> float:
	return get_viewport().get_visible_rect().size.y / camera.size
