extends Node3D
## Avatar descartável do protótipo: cápsula + cabeça, cor da equipe, um
## NavigationAgent3D para andar até a mesa e um Label3D com o estado.
##
## Não guarda regra de jogo: o estado (moral, equipe) vem do dicionário do
## funcionário, lido da Simulation pelo escritório a cada sincronização.

const TEAM_COLORS := {
	"": Color(0.6, 0.6, 0.62),
	"research": Color(0.25, 0.55, 0.95),
	"training": Color(0.95, 0.6, 0.2),
	"product": Color(0.35, 0.8, 0.45),
}
const SPEED := 1.6
const SIT_DROP := 0.35
const ARRIVE_TOLERANCE := 0.5

var employee_id: String = ""
var target: Vector3 = Vector3.ZERO
var has_target: bool = false
var sitting: bool = false
var stuck: bool = false
var look_point: Vector3 = Vector3.ZERO

var _agent: NavigationAgent3D
var _body: MeshInstance3D
var _material: StandardMaterial3D
var _label: Label3D
var _time: float = 0.0


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.22
	capsule.height = 1.1
	capsule.radial_segments = 8
	capsule.rings = 2
	_body.mesh = capsule
	_body.material_override = _material
	_body.position.y = 0.55
	add_child(_body)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	sphere.radial_segments = 8
	sphere.rings = 4
	head.mesh = sphere
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.93, 0.8, 0.68)
	head.material_override = skin
	head.position.y = 1.28
	add_child(head)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 1.75
	_label.font_size = 64
	_label.outline_size = 12
	_label.no_depth_test = true
	add_child(_label)
	_agent = NavigationAgent3D.new()
	_agent.radius = 0.25
	_agent.height = 1.5
	_agent.path_desired_distance = 0.3
	_agent.target_desired_distance = 0.25
	add_child(_agent)


## Atualiza a aparência a partir do funcionário (dicionário da simulação).
func apply_employee(e: Dictionary, work_pace: String, has_desk: bool) -> void:
	employee_id = e.id
	_material.albedo_color = TEAM_COLORS.get(e.team, TEAM_COLORS[""])
	# Prioridade do indicador: moral baixa > sem mesa > sem equipe > crunch.
	if float(e.morale) < 40.0:
		_set_badge("!", Color(0.95, 0.25, 0.25))
	elif not has_desk:
		_set_badge("sem mesa", Color(0.95, 0.85, 0.3))
	elif e.team == "":
		_set_badge("?", Color(0.8, 0.8, 0.8))
	elif work_pace == "crunch":
		_set_badge("crunch", Color(1.0, 0.55, 0.1))
	else:
		_set_badge("", Color.WHITE)


func _set_badge(text: String, color: Color) -> void:
	_label.text = text
	_label.modulate = color


## force: recalcula o caminho mesmo com o mesmo destino (depois de re-bake).
func go_to(point: Vector3, look_at_point: Vector3, force: bool = false) -> void:
	if has_target and point.is_equal_approx(target) and not force:
		return
	target = point
	look_point = look_at_point
	has_target = true
	sitting = false
	stuck = false
	_agent.target_position = point


func is_walking() -> bool:
	return has_target and not sitting


func _physics_process(delta: float) -> void:
	_time += delta
	if not has_target:
		return
	# O mapa de navegação só fica pronto depois da primeira sincronização.
	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return
	if stuck:
		return
	if sitting:
		# "Digitando": balanço curto, sem esqueleto nem animação importada.
		_body.position.y = 0.55 - SIT_DROP + sin(_time * 12.0) * 0.01
		return
	if _agent.is_navigation_finished():
		# Só senta se chegou de fato; se o destino ficou inalcançável, fica parado
		# em pé e conta como falha (stuck) para a fumaça.
		var gap := target - global_position
		gap.y = 0.0
		if gap.length() > ARRIVE_TOLERANCE:
			stuck = true
			return
		sitting = true
		var face := look_point - global_position
		face.y = 0.0
		if face.length() > 0.01:
			look_at(global_position + face.normalized(), Vector3.UP)
		return
	var next := _agent.get_next_path_position()
	var dir := next - global_position
	dir.y = 0.0
	if dir.length() < 0.001:
		return
	var step := dir.normalized() * SPEED * delta
	global_position += step if step.length() < dir.length() else dir
	look_at(global_position + dir.normalized(), Vector3.UP)
	# Passo: sobe e desce enquanto anda.
	_body.position.y = 0.55 + absf(sin(_time * 10.0)) * 0.05
