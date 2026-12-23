class_name RoomSystem
extends RefCounted
## A planta do escritório: salas, ruído e alcance dos móveis.
##
## Salas em `state.campus.rooms`: [{id, kind, x, z, w, d, door, paid, bought,
## started, ready, announced, rushed}].
## `x, z, w, d` são as células de dentro. As paredes ficam na linha entre duas
## células, então não gastam chão, e salas vizinhas dividem a mesma parede.
## `door` é a linha aberta: [x, z, eixo]. Eixo 0 separa (x-1, z) de (x, z); eixo
## 1 separa (x, z-1) de (x, z).
##
## Regras:
## - **Alcance:** um móvel atende quem senta a até `reach` metros, e divide
##   `serves` só entre essas pessoas. Quem não tem mesa circula e usa todos.
## - **Ruído:** móvel barulhento e gente de outra equipe atrapalham até
##   `noise_reach` metros. A parede deixa passar só `noise_wall` do barulho.
## - **Função:** a sala com o tamanho e os móveis que a função pede dá produção à
##   equipe dela, ou faz os móveis de dentro renderem mais.
## - **Obra:** levantar ou reformar leva dias (WorksSystem). Até o fim as paredes já
##   ocupam o lugar, mas não seguram som nem dão função, e a obra faz barulho.
## - **Relações:** no salão, colegas se aproximam no ritmo normal; na mesma sala
##   fechada, mais devagar; em ambientes diferentes, mais devagar ainda.
##
## O resultado fica gravado em cada pessoa (`workplace`, `comfort`, `noise`) e só
## é refeito quando a planta ou a equipe muda.

const OPEN := ""


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.campus


static func rooms(sim: Simulation) -> Array:
	return sim.state.campus.get("rooms", [])


static func find(sim: Simulation, uid: String) -> Dictionary:
	return sim.state.find_by_id(rooms(sim), uid)


static func kind_of(sim: Simulation, room: Dictionary) -> Dictionary:
	return sim.data.get_item("room_kind", room.kind)


static func rect_of(room: Dictionary) -> Rect2i:
	return Rect2i(int(room.x), int(room.z), int(room.w), int(room.d))


## Id da sala em que a célula está; OPEN no salão.
static func room_at(sim: Simulation, cell: Vector2i) -> String:
	for r in rooms(sim):
		if rect_of(r).has_point(cell):
			return r.id
	return OPEN


## O mesmo, mas sala em obra ainda é salão: não isola nem funciona.
static func closed_room_at(sim: Simulation, cell: Vector2i) -> String:
	var id := room_at(sim, cell)
	return id if id != OPEN and WorksSystem.is_done(sim, find(sim, id)) else OPEN


static func _item_room(sim: Simulation, it: Dictionary) -> String:
	return closed_room_at(sim, Vector2i(int(it.x), int(it.z)))


static func items_in(sim: Simulation, room: Dictionary) -> Array:
	return sim.state.campus.items.filter(func(it): return rect_of(room).has_point(Vector2i(int(it.x), int(it.z))))


static func people_in(sim: Simulation, room: Dictionary) -> Array:
	return items_in(sim, room).filter(func(it): return it.person != "").map(func(it): return sim.state.find_by_id(sim.state.employees, it.person))


# --- Paredes ----------------------------------------------------------------------

## Linhas em volta de um retângulo, em ordem de volta: [Vector3i(x, z, eixo)].
static func edges(rect: Rect2i) -> Array:
	var out := []
	for x in range(rect.position.x, rect.end.x):
		out.append(Vector3i(x, rect.end.y, 1))
	for z in range(rect.end.y - 1, rect.position.y - 1, -1):
		out.append(Vector3i(rect.end.x, z, 0))
	for x in range(rect.end.x - 1, rect.position.x - 1, -1):
		out.append(Vector3i(x, rect.position.y, 1))
	for z in range(rect.position.y, rect.end.y):
		out.append(Vector3i(rect.position.x, z, 0))
	return out


## As duas células que a linha separa.
static func sides(edge: Vector3i) -> Array:
	var b := Vector2i(edge.x, edge.y)
	return [b - (Vector2i(1, 0) if edge.z == 0 else Vector2i(0, 1)), b]


## A célula do lado de fora da porta.
static func door_step(room: Dictionary) -> Vector2i:
	var s := sides(Vector3i(room.door[0], room.door[1], room.door[2]))
	return s[0] if rect_of(room).has_point(s[1]) else s[1]


