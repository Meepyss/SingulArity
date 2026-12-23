class_name CampusSystem
extends RefCounted
## O campus que o jogador constrói: prédio, móveis e marca do lab.
##
## Tudo mora em `state.campus`:
##   office: id do prédio (`data/campus/predios.json`)
##   items:  [{id, item_id, x, z, rot, paid, bought, person}] no grid de 1 m
##   color, emblem, floor, wall: marca (`data/campus/estilo.json`), sem efeito
##   office_paid: quanto já foi gasto em mudanças de prédio
##   blocks, land, plot: espaços alugados ou construídos e o terreno (ver SpaceSystem)
##
## Regras:
## - O endereço define o espaço e o custo por mês; quanto dele o lab tem está no
##   SpaceSystem. O canto (0, 0) é fixo, então a planta vai junto na mudança.
## - Cada pessoa com equipe usa uma mesa. Sem mesa, rende menos e perde moral.
## - Os outros móveis atendem `serves` pessoas cada. Mais cópias só ajudam até
##   cobrir a equipe inteira, então variedade vale mais do que repetição, e o
##   que bastava para dez pessoas falta para cinquenta.
## - Cada móvel só atende quem senta perto, e alguns fazem barulho. Paredes,
##   função das salas, ruído e alcance estão no RoomSystem.
## - As pessoas esperam mais conforto conforme o lab cresce.
## - Compra é investimento: sai do caixa no fechamento, fora da DRE. Vender
##   devolve parte do valor; no mesmo dia da compra devolve tudo (é o desfazer).

const RECEPTION_ROWS := 3   # faixa da frente, sem móveis: porta, fila e fundador
const STYLE_KEYS := ["color", "emblem", "floor", "wall"]
const DESK := "mesa"
const AWARD := "conquista"
const STATION := "estacao_agentes"
const PASSAGE_TRIES := 60   # lugares testados atrás de um que não feche a passagem


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.campus


## Partida nova: garagem com poucas mesas. Save anterior ao modo construção:
## o prédio em que a equipe cabe, com uma mesa simples para cada pessoa.
static func ensure_state(sim: Simulation) -> void:
	var s := sim.state
	if not s.campus.is_empty():
		if s.campus.blocks.is_empty():
			SpaceSystem.open_all(sim)  # save anterior aos espaços: o prédio inteiro
		refresh(sim)
		return
	s.campus = {"office": str(cfg(sim).start_office), "items": [], "rooms": [], "blocks": [], "land": 0, "plot": {}, "office_paid": 0}
	for key in STYLE_KEYS:
		s.campus[key] = style_options(sim, key)[0].id
	var desks := maxi(int(cfg(sim).start_desks), s.employees.size())
	for o in offices(sim):
		s.campus.office = o.id
		s.campus.blocks = []
		SpaceSystem.open_first(sim)
		_fill_desks(sim, desks)
		if s.campus.items.size() < desks:
			SpaceSystem.open_all(sim)
			_fill_desks(sim, desks)
		if s.campus.items.size() >= desks:
			break
	refresh(sim)


static func _fill_desks(sim: Simulation, desks: int) -> void:
	sim.state.campus.items.clear()
	while sim.state.campus.items.size() < desks and _place_free(sim, "mesa_simples"):
		pass


static func _place_free(sim: Simulation, item_id: String) -> bool:
	var spot := find_spot(sim, item_id)
	if spot.is_empty():
		return false
	_add(sim, item_id, spot.x, spot.z, spot.rot, 0)
	return true


static func _add(sim: Simulation, item_id: String, x: int, z: int, rot: int, paid: int) -> Dictionary:
	var it := {"id": sim.state.new_id("i"), "item_id": item_id, "x": x, "z": z, "rot": rot, "paid": paid,
		"bought": sim.clock.date.to_iso(), "person": "", "team": ""}
	sim.state.campus.items.append(it)
	return it


# --- Prédio -----------------------------------------------------------------------

## Prédios para alugar, do menor para o maior.
static func offices(sim: Simulation) -> Array:
	return SpaceSystem._by_mode(sim, SpaceSystem.RENT)


