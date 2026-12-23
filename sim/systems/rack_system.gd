class_name RackSystem
extends RefCounted
## O chão do datacenter: racks, refrigeração, rede e energia, montados numa
## grade de 1 m. A conta e a energia em dinheiro ficam no InfraSystem.
##
## Cada prédio de `state.datacenters` tem:
##   items: [{id, item_id, x, z, rot, paid, bought, lot, on, cool, net, down, setup}]
##   out:   {pflops, training, cool, linked} do que está ligado, gravado em `refresh`
## `item_id` é uma peça de `data/compute/pecas_datacenter.json` ou uma GPU de
## `nuvem.json`: cada GPU comprada é um rack, e `lot` diz de qual compra ele veio.
##
## Regras:
## - Rack precisa de um corredor livre na frente. Duas fileiras frente a frente
##   dividem o mesmo corredor.
## - Todo item gasta energia do prédio. Transformador aumenta o limite.
## - Cada refrigerador esfria os racks ao alcance até acabar a capacidade. O ar só dá conta de `air_max_rack_kw` por rack.
## - Rack sem refrigeração cai até `hot_performance` do desempenho.
## - Switch liga os racks ao alcance. Ligado treina melhor que a nuvem; solto,
##   pior. Para inferência, a rede não importa.
## - Peça quebrada (`down`) e queda de energia estão no FaultSystem. Aqui, `on`
##   diz se o rack está ligado agora.
## - Montar por conta do jogo não põe rede nem transformador: funciona, mas
##   rende menos que uma boa planta.

const TRANSFORMER := "transformador"
const AUTO_COOLERS := 4  # por rack comprado montado; mais de um só com vizinhos quentes


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.infra


# --- Leituras ---------------------------------------------------------------------

## Definição de uma peça ou de uma GPU, no mesmo formato.
static func def_of(sim: Simulation, item_id: String) -> Dictionary:
	var def := sim.data.get_item("dc_item", item_id)
	if not def.is_empty():
		return def
	var g := sim.data.get_item("gpu", item_id)
	if g.is_empty():
		return {}
	return {"id": g.id, "name": "Rack %s" % str(g.name).trim_prefix("Nuvem "), "piece": "rack", "width": 1, "depth": 1, "rack": true,
		"price": InfraSystem.unit_price(sim, g), "unlock_year": g.unlock_year, "power_kw": float(g.get("power_kw", 0.0)), "pflops": float(g.pflops),
		"description": "Precisa de um corredor livre na frente."}


static func is_dc_item(sim: Simulation, item_id: String) -> bool:
	return not def_of(sim, item_id).is_empty()


static func dc_by_id(sim: Simulation, dc_id: String) -> Dictionary:
	return sim.state.find_by_id(sim.state.datacenters, dc_id)


static func tier_of(sim: Simulation, dc: Dictionary) -> Dictionary:
	return sim.data.get_item("datacenter", dc.tier)


## Prédio em que um item está, ou {}.
static func dc_of_item(sim: Simulation, uid: String) -> Dictionary:
	for dc in sim.state.datacenters:
		for it in dc.items:
			if it.id == uid:
				return dc
	return {}


static func find_item(sim: Simulation, uid: String) -> Dictionary:
	for dc in sim.state.datacenters:
		for it in dc.items:
			if it.id == uid:
				return it
	return {}


static func racks(sim: Simulation, dc: Dictionary) -> Array:
	return dc.items.filter(func(it): return it.lot != "")


static func lot_of(sim: Simulation, it: Dictionary) -> Dictionary:
	return sim.state.find_by_id(sim.state.owned_gpus, it.lot)


static func has_arrived(sim: Simulation, lot: Dictionary) -> bool:
	return sim.clock.date.to_iso() >= str(lot.get("arrives", ""))


## Quanto rende cada refrigerador no lugar do prédio.
static func climate_of(sim: Simulation, dc: Dictionary) -> float:
	return float(SiteSystem.site_of(sim, dc).cooling_mult)


static func capacity_kw(sim: Simulation, dc: Dictionary) -> float:
	var base := float(tier_of(sim, dc).power_kw)
	var total := base
	for it in dc.items:
		total += base * float(def_of(sim, it.item_id).get("power_share", 0.0))
	return total


