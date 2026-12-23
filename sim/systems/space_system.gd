class_name SpaceSystem
extends RefCounted
## O espaço do escritório: alugar aos poucos ou comprar terreno e construir.
##
## Todo endereço de `data/campus/predios.json` é um retângulo dividido em blocos
## iguais, com a recepção (as últimas linhas) na frente. `mode` diz como se
## consegue cada bloco:
## - **aluguel**: o prédio está pronto. Cada bloco custa luvas e aluguel, e abre
##   em poucos dias. O que não foi alugado fica apagado e sem uso.
## - **proprio**: compra-se o terreno (preço pedido ou negociado, com prazo de
##   escritura) e cada bloco é construído, em etapas. Custa pouco por mês.
##
## Estado, em `state.campus`:
##   blocks: [{id, block, paid, started, ready, announced, rushed}] do endereço de hoje
##   land:   quanto custou o terreno de hoje (0 no aluguel)
##   plot:   {} ou {id, office, paid, started, ready, announced, blocks}: o terreno
##           em que o lab ainda não mora
##
## Regras:
## - Um bloco precisa encostar na recepção ou em outro que o lab já tem.
## - Mudar leva a planta junto, então o endereço novo tem de ter abertos os
##   blocos em que há móveis ou salas. No aluguel eles entram na conta da mudança;
##   no terreno, precisam estar construídos antes.
## - Quem sai de um terreno próprio o vende: `land_resale` do terreno e a parte de
##   revenda (`campus.resale_share`) da construção. Luvas não voltam.

const RENT := "aluguel"
const OWN := "proprio"


# --- Endereços --------------------------------------------------------------------

static func is_own(office: Dictionary) -> bool:
	return str(office.get("mode", RENT)) == OWN


## Terrenos à venda, do menor para o maior.
static func plots(sim: Simulation) -> Array:
	return _by_mode(sim, OWN)


static func _by_mode(sim: Simulation, mode: String) -> Array:
	var all := sim.data.get_all("office").filter(func(o): return o.mode == mode)
	all.sort_custom(func(a, b): return a.order < b.order)
	return all


static func grid(office: Dictionary) -> Vector2i:
	return Vector2i(int(office.width) / int(office.block.width), (int(office.depth) - CampusSystem.RECEPTION_ROWS) / int(office.block.depth))


static func total(office: Dictionary) -> int:
	return grid(office).x * grid(office).y


static func block_rect(office: Dictionary, block: int) -> Rect2i:
	var size := Vector2i(int(office.block.width), int(office.block.depth))
	return Rect2i(Vector2i(block % grid(office).x, block / grid(office).x) * size, size)


## Blocos que uma área toca. Fora da área dos blocos não conta.
static func _touched(office: Dictionary, area: Rect2i) -> Array:
	return range(total(office)).filter(func(b): return block_rect(office, b).intersects(area))


# --- Blocos do lab ----------------------------------------------------------------

static func blocks(sim: Simulation) -> Array:
	return sim.state.campus.get("blocks", [])


static func plot(sim: Simulation) -> Dictionary:
	return sim.state.campus.get("plot", {})


static func plot_office(sim: Simulation) -> Dictionary:
	return sim.data.get_item("office", str(plot(sim).get("office", "")))


static func _find(list: Array, block: int) -> Dictionary:
	for b in list:
		if int(b.block) == block:
			return b
	return {}


static func block_of(sim: Simulation, block: int, on_plot: bool = false) -> Dictionary:
	return _find(plot(sim).get("blocks", []) if on_plot else blocks(sim), block)


static func open_blocks(sim: Simulation) -> Array:
	return blocks(sim).filter(func(b): return WorksSystem.is_done(sim, b))


## Área toda aberta? A recepção sempre está.
static func is_open(sim: Simulation, area: Rect2i) -> bool:
	return _touched(CampusSystem.office(sim), area).all(func(b):
		var own := block_of(sim, b)
		return not own.is_empty() and WorksSystem.is_done(sim, own))


## Células em que dá para andar: recepção e blocos abertos.
static func open_cells(sim: Simulation) -> Dictionary:
	var o := CampusSystem.office(sim)
	var out := {}
	var areas := open_blocks(sim).map(func(b): return block_rect(o, int(b.block)))
	areas.append(Rect2i(0, int(o.depth) - CampusSystem.RECEPTION_ROWS, int(o.width), CampusSystem.RECEPTION_ROWS))
	for a in areas:
		for x in range(a.position.x, a.end.x):
			for z in range(a.position.y, a.end.y):
				out[Vector2i(x, z)] = true
	return out


