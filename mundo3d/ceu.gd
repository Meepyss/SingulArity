class_name Ceu
extends Node3D
## Luz do dia do campus: sol, lua e luz ambiente conforme a hora.

## Hora -> [altura do sol, direção (graus), força, cor, força do ambiente, cor do
## ambiente, noite de 0 a 1]. Ao meio-dia é a luz em que as peças foram pintadas.
const QUADROS := [
	[8.0, -36.0, -45.0, 0.46, Color("ffe3b8"), 0.33, Color("c4d2ea"), 0.0],
	[12.5, -56.0, 25.0, 0.5, Color("fff1d6"), 0.34, Color("c9d6ea"), 0.0],
	[16.5, -42.0, 62.0, 0.48, Color("ffe2ad"), 0.33, Color("cdd2e2"), 0.0],
	[18.5, -24.0, 84.0, 0.42, Color("ffc497"), 0.34, Color("c9b4c6"), 0.35],
	[20.0, -20.0, 92.0, 0.1, Color("c08cb0"), 0.26, Color("7f86c0"), 0.9],
	[21.5, -50.0, 60.0, 0.12, Color("9db4ff"), 0.22, Color("6f80c4"), 1.0],
	[28.5, -50.0, -30.0, 0.12, Color("9db4ff"), 0.22, Color("6f80c4"), 1.0],
	[30.3, -22.0, -62.0, 0.28, Color("ffb98a"), 0.28, Color("a9a6cc"), 0.5],
	[32.0, -36.0, -45.0, 0.46, Color("ffe3b8"), 0.33, Color("c4d2ea"), 0.0],
]
const GRAMA := Color("93ad72")
## Abaixo desta duração (segundos), o dia vira um piscar: a luz varia menos.
const DIA_CURTO := 12.0
const VARIACAO_CURTA := 0.5
const SUAVE := 3.0

var noite := 0.0
var giro := 0.0  # graus a mais no sol: a cena do lançamento o deixa sempre atrás da câmera

var _sol: DirectionalLight3D
var _env: Environment
var _atual := []


func _init() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment = _env
	add_child(we)
	_sol = DirectionalLight3D.new()
	_sol.shadow_enabled = true
	_sol.directional_shadow_max_distance = 180.0
	add_child(_sol)
	_aplicar(quadro(12.5))


## Luz de uma hora, entre os dois quadros vizinhos.
static func quadro(hora: float) -> Array:
	var h := clampf(hora, QUADROS[0][0], QUADROS[-1][0])
	for i in range(1, QUADROS.size()):
		if h <= QUADROS[i][0]:
			return _entre(QUADROS[i - 1], QUADROS[i], inverse_lerp(QUADROS[i - 1][0], QUADROS[i][0], h))
	return QUADROS[-1]


static func _entre(a: Array, b: Array, t: float) -> Array:
	var r := []
	for i in a.size():
		r.append(lerp(a[i], b[i], t))
	return r


## `dia` é a duração real de um dia visível, em segundos. delta < 0 vai direto.
func atualizar(hora: float, dia: float, delta: float) -> void:
	var alvo := quadro(hora)
	if dia < DIA_CURTO:
		alvo = _entre(quadro(12.5), alvo, VARIACAO_CURTA)
	_aplicar(alvo if delta < 0.0 else _entre(_atual, alvo, minf(1.0, delta * SUAVE)))


func _aplicar(q: Array) -> void:
	_atual = q
	_sol.rotation_degrees = Vector3(q[1], q[2] + giro, 0)
	_sol.light_energy = q[3]
	_sol.light_color = q[4]
	_env.ambient_light_energy = q[5]
	_env.ambient_light_color = q[6]
	noite = q[7]
	_env.background_color = GRAMA.lerp(Color("1c2440"), noite * 0.8)