static func office(sim: Simulation) -> Dictionary:
	return sim.data.get_item("office", str(sim.state.campus.get("office", "")))


## Próximo prédio maior para alugar; vazio no último e em terreno próprio.
static func next_office(sim: Simulation) -> Dictionary:
	for o in offices(sim):
		if int(o.order) > int(office(sim).order):
			return o
	return {}


static func monthly_cost(sim: Simulation) -> int:
	return SpaceSystem.monthly_cost(sim)


static func _afford(sim: Simulation, cost: int) -> String:
	if cost > 0 and cost > sim.state.cash - InfraSystem.committed(sim):
		return "Caixa insuficiente: custa %s." % FinanceSystem.format_money(cost)
	return ""


static func _spend(sim: Simulation, value: int) -> void:
	sim.state.month_acc["capex"] = InfraSystem.committed(sim) + value


# --- Grid -------------------------------------------------------------------------

## Células que o item ocupa. Um quarto de volta troca largura e profundidade.
static func footprint(def: Dictionary, x: int, z: int, rot: int) -> Rect2i:
	var w := int(def.width)
	var d := int(def.depth)
	return Rect2i(x, z, w, d) if rot % 2 == 0 else Rect2i(x, z, d, w)


## Largura e fundo do endereço, contando o que ainda não é do lab.
static func office_size(sim: Simulation) -> Vector2i:
	var o := office(sim)
	return Vector2i(int(o.width), int(o.depth))


## Área dos blocos: tudo menos a recepção. Só recebe móveis onde já é do lab.
static func build_area(sim: Simulation) -> Rect2i:
	return Rect2i(Vector2i.ZERO, office_size(sim) - Vector2i(0, RECEPTION_ROWS))


static func def_of(sim: Simulation, it: Dictionary) -> Dictionary:
	return sim.data.get_item("campus_item", it.item_id)


static func find_item(sim: Simulation, uid: String) -> Dictionary:
	return sim.state.find_by_id(sim.state.campus.items, uid)


## "" quando cabe. `ignore` é o id do móvel que está sendo movido. Tapete fica
## embaixo de outros móveis, então só disputa espaço com outro tapete.
static func placement_error(sim: Simulation, item_id: String, x: int, z: int, rot: int, ignore: String = "") -> String:
	var def := sim.data.get_item("campus_item", item_id)
	var area := footprint(def, x, z, rot)
	if not build_area(sim).encloses(area):
		return "Fora da área de construção."
	if not SpaceSystem.is_open(sim, area):
		return "Este espaço ainda não é do lab."
	var by_room := RoomSystem.item_error(sim, def, x, z, rot)
	if by_room != "":
		return by_room
	for it in sim.state.campus.items:
		var other := def_of(sim, it)
		if it.id != ignore and bool(other.get("walkable", false)) == bool(def.get("walkable", false)) \
				and footprint(other, int(it.x), int(it.z), int(it.rot)).intersects(area):
			return "O lugar está ocupado por %s." % str(other.name).to_lower()
	return ""


## Lugar livre para um item, ou {}, de preferência sem fechar a passagem de ninguém.
## Mesas vão em pares com corredor entre eles; o resto encosta nas bordas primeiro.
static func find_spot(sim: Simulation, item_id: String) -> Dictionary:
	var def := sim.data.get_item("campus_item", item_id)
	var area := build_area(sim)
	var cells := []
	if bool(def.get("seat", false)):
		for z in range(0, area.size.y, 3):
			for x in range(0, area.size.x, 5):
				cells.append(Vector2i(x, z))
				cells.append(Vector2i(x + 2, z))
	else:
		for z in area.size.y:
			cells.append(Vector2i(area.size.x - int(def.width), z))
		for x in area.size.x:
			cells.append(Vector2i(x, area.size.y - int(def.depth)))
	for z in area.size.y:
		for x in area.size.x:
			cells.append(Vector2i(x, z))
	var first := {}
	var tries := 0
	for c in cells:
		if placement_error(sim, item_id, c.x, c.y, 0) != "":
			continue
		var spot := {"x": c.x, "z": c.y, "rot": 0}
		if not RoomSystem.closes_passage(sim, def, c.x, c.y, 0):
			return spot
		if first.is_empty():
			first = spot
		tries += 1
		if tries >= PASSAGE_TRIES:
			break
	return first


