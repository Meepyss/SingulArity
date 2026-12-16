extends Node3D
## PROTÓTIPO DESCARTÁVEL da Fase 4 (ver docs/fase4-prototipo.md).
##
## Uma sala, mesas posicionadas no grid e colaboradores andando até a mesa.
## Serve para medir custo (código, desempenho, re-bake de navegação), não para
## virar o mundo 3D definitivo. Nada aqui deve ser importado por sim/ ou ui/.
##
## Regra que o protótipo respeita: o 3D só LÊ a Simulation via GameState
## (funcionários, equipe, moral, ritmo, caixa) e só ENVIA ações públicas
## (contratar, pausar, velocidade). O layout fica local: ainda não existe
## modelo de layout no WorldState nem ação de compra de item na simulação.
##
## Controles: B modo construção, Tab troca item, R gira, clique coloca,
## Ctrl+Z desfaz, M mobília automática, H contrata, Espaço pausa, 1-3
## velocidade, Q/E gira câmera, roda zoom, WASD ou botão do meio pan,
## clique num avatar mostra os dados do colaborador.

const AvatarScript := preload("res://prototipos/mundo3d/avatar.gd")
const CameraRig := preload("res://prototipos/mundo3d/camera_rig.gd")
const ITEMS_PATH := "res://prototipos/mundo3d/itens.json"

const ROOM := Vector2i(14, 10)          # células (1 m cada)
const WALL_HEIGHT := 0.6                # baixa, como parede "recortada"
const DOOR_X := 7                       # porta na parede de baixo (z = ROOM.y)
const FACING := [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0)]

var items: Dictionary = {}
var build_mode: bool = false
var item_ids: Array = []
var item_index: int = 0
var rot: int = 0
var spent: int = 0
var last_bake_ms: float = 0.0
var bake_count: int = 0

var _nav: NavigationRegion3D
var _props: Node3D                     # cadeiras: fora da região, não bloqueiam
var _avatars_root: Node3D
var _rig: Node3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _hud: Label
var _info: Label
var _help: Label

var _occupied: Dictionary = {}         # Vector2i -> true (móvel ou assento)
var _placed: Array = []                # pilha para desfazer
var _desks: Array = []                 # [{node, chair, seat, look, owner}]
var _avatars: Dictionary = {}          # employee id -> avatar
var _selected: String = ""
var _hover_cell: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	items = JSON.parse_string(FileAccess.get_file_as_string(ITEMS_PATH))
	items.erase("_nota")
	item_ids = items.keys()
	_build_world()
	_build_hud()
	_ensure_game()
	EventBus.sim_changed.connect(sync_from_sim)
	EventBus.month_closed.connect(func(_r): sync_from_sim())
	rebake()
	sync_from_sim()


# --- Partida -----------------------------------------------------------------------

## Rodado sozinho, o protótipo cria uma partida e deixa o bot jogar alguns meses
## para ter gente no escritório. O bot usa as mesmas ações públicas da interface.
func _ensure_game() -> void:
	if GameState.has_game():
		return
	GameState.new_game(7)
	var sim: Simulation = GameState.sim
	var bot := AutoPlayer.new("equilibrado")
	bot.act(sim)
	sim.month_closed.connect(bot.on_month_closed.bind(sim))
	sim.advance_months(3)
	sim.month_closed.disconnect(bot.on_month_closed)
	sim.clock.set_paused(true)