## kW reservados: tudo o que está no prédio, inclusive o que ainda vai chegar.
static func used_kw(sim: Simulation, dc: Dictionary) -> float:
	var total := 0.0
	for it in dc.items:
		total += float(def_of(sim, it.item_id).power_kw)
	return total


## kW que já aparecem na conta de luz.
static func running_kw(sim: Simulation, dc: Dictionary) -> float:
	var total := 0.0
	for it in dc.items:
		if it.on if it.lot != "" else not (FaultSystem.is_down(it) or FaultSystem.in_blackout(dc)):
			total += float(def_of(sim, it.item_id).power_kw)
	return total


## Desempenho de um rack, de `hot_performance` a 1.
static func performance(sim: Simulation, it: Dictionary) -> float:
	return lerpf(float(cfg(sim).hot_performance), 1.0, float(it.cool))


## Refrigeração média dos racks ligados do lab; 1 sem nenhum.
static func average(sim: Simulation, key: String) -> float:
	var n := 0
	var total := 0.0
	for dc in sim.state.datacenters:
		for it in dc.items:
			if it.lot != "" and it.on:
				n += 1
				total += float(it[key])
	return total / n if n > 0 else 1.0


## Racks ligados que perdem desempenho por calor.
static func hot_racks(sim: Simulation, dc: Dictionary) -> int:
	return dc.items.filter(func(it): return it.lot != "" and it.on and float(it.cool) < 0.995).size()


# --- Calor e rede -----------------------------------------------------------------

static func _none(_it: Dictionary) -> bool:
	return false


## Célula -> índice do item que a ocupa.
static func _cells(sim: Simulation, items: Array) -> Dictionary:
	var cells := {}
	for i in items.size():
		var it: Dictionary = items[i]
		var area := CampusSystem.footprint(def_of(sim, it.item_id), int(it.x), int(it.z), int(it.rot))
		for x in range(area.position.x, area.end.x):
			for z in range(area.position.y, area.end.y):
				cells[Vector2i(x, z)] = i
	return cells


## Racks ao alcance de um item, do mais perto para o mais longe.
static func _reached(items: Array, cells: Dictionary, it: Dictionary, reach: int) -> Array:
	var out := []
	for x in range(int(it.x) - reach, int(it.x) + reach + 1):
		for z in range(int(it.z) - reach, int(it.z) + reach + 1):
			var i: int = cells.get(Vector2i(x, z), -1)
			if i >= 0 and items[i].lot != "":
				var d := Vector2i(x - int(it.x), z - int(it.z))
				out.append([d.length_squared(), i])
	out.sort()
	return out.map(func(p): return p[1])


## Parte do calor de cada rack que a refrigeração tira: índice -> 0 a 1. `off`
## diz que peça não conta (parada); sem ele vale a planta montada. `climate` é
## quanto cada refrigerador rende no lugar.
static func cooling(sim: Simulation, items: Array, off: Callable = _none, climate: float = 1.0) -> Dictionary:
	var cells := _cells(sim, items)
	var kw := {}
	var got := {}
	for i in items.size():
		if items[i].lot != "":
			kw[i] = float(def_of(sim, items[i].item_id).power_kw)
			got[i] = 0.0
	# A líquida primeiro: ela atende o que o ar não consegue. Cada refrigerador
	# começa pelos racks que têm menos opções e, entre eles, pelos mais perto.
	for kind in ["liquida", "ar"]:
		var coolers := []
		var options := {}
		for it in items:
			var def := def_of(sim, it.item_id)
			if def.get("cooling_kind", "") == kind and not off.call(it):
				var near := _reached(items, cells, it, int(def.reach))
				coolers.append([float(def.cooling_kw) * climate, near])
				for i in near:
					options[i] = int(options.get(i, 0)) + 1
		for c in coolers:
			var order: Array = range(c[1].size()).map(func(n): return [options[c[1][n]], n, c[1][n]])
			order.sort()
			for o in order:
				var i: int = o[2]
				var need: float = kw[i] if kind == "liquida" else minf(kw[i], float(cfg(sim).air_max_rack_kw))
				var give := clampf(need - got[i], 0.0, c[0])
				got[i] += give
				c[0] -= give
	var out := {}
	for i in kw:
		out[i] = got[i] / kw[i] if kw[i] > 0.0 else 1.0
	return out


