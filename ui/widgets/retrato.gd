class_name Retrato
extends SubViewportContainer
## Retrato 3D do fundador ou de alguém da equipe, com as mesmas peças do
## campus. Tem mundo próprio, então não aparece no jogo. Arrastar gira.

const GRAUS_POR_PIXEL := 0.6

var _palco: Node3D
var _fundo: Environment


func _init(tamanho: Vector2, corpo_inteiro: bool = true) -> void:
	custom_minimum_size = tamanho
	stretch = true
	mouse_default_cursor_shape = CURSOR_DRAG
	tooltip_text = "Arraste para girar"
	var vista := SubViewport.new()
	vista.own_world_3d = true
	vista.msaa_3d = Viewport.MSAA_4X
	# Quem recebe o arrasto é o container; a vista não precisa de entrada.
	vista.handle_input_locally = false
	add_child(vista)
	var mundo := WorldEnvironment.new()
	_fundo = Environment.new()
	_fundo.background_mode = Environment.BG_COLOR
	_fundo.background_color = UIKit.BG
	_fundo.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_fundo.ambient_light_color = Color("c9d6ea")
	_fundo.ambient_light_energy = 0.34
	mundo.environment = _fundo
	vista.add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_color = Color("fff1d6")
	sol.light_energy = 0.5
	sol.rotation_degrees = Vector3(-35, 30, 0)
	vista.add_child(sol)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.85 if corpo_inteiro else 1.02
	camera.position = Vector3(0, 1.25 if corpo_inteiro else 1.5, 3)
	camera.rotation_degrees.x = -9
	vista.add_child(camera)
	_palco = Node3D.new()
	_palco.rotation_degrees.y = 22
	vista.add_child(_palco)


func mostrar(look: Dictionary) -> void:
	_vestir(Pecas.do_fundador(look), Pecas.cor_fundador(look))


## A mesma cara e a mesma roupa que a pessoa tem no campus.
func mostrar_equipe(id: String, equipe: String) -> void:
	_vestir(Pecas.da_equipe(id), Pecas.cor_da_equipe(id, equipe))


func _vestir(camadas: Array, cor: Color) -> void:
	for c in _palco.get_children():
		_palco.remove_child(c)
		c.queue_free()
	for nome in ["avatar_em_pe"] + camadas:
		_palco.add_child(Pecas.varias(nome, [Transform3D()], [cor]))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_palco.rotation_degrees.y += event.relative.x * GRAUS_POR_PIXEL
		accept_event()
