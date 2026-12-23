class_name SpaceSystem
extends RefCounted
## O espaço do escritório: alugar aos poucos ou comprar terreno e construir.
##
## Todo endereço de `data/campus/predios.json` é um retângulo dividido em blocos
## iguais, com a recepção (as últimas linhas) na frente. `mode` diz como se
## consegue cada bloco:
## - **aluguel**: o prédio está pronto. Cada bloco custa luvas e aluguel, e abre
##   na hora. O que não foi alugado fica apagado e sem uso.
## - **proprio**: compra-se o terreno (preço pedido ou negociado, com prazo de
##   escritura) e cada bloco é construído, também na hora. Custa pouco por mês.
##
## Estado, em `state.campus`:
##   blocks: [{id, block, paid}] do endereço de hoje
##   land:   quanto custou o terreno de hoje (0 no aluguel)
##   plot:   {} ou {id, office, paid, started, ready, announced, blocks}: o terreno
##           em que o lab ainda não mora
##
## Regras:
## - Um bloco precisa encostar na recepção ou em outro que o lab já tem.
## - Mudar é recomeçar num lugar maior: o prédio alugado já abre com `start_blocks`
##   espaços, sempre mais área do que o anterior inteiro. No terreno, abre o que foi
##   construído antes.
## - O que foi construído no endereço antigo fica lá: salas, luvas e blocos não
##   voltam. Os móveis vão para o inventário (`campus.stored`). Os datacenters não
##   mudam de lugar.
## - Quem sai de um terreno próprio vende a terra (`land.resale`), sem a construção.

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


## Área toda aberta? A recepção sempre está.
static func is_open(sim: Simulation, area: Rect2i) -> bool:
	return _touched(CampusSystem.office(sim), area).all(func(b): return not block_of(sim, b).is_empty())


## Células em que dá para andar: recepção e blocos abertos.
static func open_cells(sim: Simulation) -> Dictionary:
	var o := CampusSystem.office(sim)
	var out := {}
	var areas := blocks(sim).map(func(b): return block_rect(o, int(b.block)))
	areas.append(Rect2i(0, int(o.depth) - CampusSystem.RECEPTION_ROWS, int(o.width), CampusSystem.RECEPTION_ROWS))
	for a in areas:
		for x in range(a.position.x, a.end.x):
			for z in range(a.position.y, a.end.y):
				out[Vector2i(x, z)] = true
	return out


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


static func _new_block(sim: Simulation, block: int, paid: int) -> Dictionary:
	return {"id": sim.state.new_id("b"), "block": block, "paid": paid}


## Abre o prédio inteiro sem cobrar: partida nova ou save anterior aos blocos.
static func open_all(sim: Simulation) -> void:
	sim.state.campus["blocks"] = range(total(CampusSystem.office(sim))).map(func(b): return _new_block(sim, b, 0))


## Os espaços com que um prédio alugado começa: da recepção para o fundo.
static func first_blocks(office: Dictionary) -> Array:
	var g := grid(office)
	var out := []
	for row in range(g.y - 1, -1, -1):
		for col in g.x:
			out.append(row * g.x + col)
	return out.slice(0, int(office.start_blocks))


## Metros quadrados de trabalho em `count` blocos.
static func area_of(office: Dictionary, count: int) -> int:
	return count * int(office.block.width) * int(office.block.depth)


## Partida nova: só o primeiro espaço.
static func open_first(sim: Simulation) -> void:
	for b in first_blocks(CampusSystem.office(sim)):
		blocks(sim).append(_new_block(sim, b, 0))


# --- Alugar e construir -----------------------------------------------------------

## Por que não dá para ter este bloco agora ("" = dá). `on_plot`: no terreno em que
## o lab ainda não mora.
static func block_error(sim: Simulation, block: int, on_plot: bool = false) -> String:
	var o := plot_office(sim) if on_plot else CampusSystem.office(sim)
	if o.is_empty() or block < 0 or block >= total(o):
		return "Espaço não encontrado."
	if on_plot and not has_deed(sim):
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
	CampusSystem._spend(sim, int(o.block.price))
	(plot(sim).blocks if on_plot else blocks(sim)).append(_new_block(sim, block, int(o.block.price)))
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
	if not _all_walkable(sim, rest):
		return "Uma sala ficaria sem passagem. Mude a porta dela antes."
	return ""


## Com só estes blocos, dá para andar da recepção a todo canto? Troca a lista por um
## instante e devolve, para usar as mesmas regras de parede.
static func _all_walkable(sim: Simulation, list: Array) -> bool:
	var now := blocks(sim)
	sim.state.campus.blocks = list
	var ok := RoomSystem.all_reachable(sim, RoomSystem.walls(sim))
	sim.state.campus.blocks = now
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

## A escritura do terreno já saiu?
static func has_deed(sim: Simulation) -> bool:
	return not plot(sim).is_empty() and sim.clock.date.to_iso() >= str(plot(sim).ready)


## Quanto do prazo da escritura já passou, de 0 a 1.
static func deed_progress(sim: Simulation) -> float:
	var from := SimDate.from_iso(plot(sim).started).to_days()
	return clampf(float(sim.clock.date.to_days() - from) / maxi(1, SimDate.from_iso(plot(sim).ready).to_days() - from), 0.0, 1.0)


