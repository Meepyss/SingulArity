extends SceneTree
## Fotos dos lugares para os cartões de Compute, tiradas do próprio mundo 3D.
## Rode de novo quando a paisagem ou uma peça mudar:
##   xvfb-run -a -s "-screen 0 1840x1040x24" godot --resolution 1840x1040 -s tools/fotos_lugares.gd

const PASTA := "res://assets/lugares/"
const TAMANHO := Vector2i(460, 260)

var _campus: Node3D
var _ids: Array = []
var _quadros := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(PASTA)


func _process(_delta: float) -> bool:
	_quadros += 1
	if _quadros == 2:
		_montar()
	elif _quadros > 2 and _quadros % 12 == 0:
		var foto := root.get_texture().get_image()
		foto.resize(TAMANHO.x, TAMANHO.y, Image.INTERPOLATE_LANCZOS)
		foto.save_jpg(PASTA + _ids.pop_front() + ".jpg", 0.9)
		if _ids.is_empty():
			return true
		_mostrar()
	return false


func _montar() -> void:
	var jogo := root.get_node("GameState")
	jogo.new_game(1)
	var sim: Simulation = jogo.sim
	sim.clock.date = SimDate.new(2024, 3, 1)
	sim.clock._accumulator = sim.clock.fraction_at(11.0) / sim.clock.visible_days * 31.0
	sim.clock.paused = true
	sim.state.cash = 9000000000
	var predios := []
	for s in SiteSystem.all(sim):
		_ids.append(s.id)
		if s.id != SiteSystem.HOME:
			sim.buy_site(s.id)
			SiteSystem.owned(sim, s.id).ready = "2017-01-01"
		sim.state.datacenters = []  # a compra montada vai para o prédio deste lugar
		sim.build_datacenter("datacenter_pequeno", s.id)
		sim.buy_gpus("b5", 24)
		predios.append_array(sim.state.datacenters)
	sim.state.datacenters = predios
	for l in sim.state.owned_gpus:
		l.arrives = sim.clock.date.to_iso()
	RackSystem.refresh(sim)
	_campus = load("res://mundo3d/campus.gd").new()
	root.add_child(_campus)
	_mostrar()


func _mostrar() -> void:
	_campus.ir_para(_ids[0])
	_campus.atualizar()
	# Sobra ao fundo, onde fica o que identifica cada lugar.
	var area: Rect2 = _campus.planta.limites
	if _ids[0] != SiteSystem.HOME:
		area = area.grow_individual(4, 15, 0, -1)
	_campus.camera.enquadrar(area, Rect2(Vector2.ZERO, root.size).grow(-root.size.y * 0.04))