# --- Mundo -------------------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.13, 0.14, 0.17)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.35
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.75
	add_child(sun)

	_nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.25
	nm.agent_height = 1.5
	nm.agent_max_climb = 0.2
	nm.cell_size = 0.25
	nm.cell_height = 0.1
	_nav.navigation_mesh = nm
	NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, nm.cell_height)
	add_child(_nav)
	_props = Node3D.new()
	add_child(_props)
	_avatars_root = Node3D.new()
	add_child(_avatars_root)

	# Chão com um pouco de calçada na frente da porta.
	_box(_nav, Vector3(ROOM.x, 0.1, ROOM.y + 2), Vector3(ROOM.x / 2.0, -0.05, (ROOM.y + 2) / 2.0), Color(0.5, 0.53, 0.58))
	var wall_col := Color(0.86, 0.8, 0.7)
	_box(_nav, Vector3(ROOM.x, WALL_HEIGHT, 0.15), Vector3(ROOM.x / 2.0, WALL_HEIGHT / 2.0, 0), wall_col)
	_box(_nav, Vector3(0.15, WALL_HEIGHT, ROOM.y), Vector3(0, WALL_HEIGHT / 2.0, ROOM.y / 2.0), wall_col)
	_box(_nav, Vector3(0.15, WALL_HEIGHT, ROOM.y), Vector3(ROOM.x, WALL_HEIGHT / 2.0, ROOM.y / 2.0), wall_col)
	_box(_nav, Vector3(DOOR_X, WALL_HEIGHT, 0.15), Vector3(DOOR_X / 2.0, WALL_HEIGHT / 2.0, ROOM.y), wall_col)
	_box(_nav, Vector3(ROOM.x - DOOR_X - 1, WALL_HEIGHT, 0.15), Vector3((DOOR_X + 1 + ROOM.x) / 2.0, WALL_HEIGHT / 2.0, ROOM.y), wall_col)
	# Copa: balcão no canto, células reservadas.
	_box(_nav, Vector3(3, 0.9, 0.6), Vector3(1.5, 0.45, 0.4), Color(0.45, 0.35, 0.3))
	for x in 3:
		for z in 2:
			_occupied[Vector2i(x, z)] = true
	# Corredor da porta fica livre.
	for z in range(ROOM.y - 2, ROOM.y):
		_occupied[Vector2i(DOOR_X, z)] = true

	_rig = CameraRig.new()
	_rig.position = Vector3(ROOM.x / 2.0, 0, ROOM.y / 2.0)
	add_child(_rig)

	_ghost = MeshInstance3D.new()
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.material_override = _ghost_mat
	_ghost.visible = false
	add_child(_ghost)


func _box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


## Re-bake síncrono da malha de navegação. É um dos custos medidos: cada móvel
## colocado muda a malha. A geometria de origem é montada em código a partir das
## malhas primitivas (que vivem na CPU); deixar o Godot ler as malhas visuais do
## RenderingServer bloqueia a renderização e gera aviso de desempenho.
func rebake() -> void:
	var t := Time.get_ticks_usec()
	var source := NavigationMeshSourceGeometryData3D.new()
	_collect_geometry(_nav, source)
	var nm: NavigationMesh = _nav.navigation_mesh
	NavigationServer3D.bake_from_source_geometry_data(nm, source)
	_nav.navigation_mesh = nm
	last_bake_ms = (Time.get_ticks_usec() - t) / 1000.0
	bake_count += 1
	for a in _avatars.values():
		a.has_target = false
	_assign_targets(true)


func _collect_geometry(node: Node, source: NavigationMeshSourceGeometryData3D) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh is PrimitiveMesh:
			source.add_mesh_array(child.mesh.get_mesh_arrays(), child.global_transform)
		_collect_geometry(child, source)


# --- Construção --------------------------------------------------------------------

## Células do móvel e do assento para uma posição e rotação.
func footprint(item_id: String, cell: Vector2i, r: int) -> Dictionary:
	var size: Array = items[item_id].celulas
	var f: Vector2i = FACING[r]
	var w := int(size[0])
	var d := int(size[1])
	var along := Vector2i(1, 0) if f.y != 0 else Vector2i(0, 1)
	var cells: Array = []
	var seat: Array = []
	# O móvel cresce para trás (-f); o assento fica uma célula à frente (+f).
	for i in w:
		for j in d:
			cells.append(cell + along * i - f * j)
		if items[item_id].assento:
			seat.append(cell + along * i + f)
	return {"cells": cells, "seat": seat}


func can_place(item_id: String, cell: Vector2i, r: int) -> bool:
	var fp := footprint(item_id, cell, r)
	for c in fp.cells + fp.seat:
		if c.x < 0 or c.y < 0 or c.x >= ROOM.x or c.y >= ROOM.y:
			return false
		if _occupied.has(c):
			return false
	return true


static func _center(cells: Array) -> Vector3:
	var s := Vector2.ZERO
	for c in cells:
		s += Vector2(c) + Vector2(0.5, 0.5)
	s /= cells.size()
	return Vector3(s.x, 0, s.y)