## Índices dos racks ligados a um switch. Cada rack usa uma porta.
static func network(sim: Simulation, items: Array, off: Callable = _none) -> Dictionary:
	var cells := _cells(sim, items)
	var linked := {}
	for it in items:
		var def := def_of(sim, it.item_id)
		if not def.has("ports") or off.call(it):
			continue
		var ports := int(def.ports)
		for i in _reached(items, cells, it, int(def.reach)):
			if ports > 0 and not linked.has(i):
				linked[i] = true
				ports -= 1
	return linked


## Racks que ficam ligados com `kw` disponíveis: id -> true. Refrigeração e rede
## são atendidas antes; depois, os racks na ordem em que foram comprados.
static func powered(sim: Simulation, dc: Dictionary, kw: float) -> Dictionary:
	var out := {}
	var racks_in := []
	for it in dc.items:
		if FaultSystem.is_down(it):
			continue
		if it.lot == "":
			kw -= float(def_of(sim, it.item_id).power_kw)
		elif has_arrived(sim, lot_of(sim, it)):
			racks_in.append(it)
	for it in racks_in:
		kw -= float(def_of(sim, it.item_id).power_kw)
		if kw < -0.001:
			break
		out[it.id] = true
	return out


## Recalcula calor, rede e compute de todos os prédios e grava o resultado:
## `total_pflops` é lido várias vezes por dia e não pode varrer os racks.
static func refresh(sim: Simulation) -> void:
	for dc in sim.state.datacenters:
		var cool := cooling(sim, dc.items, FaultSystem.is_down, climate_of(sim, dc))
		var linked := network(sim, dc.items, FaultSystem.is_down)
		var out := {"pflops": 0.0, "training": 0.0}
		var on := powered(sim, dc, FaultSystem.supply_kw(sim, dc))
		for i in dc.items.size():
			var it: Dictionary = dc.items[i]
			if it.lot == "":
				continue
			it.on = on.has(it.id)
			it.cool = cool[i]
			it.net = linked.has(i)
			if it.on:
				var pf := float(def_of(sim, it.item_id).pflops) * performance(sim, it)
				out.pflops += pf
				out.training += pf * float(cfg(sim).network_on if it.net else cfg(sim).network_off)
		# A distância atrasa a resposta aos clientes, não o treino.
		out.pflops *= float(SiteSystem.site_of(sim, dc).serving)
		dc.out = out


## Só refaz as contas no dia em que algo muda: um lote chega, uma
## peça volta do conserto ou a energia cai e volta.
static func tick_day(sim: Simulation) -> void:
	var today := sim.clock.date.to_iso()
	var arrived := sim.state.owned_gpus.filter(func(l): return str(l.arrives) == today)
	for lot in arrived:
		sim.notify("Chegaram %d racks %s: já estão ligados no datacenter." % [int(lot.qty), str(lot.name).trim_prefix("Nuvem ")] if int(lot.qty) != 1
			else "Chegou 1 rack %s: já está ligado no datacenter." % str(lot.name).trim_prefix("Nuvem "), "success")
	var changed := FaultSystem.tick_day(sim)
	if not arrived.is_empty() or changed:
		refresh(sim)


# --- Colocar, mover e vender ------------------------------------------------------

## Célula na frente de um rack (z maior com rot = 0).
static func front_of(it: Dictionary) -> Vector2i:
	var turn: Vector2i = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)][posmod(int(it.rot), 4)]
	return Vector2i(int(it.x), int(it.z)) + turn