# --- Itens ------------------------------------------------------------------------

## Por que não dá para comprar agora ("" = dá).
static func block_reason(sim: Simulation, item_id: String) -> String:
	var def := sim.data.get_item("campus_item", item_id)
	if def.is_empty():
		return "Item não encontrado."
	if int(def.get("unlock_year", 0)) > sim.clock.date.year:
		return "Chega em %d." % int(def.unlock_year)
	if def.has("tech") and not str(def.tech) in sim.state.researched:
		return "Falta pesquisar %s." % sim.data.get_item("tech", def.tech).name
	if def.category == AWARD:
		var from := AchievementSystem.of_item(sim, item_id)
		if not AchievementSystem.has(sim, from.id):
			return "Conquista: %s" % from.description
		if sim.state.campus.items.any(func(i): return i.item_id == item_id):
			return "Já está no escritório."
	return _afford(sim, int(def.price))


static func buy_item(sim: Simulation, item_id: String, x: int, z: int, rot: int = 0) -> String:
	var err := block_reason(sim, item_id)
	if err == "":
		err = placement_error(sim, item_id, x, z, rot)
	if err != "":
		return err
	var price := int(sim.data.get_item("campus_item", item_id).price)
	_spend(sim, price)
	_add(sim, item_id, x, z, rot, price)
	return ""


static func move_item(sim: Simulation, uid: String, x: int, z: int, rot: int) -> String:
	var it := find_item(sim, uid)
	if it.is_empty():
		return "Móvel não encontrado."
	var err := placement_error(sim, it.item_id, x, z, rot, uid)
	if err != "":
		return err
	it.merge({"x": x, "z": z, "rot": rot}, true)
	return ""


## Quanto volta para o caixa: tudo no dia da compra, depois só uma parte.
static func sale_value(sim: Simulation, it: Dictionary) -> int:
	if str(it.bought) == sim.clock.date.to_iso():
		return int(it.paid)
	return int(int(it.paid) * float(cfg(sim).resale_share))


static func sell_item(sim: Simulation, uid: String) -> String:
	var it := find_item(sim, uid)
	if it.is_empty():
		return "Móvel não encontrado."
	_spend(sim, -sale_value(sim, it))
	sim.state.campus.items.erase(it)
	return ""


## Compra e posiciona uma mesa simples para cada pessoa sem mesa, enquanto
## houver espaço e caixa. É o caminho de quem não quer arrumar o escritório.
static func furnish(sim: Simulation) -> String:
	var missing := without_desk(sim).size()
	if missing == 0:
		return "Todo mundo já tem mesa."
	for i in missing:
		var spot := find_spot(sim, "mesa_simples")
		var err := "Não cabe mais mesa. Aumente o espaço na aba Prédio." if spot.is_empty() else buy_item(sim, "mesa_simples", spot.x, spot.z, spot.rot)
		if err != "":
			return err if i == 0 else ""
	return ""


# --- Estações de agentes ------------------------------------------------------------

static func is_station(sim: Simulation, it: Dictionary) -> bool:
	return def_of(sim, it).has("agents")


## Liga uma estação a uma equipe.
static func assign_station(sim: Simulation, uid: String, team: String) -> String:
	var it := find_item(sim, uid)
	if it.is_empty() or not is_station(sim, it):
		return "Estação não encontrada."
	if not team in AutomationSystem.TEAMS:
		return "Equipe inválida."
	it.team = team
	return ""


static func station_block_reason(sim: Simulation) -> String:
	var why := block_reason(sim, STATION)
	return "Não cabe mais estação. Aumente o espaço em Construir, aba Prédio." if why == "" and find_spot(sim, STATION).is_empty() else why