func place_item(item_id: String, cell: Vector2i, r: int, do_rebake: bool = true) -> bool:
	if not can_place(item_id, cell, r):
		return false
	var fp := footprint(item_id, cell, r)
	var center := _center(fp.cells)
	var root := Node3D.new()
	_nav.add_child(root)
	var entry := {"node": root, "cells": fp.cells + fp.seat, "cost": int(items[item_id].preco)}
	if item_id == "mesa":
		var long_x: bool = FACING[r].y != 0
		var size := Vector3(2.0 if long_x else 0.9, 0.75, 0.9 if long_x else 2.0)
		_box(root, size, center + Vector3(0, 0.375, 0), Color(0.62, 0.48, 0.34))
		var monitor := _box(root, Vector3(0.6 if long_x else 0.08, 0.4, 0.08 if long_x else 0.6), center + Vector3(0, 0.95, 0), Color(0.15, 0.15, 0.18))
		monitor.position -= Vector3(FACING[r].x, 0, FACING[r].y) * 0.2
		var seat_pos := _center(fp.seat)
		var chair := _box(_props, Vector3(0.45, 0.45, 0.45), seat_pos + Vector3(0, 0.225, 0), Color(0.2, 0.22, 0.28))
		var desk := {"node": root, "chair": chair, "seat": seat_pos, "look": center, "owner": ""}
		_desks.append(desk)
		entry["desk"] = desk
	else:
		var pot := _box(root, Vector3(0.4, 0.4, 0.4), center + Vector3(0, 0.2, 0), Color(0.55, 0.35, 0.25))
		var leaves := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.35
		s.height = 0.7
		leaves.mesh = s
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.6, 0.3)
		leaves.material_override = mat
		leaves.position = pot.position + Vector3(0, 0.5, 0)
		root.add_child(leaves)
	for c in entry.cells:
		_occupied[c] = true
	_placed.append(entry)
	spent += entry.cost
	if do_rebake:
		rebake()
	return true


func undo() -> void:
	if _placed.is_empty():
		return
	var entry: Dictionary = _placed.pop_back()
	for c in entry.cells:
		_occupied.erase(c)
	spent -= entry.cost
	if entry.has("desk"):
		entry.desk.chair.queue_free()
		_desks.erase(entry.desk)
	_nav.remove_child(entry.node)
	entry.node.queue_free()
	rebake()


## "Modo automático": põe uma mesa para cada colaborador sem mesa, varrendo o
## grid. É a versão do protótipo para quem não quer construir.
func auto_furnish() -> int:
	var missing := 0
	for e in GameState.sim.state.employees:
		if _desk_of(e.id).is_empty():
			missing += 1
	var need := missing - _free_desks()
	var placed := 0
	for z in range(0, ROOM.y, 3):  # fileiras com corredor entre elas
		for x in range(0, ROOM.x, 2):
			if placed >= need:
				break
			if place_item("mesa", Vector2i(x, z + 1), 2, false) or place_item("mesa", Vector2i(x, z), 0, false):
				placed += 1
	if placed > 0:
		rebake()
	return placed


func _free_desks() -> int:
	return _desks.filter(func(d): return d.owner == "").size()


# --- Sincronização com a simulação -----------------------------------------------

func sync_from_sim() -> void:
	if not GameState.has_game():
		return
	var s: WorldState = GameState.sim.state
	var alive := {}
	for e in s.employees:
		alive[e.id] = e
	for id in _avatars.keys():
		if not alive.has(id):
			_avatars[id].queue_free()
			_avatars.erase(id)
			var d := _desk_of(id)
			if not d.is_empty():
				d.owner = ""
	for e in s.employees:
		if not _avatars.has(e.id):
			var a: Node3D = AvatarScript.new()
			_avatars_root.add_child(a)
			# Chega pela calçada, espalhado, para não nascerem todos no mesmo ponto.
			var k := _avatars.size()
			a.global_position = Vector3(DOOR_X + 0.5 + (k % 7 - 3) * 0.6, 0, ROOM.y + 0.7 + (k / 7 % 2) * 0.6)
			_avatars[e.id] = a
	_assign_targets(false)
	for e in s.employees:
		_avatars[e.id].apply_employee(e, s.work_pace, not _desk_of(e.id).is_empty())
	_refresh_info()


func _desk_of(employee_id: String) -> Dictionary:
	for d in _desks:
		if d.owner == employee_id:
			return d
	return {}


func _assign_targets(force: bool) -> void:
	if not GameState.has_game():
		return
	var waiting := 0
	for e in GameState.sim.state.employees:
		if not _avatars.has(e.id):
			continue
		var d := _desk_of(e.id)
		if d.is_empty():
			for free in _desks:
				if free.owner == "":
					free.owner = e.id
					d = free
					break
		var a = _avatars[e.id]
		if d.is_empty():
			# Sem mesa: espera em pé perto da copa.
			var spot := Vector3(0.8 + (waiting % 5) * 0.7, 0, 2.6 + (waiting / 5) * 0.7)
			waiting += 1
			a.go_to(spot, Vector3(1.5, 0, 0.4), force)
		else:
			a.go_to(d.seat, d.look, force)
		a.apply_employee(e, GameState.sim.state.work_pace, not d.is_empty())


# --- Entrada e HUD -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _rig.handle_input(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_B:
				build_mode = not build_mode
			KEY_TAB:
				item_index = (item_index + 1) % item_ids.size()
			KEY_R:
				rot = (rot + 1) % 4
			KEY_Z:
				if event.ctrl_pressed:
					undo()
			KEY_M:
				auto_furnish()
			KEY_H:
				_hire_one()
			KEY_SPACE:
				GameClock.toggle_pause()
			KEY_1, KEY_2, KEY_3:
				GameClock.set_speed(event.keycode - KEY_1)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if build_mode:
			place_item(item_ids[item_index], _hover_cell, rot)
		else:
			_pick_avatar(event.position)


