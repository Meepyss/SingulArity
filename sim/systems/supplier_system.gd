class_name SupplierSystem
extends RefCounted
## Fornecedoras de tecnologia, contratos e relacionamento.
##
## Cinco empresas fictícias (data/suppliers/fornecedores.json) vendem até três
## serviços: compute (GPUs alugadas), storage (guardar os dados comprados) e
## processing (limpar esses dados). A lista de gerações de GPU continua em
## data/compute/nuvem.json; cada fornecedora lança a dela, na data e com o
## desempenho sorteados no começo da partida.
##
## Contrato: uma linha em `state.clusters` (compute) ou em
## `state.supply_contracts` (storage e processing), com as mesmas chaves
## supplier_id, qty, unit_price, monthly_cost, since, plan, until e exclusive.
##   avulso        preço de lista do mês, sai quando quiser, sente as crises
##   12/36 meses   desconto e preço travado; sair antes paga multa
##   exclusivo     mais desconto; fecha o serviço para as outras e as irrita
## Contrato vencido vira avulso: nada desliga sozinho, mas o preço sobe.
##
## Armazenamento: `free_storage_btokens` cabem nos discos do lab. O que passa e
## não está contratado é cobrado sozinho no avulso da fornecedora de referência.
## Processamento: a cada mês trata o volume contratado, da fonte de pior
## qualidade para a melhor, e leva esse volume até a qualidade da fornecedora.
##
## Relação (0 a 100): cresce com gasto (em log, e menos perto do topo, para
## dinheiro sozinho não comprar uma parceira), contratos e ações; esfria um pouco
## todo mês e cai com multa, atraso e exclusividade dada a outra. O nível dá desconto, cota, visão do que vem aí e,
## em parceiro, o benefício próprio da fornecedora.

const COMPUTE := "compute"
const STORAGE := "storage"
const PROCESSING := "processing"
const SERVICES := [COMPUTE, STORAGE, PROCESSING]
const SPOT := "avulso"
const LOG_SIZE := 8


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.suppliers


static func reference_id(sim: Simulation) -> String:
	return str(cfg(sim).reference)


static func get_def(sim: Simulation, id: String) -> Dictionary:
	return sim.data.get_item("supplier", id)


static func state_of(sim: Simulation, id: String) -> Dictionary:
	return sim.state.suppliers.get(id, {})


static func service(sim: Simulation, id: String, kind: String) -> Dictionary:
	return get_def(sim, id).get("services", {}).get(kind, {})


static func plans(sim: Simulation) -> Array:
	var out := sim.data.get_all("supply_plan")
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


## Partida nova, save antigo e fornecedora ou geração acrescentada aos dados.
static func ensure_state(sim: Simulation) -> void:
	var rng := sim.rng.stream("suppliers")
	for def in sim.data.get_all("supplier"):
		var st: Dictionary = sim.state.suppliers.get_or_add(def.id, {"relation": float(cfg(sim).relation_start), "launches": {},
			"deal": {}, "last": {}, "codev": [], "log": []})
		for kind in [STORAGE, PROCESSING]:
			if def.services.has(kind) and not st.has(kind):
				st[kind] = _starting_tech(sim, def.services[kind])
		if not def.services.has(COMPUTE):
			continue
		var c: Dictionary = def.services[COMPUTE]
		for g in ComputeSystem.all_offers(sim):
			if st.launches.has(g.id):
				continue
			var delay := int(c.delay)
			var perf := float(c.perf)
			if int(c.delay_spread) > 0:
				delay += rng.randi_range(-int(c.delay_spread), int(c.delay_spread))
			if float(c.perf_spread) > 0.0:
				perf *= 1.0 + rng.randf_range(-float(c.perf_spread), float(c.perf_spread))
			st.launches[g.id] = {"date": _shift(SimDate.new(int(g.unlock_year), 1, 1), delay).to_iso(), "perf": snappedf(perf, 0.01)}
	# Aluguel de um save sem fornecedoras: tudo avulso, com a de referência.
	for row in sim.state.clusters:
		if not row.has("supplier_id"):
			var g := sim.data.get_item("gpu", row.gpu_id)
			row.merge({"supplier_id": reference_id(sim), "plan": SPOT, "until": "", "exclusive": false,
				"unit_price": int(g.get("monthly_cost", 0)), "name": _row_name(sim, reference_id(sim), row.gpu_id) if not g.is_empty() else row.name})


