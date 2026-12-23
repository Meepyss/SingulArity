class_name Miniatura
extends TextureRect
## Foto de um móvel para o catálogo: as mesmas peças do campus, num mundo 3D
## próprio, desenhadas uma vez só.

const LADO := 64


## `larga` troca o quadrado por uma foto desse tamanho, com a peça enquadrada rente:
## é a dos prédios.
func _init(sim: Simulation, def: Dictionary, lado: int = LADO, larga: Vector2i = Vector2i.ZERO) -> void:
	var tamanho := larga if larga != Vector2i.ZERO else Vector2i(lado, lado)
	custom_minimum_size = tamanho
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = MOUSE_FILTER_IGNORE
	var tela := SubViewport.new()
	tela.size = tamanho * 2
	tela.own_world_3d = true
	tela.transparent_bg = true
	tela.msaa_3d = Viewport.MSAA_4X
	tela.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(tela)
	var caixa := AABB()
	for peca in PlantaCampus.pecas_do_movel(sim, def, 0, 0, 0, true):
		tela.add_child(Pecas.varias(peca[0], [peca[1]], [peca[2]]))
		var parte: AABB = peca[1] * Pecas.malha(peca[0]).get_aabb()
		caixa = parte if caixa.size == Vector3.ZERO else caixa.merge(parte)
	var ambiente := WorldEnvironment.new()
	ambiente.environment = Environment.new()
	ambiente.environment.background_mode = Environment.BG_COLOR
	ambiente.environment.background_color = Color(0, 0, 0, 0)
	ambiente.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.environment.ambient_light_color = Color("c9d6ea")
	ambiente.environment.ambient_light_energy = 0.4
	tela.add_child(ambiente)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 0.55 if larga == Vector2i.ZERO else 0.8  # a maquete é um dia claro
	sol.rotation_degrees = Vector3(-52, 25, 0)
	tela.add_child(sol)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(caixa.size.length(), 1.0) * 0.95
	camera.rotation_degrees = Vector3(-30, 40, 0)
	if larga != Vector2i.ZERO:
		var vista := Transform3D(Basis.from_euler(camera.rotation), caixa.get_center()).affine_inverse() * caixa
		camera.size = maxf(vista.size.y, vista.size.x * tamanho.y / tamanho.x) * 1.02
	camera.position = caixa.get_center() + Basis.from_euler(camera.rotation) * Vector3(0, 0, 20)
	tela.add_child(camera)
	texture = tela.get_texture()