## Blocos que ligam cada um de `list` à recepção, em linha reta, sem repetir.
static func _with_path(office: Dictionary, list: Array) -> Array:
	var cols := grid(office).x
	var out := {}
	for b in list:
		for i in range(b, total(office), cols):
			out[i] = true
	var all := out.keys()
	all.sort()
	return all


## Blocos que a planta de hoje ocuparia em outro endereço.
static func needed(sim: Simulation, office: Dictionary) -> Array:
	var used := {}
	# A célula em frente de cada porta também: sem ela a sala ficaria trancada.
	var doors := RoomSystem.rooms(sim).map(func(r): return Rect2i(RoomSystem.door_step(r), Vector2i.ONE))
	for area in _used_areas(sim) + doors:
		for b in _touched(office, area):
			used[b] = true
	if used.is_empty():
		used[total(office) - grid(office).x] = true
	return _with_path(office, used.keys())


static func _used_areas(sim: Simulation) -> Array:
	var out: Array = sim.state.campus.items.map(func(it): return CampusSystem.footprint(CampusSystem.def_of(sim, it), int(it.x), int(it.z), int(it.rot)))
	return out + RoomSystem.rooms(sim).map(func(r): return RoomSystem.rect_of(r))


## Encosta na recepção ou num bloco da lista?
static func _connected(office: Dictionary, list: Array, block: int) -> bool:
	var g := grid(office)
	if block / g.x == g.y - 1:
		return true
	var near := [block + g.x, block - g.x]
	if block % g.x > 0:
		near.append(block - 1)
	if block % g.x < g.x - 1:
		near.append(block + 1)
	return near.any(func(n): return not _find(list, n).is_empty())


static func _new_block(sim: Simulation, office: Dictionary, block: int, paid: int, ready: String) -> Dictionary:
	return {"id": sim.state.new_id("b"), "block": block, "paid": paid, "started": sim.clock.date.to_iso(), "ready": ready,
		"announced": ready <= sim.clock.date.to_iso(), "rushed": not is_own(office)}


## Abre o prédio inteiro sem cobrar: partida nova ou save anterior aos blocos.
static func open_all(sim: Simulation) -> void:
	var o := CampusSystem.office(sim)
	sim.state.campus["blocks"] = range(total(o)).map(func(b): return _new_block(sim, o, b, 0, sim.clock.date.to_iso()))


## Partida nova: só o primeiro espaço.
static func open_first(sim: Simulation) -> void:
	var o := CampusSystem.office(sim)
	blocks(sim).append(_new_block(sim, o, total(o) - grid(o).x, 0, sim.clock.date.to_iso()))


# --- Alugar e construir -----------------------------------------------------------

## Por que não dá para ter este bloco agora ("" = dá). `on_plot`: no terreno em que
## o lab ainda não mora.
static func block_error(sim: Simulation, block: int, on_plot: bool = false) -> String:
	var o := plot_office(sim) if on_plot else CampusSystem.office(sim)
	if o.is_empty() or block < 0 or block >= total(o):
		return "Espaço não encontrado."
	if on_plot and not WorksSystem.is_done(sim, plot(sim)):
		return "A escritura do terreno ainda não saiu."
	var list: Array = plot(sim).blocks if on_plot else blocks(sim)
	if not _find(list, block).is_empty():
		return "Este espaço já é do lab."
	if not _connected(o, list, block):
		return "Precisa encostar na recepção ou num espaço que já é do lab."
	return CampusSystem._afford(sim, int(o.block.price))


static func add_block(sim: Simulation, block: int, on_plot: bool = false) -> String:
	var err := block_error(sim, block, on_plot)
	if err != "":
		return err
	var o := plot_office(sim) if on_plot else CampusSystem.office(sim)
	var ready := WorksSystem._date_after(sim, int(o.block.months)) if is_own(o) else sim._plus_days(int(o.block.days))
	CampusSystem._spend(sim, int(o.block.price))
	(plot(sim).blocks if on_plot else blocks(sim)).append(_new_block(sim, o, block, int(o.block.price), ready))
	return ""


## Próximo espaço que dá para ter no endereço de hoje, ou -1.
static func next_block(sim: Simulation) -> int:
	var o := CampusSystem.office(sim)
	var cols := grid(o).x
	for col in cols:
		for row in range(grid(o).y - 1, -1, -1):
			var b := row * cols + col
			if block_of(sim, b).is_empty() and _connected(o, blocks(sim), b):
				return b
	return -1


## Constrói de uma vez o que falta no terreno para a planta de hoje caber.
static func missing_on_plot(sim: Simulation) -> Array:
	return needed(sim, plot_office(sim)).filter(func(b): return block_of(sim, b, true).is_empty())