## Save que começa no meio da linha do tempo recebe a evolução média até ali.
static func _starting_tech(sim: Simulation, s: Dictionary) -> Dictionary:
	var years := sim.clock.date.year - sim.clock.start_date.year
	var out := {"price": float(s.price) * pow(1.0 - float(s.improve), years)}
	if s.has("quality"):
		out["quality"] = minf(float(s.quality) + float(s.quality_per_year) * years, float(cfg(sim).processing_quality_max))
	return out


static func _shift(d: SimDate, months: int) -> SimDate:
	var idx := d.year * 12 + d.month - 1 + months
	return SimDate.new(idx / 12, idx % 12 + 1, 1)


static func _months_left(sim: Simulation, iso: String) -> int:
	var d := SimDate.from_iso(iso)
	return maxi(0, d.months_since(sim.clock.date)) if d != null else 0


# --- Tecnologia -----------------------------------------------------------------------

static func launch(sim: Simulation, id: String, gpu_id: String) -> Dictionary:
	return state_of(sim, id).get("launches", {}).get(gpu_id, {})


static func has_launched(sim: Simulation, id: String, gpu_id: String) -> bool:
	var l := launch(sim, id, gpu_id)
	return not l.is_empty() and str(l.date) <= sim.clock.date.to_iso()


## Próxima geração ainda não lançada: {gpu, date, perf} ou {}.
static func next_launch(sim: Simulation, id: String) -> Dictionary:
	var best := {}
	for g in ComputeSystem.all_offers(sim):
		var l := launch(sim, id, g.id)
		if not l.is_empty() and str(l.date) > sim.clock.date.to_iso() and (best.is_empty() or str(l.date) < str(best.date)):
			best = {"gpu": g, "date": l.date, "perf": l.perf}
	return best


## Quem está mais perto da fornecedora vê mais longe no plano de lançamentos.
static func sees_next(sim: Simulation, id: String) -> bool:
	var n := next_launch(sim, id)
	return not n.is_empty() and _months_left(sim, n.date) <= int(level(sim, id).roadmap_months)


static func pflops_each(sim: Simulation, id: String, gpu_id: String) -> float:
	return float(sim.data.get_item("gpu", gpu_id).pflops) * float(launch(sim, id, gpu_id).get("perf", 1.0))


static func processing_quality(sim: Simulation, id: String) -> float:
	var q := float(state_of(sim, id).get(PROCESSING, {}).get("quality", 0.0))
	return minf(q + perk_of(sim, id, "processing_quality"), 1.0)


static func short_gpu(gpu: Dictionary) -> String:
	return str(gpu.name).trim_prefix("Nuvem ")


# --- Relação --------------------------------------------------------------------------

static func relation(sim: Simulation, id: String) -> float:
	return float(state_of(sim, id).get("relation", 0.0))


static func level_index(sim: Simulation, id: String) -> int:
	var out := 0
	var levels: Array = cfg(sim).levels
	for i in levels.size():
		if relation(sim, id) >= float(levels[i].min):
			out = i
	return out


static func level(sim: Simulation, id: String) -> Dictionary:
	return cfg(sim).levels[level_index(sim, id)]


static func change_relation(sim: Simulation, id: String, delta: float, why: String = "") -> void:
	var st := state_of(sim, id)
	if st.is_empty() or delta == 0.0:
		return
	var before := level_index(sim, id)
	st.relation = clampf(float(st.relation) + delta, 0.0, 100.0)
	if why != "":
		st.log.append({"date": sim.clock.date.to_iso(), "delta": delta, "why": why})
		while st.log.size() > LOG_SIZE:
			st.log.pop_front()
	var after := level_index(sim, id)
	if after != before:
		var def := get_def(sim, id)
		var text := "%s agora trata o lab como %s." % [def.name, str(level(sim, id).name).to_lower()]
		if (before < int(cfg(sim).perk_level)) != (after < int(cfg(sim).perk_level)):
			text += (" Benefício liberado: %s." if after > before else " Benefício perdido: %s.") % def.perk.text
		sim.notify(text, "success" if after > before else "warning")


static func _cool_others(sim: Simulation, id: String, loss: float, why: String) -> void:
	for def in sim.data.get_all("supplier"):
		if def.id != id:
			change_relation(sim, def.id, -loss, why)


static func has_perk(sim: Simulation, id: String) -> bool:
	return level_index(sim, id) >= int(cfg(sim).perk_level) and not rows_of(sim, id).is_empty()