func _hire_one() -> void:
	var s: WorldState = GameState.sim.state
	if s.candidates.is_empty():
		return
	var msg: String = GameState.sim.hire(s.candidates[0].id, "research")
	if msg != "":
		_info.text = msg


func _pick_avatar(screen_pos: Vector2) -> void:
	var cam: Camera3D = _rig.camera
	var best := ""
	var best_d := 40.0
	for id in _avatars:
		var p := cam.unproject_position(_avatars[id].global_position + Vector3(0, 0.8, 0))
		var d := p.distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = id
	_selected = best
	_refresh_info()


func _refresh_info() -> void:
	if _selected == "" or not GameState.has_game():
		_info.text = ""
		return
	var e := GameState.sim.state.find_by_id(GameState.sim.state.employees, _selected)
	if e.is_empty():
		_selected = ""
		_info.text = ""
		return
	_info.text = "%s\nEquipe: %s\nEspecialidade: %s\nMoral: %d\nSalário: $%d\n(no jogo, abriria a aba Pessoas)" % [
		e.name, PeopleSystem.TEAM_NAMES.get(e.team, e.team), PeopleSystem.SKILL_NAMES.get(e.specialty, e.specialty),
		int(e.morale), int(e.salary)]


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(12, 8)
	layer.add_child(_hud)
	_info = Label.new()
	_info.anchor_left = 1.0
	_info.anchor_right = 1.0
	_info.position = Vector2(-320, 8)
	_info.size = Vector2(300, 140)
	layer.add_child(_info)
	_help = Label.new()
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.position = Vector2(12, -52)
	_help.text = "B construir · Tab item · R girar · clique colocar · Ctrl+Z desfazer · M mobília automática · H contratar\nEspaço pausa · 1-3 velocidade · Q/E girar câmera · roda zoom · WASD/botão do meio mover · clique no avatar = detalhes"
	layer.add_child(_help)


func _process(_delta: float) -> void:
	_update_ghost()
	var s: WorldState = GameState.sim.state if GameState.has_game() else null
	var walking := 0
	for a in _avatars.values():
		if a.is_walking():
			walking += 1
	var item: Dictionary = items[item_ids[item_index]]
	_hud.text = "PROTÓTIPO 3D · %s · caixa $%s · %s\nFPS %d · draw calls %d · avatares %d (andando %d) · mesas %d (livres %d)\nÚltimo bake da navegação: %.1f ms (%d bakes) · gasto em obra (local, não cobra): $%d%s" % [
		GameState.sim.clock.date.to_iso() if s else "-", s.cash if s else 0,
		"pausado" if GameClock.is_paused() else "rodando",
		Engine.get_frames_per_second(), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		_avatars.size(), walking, _desks.size(), _free_desks(), last_bake_ms, bake_count, spent,
		("\nCONSTRUÇÃO: %s ($%d) · rotação %d" % [item.nome, int(item.preco), rot * 90]) if build_mode else ""]


func _update_ghost() -> void:
	_ghost.visible = build_mode
	if not build_mode:
		return
	var p = _rig.ground_point(get_viewport().get_mouse_position())
	if p == null:
		return
	_hover_cell = Vector2i(floori(p.x), floori(p.z))
	var id: String = item_ids[item_index]
	var fp := footprint(id, _hover_cell, rot)
	var all: Array = fp.cells + fp.seat
	var b := BoxMesh.new()
	var mn := Vector2(all[0])
	var mx := Vector2(all[0])
	for cell in all:
		mn = mn.min(Vector2(cell))
		mx = mx.max(Vector2(cell))
	b.size = Vector3(mx.x - mn.x + 1, 0.8, mx.y - mn.y + 1)
	_ghost.mesh = b
	_ghost.position = Vector3((mn.x + mx.x + 1) / 2.0, 0.4, (mn.y + mx.y + 1) / 2.0)
	var ok := can_place(id, _hover_cell, rot)
	_ghost_mat.albedo_color = Color(0.3, 0.9, 0.4, 0.35) if ok else Color(0.95, 0.3, 0.3, 0.35)


## Resumo para o teste de fumaça.
func stats() -> Dictionary:
	var seated := 0
	for a in _avatars.values():
		if a.sitting and not _desk_of(a.employee_id).is_empty():
			seated += 1
	return {"avatars": _avatars.size(), "desks": _desks.size(), "seated": seated, "bake_ms": last_bake_ms}