## Linha -> true (parede) ou false (porta). A parede de fora do prédio não entra.
## Porta de uma sala abre também a parede que ela divide com a vizinha.
static func walls(sim: Simulation, extra: Array = []) -> Dictionary:
	var out := {}
	var all := rooms(sim) + extra
	for r in all:
		for e in edges(rect_of(r)):
			if _inside(sim, e):
				out[e] = true
	for r in all:
		out[Vector3i(r.door[0], r.door[1], r.door[2])] = false
	return out


## A linha fica entre duas células abertas do prédio?
static func _inside(sim: Simulation, edge: Vector3i) -> bool:
	return sides(edge).all(func(c): return Rect2i(Vector2i.ZERO, CampusSystem.office_size(sim)).has_point(c) and SpaceSystem.is_open(sim, Rect2i(c, Vector2i.ONE)))


## Células tampadas por móveis. Da mesa, só o tampo: na cadeira dá para passar.
static func solid_cells(sim: Simulation, items: Array) -> Dictionary:
	var out := {}
	for it in items:
		var def := CampusSystem.def_of(sim, it)
		if not bool(def.get("walkable", false)):
			for c in _solid_of(def, int(it.x), int(it.z), int(it.rot)):
				out[c] = true
	return out


static func _solid_of(def: Dictionary, x: int, z: int, rot: int) -> Array:
	var area := CampusSystem.footprint(def, x, z, rot)
	var front: Vector2 = [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)][posmod(rot, 4)]
	var center := Rect2(area).get_center()
	var out := []
	for cx in range(area.position.x, area.end.x):
		for cz in range(area.position.y, area.end.y):
			if not bool(def.get("seat", false)) or (Vector2(cx + 0.5, cz + 0.5) - center).dot(front) < 0.0:
				out.append(Vector2i(cx, cz))
	return out


## Lugares possíveis para a porta, dando a volta na sala a partir do melhor: o que
## fica mais perto da recepção. Os dois lados precisam estar livres, e dali tem de
## dar para chegar à recepção.
static func door_options(sim: Simulation, rect: Rect2i, ignore: String = "") -> Array:
	var solid := solid_cells(sim, sim.state.campus.items)
	var others := rooms(sim).filter(func(r): return r.id != ignore)
	var blocked := {}
	for r in others:
		for e in edges(rect_of(r)):
			blocked[e] = true
	for r in others:
		blocked.erase(Vector3i(r.door[0], r.door[1], r.door[2]))
	for e in edges(rect):
		blocked[e] = true
	var reach := _reachable(sim, blocked)
	var out := edges(rect).filter(func(e):
		var s := sides(e)
		var outer: Vector2i = s[0] if rect.has_point(s[1]) else s[1]
		return _inside(sim, e) and reach.has(outer) and not solid.has(s[0]) and not solid.has(s[1]))
	if out.is_empty():
		return out
	var best := 0
	var score := func(e: Vector3i) -> float: return e.y * 100.0 - absf(e.x + 0.5 * e.z - rect.get_center().x)
	for i in out.size():
		if score.call(out[i]) > score.call(out[best]):
			best = i
	return out.slice(best) + out.slice(0, best)


## Células a que se chega andando da recepção, sem atravessar `blocked`.
static func _reachable(sim: Simulation, blocked: Dictionary) -> Dictionary:
	var open := SpaceSystem.open_cells(sim)
	var seen := {Vector2i(0, CampusSystem.office_size(sim).y - 1): true}
	var queue := seen.keys()
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for step in [[Vector2i(1, 0), Vector3i(c.x + 1, c.y, 0)], [Vector2i(-1, 0), Vector3i(c.x, c.y, 0)],
				[Vector2i(0, 1), Vector3i(c.x, c.y + 1, 1)], [Vector2i(0, -1), Vector3i(c.x, c.y, 1)]]:
			var n: Vector2i = c + step[0]
			if open.has(n) and not seen.has(n) and not blocked.has(step[1]):
				seen[n] = true
				queue.append(n)
	return seen


# --- Construir --------------------------------------------------------------------

