extends SceneTree
## Fotos das origens de compute na aba Compute, tiradas das peças do Blender com
## fundo transparente. Rode de novo quando o rack mudar:
##   xvfb-run -a godot -s tools/fotos_compute.gd

const PASTA := "res://assets/compute/"
const TAMANHO := Vector2i(260, 210)
## Quantos racks aparecem em cada foto, em fileiras de três.
const FOTOS := {"rack1": 1, "rack3": 3, "rack6": 6}

var _telas := {}
var _quadros := 0


func _process(_delta: float) -> bool:
	_quadros += 1
	if _quadros == 2:
		DirAccess.make_dir_recursive_absolute(PASTA)
		for nome in FOTOS:
			_telas[nome] = _montar(FOTOS[nome])
	elif _quadros == 12:
		for nome in _telas:
			var foto: Image = _telas[nome].get_texture().get_image()
			foto.resize(TAMANHO.x, TAMANHO.y, Image.INTERPOLATE_LANCZOS)
			foto.save_png(PASTA + nome + ".png")
		return true
	return false


func _montar(racks: int) -> SubViewport:
	var tela := SubViewport.new()
	tela.size = TAMANHO * 2
	tela.own_world_3d = true
	tela.transparent_bg = true
	tela.msaa_3d = Viewport.MSAA_4X
	tela.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(tela)
	var caixa := AABB()
	for i in racks:
		var lugar := Transform3D(Basis(), Vector3(i % 3, 0, i / 3 * 2.4))
		tela.add_child(Pecas.varias("rack", [lugar], []))
		var parte := lugar * Pecas.malha("rack").get_aabb()
		caixa = parte if i == 0 else caixa.merge(parte)
	var ambiente := WorldEnvironment.new()
	ambiente.environment = Environment.new()
	ambiente.environment.background_mode = Environment.BG_COLOR
	ambiente.environment.background_color = Color(0, 0, 0, 0)
	ambiente.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.environment.ambient_light_color = Color("c9d6ea")
	ambiente.environment.ambient_light_energy = 0.4
	tela.add_child(ambiente)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 0.7
	sol.shadow_enabled = true
	sol.rotation_degrees = Vector3(-52, 25, 0)
	tela.add_child(sol)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation_degrees = Vector3(-30, 40, 0)
	var vista := Transform3D(Basis.from_euler(camera.rotation), caixa.get_center()).affine_inverse() * caixa
	camera.size = maxf(vista.size.y, vista.size.x * TAMANHO.y / TAMANHO.x) * 1.04
	camera.position = caixa.get_center() + Basis.from_euler(camera.rotation) * Vector3(0, 0, 40)
	tela.add_child(camera)
	return tela