static func build_missing(sim: Simulation) -> String:
	if plot(sim).is_empty():
		return "O lab não tem terreno."
	var list := missing_on_plot(sim)
	if list.is_empty():
		return "A planta de hoje já cabe no que foi construído."
	var err := CampusSystem._afford(sim, list.size() * int(plot_office(sim).block.price))
	if err != "":
		return err
	list.reverse()  # da recepção para o fundo, para cada um encostar no anterior
	for b in list:
		err = add_block(sim, b, true)
		if err != "":
			return err
	return ""


static func return_error(sim: Simulation, block: int) -> String:
	var o := CampusSystem.office(sim)
	if is_own(o):
		return "Este espaço é próprio."
	if block_of(sim, block).is_empty():
		return "Este espaço não está alugado."
	if _used_areas(sim).any(func(a): return block_rect(o, block).intersects(a)):
		return "Tire antes os móveis e as salas."
	var rest := blocks(sim).filter(func(b): return int(b.block) != block)
	if rest.is_empty():
		return "O lab precisa de pelo menos um espaço."
	if not _all_connected(o, rest):
		return "Os espaços do fundo ficariam sem passagem."
	if not _all_walkable(sim, o, rest):
		return "Uma sala ficaria sem passagem. Mude a porta dela antes."
	return ""


## Com só estes blocos, neste endereço, dá para andar da recepção a todo canto?
## Troca o endereço por um instante e devolve, para usar as mesmas regras de parede.
static func _all_walkable(sim: Simulation, office: Dictionary, list: Array) -> bool:
	var c: Dictionary = sim.state.campus
	var now := [c.office, c.blocks]
	c.office = office.id
	c.blocks = list
	var ok := RoomSystem.all_reachable(sim, RoomSystem.walls(sim))
	c.office = now[0]
	c.blocks = now[1]
	return ok


## Cada bloco chega à recepção passando só por blocos da lista?
static func _all_connected(office: Dictionary, list: Array) -> bool:
	var seen := []
	var left := list.duplicate()
	while true:
		var next := left.filter(func(b): return _connected(office, seen, int(b.block)))
		if next.is_empty():
			return left.is_empty()
		seen.append_array(next)
		left = left.filter(func(b): return not b in next)
	return true


static func return_block(sim: Simulation, block: int) -> String:
	var err := return_error(sim, block)
	if err == "":
		blocks(sim).erase(block_of(sim, block))
	return err


# --- Terreno ----------------------------------------------------------------------

static func land_price(sim: Simulation, office: Dictionary, haggle: bool) -> int:
	return roundi(int(office.land) * (1.0 - float(sim.cfg.works.haggle_discount) * float(haggle)))


static func land_error(sim: Simulation, office_id: String, haggle: bool) -> String:
	var o := sim.data.get_item("office", office_id)
	if o.is_empty() or not is_own(o):
		return "Terreno não encontrado."
	if office_id == str(sim.state.campus.office):
		return "O lab já mora aqui."
	if not plot(sim).is_empty():
		return "O lab já tem um terreno. Venda antes de comprar outro."
	return CampusSystem._afford(sim, land_price(sim, o, haggle))


static func buy_land(sim: Simulation, office_id: String, haggle: bool) -> String:
	var err := land_error(sim, office_id, haggle)
	if err != "":
		return err
	var price := land_price(sim, sim.data.get_item("office", office_id), haggle)
	CampusSystem._spend(sim, price)
	sim.state.campus["plot"] = {"id": sim.state.new_id("t"), "office": office_id, "paid": price, "started": sim.clock.date.to_iso(),
		"ready": WorksSystem._date_after(sim, int(sim.cfg.works.haggle_months if haggle else sim.cfg.works.deed_months)), "announced": false, "blocks": []}
	return ""


static func _resale(sim: Simulation, land: int, list: Array) -> int:
	return int(land * float(sim.cfg.works.land_resale)) + int(_paid(list) * float(CampusSystem.cfg(sim).resale_share))


static func _paid(list: Array) -> int:
	return list.reduce(func(acc, b): return acc + int(b.paid), 0)


static func plot_value(sim: Simulation) -> int:
	return _resale(sim, int(plot(sim).get("paid", 0)), plot(sim).get("blocks", []))


static func sell_land(sim: Simulation) -> String:
	if plot(sim).is_empty() or not WorksSystem.is_done(sim, plot(sim)):
		return "O lab não tem terreno para vender."
	CampusSystem._spend(sim, -plot_value(sim))
	sim.state.campus.plot = {}
	return ""


# --- Mudança ----------------------------------------------------------------------