## Paredes que ainda não existem, mais a porta. Encostar no prédio ou em outra sala
## sai mais barato.
static func cost(sim: Simulation, rect: Rect2i) -> int:
	var have := walls(sim)
	var new_walls := edges(rect).filter(func(e): return _inside(sim, e) and not have.has(e)).size()
	return maxi(0, new_walls - 1) * int(cfg(sim).wall_price) + int(cfg(sim).door_price)


## Porta `step` lugares depois do melhor, como [x, z, eixo]; [] se não há lugar.
static func door_for(sim: Simulation, rect: Rect2i, step: int = 0) -> Array:
	var options := door_options(sim, rect)
	if options.is_empty():
		return []
	var e: Vector3i = options[posmod(step, options.size())]
	return [e.x, e.y, e.z]


static func build_error(sim: Simulation, kind: String, rect: Rect2i, door_step: int = 0) -> String:
	var def := sim.data.get_item("room_kind", kind)
	if def.is_empty():
		return "Função de sala não encontrada."
	if not CampusSystem.build_area(sim).encloses(rect):
		return "Fora da área de construção."
	if not SpaceSystem.is_open(sim, rect):
		return "Este espaço ainda não é do lab."
	var side := int(cfg(sim).room_min_side)
	if rect.size.x < side or rect.size.y < side or rect.get_area() < int(def.min_area):
		return "Pequena demais: precisa de %d m²." % int(def.min_area)
	for r in rooms(sim):
		if rect_of(r).intersects(rect):
			return "Já existe uma sala aqui."
	for it in sim.state.campus.items:
		var d := CampusSystem.def_of(sim, it)
		var area := CampusSystem.footprint(d, int(it.x), int(it.z), int(it.rot))
		if area.intersects(rect) and not rect.encloses(area):
			return "A parede cortaria: %s." % str(d.name).to_lower()
	var door := door_for(sim, rect, door_step)
	if door.is_empty():
		return "Não há lugar livre para a porta."
	if not all_reachable(sim, walls(sim, [{"x": rect.position.x, "z": rect.position.y, "w": rect.size.x, "d": rect.size.y, "door": door}])):
		return "Fecharia a passagem. Gire a porta com R ou deixe um corredor."
	return CampusSystem._afford(sim, cost(sim, rect))


## Dá para andar da recepção a todas as células do prédio?
static func all_reachable(sim: Simulation, all_walls: Dictionary) -> bool:
	var closed := {}
	for e in all_walls:
		if all_walls[e]:
			closed[e] = true
	return _reachable(sim, closed).size() == SpaceSystem.open_cells(sim).size()


static func build(sim: Simulation, kind: String, rect: Rect2i, door_step: int = 0) -> String:
	var err := build_error(sim, kind, rect, door_step)
	if err != "":
		return err
	var price := cost(sim, rect)
	var r := {"id": sim.state.new_id("s"), "kind": kind, "x": rect.position.x, "z": rect.position.y, "w": rect.size.x, "d": rect.size.y,
		"door": door_for(sim, rect, door_step), "paid": price, "bought": sim.clock.date.to_iso()}
	_start_work(sim, r, 1.0)
	sim.state.campus.rooms.append(r)
	CampusSystem._spend(sim, price)
	return ""


static func work_days(sim: Simulation, rect: Rect2i) -> int:
	return roundi(float(sim.cfg.works.room_days) + rect.get_area() * float(sim.cfg.works.room_days_per_cell))


static func _start_work(sim: Simulation, r: Dictionary, share: float) -> void:
	r.merge({"started": sim.clock.date.to_iso(), "ready": sim._plus_days(roundi(work_days(sim, rect_of(r)) * share)),
		"announced": false, "rushed": false}, true)


## Derrubar devolve como móvel: tudo no dia, depois só uma parte.
static func remove(sim: Simulation, uid: String) -> String:
	var r := find(sim, uid)
	if r.is_empty():
		return "Sala não encontrada."
	CampusSystem._spend(sim, -CampusSystem.sale_value(sim, r))
	rooms(sim).erase(r)
	return ""


## Preço da reforma para trocar de função.
static func change_cost(sim: Simulation, room: Dictionary) -> int:
	return rect_of(room).get_area() * int(cfg(sim).room_change_per_cell)