static func _date_after(sim: Simulation, months: int) -> String:
	var d := sim.clock.date.copy()
	for i in months:
		d = RivalSystem._add_month(d)
	return d.to_iso()


static func land_price(sim: Simulation, office: Dictionary, haggle: bool) -> int:
	return roundi(int(office.land) * (1.0 - float(sim.cfg.land.haggle_discount) * float(haggle)))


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
		"ready": _date_after(sim, int(sim.cfg.land.haggle_months if haggle else sim.cfg.land.deed_months)), "announced": false, "blocks": []}
	return ""


static func _paid(list: Array) -> int:
	return list.reduce(func(acc, b): return acc + int(b.paid), 0)


## O que já foi pago no endereço de hoje e não volta na mudança: espaços, salas e
## a parte da terra que a venda não cobre.
static func lost_on_move(sim: Simulation) -> int:
	var c: Dictionary = sim.state.campus
	return _paid(blocks(sim)) + _paid(c.rooms) + int(c.land) - int(int(c.land) * float(sim.cfg.land.resale))


static func plot_value(sim: Simulation) -> int:
	return int(int(plot(sim).get("paid", 0)) * float(sim.cfg.land.resale)) + int(_paid(plot(sim).get("blocks", [])) * float(CampusSystem.cfg(sim).resale_share))


static func sell_land(sim: Simulation) -> String:
	if not has_deed(sim):
		return "O lab não tem terreno para vender."
	CampusSystem._spend(sim, -plot_value(sim))
	sim.state.campus.plot = {}
	return ""


# --- Mudança ----------------------------------------------------------------------

## O que a mudança custa e o que muda: {erro, custo, volta, aluguel, area}. `volta` é
## a venda da terra de hoje e `area`, os m² abertos na chegada. Não muda nada.
static func move_quote(sim: Simulation, office_id: String) -> Dictionary:
	var out := {"erro": "", "custo": 0, "volta": 0, "aluguel": 0, "area": 0}
	var o := sim.data.get_item("office", office_id)
	var now := CampusSystem.office(sim)
	if o.is_empty():
		out.erro = "Prédio não encontrado."
		return out
	var mine: bool = plot(sim).get("office", "") == o.id
	var open: int = int(o.get("start_blocks", 0)) if not is_own(o) else (plot(sim).blocks.size() if mine else 0)
	out.custo = int(o.move_cost) + (0 if is_own(o) else open * int(o.block.price))
	out.volta = int(int(sim.state.campus.land) * float(sim.cfg.land.resale))
	out.aluguel = _monthly(sim, o, open)
	out.area = area_of(o, open)
	if o.id == now.id:
		out.erro = "O lab já está aqui."
	elif is_own(o) and not mine:
		out.erro = "Compre antes este terreno."
	elif is_own(o) and open == 0:
		out.erro = "Construa pelo menos um bloco antes."
	elif not is_own(o) and not is_own(now) and int(o.order) < int(now.order):
		out.erro = "O lab já está num lugar maior."
	else:
		out.erro = CampusSystem._afford(sim, out.custo - out.volta)
	return out


static func move(sim: Simulation, office_id: String) -> String:
	var q := move_quote(sim, office_id)
	if q.erro != "":
		return q.erro
	var c: Dictionary = sim.state.campus
	var o := sim.data.get_item("office", office_id)
	CampusSystem._spend(sim, q.custo - q.volta)
	CampusSystem.store_all(sim)
	c.rooms = []
	# O que ficou para trás e não voltou segue na conta do que já foi investido.
	c.office_paid = int(c.office_paid) + int(q.custo) + int(c.land) + _paid(blocks(sim)) - int(q.volta)
	c.office = o.id
	if is_own(o):
		c.blocks = plot(sim).blocks
		c.land = int(plot(sim).paid)
		c.plot = {}
	else:
		c.land = 0
		c.blocks = []
		open_first(sim)
	sim.notify("De mudança: %s é a nova casa do %s. Os móveis estão no inventário." % [o.name, sim.state.company_name], "success")
	return ""


# --- Contas -----------------------------------------------------------------------

static func _monthly(sim: Simulation, office: Dictionary, open: int) -> int:
	return roundi(float(int(office.monthly_cost) + open * int(office.block.monthly_cost)) * float(CampusSystem.cfg(sim).rent_mult))


## Aluguel ou contas só do endereço de hoje.
static func monthly_here(sim: Simulation) -> int:
	return _monthly(sim, CampusSystem.office(sim), blocks(sim).size())


## O endereço de hoje mais os blocos já construídos no terreno.
static func monthly_cost(sim: Simulation) -> int:
	var cost := monthly_here(sim)
	if not plot(sim).is_empty():
		cost += plot(sim).blocks.size() * int(plot_office(sim).block.monthly_cost)
	return cost


## Tudo o que foi pago por espaço: terrenos, obras e luvas.
static func invested(sim: Simulation) -> int:
	return int(sim.state.campus.get("land", 0)) + _paid(blocks(sim)) + int(plot(sim).get("paid", 0)) + _paid(plot(sim).get("blocks", []))


## Avisa quando a escritura sai.
static func tick_day(sim: Simulation) -> void:
	var land := plot(sim)
	if has_deed(sim) and not bool(land.announced):
		land.announced = true
		sim.notify("A escritura saiu: %s é do lab. Já dá para construir (Construir, Mudar de prédio)." % str(plot_office(sim).name).to_lower(), "success", true)
