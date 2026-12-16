extends Node3D
## Câmera isométrica do protótipo: ortográfica, gira em passos de 90 graus,
## zoom pela roda do mouse e pan com WASD ou botão do meio.

const PITCH_DEG := -35.0
const DISTANCE := 30.0
const ZOOM_MIN := 6.0
const ZOOM_MAX := 40.0
const PAN_SPEED := 10.0

var camera: Camera3D
var _yaw_target: float = 45.0
var _dragging: bool = false


func _ready() -> void:
	rotation_degrees.y = _yaw_target
	var pitch := Node3D.new()
	pitch.rotation_degrees.x = PITCH_DEG
	add_child(pitch)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18.0
	camera.position.z = DISTANCE
	camera.far = 200.0
	pitch.add_child(camera)
	camera.make_current()


func _process(delta: float) -> void:
	rotation_degrees.y = lerpf(rotation_degrees.y, _yaw_target, minf(1.0, delta * 10.0))
	var move := Vector2(
		Input.get_axis(&"ui_left", &"ui_right") + float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		Input.get_axis(&"ui_up", &"ui_down") + float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if move != Vector2.ZERO:
		var basis_flat := Basis(Vector3.UP, rotation.y)
		position += basis_flat * Vector3(move.x, 0, move.y).normalized() * PAN_SPEED * delta * camera.size / 18.0


func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				camera.size = clampf(camera.size * 0.9, ZOOM_MIN, ZOOM_MAX)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.size = clampf(camera.size * 1.1, ZOOM_MIN, ZOOM_MAX)
				return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = event.pressed
		return true
	if event is InputEventMouseMotion and _dragging:
		var basis_flat := Basis(Vector3.UP, rotation.y)
		var scale := camera.size / float(get_viewport().get_visible_rect().size.y)
		position -= basis_flat * Vector3(event.relative.x, 0, event.relative.y / sin(deg_to_rad(-PITCH_DEG))) * scale
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			_yaw_target -= 90.0
			return true
		if event.keycode == KEY_E:
			_yaw_target += 90.0
			return true
	return false


## Ponto no chão (y = 0) embaixo do cursor.
func ground_point(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)