static func set_kind(sim: Simulation, uid: String, kind: String) -> String:
	var r := find(sim, uid)
	var def := sim.data.get_item("room_kind", kind)
	if r.is_empty() or def.is_empty():
		return "Sala não encontrada."
	if r.kind == kind:
		return ""
	if not WorksSystem.is_done(sim, r):
		return "Espere a obra desta sala terminar."
	if rect_of(r).get_area() < int(def.min_area):
		return "Pequena demais: precisa de %d m²." % int(def.min_area)
	var price := change_cost(sim, r)
	var err := CampusSystem._afford(sim, price)
	if err != "":
		return err
	CampusSystem._spend(sim, price)
	r.kind = kind
	_start_work(sim, r, 0.5)  # as paredes já existem
	return ""


## Leva a porta para o próximo lugar possível, dando a volta na sala. É grátis.
static func move_door(sim: Simulation, uid: String) -> String:
	var r := find(sim, uid)
	if r.is_empty():
		return "Sala não encontrada."
	var before: Array = r.door
	var ring := edges(rect_of(r))
	var at := ring.find(Vector3i(before[0], before[1], before[2]))
	var options := door_options(sim, rect_of(r), uid)
	for i in range(1, ring.size()):
		var e: Vector3i = ring[(at + i) % ring.size()]
		if e in options:
			r.door = [e.x, e.y, e.z]
			if all_reachable(sim, walls(sim)):
				return ""
	r.door = before
	return "Não há outro lugar livre para a porta."


## Móvel não atravessa parede nem tapa porta.
static func item_error(sim: Simulation, def: Dictionary, x: int, z: int, rot: int) -> String:
	if rooms(sim).is_empty():
		return ""
	var area := CampusSystem.footprint(def, x, z, rot)
	var solid := [] if bool(def.get("walkable", false)) else _solid_of(def, x, z, rot)
	for r in rooms(sim):
		var rect := rect_of(r)
		if rect.intersects(area) and not rect.encloses(area):
			return "Tem uma parede no meio."
		for c in sides(Vector3i(r.door[0], r.door[1], r.door[2])):
			if c in solid:
				return "Taparia a porta de uma sala."
	return ""


# --- Função da sala ---------------------------------------------------------------

## O que falta para a função valer ("" = nada).
static func missing(sim: Simulation, room: Dictionary) -> String:
	var def := kind_of(sim, room)
	var inside := items_in(sim, room)
	var out := []
	var desks := inside.filter(func(it): return bool(CampusSystem.def_of(sim, it).get("seat", false))).size()
	if desks < int(def.get("desks", 0)):
		out.append("%d mesas" % int(def.desks))
	for any in def.get("needs", []):
		if not inside.any(func(it): return it.item_id in any):
			out.append(" ou ".join(any.map(func(id): return str(sim.data.get_item("campus_item", id).name).to_lower())))
	return ", ".join(out)


static func has_function(sim: Simulation, room: Dictionary) -> bool:
	var def := kind_of(sim, room)
	return (def.has("productivity") or def.has("boost")) and missing(sim, room) == "" and WorksSystem.is_done(sim, room)


# --- Ruído ------------------------------------------------------------------------

## Fontes de barulho: [{at, room, value, team, person}]. `team` só em gente, que
## não incomoda a própria equipe.
static func noise_sources(sim: Simulation) -> Array:
	var out := []
	var teams := {}
	for e in sim.state.employees:
		teams[e.id] = e.team
	for it in sim.state.campus.items:
		var def := CampusSystem.def_of(sim, it)
		var value := float(def.get("noise", 0.0))
		if it.person != "":
			value = float(cfg(sim).noise_neighbor)
		elif def.has("agents") and it.team == "":
			value = 0.0
		if value > 0.0:
			out.append({"at": center(def, it), "room": _item_room(sim, it), "value": value, "team": teams.get(it.person, "")})
	# Obra incomoda todo mundo em volta, inclusive a do bloco ao lado, do outro lado da parede.
	var loud := float(sim.cfg.works.noise)
	for r in rooms(sim):
		if not WorksSystem.is_done(sim, r):
			out.append({"at": Rect2(rect_of(r)).get_center(), "room": OPEN, "value": loud, "team": ""})
	var o := CampusSystem.office(sim)
	for b in SpaceSystem.blocks(sim) if SpaceSystem.is_own(o) else []:
		if not WorksSystem.is_done(sim, b):
			out.append({"at": Rect2(SpaceSystem.block_rect(o, int(b.block))).get_center(), "room": OPEN, "value": loud, "team": ""})
	return out