## Compra uma estação para a equipe e põe no primeiro lugar livre, para quem
## não quer arrumar o escritório.
static func add_station(sim: Simulation, team: String) -> String:
	if not team in AutomationSystem.TEAMS:
		return "Equipe inválida."
	var why := station_block_reason(sim)
	if why != "":
		return why
	var spot := find_spot(sim, STATION)
	why = buy_item(sim, STATION, spot.x, spot.z, spot.rot)
	return why if why != "" else assign_station(sim, sim.state.campus.items[-1].id, team)


## Estação sem equipe vai para a equipe autônoma que tem menos postos.
static func _assign_stations(sim: Simulation) -> void:
	for it in sim.state.campus.items:
		if it.team != "" or not is_station(sim, it):
			continue
		var teams := AutomationSystem.TEAMS.filter(func(t): return AutomationSystem.uses_stations(sim, AutomationSystem.level_of(sim, t)))
		for t in teams:
			if it.team == "" or AutomationSystem.posts(sim, t) < AutomationSystem.posts(sim, it.team) - int(def_of(sim, it).agents):
				it.team = t


# --- Mesas ------------------------------------------------------------------------

static func desks(sim: Simulation) -> Array:
	return sim.state.campus.items.filter(func(i): return bool(def_of(sim, i).get("seat", false)))


static func desk_of(sim: Simulation, person_id: String) -> Dictionary:
	for it in sim.state.campus.items:
		if it.person == person_id:
			return it
	return {}


## Pessoas com equipe e sem mesa.
static func without_desk(sim: Simulation) -> Array:
	var seated := {}
	for it in sim.state.campus.items:
		seated[it.person] = true
	return sim.state.employees.filter(func(e): return e.team != "" and not seated.has(e.id))


## Senta alguém numa mesa; quem estava nela vai para a mesa que a pessoa deixou.
static func seat_person(sim: Simulation, uid: String, person_id: String) -> String:
	var it := find_item(sim, uid)
	if it.is_empty() or not bool(def_of(sim, it).get("seat", false)):
		return "Mesa não encontrada."
	var e := sim.state.find_by_id(sim.state.employees, person_id)
	if e.is_empty() or e.team == "":
		return "Só quem tem equipe usa mesa."
	var old := desk_of(sim, person_id)
	if not old.is_empty():
		old.person = it.person
	it.person = person_id
	return ""


## Libera a mesa de quem saiu e dá mesa a quem não tem: as melhores primeiro e,
## entre iguais, a mais perto da equipe. O efeito do lugar sai do RoomSystem.
static func refresh(sim: Simulation) -> void:
	if sim.state.campus.is_empty():
		return
	_assign_stations(sim)
	var active := {}
	for e in sim.state.employees:
		if e.team != "":
			active[e.id] = true
	var bonus := {}
	var free := []
	for it in desks(sim):
		if not active.has(it.person) or bonus.has(it.person):
			it.person = ""
			free.append(it)
		else:
			bonus[it.person] = true
	free.sort_custom(func(a, b):
		var pa := float(def_of(sim, a).get("productivity", 0.0))
		var pb := float(def_of(sim, b).get("productivity", 0.0))
		return pa > pb or (pa == pb and sim.state.campus.items.find(a) < sim.state.campus.items.find(b)))
	for e in sim.state.employees:
		if active.has(e.id) and not bonus.has(e.id) and not free.is_empty():
			var it := RoomSystem.best_desk(sim, e, free)
			free.erase(it)
			it.person = e.id
	RoomSystem.refresh(sim)


# --- Efeitos ----------------------------------------------------------------------

## Soma de um efeito dos móveis coletivos. Cada tipo entra pela parte da equipe
## que ele atende: cópias × `serves` ÷ pessoas, no máximo 1.
static func coverage_sum(sim: Simulation, effect: String, people: int = -1) -> float:
	var copies := {}
	for it in sim.state.campus.items:
		copies[it.item_id] = int(copies.get(it.item_id, 0)) + 1
	people = maxi(1, people if people >= 0 else sim.state.employees.size())
	var total := 0.0
	for item_id in copies:
		var def := sim.data.get_item("campus_item", item_id)
		if def.has(effect) and not bool(def.get("seat", false)):
			total += float(def[effect]) * minf(1.0, copies[item_id] * float(def.get("serves", 1)) / people)
	return total