## "" quando cabe. `ignore` é o id do item que está sendo movido.
static func placement_error(sim: Simulation, dc: Dictionary, item_id: String, x: int, z: int, rot: int, ignore: String = "") -> String:
	if dc.is_empty():
		return "Escolha um lugar dentro de um datacenter."
	var def := def_of(sim, item_id)
	var tier := tier_of(sim, dc)
	var room := Rect2i(0, 0, int(tier.width), int(tier.depth))
	var area := CampusSystem.footprint(def, x, z, rot)
	if not room.encloses(area):
		return "Fora do prédio."
	var new_front := front_of({"x": x, "z": z, "rot": rot})
	if def.get("rack", false) and not room.has_point(new_front):
		return "O rack precisa de um corredor na frente. Gire com R."
	for other in dc.items:
		if other.id == ignore:
			continue
		var odef := def_of(sim, other.item_id)
		var oarea := CampusSystem.footprint(odef, int(other.x), int(other.z), int(other.rot))
		if oarea.intersects(area):
			return "O lugar está ocupado por %s." % str(odef.name).to_lower()
		if def.get("rack", false) and oarea.has_point(new_front):
			return "O rack precisa de um corredor na frente. Gire com R."
		if odef.get("rack", false) and area.has_point(front_of(other)):
			return "Aqui é o corredor de outro rack."
	if dc.items.any(func(it): return it.id == ignore):
		return ""
	if def.has("max_per_building") and dc.items.filter(func(it): return it.item_id == item_id).size() >= int(def.max_per_building):
		return "Cabem até %d por prédio." % int(def.max_per_building)
	var left := capacity_kw(sim, dc) - used_kw(sim, dc)
	if float(def.power_kw) > left + 0.001:
		return "Falta energia: pede %s kW e sobram %s kW no prédio." % [Simulation.fmt(float(def.power_kw), 0), Simulation.fmt(maxf(0.0, left), 0)]
	return ""


## Por que não dá para comprar agora ("" = dá).
static func block_reason(sim: Simulation, item_id: String) -> String:
	var def := def_of(sim, item_id)
	if def.is_empty():
		return "Item não encontrado."
	if int(def.unlock_year) > sim.clock.date.year:
		return "Chega em %d." % int(def.unlock_year)
	if sim.state.datacenters.is_empty():
		return "O lab ainda não tem um datacenter."
	if int(def.price) > sim.state.cash - InfraSystem.committed(sim):
		return "Caixa insuficiente: custa %s." % FinanceSystem.format_money(int(def.price))
	return ""


static func place(sim: Simulation, dc_id: String, item_id: String, x: int, z: int, rot: int = 0) -> String:
	var err := block_reason(sim, item_id)
	if err == "":
		err = placement_error(sim, dc_by_id(sim, dc_id), item_id, x, z, rot)
	if err == "":
		_buy(sim, dc_by_id(sim, dc_id), item_id, x, z, rot)
	return err


static func _buy(sim: Simulation, dc: Dictionary, item_id: String, x: int, z: int, rot: int) -> void:
	var def := def_of(sim, item_id)
	sim.state.month_acc["capex"] = InfraSystem.committed(sim) + int(def.price)
	var it := _new_item(sim, item_id, x, z, rot, int(def.price))
	if def.get("rack", false):
		it.lot = InfraSystem.add_to_lot(sim, item_id)
	dc.items.append(it)


static func _new_item(sim: Simulation, item_id: String, x: int, z: int, rot: int, paid: int) -> Dictionary:
	return {"id": sim.state.new_id("r"), "item_id": item_id, "x": x, "z": z, "rot": rot, "paid": paid,
		"bought": sim.clock.date.to_iso(), "lot": "", "on": false, "cool": 0.0, "net": false, "down": ""}


## Muda de lugar, no mesmo prédio ou em outro. É grátis.
static func move(sim: Simulation, uid: String, dc_id: String, x: int, z: int, rot: int) -> String:
	var it := find_item(sim, uid)
	var to := dc_by_id(sim, dc_id)
	if it.is_empty():
		return "Peça não encontrada."
	var from := dc_of_item(sim, uid)
	var err := placement_error(sim, to, it.item_id, x, z, rot, uid)
	if err == "" and from.site != to.site:
		err = "Peça não viaja de um lugar para outro. Venda aqui e compre lá."
	if err == "" and from != to:
		err = _removal_error(sim, from, it)
	if err != "":
		return err
	if from != to:
		from.items.erase(it)
		to.items.append(it)
	it.merge({"x": x, "z": z, "rot": rot}, true)
	return ""


## Tirar um transformador não pode deixar o prédio sem energia.
static func _removal_error(sim: Simulation, dc: Dictionary, it: Dictionary) -> String:
	var extra := float(tier_of(sim, dc).power_kw) * float(def_of(sim, it.item_id).get("power_share", 0.0))
	if extra > 0.0 and used_kw(sim, dc) > capacity_kw(sim, dc) - extra:
		return "O prédio precisa deste transformador. Tire racks antes."
	return ""