static func center(def: Dictionary, it: Dictionary) -> Vector2:
	return Rect2(CampusSystem.footprint(def, int(it.x), int(it.z), int(it.rot))).get_center()


static func noise_at(sim: Simulation, sources: Array, at: Vector2, room: String, team: String) -> float:
	var reach := float(cfg(sim).noise_reach)
	var total := 0.0
	for s in sources:
		if s.team != "" and s.team == team:
			continue
		var near: float = 1.0 - at.distance_to(s.at) / reach
		if near > 0.0:
			total += s.value * near * (1.0 if s.room == room else float(cfg(sim).noise_wall))
	return total


## 0 = silêncio, 1 = incomoda, 2 = atrapalha muito.
static func noise_level(sim: Simulation, noise: float) -> int:
	return int(noise >= float(cfg(sim).noise_some)) + int(noise >= float(cfg(sim).noise_high))


## Parte da produção que o ruído tira.
static func noise_penalty(sim: Simulation, noise: float) -> float:
	return minf(float(cfg(sim).noise_max), noise * float(cfg(sim).noise_productivity))


## Perda média da equipe por ruído.
static func noise_loss(sim: Simulation) -> float:
	var total := 0.0
	for e in sim.state.employees:
		total += noise_penalty(sim, float(e.get("noise", 0.0)))
	return total / maxi(1, sim.state.employees.size())


# --- Efeito em cada pessoa --------------------------------------------------------

static func refresh(sim: Simulation) -> void:
	var key := hash([sim.state.campus.office, SpaceSystem.blocks(sim).map(func(b): return [b.block, WorksSystem.is_done(sim, b)]), rooms(sim).map(func(r): return WorksSystem.is_done(sim, r)), sim.state.campus.items, rooms(sim), sim.state.employees.map(func(e): return [e.id, e.team, e.has("noise")])])
	if key == sim.layout_key:
		return
	sim.layout_key = key
	var desk := {}
	for it in CampusSystem.desks(sim):
		if it.person != "":
			desk[it.person] = it
	var people := []
	for e in sim.state.employees:
		var it: Dictionary = desk.get(e.id, {})
		var def := CampusSystem.def_of(sim, it) if not it.is_empty() else {}
		people.append({"e": e, "it": it, "def": def, "at": center(def, it) if not it.is_empty() else Vector2.INF,
			"room": _item_room(sim, it) if not it.is_empty() else OPEN})
	var active := {}
	for r in rooms(sim):
		if has_function(sim, r):
			active[r.id] = kind_of(sim, r)
	var shared := _shared(sim, people, active)
	var sources := noise_sources(sim)
	for i in people.size():
		var p: Dictionary = people[i]
		var e: Dictionary = p.e
		e["comfort"] = shared[i].comfort
		e["noise"] = noise_at(sim, sources, p.at, p.room, e.team) if not p.it.is_empty() else 0.0
		var own := float(p.def.get("productivity", 0.0)) if not p.it.is_empty() else float(cfg(sim).no_desk_productivity)
		if active.has(p.room) and active[p.room].get("team", "-") == e.team:
			own += float(active[p.room].get("productivity", 0.0))
		e["workplace"] = 1.0 + shared[i].productivity + own - noise_penalty(sim, e.noise)


## Conforto e produção que os móveis coletivos levam a cada pessoa.
static func _shared(sim: Simulation, people: Array, active: Dictionary) -> Array:
	var reach := float(cfg(sim).reach)
	var out := people.map(func(_p): return {"comfort": 0.0, "productivity": 0.0})
	var by_type := {}
	for it in sim.state.campus.items:
		var def := CampusSystem.def_of(sim, it)
		if (def.has("comfort") or def.has("productivity")) and not bool(def.get("seat", false)):
			by_type.get_or_add(it.item_id, []).append(it)
	for id in by_type:
		var def := sim.data.get_item("campus_item", id)
		var covered := people.map(func(_p): return 0.0)
		var worth := people.map(func(_p): return 0.0)
		# A sala só melhora a parte que vem dos móveis dela. Eles contam primeiro:
		# se já dão conta da pessoa, os de fora não somam.
		var copies: Array = by_type[id]
		var factor_of := func(it): return float(active.get(_item_room(sim, it), {}).get("boost", 1.0))
		for it in copies.filter(func(c): return factor_of.call(c) > 1.0) + copies.filter(func(c): return factor_of.call(c) <= 1.0):
			var at := center(def, it)
			var near := range(people.size()).filter(func(i): return people[i].it.is_empty() or people[i].at.distance_to(at) <= reach)
			for i in near:
				var part := minf(1.0 - covered[i], float(def.serves) / near.size())
				covered[i] += part
				worth[i] += part * factor_of.call(it)
		for i in people.size():
			for effect in ["comfort", "productivity"]:
				out[i][effect] += float(def.get(effect, 0.0)) * worth[i]
	return out