static func perk_of(sim: Simulation, id: String, effect: String) -> float:
	var perk: Dictionary = get_def(sim, id).get("perk", {})
	return float(perk.value) if perk.get("effect", "") == effect and has_perk(sim, id) else 0.0


## Benefício somado de todas as fornecedoras parceiras.
static func perk(sim: Simulation, effect: String) -> float:
	var total := 0.0
	for def in sim.data.get_all("supplier"):
		total += perk_of(sim, def.id, effect)
	return total


# --- Contratos ------------------------------------------------------------------------

static func rows(sim: Simulation, kind: String) -> Array:
	if kind == COMPUTE:
		return sim.state.clusters.filter(func(c): return c.has("supplier_id"))
	return sim.state.supply_contracts.filter(func(c): return c.service == kind)


static func rows_of(sim: Simulation, id: String) -> Array:
	return (rows(sim, COMPUTE) + sim.state.supply_contracts).filter(func(c): return c.supplier_id == id)


static func find_row(sim: Simulation, row_id: String) -> Dictionary:
	return sim.state.find_by_id(sim.state.clusters + sim.state.supply_contracts, row_id)


static func service_of(row: Dictionary) -> String:
	return str(row.get("service", COMPUTE))


static func is_term(row: Dictionary) -> bool:
	return str(row.get("plan", SPOT)) != SPOT


static func spend(sim: Simulation, id: String) -> int:
	return rows_of(sim, id).reduce(func(acc, c): return acc + int(c.monthly_cost), 0)


static func crisis(sim: Simulation, date: SimDate = null) -> Dictionary:
	var d := date if date != null else sim.clock.date
	for c in sim.data.get_all("supply_crisis"):
		var passed := d.months_since(SimDate.from_iso(str(c.start) + "-01"))
		if passed >= 0 and passed < int(c.months):
			return c
	return {}


## Desconto negociado que ainda vale para o próximo contrato com prazo.
static func deal(sim: Simulation, id: String) -> float:
	var d: Dictionary = state_of(sim, id).get("deal", {})
	return float(d.get("discount", 0.0)) if str(d.get("until", "")) > sim.clock.date.to_iso() else 0.0


## Preço mensal de lista: por GPU, por bi de tokens guardado ou por bi tratado.
static func list_price(sim: Simulation, id: String, kind: String, gpu_id: String = "") -> float:
	if kind != COMPUTE:
		return float(state_of(sim, id).get(kind, {}).get("price", 0.0))
	return float(sim.data.get_item("gpu", gpu_id).monthly_cost) * float(service(sim, id, COMPUTE).price) * float(crisis(sim).get("price_mult", 1.0)) * float(cfg(sim).gpu_price_mult)


static func unit_price(sim: Simulation, id: String, kind: String, gpu_id: String, plan_id: String, exclusive: bool = false) -> float:
	var p := list_price(sim, id, kind, gpu_id) * (1.0 - float(level(sim, id).discount))
	if plan_id != SPOT:
		p *= (1.0 - float(sim.data.get_item("supply_plan", plan_id).discount)) * (1.0 - deal(sim, id))
		if exclusive:
			p *= 1.0 - float(cfg(sim).exclusive_discount)
	return roundf(p) if kind == COMPUTE else snappedf(p, 0.01)


## Conta de um contrato antes de assinar. `unit` e `month` já são o que sai do
## caixa; `fee` é a multa de quem quebrasse no primeiro dia.
static func quote(sim: Simulation, id: String, kind: String, gpu_id: String, qty: int, plan_id: String, exclusive: bool = false) -> Dictionary:
	var plan := sim.data.get_item("supply_plan", plan_id)
	var months := int(plan.get("months", 0))
	var unit := unit_price(sim, id, kind, gpu_id, plan_id, exclusive)
	var month := roundf(unit * qty)
	var row := {"supplier_id": id, "plan": plan_id, "qty": qty, "unit_price": unit, "until": _shift(sim.clock.date, months).to_iso() if months > 0 else ""}
	var mult := _bill_mult(sim, kind)
	return {"unit": unit * mult, "month": int(roundf(month * mult)), "until": row.until, "total": int(roundf(month * mult * months)),
		"fee": break_fee(sim, row), "credit": _signing_credit(sim, id, kind, int(month), months)}


## O fundador pode baratear o aluguel de GPU; os dados pagam o preço cheio.
static func _bill_mult(sim: Simulation, kind: String) -> float:
	return FounderSystem.mult(sim, "compute_cost") if kind == COMPUTE else 1.0