## Quanto volta para o caixa: tudo no dia da compra, depois só uma parte.
static func sale_value(sim: Simulation, it: Dictionary) -> int:
	if it.lot != "":
		return InfraSystem.resale_value(sim, lot_of(sim, it))
	if str(it.bought) == sim.clock.date.to_iso():
		return int(it.paid)
	return int(int(it.paid) * float(cfg(sim).item_resale_share))


static func sell(sim: Simulation, uid: String) -> String:
	var it := find_item(sim, uid)
	if it.is_empty():
		return "Peça não encontrada."
	var dc := dc_of_item(sim, uid)
	var err := _removal_error(sim, dc, it)
	if err != "":
		return err
	sim.state.month_acc["capex"] = InfraSystem.committed(sim) - sale_value(sim, it)
	if it.lot != "":
		InfraSystem.take_from_lot(sim, lot_of(sim, it))
	dc.items.erase(it)
	return ""


# --- Montagem automática ----------------------------------------------------------

## Vagas no padrão de fileiras frente a frente: [x, z, rot], por corredor.
static func _slots(tier: Dictionary) -> Array:
	var out := []
	for t in range(0, int(tier.depth) - 2, 3):
		for x in int(tier.width):
			out.append([x, t, 0])
			out.append([x, t + 2, 2])
	return out


## Refrigeração que o rack pede hoje.
static func cooler_for(sim: Simulation, gpu_id: String) -> String:
	var dense := float(def_of(sim, gpu_id).power_kw) > float(cfg(sim).air_max_rack_kw)
	var liquid := int(sim.data.get_item("dc_item", "liquida").unlock_year) <= sim.clock.date.year
	return "liquida" if dense and liquid else "ar"


## Põe um rack no primeiro lugar em que ele fique frio, com até
## `AUTO_COOLERS` refrigeradores novos. `add` recebe (dc, item_id, x, z, rot) e coloca de fato;
## `fits` diz se a vaga serve. O plano é testado antes no próprio prédio, para
## uma tentativa que falha não deixar refrigerador sobrando.
static func _auto_rack(sim: Simulation, dc: Dictionary, gpu_id: String, add: Callable, fits: Callable) -> bool:
	var cooler := cooler_for(sim, gpu_id)
	var kw := float(def_of(sim, gpu_id).power_kw)
	var goal := 1.0 if cooler == "liquida" else minf(1.0, float(cfg(sim).air_max_rack_kw) / kw)
	var sum := func() -> float: return cooling(sim, dc.items, _none, climate_of(sim, dc)).values().reduce(func(a, b): return a + b, 0.0)
	var before: float = sum.call()
	var plan := []
	var placed := false
	for s in _slots(tier_of(sim, dc)):
		while fits.call(dc, gpu_id, s[0], s[1], s[2]):
			dc.items.append(_planned(gpu_id, s, "?"))
			# Ele precisa ficar frio e não esquentar os outros. Só a soma não basta:
			# vizinhos que já estavam quentes podem levar a refrigeração nova.
			var cool := cooling(sim, dc.items, _none, climate_of(sim, dc))
			placed = cool[dc.items.size() - 1] >= goal - 0.001 and sum.call() >= before + goal - 0.001
			if placed:
				plan.append([gpu_id, s])
			dc.items.pop_back()
			if placed or plan.size() >= AUTO_COOLERS:
				break
			var spot := _cooler_spot(sim, dc, cooler, s, fits)
			if spot.is_empty():
				break
			plan.append([cooler, spot])
			dc.items.append(_planned(cooler, spot, ""))
		if placed:
			break
	dc.items = dc.items.filter(func(it): return it.id != "?")
	if placed:
		for p in plan:
			add.call(dc, p[0], p[1][0], p[1][1], p[1][2])
	return placed


static func _planned(item_id: String, slot: Array, lot: String) -> Dictionary:
	return {"id": "?", "item_id": item_id, "x": slot[0], "z": slot[1], "rot": slot[2], "lot": lot}