## Pessoas que sentam ao alcance de um móvel.
static func served(sim: Simulation, it: Dictionary) -> int:
	return served_at(sim, center(CampusSystem.def_of(sim, it), it))


static func served_at(sim: Simulation, at: Vector2) -> int:
	return CampusSystem.desks(sim).filter(func(d): return d.person != "" and center(CampusSystem.def_of(sim, d), d).distance_to(at) <= float(cfg(sim).reach)).size()


## Ritmo em que a relação de dois colegas anda, conforme onde sentam.
static func bond_rate(sim: Simulation, a: Dictionary, b: Dictionary) -> float:
	if rooms(sim).is_empty():
		return 1.0
	var da := CampusSystem.desk_of(sim, a.id)
	var db := CampusSystem.desk_of(sim, b.id)
	if da.is_empty() or db.is_empty():
		return 1.0
	var ra := _item_room(sim, da)
	if ra != _item_room(sim, db):
		return float(cfg(sim).apart_bond_rate)
	return 1.0 if ra == OPEN else float(cfg(sim).room_bond_rate)


# --- Quem senta onde --------------------------------------------------------------

## Entre as mesas livres mais produtivas (`free` vem em ordem), a da sala da
## equipe e, depois, a mais perto dos colegas.
static func best_desk(sim: Simulation, e: Dictionary, free: Array) -> Dictionary:
	var prod := func(it): return float(CampusSystem.def_of(sim, it).get("productivity", 0.0))
	var top: float = prod.call(free[0])
	var mates := []
	for it in CampusSystem.desks(sim):
		if it.person != "" and sim.state.find_by_id(sim.state.employees, it.person).get("team", "") == e.team:
			mates.append(it)
	return _closest(sim, free.filter(func(it): return prod.call(it) == top), mates, e.team)


static func _closest(sim: Simulation, options: Array, mates: Array, team: String) -> Dictionary:
	var middle := Vector2.ZERO
	for it in mates:
		middle += center(CampusSystem.def_of(sim, it), it) / mates.size()
	var best: Dictionary = options[0]
	var best_score := INF
	for it in options:
		var score := 0.0 if mates.is_empty() else center(CampusSystem.def_of(sim, it), it).distance_to(middle)
		var r := find(sim, _item_room(sim, it))
		if not r.is_empty() and kind_of(sim, r).has("team"):
			score += -1000.0 if kind_of(sim, r).team == team else 1000.0
		if score < best_score:
			best = it
			best_score = score
	return best


## Junta cada equipe em mesas vizinhas, nas salas dela quando existem. Se sobram
## mesas, ficam vazias as piores.
static func seat_by_team(sim: Simulation) -> String:
	var all := CampusSystem.desks(sim)
	var people: Array = sim.state.employees.filter(func(e): return e.team != "")
	if all.is_empty() or people.is_empty():
		return "Ninguém para sentar."
	var order := range(all.size())
	var prod := func(i): return float(CampusSystem.def_of(sim, all[i]).get("productivity", 0.0))
	order.sort_custom(func(a, b): return prod.call(a) > prod.call(b) or (prod.call(a) == prod.call(b) and a < b))
	var free := order.slice(0, people.size()).map(func(i): return all[i])
	free.sort_custom(func(a, b): return a.x + a.z < b.x + b.z or (a.x + a.z == b.x + b.z and a.x < b.x))
	for it in all:
		it.person = ""
	var teams := TeamSystem.IDS.duplicate()
	teams.sort_custom(func(a, b): return PeopleSystem.team(sim, a).size() > PeopleSystem.team(sim, b).size())
	for t in teams:
		var mates := []
		for e in PeopleSystem.team(sim, t):
			if free.is_empty():
				return ""
			var it := _closest(sim, free, mates, t)
			free.erase(it)
			it.person = e.id
			mates.append(it)
	return ""