## O que a linha custa de fato por mês.
static func row_cost(sim: Simulation, row: Dictionary) -> float:
	return float(row.monthly_cost) * _bill_mult(sim, service_of(row))


static func _signing_credit(sim: Simulation, id: String, kind: String, month: int, months: int) -> int:
	return int(float(month) * months * float(get_def(sim, id).get("signing_credit", 0.0))) if kind == COMPUTE else 0


## Unidades de GPU que a fornecedora ainda entrega ao lab (-1 = sem limite).
static func quota_left(sim: Simulation, id: String) -> int:
	var quota := int(service(sim, id, COMPUTE).quota[level_index(sim, id)])
	if quota <= 0:
		return -1
	quota = maxi(1, int(quota * float(crisis(sim).get("quota_mult", 1.0))))
	return maxi(0, quota - rows(sim, COMPUTE).reduce(func(acc, c): return acc + (int(c.qty) if c.supplier_id == id else 0), 0))


static func exclusive_with(sim: Simulation, kind: String) -> String:
	for c in rows(sim, kind):
		if bool(c.get("exclusive", false)):
			return c.supplier_id
	return ""


## Por que não dá para assinar ("" = dá).
static func sign_block_reason(sim: Simulation, id: String, kind: String, gpu_id: String, qty: int, plan_id: String, exclusive: bool = false) -> String:
	var def := get_def(sim, id)
	if def.is_empty() or not def.services.has(kind):
		return "Essa fornecedora não oferece esse serviço."
	if sim.data.get_item("supply_plan", plan_id).is_empty():
		return "Modalidade de contrato não encontrada."
	if qty <= 0:
		return "Quantidade precisa ser positiva."
	if exclusive and plan_id == SPOT:
		return "Exclusividade só vale em contrato com prazo."
	if kind == COMPUTE:
		var g := sim.data.get_item("gpu", gpu_id)
		if g.is_empty():
			return "Oferta de GPU não encontrada."
		if not has_launched(sim, id, gpu_id):
			return "%s ainda não está disponível na %s." % [short_gpu(g), def.name]
		var left := quota_left(sim, id)
		if left >= 0 and qty > left:
			return "A %s só libera mais %d unidades para o lab. A cota sobe com a relação." % [def.name, left]
	return _exclusive_block(sim, id, kind, exclusive)


static func _exclusive_block(sim: Simulation, id: String, kind: String, exclusive: bool) -> String:
	var owner := exclusive_with(sim, kind)
	if owner != "" and owner != id:
		return "Há um contrato de exclusividade com a %s nesse serviço." % get_def(sim, owner).name
	if exclusive and rows(sim, kind).any(func(c): return c.supplier_id != id):
		return "Encerre antes os contratos desse serviço com outras fornecedoras."
	return ""


## Assina um contrato. qty: GPUs, bi de tokens guardados ou bi tratados por mês.
static func sign(sim: Simulation, id: String, kind: String, gpu_id: String, qty: int, plan_id: String = SPOT, exclusive: bool = false) -> String:
	var err := sign_block_reason(sim, id, kind, gpu_id, qty, plan_id, exclusive)
	if err != "":
		return err
	var s := sim.state
	if plan_id == SPOT:
		var same := _spot_row(sim, id, kind, gpu_id)
		if not same.is_empty():
			same.qty = int(same.qty) + qty
			_price_row(sim, same)
			return ""
	var row := {"id": s.new_id("c"), "supplier_id": id, "qty": qty, "plan": SPOT, "until": "", "exclusive": false,
		"unit_price": 0.0, "monthly_cost": 0, "since": sim.clock.date.to_iso()}
	if kind == COMPUTE:
		row.merge({"gpu_id": gpu_id, "name": _row_name(sim, id, gpu_id), "pflops_each": pflops_each(sim, id, gpu_id)})
		s.clusters.append(row)
	else:
		row["service"] = kind
		s.supply_contracts.append(row)
	_price_row(sim, row)
	return commit(sim, row.id, plan_id, exclusive) if plan_id != SPOT else ""


## Avulsos iguais se somam numa linha só.
static func _spot_row(sim: Simulation, id: String, kind: String, gpu_id: String, skip: Dictionary = {}) -> Dictionary:
	for c in rows(sim, kind):
		if c.supplier_id == id and not is_term(c) and c.get("gpu_id", "") == gpu_id and not is_same(c, skip):
			return c
	return {}