## Vaga para um refrigerador que alcance `target` e o maior número de vagas livres.
static func _cooler_spot(sim: Simulation, dc: Dictionary, cooler: String, target: Array, fits: Callable) -> Array:
	var reach := int(def_of(sim, cooler).reach)
	var cells := _cells(sim, dc.items)
	var free := _slots(tier_of(sim, dc)).filter(func(s): return not cells.has(Vector2i(s[0], s[1])))
	var near := func(a: Array, b: Array) -> bool: return absi(a[0] - b[0]) <= reach and absi(a[1] - b[1]) <= reach
	var best := []
	var best_n := -1
	for s in free:
		if not near.call(s, target):
			continue
		var n := free.filter(func(o): return near.call(s, o)).size()
		if n > best_n and fits.call(dc, cooler, s[0], s[1], s[2]):
			best = s
			best_n = n
	return best


## Compra `qty` racks já montados, com a refrigeração. Ou todos, ou nenhum.
static func buy_mounted(sim: Simulation, gpu_id: String, qty: int, site_id: String = "") -> String:
	var saved := _snapshot(sim)
	var err := _mount(sim, gpu_id, qty, site_id)
	var cost: int = InfraSystem.committed(sim) - int(saved.capex)
	if err == "" and cost > sim.state.cash - int(saved.capex):
		err = "Caixa insuficiente: %d unidades custam %s com a refrigeração." % [qty, FinanceSystem.format_money(cost)]
	if err != "":
		_restore(sim, saved)
	return err


## O que `buy_mounted` cobraria agora, com a refrigeração: {erro, custo, kw}.
## `erro` é só o de lugar: o caixa quem compara é quem mostra. `kw` é a energia
## que a compra soma. Não muda nada.
static func mounted_quote(sim: Simulation, gpu_id: String, qty: int, site_id: String = "") -> Dictionary:
	var saved := _snapshot(sim)
	var total := func() -> float: return sim.state.datacenters.reduce(func(a, dc): return a + used_kw(sim, dc), 0.0)
	var before: float = total.call()
	var err := _mount(sim, gpu_id, qty, site_id)
	var out := {"erro": err, "custo": InfraSystem.committed(sim) - int(saved.capex), "kw": total.call() - before}
	_restore(sim, saved)
	return out


## Coloca os racks e a refrigeração, sem olhar o caixa. Se faltar lugar, para no
## meio: quem chama desfaz com `_restore`.
static func _mount(sim: Simulation, gpu_id: String, qty: int, site_id: String) -> String:
	var built := sim.state.datacenters if site_id == "" else SiteSystem.buildings(sim, site_id)
	if built.is_empty():
		return "O lab ainda não tem um datacenter." if site_id == "" else "O lab não tem datacenter neste lugar."
	var add := func(dc, id, x, z, rot): _buy(sim, dc, id, x, z, rot)
	var fits := func(dc, id, x, z, rot): return placement_error(sim, dc, id, x, z, rot) == ""
	for n in qty:
		if not built.any(func(dc): return _auto_rack(sim, dc, gpu_id, add, fits)):
			return "Não cabe: falta espaço ou energia para %d unidades." % qty if n == 0 or qty == 1 \
				else "Só cabem %d: falta espaço ou energia para o resto." % n
	return ""


static func _snapshot(sim: Simulation) -> Dictionary:
	return {"items": sim.state.datacenters.map(func(dc): return dc.items.duplicate(true)), "lots": sim.state.owned_gpus.duplicate(true),
		"capex": InfraSystem.committed(sim), "next_id": sim.state.next_id}


static func _restore(sim: Simulation, saved: Dictionary) -> void:
	for i in sim.state.datacenters.size():
		sim.state.datacenters[i].items = saved.items[i]
	sim.state.owned_gpus = saved.lots
	sim.state.month_acc["capex"] = saved.capex
	sim.state.next_id = saved.next_id


## "Montar por mim": rearruma o prédio em fileiras com corredor, reaproveita o
## que já existe e compra a refrigeração que faltar.
static func tidy(sim: Simulation, dc_id: String) -> String:
	var dc := dc_by_id(sim, dc_id)
	if dc.is_empty():
		return "Datacenter não encontrado."
	if racks(sim, dc).is_empty():
		return "Compre racks antes: não há o que montar."
	var saved := _snapshot(sim)
	if not _rebuild(sim, dc, dc.items.duplicate(true), false).is_empty():
		_restore(sim, saved)
		return "Não cabe tudo em fileiras com refrigeração: falta espaço ou energia."
	var cost: int = InfraSystem.committed(sim) - int(saved.capex)
	if cost > sim.state.cash - int(saved.capex):
		_restore(sim, saved)
		return "Caixa insuficiente: a refrigeração que falta custa %s." % FinanceSystem.format_money(cost)
	return ""