## O que a mudança custa: {erro, custo, volta, blocos, aluguel}. Não muda nada.
static func move_quote(sim: Simulation, office_id: String) -> Dictionary:
	var out := {"erro": "", "custo": 0, "volta": 0, "blocos": [], "aluguel": 0}
	var o := sim.data.get_item("office", office_id)
	var now := CampusSystem.office(sim)
	if o.is_empty():
		out.erro = "Prédio não encontrado."
		return out
	out.blocos = needed(sim, o)
	out.custo = int(o.move_cost)
	out.volta = _resale(sim, int(sim.state.campus.land), blocks(sim)) if is_own(now) else 0
	var open: int = out.blocos.size()
	if o.id == now.id:
		out.erro = "O lab já está aqui."
	elif is_own(o):
		if plot(sim).get("office", "") != o.id:
			out.erro = "Compre antes este terreno."
		else:
			var ready: Array = plot(sim).blocks.filter(func(b): return WorksSystem.is_done(sim, b))
			open = ready.size()
			if out.blocos.any(func(b): return _find(ready, b).is_empty()):
				out.erro = "Falta construir onde ficam os móveis de hoje."
	else:
		out.custo += open * int(o.block.price)
		if not is_own(now) and int(o.order) < int(now.order):
			out.erro = "O lab já está num lugar desse tamanho ou maior."
	out.aluguel = _monthly(sim, o, open)
	var room := Rect2i(0, 0, int(o.width), int(o.depth) - CampusSystem.RECEPTION_ROWS)
	if out.erro == "" and _used_areas(sim).any(func(a): return not room.encloses(a)):
		out.erro = "A planta de hoje não cabe lá."
	if out.erro == "":
		var there: Array = plot(sim).blocks if is_own(o) else out.blocos.map(func(b): return {"block": b, "ready": sim.clock.date.to_iso()})
		if not _all_walkable(sim, o, there):
			out.erro = "Uma sala ficaria sem passagem lá. Mude a porta dela antes."
	if out.erro == "":
		out.erro = CampusSystem._afford(sim, out.custo - out.volta)
	return out


static func move(sim: Simulation, office_id: String) -> String:
	var q := move_quote(sim, office_id)
	if q.erro != "":
		return q.erro
	var c: Dictionary = sim.state.campus
	var o := sim.data.get_item("office", office_id)
	CampusSystem._spend(sim, q.custo - q.volta)
	# O que ficou para trás e não voltou segue na conta do que já foi investido.
	c.office_paid = int(c.office_paid) + int(q.custo) + int(c.land) + _paid(blocks(sim)) - int(q.volta)
	c.office = o.id
	if is_own(o):
		c.blocks = plot(sim).blocks
		c.land = int(plot(sim).paid)
		c.plot = {}
	else:
		c.land = 0
		c.blocks = q.blocos.map(func(b): return _new_block(sim, o, b, 0, sim.clock.date.to_iso()))
	sim.notify("De mudança: %s é a nova casa do %s." % [o.name, sim.state.company_name], "success")
	return ""


# --- Contas -----------------------------------------------------------------------

static func _monthly(sim: Simulation, office: Dictionary, open: int) -> int:
	return roundi(float(int(office.monthly_cost) + open * int(office.block.monthly_cost)) * float(CampusSystem.cfg(sim).rent_mult))


## Aluguel ou contas do endereço de hoje, mais as do terreno em obra.
static func monthly_cost(sim: Simulation) -> int:
	var cost := _monthly(sim, CampusSystem.office(sim), open_blocks(sim).size())
	if not plot(sim).is_empty():
		cost += plot(sim).blocks.filter(func(b): return WorksSystem.is_done(sim, b)).size() * int(plot_office(sim).block.monthly_cost)
	return cost


## Tudo o que foi pago por espaço: terrenos, obras e luvas.
static func invested(sim: Simulation) -> int:
	return int(sim.state.campus.get("land", 0)) + _paid(blocks(sim)) + int(plot(sim).get("paid", 0)) + _paid(plot(sim).get("blocks", []))


## Avisa contratos, escritura e blocos que terminam.
static func tick_day(sim: Simulation) -> void:
	var land := plot(sim)
	if not land.is_empty() and not bool(land.announced) and WorksSystem.is_done(sim, land):
		land.announced = true
		sim.notify("A escritura saiu: %s é do lab. Já dá para construir (Construir, aba Prédio)." % str(plot_office(sim).name).to_lower(), "success", true)
	var own := is_own(CampusSystem.office(sim))
	for pair in [[blocks(sim), "Obra pronta: o bloco novo abriu." if own else "Contrato assinado: o espaço novo está aceso e liberado."],
			[land.get("blocks", []), "Obra pronta: um bloco do terreno está de pé."]]:
		var done: Array = pair[0].filter(func(b): return not bool(b.announced) and WorksSystem.is_done(sim, b))
		for b in done:
			b.announced = true
		if not done.is_empty():
			sim.notify(pair[1], "success")