static func _row_name(sim: Simulation, id: String, gpu_id: String) -> String:
	return "%s %s" % [get_def(sim, id).name, short_gpu(sim.data.get_item("gpu", gpu_id))]


static func _price_row(sim: Simulation, row: Dictionary) -> void:
	row.unit_price = unit_price(sim, row.supplier_id, service_of(row), str(row.get("gpu_id", "")), row.plan, bool(row.exclusive))
	row.monthly_cost = int(roundf(float(row.unit_price) * int(row.qty)))


## Transforma um avulso em contrato com prazo, no preço de hoje.
static func commit(sim: Simulation, row_id: String, plan_id: String, exclusive: bool = false) -> String:
	var row := find_row(sim, row_id)
	var plan := sim.data.get_item("supply_plan", plan_id)
	if row.is_empty() or plan.is_empty() or int(plan.months) <= 0:
		return "Contrato não encontrado."
	if is_term(row):
		return "Esse contrato já tem prazo, até %s." % row.until
	var err := _exclusive_block(sim, row.supplier_id, service_of(row), exclusive)
	if err != "":
		return err
	var id: String = row.supplier_id
	var def := get_def(sim, id)
	var st := state_of(sim, id)
	row.merge({"plan": plan_id, "until": _shift(sim.clock.date, int(plan.months)).to_iso(), "exclusive": exclusive,
		"since": sim.clock.date.to_iso()}, true)
	_price_row(sim, row)
	st.deal = {}
	# Um ganho por semestre: dividir o contrato em pedaços não rende relação.
	if _wait(sim, id, "sign", 6) == 0:
		st.last["sign"] = sim.clock.date.to_iso()
		change_relation(sim, id, float(cfg(sim).sign_gain) * int(plan.months) / 12.0, "Contrato assinado")
	if exclusive:
		_cool_others(sim, id, float(cfg(sim).exclusive_rival_loss), "Exclusividade com a %s" % def.name)
	var text := "%s com a %s assinado: %s por mês até %s." % [plan.name, def.name, FinanceSystem.format_money(int(row.monthly_cost)), row.until]
	var credit := _signing_credit(sim, id, service_of(row), int(row.monthly_cost), int(plan.months))
	if credit > 0:
		sim.state.compute_credit += credit
		text += " Veio com %s em créditos de nuvem." % FinanceSystem.format_money(credit)
	sim.notify(text, "success")
	return ""


## Multa para devolver `qty` unidades hoje (0 no avulso).
static func break_fee(sim: Simulation, row: Dictionary, qty: int = 0) -> int:
	if not is_term(row):
		return 0
	var n := int(row.qty) if qty <= 0 else mini(qty, int(row.qty))
	var id: String = row.supplier_id
	return int(roundf(float(row.unit_price) * n * _months_left(sim, row.until) * float(cfg(sim).break_share)
		* float(get_def(sim, id).break_mult) * (1.0 + perk_of(sim, id, "break_fee"))))


## Devolve `qty` unidades (ou todas, com qty <= 0). Contrato com prazo só sai
## com `accept_fee`, para ninguém pagar multa sem querer.
static func release(sim: Simulation, row_id: String, qty: int = 0, accept_fee: bool = false) -> String:
	var row := find_row(sim, row_id)
	if row.is_empty():
		return "Contrato não encontrado."
	var fee := break_fee(sim, row, qty)
	if fee > 0 and not accept_fee:
		return "Contrato até %s: sair agora custa %s de multa." % [row.until, FinanceSystem.format_money(fee)]
	var n := int(row.qty) if qty <= 0 else mini(qty, int(row.qty))
	var share := float(n) / float(row.qty)
	var id := str(row.get("supplier_id", ""))
	if service_of(row) == PROCESSING:
		_deliver(sim, row)
	row.qty = int(row.qty) - n
	if int(row.qty) <= 0:
		sim.state.clusters.erase(row)
		sim.state.supply_contracts.erase(row)
	elif is_term(row):
		row.monthly_cost = int(roundf(float(row.unit_price) * int(row.qty)))
	elif id != "":
		_price_row(sim, row)
	if fee > 0:
		_charge(sim, fee)
		change_relation(sim, id, -float(cfg(sim).break_loss) * share, "Contrato quebrado")
		sim.notify("Contrato com a %s encerrado antes do prazo. Multa de %s." % [get_def(sim, id).name, FinanceSystem.format_money(fee)], "warning")
	return ""


# --- Armazenamento e processamento ------------------------------------------------------