## Quanto "Montar por mim" cobraria agora: {erro, custo}. Não muda nada.
static func tidy_quote(sim: Simulation, dc_id: String) -> Dictionary:
	var saved := _snapshot(sim)
	var err := tidy(sim, dc_id)
	var cost := InfraSystem.committed(sim) - int(saved.capex)
	if err == "":
		_restore(sim, saved)
	return {"erro": err, "custo": cost}


## Põe `items` no prédio do zero e devolve o que não coube. `gift`: refrigeração
## de graça e sem limite de energia, para a conversão de um save antigo.
static func _rebuild(sim: Simulation, dc: Dictionary, items: Array, gift: bool) -> Array:
	var todo := items.duplicate()
	dc.items = []
	var stock := {}
	for it in todo:
		if it.lot == "":
			stock.get_or_add(it.item_id, []).append(it)
	var fits := func(d, id, x, z, rot):
		var err := placement_error(sim, d, id, x, z, rot)
		return err == "" or (gift and err.begins_with("Falta energia"))
	var left := []
	# O transformador primeiro: ocupa mais e libera energia para o resto.
	for it in stock.get(TRANSFORMER, []):
		if not _first_free(sim, dc, it, fits):
			left.append(it)
	stock.erase(TRANSFORMER)
	var current := {}
	var add := func(d, id, x, z, rot):
		if current.it.item_id == id:
			current.it.merge({"x": x, "z": z, "rot": rot}, true)
			d.items.append(current.it)
		elif not stock.get(id, []).is_empty():
			var it: Dictionary = stock[id].pop_front()
			it.merge({"x": x, "z": z, "rot": rot}, true)
			d.items.append(it)
		elif gift:
			d.items.append(_new_item(sim, id, x, z, rot, 0))
		else:
			_buy(sim, d, id, x, z, rot)
	for it in todo.filter(func(i): return i.lot != ""):
		current.it = it
		if not _auto_rack(sim, dc, it.item_id, add, fits):
			left.append(it)
	for id in stock:
		for it in stock[id]:
			if not _first_free(sim, dc, it, fits):
				left.append(it)
	return left


## Primeiro lugar livre, do fundo para a frente, sem tapar corredor.
static func _first_free(sim: Simulation, dc: Dictionary, it: Dictionary, fits: Callable) -> bool:
	var tier := tier_of(sim, dc)
	for x in range(int(tier.width) - 1, -1, -1):
		for z in range(int(tier.depth) - 1, -1, -1):
			if fits.call(dc, it.item_id, x, z, 0):
				it.merge({"x": x, "z": z, "rot": 0}, true)
				dc.items.append(it)
				return true
	return false


# --- Saves ------------------------------------------------------------------------

## Save anterior à montagem: cada GPU comprada ganha um rack, com refrigeração de
## graça. O que não couber leva um prédio extra, para ninguém perder hardware.
static func ensure_state(sim: Simulation) -> void:
	var loose := []
	for lot in sim.state.owned_gpus:
		if not lot.has("arrives"):
			lot["arrives"] = lot.bought
			for i in int(lot.qty):
				var it := _new_item(sim, lot.gpu_id, 0, 0, 0, int(lot.unit_price))
				it.merge({"lot": lot.id, "bought": lot.bought}, true)
				loose.append(it)
	for dc in sim.state.datacenters:
		if not dc.has("items"):
			dc["items"] = []
			dc["out"] = {}
			loose = _rebuild(sim, dc, loose, true)
	while not loose.is_empty():
		var tier := sim.data.get_item("datacenter", "datacenter_pequeno")
		var dc := {"id": sim.state.new_id("dc"), "tier": tier.id, "name": tier.name, "site": SiteSystem.HOME, "items": [], "out": {}, "blackout": {}}
		sim.state.datacenters.append(dc)
		loose = _rebuild(sim, dc, loose, true)
	refresh(sim)