## Quanto as mesas de supervisão ajudam a equipe de Segurança a revisar.
static func supervision(sim: Simulation) -> float:
	return coverage_sum(sim, "review", PeopleSystem.team(sim, "safety").size())


## Conforto médio da equipe. Cada pessoa sente só o que está perto dela.
static func comfort(sim: Simulation) -> float:
	var total := 0.0
	for e in sim.state.employees:
		total += comfort_for(sim, e)
	return total / sim.state.employees.size() if not sim.state.employees.is_empty() else _comfort_everywhere(sim)


static func comfort_for(sim: Simulation, e: Dictionary) -> float:
	return minf(float(cfg(sim).comfort_max), float(e.comfort)) if e.has("comfort") else _comfort_everywhere(sim)


static func _comfort_everywhere(sim: Simulation) -> float:
	return minf(float(cfg(sim).comfort_max), coverage_sum(sim, "comfort"))


static func comfort_expected(sim: Simulation) -> float:
	return minf(float(cfg(sim).comfort_expected_max), float(cfg(sim).comfort_expected_base)
		+ sim.state.employees.size() * float(cfg(sim).comfort_expected_per_person))


## Parcela do campus no alvo de moral de cada pessoa, por motivo.
static func morale_parts(sim: Simulation, e: Dictionary) -> Array:
	if sim.state.campus.is_empty():
		return []
	var no_desk: bool = e.team != "" and desk_of(sim, e.id).is_empty()
	return [{"id": "conforto", "text": "Conforto", "value": comfort_for(sim, e) - comfort_expected(sim)},
		{"id": "sem_mesa", "text": "Sem mesa", "value": -float(cfg(sim).no_desk_morale) if no_desk else 0.0}]


static func morale_term(sim: Simulation, e: Dictionary) -> float:
	return morale_parts(sim, e).reduce(func(acc, x): return acc + x.value, 0.0)


## Tudo o que o lab já comprou: prédio, obras e móveis pelo valor pago, GPUs
## pelo valor de revenda.
static func assets_value(sim: Simulation) -> int:
	var total := int(sim.state.campus.get("office_paid", 0))
	for it in sim.state.campus.get("items", []):
		total += int(it.paid)
	for r in sim.state.campus.get("rooms", []):
		total += int(r.paid)
	total += SpaceSystem.invested(sim)
	for dc in sim.state.datacenters:
		total += SiteSystem.build_cost(sim, RackSystem.tier_of(sim, dc), dc.site)
	for s in sim.state.sites:
		total += int(s.paid)
	for lot in sim.state.owned_gpus:
		total += InfraSystem.resale_value(sim, lot) * int(lot.qty)
	return total


# --- Marca do lab -----------------------------------------------------------------

static func style_options(sim: Simulation, key: String) -> Array:
	return sim.data.get_config("campus_style").get(key, [])


static func style_of(sim: Simulation, key: String) -> Dictionary:
	var options := style_options(sim, key)
	for o in options:
		if o.id == sim.state.campus.get(key, ""):
			return o
	return options[0]


static func set_style(sim: Simulation, key: String, id: String) -> String:
	if not key in STYLE_KEYS or not style_options(sim, key).any(func(o): return o.id == id):
		return "Opção não encontrada."
	sim.state.campus[key] = id
	return ""


static func rename_lab(sim: Simulation, text: String) -> String:
	var name := text.strip_edges()
	if name == "":
		return "O lab precisa de um nome."
	if name.length() > int(cfg(sim).name_max_length):
		return "Use até %d letras." % int(cfg(sim).name_max_length)
	sim.state.company_name = name
	for m in sim.state.leaderboard:
		if m.lab_id == "player":
			m["lab_name"] = name
	return ""