static func contracted(sim: Simulation, kind: String) -> int:
	return rows(sim, kind).reduce(func(acc, c): return acc + int(c.qty), 0)


## Dados comprados que não cabem nos discos do lab nem nos contratos (bi).
static func storage_overflow(sim: Simulation) -> float:
	return maxf(0.0, stored_btokens(sim) - float(cfg(sim).free_storage_btokens) - contracted(sim, STORAGE))


static func stored_btokens(sim: Simulation) -> float:
	return sim.state.data_stock.values().reduce(func(acc, st): return acc + float(st.btokens), 0.0)


static func overflow_cost(sim: Simulation) -> int:
	return int(roundf(storage_overflow(sim) * list_price(sim, reference_id(sim), STORAGE)))


## Dados e excedente. O compute tem linha própria na DRE.
static func monthly_cost(sim: Simulation) -> int:
	return sim.state.supply_contracts.reduce(func(acc, c): return acc + int(c.monthly_cost), 0) + overflow_cost(sim)


## Trabalho do dia: a mesma fração do mês que a conta cobra. Fica guardado na
## linha e entra no estoque no fechamento, ou quando o contrato é encerrado.
static func accrue_day(sim: Simulation, days_in_month: int) -> void:
	for c in rows(sim, PROCESSING):
		c["worked"] = float(c.get("worked", 0.0)) + float(c.qty) / days_in_month


## Leva o volume já trabalhado até a qualidade da fornecedora, da pior fonte que
## ela consegue melhorar para a melhor. O que não acha o que tratar se perde.
static func _deliver(sim: Simulation, c: Dictionary) -> void:
	var target := processing_quality(sim, c.supplier_id)
	var left := float(c.get("worked", 0.0))
	c["worked"] = 0.0
	var stock: Array = sim.state.data_stock.values().filter(func(st): return float(st.btokens) > 0.0 and float(st.quality) < target)
	stock.sort_custom(func(a, b): return a.quality < b.quality)
	for st in stock:
		if left <= 0.0:
			break
		var n := minf(left, float(st.btokens))
		st.quality = float(st.quality) + n / float(st.btokens) * (target - float(st.quality))
		left -= n


## Bi de tokens que os contratos de processamento ainda conseguem melhorar.
static func processable(sim: Simulation, id: String) -> float:
	var target := processing_quality(sim, id)
	# A média chega perto do alvo sem encostar: abaixo de meio ponto está pronto.
	return sim.state.data_stock.values().reduce(func(acc, st): return acc + (float(st.btokens) if target - float(st.quality) > 0.005 else 0.0), 0.0)


static func _charge(sim: Simulation, cost: int) -> void:
	sim.state.month_acc["suppliers"] = float(sim.state.month_acc.get("suppliers", 0.0)) + cost


# --- Ações de relacionamento ---------------------------------------------------------------

static func _wait(sim: Simulation, id: String, action: String, months: int) -> int:
	var last := SimDate.from_iso(str(state_of(sim, id).get("last", {}).get(action, "")))
	return maxi(0, months - sim.clock.date.months_since(last)) if last != null else 0


static func _wait_text(n: int) -> String:
	return "" if n == 0 else "Só de novo em %d %s." % [n, "mês" if n == 1 else "meses"]


static func _affordable(sim: Simulation, cost: int) -> String:
	return "Caixa insuficiente." if cost > sim.state.cash - InfraSystem.committed(sim) - int(sim.state.month_acc.get("suppliers", 0.0)) else ""


static func meeting_cost(sim: Simulation, id: String) -> int:
	return int(cfg(sim).meeting_cost) + int(spend(sim, id) * float(cfg(sim).meeting_spend_share))


static func meeting_block_reason(sim: Simulation, id: String) -> String:
	var wait := _wait_text(_wait(sim, id, "meeting", int(cfg(sim).meeting_months)))
	return wait if wait != "" else _affordable(sim, meeting_cost(sim, id))


static func meet(sim: Simulation, id: String) -> String:
	var err := "Fornecedora não encontrada." if get_def(sim, id).is_empty() else meeting_block_reason(sim, id)
	if err != "":
		return err
	_charge(sim, meeting_cost(sim, id))
	state_of(sim, id).last["meeting"] = sim.clock.date.to_iso()
	change_relation(sim, id, float(cfg(sim).meeting_gain), "Reunião entre as diretorias")
	return ""


static func case_block_reason(sim: Simulation, id: String) -> String:
	if rows_of(sim, id).is_empty():
		return "Precisa de um contrato ativo com ela."
	if sim.state.active_model().is_empty():
		return "Precisa de um modelo na API."
	return _wait_text(_wait(sim, id, "case", int(cfg(sim).case_months)))


## Caso de sucesso: propaganda para ela, e as concorrentes dela esfriam.
static func publish_case(sim: Simulation, id: String) -> String:
	var err := case_block_reason(sim, id)
	if err != "":
		return err
	state_of(sim, id).last["case"] = sim.clock.date.to_iso()
	change_relation(sim, id, float(cfg(sim).case_gain), "Caso de sucesso publicado")
	_cool_others(sim, id, float(cfg(sim).case_rival_loss), "Caso de sucesso com a %s" % get_def(sim, id).name)
	return ""


static func negotiate_chance(sim: Simulation, id: String) -> float:
	var business := float(sim.state.founder.get("skills", {}).get("negocios", 0))
	return clampf(float(cfg(sim).negotiate_base) + float(cfg(sim).negotiate_per_point) * relation(sim, id)
		+ float(cfg(sim).negotiate_per_business) * business, 0.05, 0.95)


static func negotiate_block_reason(sim: Simulation, id: String) -> String:
	if deal(sim, id) > 0.0:
		return "Já há um desconto negociado esperando contrato."
	return _wait_text(_wait(sim, id, "negotiate", int(cfg(sim).negotiate_months)))


## Pede desconto para o próximo contrato com prazo. Insistir desgasta.
static func negotiate(sim: Simulation, id: String) -> String:
	var def := get_def(sim, id)
	var err := "Fornecedora não encontrada." if def.is_empty() else negotiate_block_reason(sim, id)
	if err != "":
		return err
	var st := state_of(sim, id)
	st.last["negotiate"] = sim.clock.date.to_iso()
	if sim.rng.stream("supplier_deals").randf() < negotiate_chance(sim, id):
		st.deal = {"discount": float(cfg(sim).negotiate_discount), "until": _shift(sim.clock.date, int(cfg(sim).negotiate_valid_months)).to_iso()}
		sim.notify("A %s aceitou: mais %d%% de desconto no próximo contrato com prazo, até %s." % [def.name,
			int(roundf(float(cfg(sim).negotiate_discount) * 100)), st.deal.until], "success")
	else:
		change_relation(sim, id, -float(cfg(sim).negotiate_loss), "Negociação recusada")
		sim.notify("A %s não cedeu no preço, e a insistência desgastou a relação." % def.name, "warning")
	return ""


static func codev_cost(sim: Simulation, id: String) -> int:
	var n := next_launch(sim, id)
	return 0 if n.is_empty() else int(float(cfg(sim).codev_units) * float(n.gpu.monthly_cost) * float(cfg(sim).gpu_price_mult))


static func codev_block_reason(sim: Simulation, id: String) -> String:
	if not get_def(sim, id).get("services", {}).has(COMPUTE):
		return "Ela não desenvolve GPUs."
	var n := next_launch(sim, id)
	if n.is_empty():
		return "Não há geração nova a caminho."
	if n.gpu.id in state_of(sim, id).codev:
		return "O lab já participa da próxima geração."
	if level_index(sim, id) < int(cfg(sim).perk_level):
		return "Só para parceiros (relação %d)." % int(cfg(sim).levels[int(cfg(sim).perk_level)].min)
	return _affordable(sim, codev_cost(sim, id))


## Desenvolvimento conjunto: a próxima geração dela sai antes e mais forte.
static func codevelop(sim: Simulation, id: String) -> String:
	var err := codev_block_reason(sim, id)
	if err != "":
		return err
	var n := next_launch(sim, id)
	_charge(sim, codev_cost(sim, id))
	var l := launch(sim, id, n.gpu.id)
	var sooner := _shift(SimDate.from_iso(l.date), -int(cfg(sim).codev_months)).to_iso()
	l.date = maxi_iso(sooner, _shift(sim.clock.date, 1).to_iso())
	l.perf = snappedf(float(l.perf) * (1.0 + float(cfg(sim).codev_perf)), 0.01)
	state_of(sim, id).codev.append(n.gpu.id)
	sim.notify("Desenvolvimento conjunto com a %s: a %s sai em %s, com mais desempenho." % [get_def(sim, id).name, short_gpu(n.gpu), l.date], "success")
	return ""


static func maxi_iso(a: String, b: String) -> String:
	return a if a > b else b


# --- Mês --------------------------------------------------------------------------------------

## `date` é o primeiro dia do mês novo. Roda depois do fechamento da DRE.
static func tick_month(sim: Simulation, date: SimDate) -> void:
	for c in rows(sim, PROCESSING):
		_deliver(sim, c)
	_tick_relations(sim)
	_expire(sim, date)
	if date.month == 1:
		_improve(sim)
	_announce(sim, date)
	for row in sim.state.clusters + sim.state.supply_contracts:
		if row.has("supplier_id") and not is_term(row):
			_price_row(sim, row)


static func _tick_relations(sim: Simulation) -> void:
	var c := cfg(sim)
	for def in sim.data.get_all("supplier"):
		var mine := rows_of(sim, def.id)
		var loss := clampf(relation(sim, def.id) - float(c.relation_start), 0.0, float(c.monthly_loss))
		if mine.is_empty():
			change_relation(sim, def.id, -loss)
			continue
		var gain := float(c.spend_gain) * log(1.0 + spend(sim, def.id) / float(c.spend_unit)) / log(10.0) * float(def.relation_speed)
		if mine.any(is_term):
			gain *= float(c.contract_gain_mult)
		# Perto do topo o dinheiro rende menos: só gasto não faz uma parceira.
		change_relation(sim, def.id, gain * (1.0 - relation(sim, def.id) / 100.0) - loss)
		if sim.state.cash < 0:
			change_relation(sim, def.id, -float(c.late_payment_loss), "Pagamento atrasado")
		if def.has("rival_share") and sim.state.market_share > float(def.rival_share):
			change_relation(sim, def.id, -float(c.rival_loss), "Você disputa o mercado dela")


static func _expire(sim: Simulation, date: SimDate) -> void:
	for row in sim.state.clusters + sim.state.supply_contracts:
		if not is_term(row) or date.to_iso() < str(row.until):
			continue
		var before := int(row.monthly_cost)
		row.merge({"plan": SPOT, "until": "", "exclusive": false}, true)
		_price_row(sim, row)
		sim.notify("Contrato com a %s venceu e virou avulso: de %s para %s por mês. Renove ou devolva na aba Compute." % [
			get_def(sim, row.supplier_id).name, FinanceSystem.format_money(before), FinanceSystem.format_money(int(row.monthly_cost))], "warning", true)
		var same := _spot_row(sim, row.supplier_id, service_of(row), str(row.get("gpu_id", "")), row)
		if not same.is_empty():
			same.qty = int(same.qty) + int(row.qty)
			_price_row(sim, same)
			sim.state.clusters.erase(row)
			sim.state.supply_contracts.erase(row)


## Virada do ano: armazenamento e processamento ficam mais baratos e melhores,
## cada fornecedora no seu passo.
static func _improve(sim: Simulation) -> void:
	var rng := sim.rng.stream("suppliers")
	var spread := float(cfg(sim).tech_spread)
	for def in sim.data.get_all("supplier"):
		for kind in [STORAGE, PROCESSING]:
			if not def.services.has(kind):
				continue
			var s: Dictionary = def.services[kind]
			var tech: Dictionary = state_of(sim, def.id)[kind]
			tech.price = float(tech.price) * (1.0 - float(s.improve) * rng.randf_range(1.0 - spread, 1.0 + spread))
			if s.has("quality"):
				tech.quality = minf(float(tech.quality) + float(s.quality_per_year) * rng.randf_range(1.0 - spread, 1.0 + spread), float(cfg(sim).processing_quality_max))


static func _announce(sim: Simulation, date: SimDate) -> void:
	for def in sim.data.get_all("supplier"):
		if def.id == reference_id(sim):
			continue  # a de referência lança na virada do ano, com aviso da Simulation
		for g in ComputeSystem.all_offers(sim):
			if str(launch(sim, def.id, g.id).get("date", "")) == date.to_iso():
				sim.notify("A %s lançou a geração %s: %s PFLOPS por unidade." % [def.name, short_gpu(g), Simulation.fmt(pflops_each(sim, def.id, g.id))], "info")
	var now := crisis(sim, date)
	var before := crisis(sim, date.previous_month())
	if now.get("id", "") == before.get("id", ""):
		return
	if not before.is_empty():
		sim.notify("Fim da crise \"%s\": o avulso volta ao preço normal." % before.name, "info")
	if not now.is_empty():
		sim.notify("%s: %s Avulso de GPU +%d%%." % [now.name, now.description, int(roundf((float(now.price_mult) - 1.0) * 100))], "warning", true)
