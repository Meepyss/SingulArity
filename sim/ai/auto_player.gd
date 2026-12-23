class_name AutoPlayer
extends RefCounted
## Jogador automático simples, para testes e balanceamento headless.
##
## Não é a IA dos rivais: ele usa as mesmas ações que a interface (os métodos
## públicos da Simulation), então serve de teste de integração do loop inteiro
## e gera telemetria parecida com a de uma pessoa jogando "no básico".
## Existem estilos para comparar estratégias pela telemetria:
##   cauteloso: cresce devagar e guarda caixa
##   agressivo: contrata e aluga mais, aposta em modelos grandes

const STYLES := {
	"cauteloso": {"philosophy": "seguranca_primeiro", "alignment": 0.3, "data_budget_share": 0.04, "accept_vetoes": false, "ipo": false, "funding": "anjos", "team": {"research": 2, "training": 2, "product": 1}, "max_burn_share": 0.04, "budget": 1, "price_mult": 1.0, "max_eta": 120, "red_team": 1, "focus": ["generalista"], "hunt": false, "team_focus": {"training": "seguranca", "research": "metodo"}, "project_people": 1, "max_autonomy": 1, "stations": 0, "pact": true, "crisis": "", "review": 1.0, "supply_plan": "anual", "service": "dedicado", "bets": ["salto_de_pesquisa", "assistente_nacional"], "bet_cash_share": 0.25, "raid": ["cobrir", "deixar"], "raid_cash_share": 0.05},
	"equilibrado": {"philosophy": "", "alignment": 0.1, "data_budget_share": 0.05, "accept_vetoes": true, "ipo": true, "funding": "aceleradora", "team": {"research": 3, "training": 3, "product": 2}, "max_burn_share": 0.05, "budget": 2, "price_mult": 0.9, "max_eta": 100, "focus": ["codigo", "generalista"], "hunt": false, "team_focus": {}, "project_people": 2, "max_autonomy": 4, "stations": 2, "pact": false, "crisis": "", "review": 1.0, "supply_plan": "anual", "service": "padrao", "bets": ["treino_recorde", "salto_de_pesquisa", "assistente_nacional"], "bet_cash_share": 0.4, "raid": ["cobrir", "baixar", "deixar"], "raid_cash_share": 0.1},
	# Joga pelo final de código aberto: abre os pesos de tudo e não vende a maioria.
	"aberto": {"philosophy": "codigo_aberto", "alignment": 0.15, "data_budget_share": 0.05, "accept_vetoes": false, "ipo": false, "funding": "anjos", "team": {"research": 3, "training": 3, "product": 2}, "max_burn_share": 0.05, "budget": 2, "price_mult": 0.9, "max_eta": 100, "focus": ["codigo", "generalista"], "hunt": false, "team_focus": {}, "project_people": 2, "max_autonomy": 3, "stations": 2, "pact": false, "crisis": "", "review": 1.0, "supply_plan": "anual", "open": true, "ending": "aberto", "service": "padrao", "bets": ["salto_de_pesquisa", "treino_recorde"], "bet_cash_share": 0.35, "raid": ["cobrir", "deixar"], "raid_cash_share": 0.05},
	"agressivo": {"philosophy": "comercial_agressivo", "alignment": 0.1, "data_budget_share": 0.06, "accept_vetoes": true, "ipo": true, "funding": "fundo_vc", "team": {"research": 4, "training": 5, "product": 3}, "max_burn_share": 0.07, "budget": 2, "price_mult": 0.8, "max_eta": 90, "focus": ["agentes", "codigo", "generalista"], "hunt": true, "team_focus": {"training": "prazo", "research": "corrida", "product": "crescimento"}, "project_people": 3, "max_autonomy": 4, "stations": 4, "pact": false, "crisis": "insistir", "review": 0.0, "supply_plan": "trienal", "service": "enxuto", "bets": ["treino_recorde", "tomada_de_mercado", "assistente_nacional"], "bet_cash_share": 0.7, "raid": ["baixar", "cobrir", "deixar"], "raid_cash_share": 0.1},
}

## Fundador de cada estilo: origem, pontos, ordem de foco (o próximo entra quando
## o anterior chega ao máximo) e especializações preferidas.
const FOUNDERS := {
	"cauteloso": {"origin": "academia", "points": {"pesquisa": 1, "engenharia": 2, "negocios": 2}, "focus": ["pesquisa", "engenharia", "negocios"], "perks": ["faro", "referencia", "cuidado", "consultivo"]},
	"equilibrado": {"origin": "big_tech", "points": {"pesquisa": 2, "engenharia": 1, "negocios": 2}, "focus": ["engenharia", "negocios", "pesquisa"], "perks": ["gargalos", "infra_enxuta", "consultivo", "board_na_mao"]},
	"aberto": {"origin": "academia", "points": {"pesquisa": 1, "engenharia": 2, "negocios": 2}, "focus": ["pesquisa", "engenharia", "negocios"], "perks": ["faro", "referencia", "gargalos", "consultivo"]},
	"agressivo": {"origin": "startups", "points": {"engenharia": 3, "negocios": 2}, "focus": ["negocios", "engenharia", "comunicacao"], "perks": ["negociacao", "maquina_vendas", "gargalos", "sem_rede", "rodada_show"]},
}

var style: Dictionary
## Vazio = sem fundador (para medir o efeito dele).
var founder: Dictionary
var style_name: String


func _init(p_style: String = "equilibrado") -> void:
	style_name = p_style if STYLES.has(p_style) else "equilibrado"
	style = STYLES[style_name]
	founder = FOUNDERS[style_name]


## Para ligar direto no sinal month_closed: sim.month_closed.connect(bot.on_month_closed.bind(sim)).
func on_month_closed(_row: Dictionary, sim: Simulation) -> void:
	act(sim)


## Uma rodada de decisões. Chame no início e a cada mês fechado.
func act(sim: Simulation) -> void:
	if sim.state.is_game_over():
		return
	var s := sim.state
	if not s.is_funded():
		if not founder.is_empty():
			var spec := founder.duplicate(true)
			spec.merge({"name": "Fundador", "look": FounderSystem.default_look(sim), "focus": founder.focus[0]}, true)
			sim.create_founder(spec)
		sim.accept_funding(style.funding)
	if not PeopleSystem.jobs_open(sim):
		sim.open_jobs()
	_manage_founder(sim)
	_manage_people(sim)
	_manage_teams(sim)
	_manage_campus(sim)
	_manage_talent(sim)
	_manage_automation(sim)
	_manage_compute(sim)
	_manage_suppliers(sim)
	_manage_research(sim)
	_manage_loop(sim)
	_manage_models(sim)
	_manage_products(sim)
	_manage_projects(sim)
	_manage_strategy(sim)
	_manage_world(sim)
	_manage_incidents(sim)
	_manage_customers(sim)
	_manage_bets(sim)
	if style.has("ending") and EndingSystem.block_reason(sim, style.ending) == "":
		sim.claim_ending(style.ending)
	_manage_stories(sim)


## Especialização: a preferida do estilo; sem preferência, a primeira aberta.
func _manage_founder(sim: Simulation) -> void:
	if not FounderSystem.exists(sim):
		return
	var open := FounderSystem.open_perks(sim).map(func(p): return p.id)
	while not open.is_empty():
		var wanted: Array = open.filter(func(id): return id in founder.get("perks", []))
		sim.choose_founder_perk(wanted[0] if not wanted.is_empty() else open[0])
		open = FounderSystem.open_perks(sim).map(func(p): return p.id)
	for id in founder.get("focus", []):
		if not FounderSystem.at_max(sim, id):
			if sim.state.founder.focus != id and FounderSystem.focus_wait(sim) == 0:
				sim.set_founder_focus(id)
			break


## Incidentes: a primeira resposta possível que caiba no orçamento (a lista
## começa pelas respostas que corrigem o problema).
func _manage_incidents(sim: Simulation) -> void:
	for p in sim.state.pending_incidents.duplicate():
		var inc := sim.data.get_item("incident", p.incident_id)
		for r in inc.responses:
			if WorldSystem.choice_blocked(sim, r) != "" or int(r.get("cost", 0)) > sim.state.cash * float(style.max_burn_share):
				continue
			if inc.source == LoopSystem.CRISIS and str(style.crisis) != "" and inc.responses.any(func(x): return x.id == style.crisis) and r.id != style.crisis:
				continue
			sim.respond_incident(p.key, r.id)
			break


## Clientes: o atendimento do estilo e a primeira resposta da lista que cabe.
func _manage_customers(sim: Simulation) -> void:
	sim.set_service_level(style.service)
	for raid in sim.state.customers.raids.duplicate():
		for choice in style.raid:
			if choice == CustomerSystem.COVER and int(raid.cost) > sim.state.cash * float(style.raid_cash_share):
				continue
			if CustomerSystem.choice_blocked(sim, raid, choice) == "":
				sim.respond_raid(raid.key, choice)
				break


## Apostas: a que o lab fez menos vezes entre as preferidas, se o total cabe na
## parte do caixa que o estilo aceita prender. Desiste quando o caixa seca.
func _manage_bets(sim: Simulation) -> void:
	if not BetSystem.active(sim).is_empty():
		var runway := FinanceSystem.runway_months(sim)
		if runway >= 0.0 and runway < 2.0 and BetSystem.quit_fee(sim) < sim.state.cash:
			sim.quit_bet()
		return
	var times := func(id): return sim.state.bets.log.filter(func(l): return l.bet_id == id).size()
	var order: Array = style.bets.duplicate()
	order.sort_custom(func(a, b): return [times.call(a), style.bets.find(a)] < [times.call(b), style.bets.find(b)])
	for id in order:
		if BetSystem.block_reason(sim, id) == "" and BetSystem.quote(sim, id).total <= (sim.state.cash - InfraSystem.committed(sim)) * float(style.bet_cash_share):
			sim.start_bet(id)
			return


## Histórias: não há escolha certa, então cada estilo cai numa diferente entre as
## que cabem no caixa. O nome decide, para a mesma partida se repetir.
func _manage_stories(sim: Simulation) -> void:
	for p in sim.state.stories.pending.duplicate():
		var options: Array = StorySystem.def_of(sim, p.story_id).choices.filter(func(c): return StorySystem.choice_blocked(sim, p, c) == "" \
			and StorySystem.cost_of(p, c) <= sim.state.cash * float(StorySystem.cfg(sim).bot_max_cash_share))
		if not options.is_empty():
			sim.resolve_story(p.key, options[SeededRng.fnv1a_32(p.key + style_name) % options.size()].id)


## Calendário do mundo: a primeira escolha possível que caiba no orçamento
## (a lista de cada evento começa pelas escolhas mais ativas).
func _manage_world(sim: Simulation) -> void:
	for p in sim.state.pending_events.duplicate():
		var ev := sim.data.get_item("world_event", p.event_id)
		for c in ev.choices:
			if WorldSystem.choice_blocked(sim, c) != "" or int(c.cost) > sim.state.cash * float(style.max_burn_share):
				continue
			if c.has("pact_months") and not bool(style.pact):
				continue
			sim.resolve_world_event(p.key, c.id)
			break


func _budget_ok(sim: Simulation, extra_monthly: int) -> bool:
	var s := sim.state
	var revenue := 0
	if not s.statements.is_empty():
		revenue = int(s.statements.back().revenue)
	var burn := FinanceSystem.run_rate(sim) + extra_monthly - revenue
	return burn <= 0 or burn <= float(s.cash - InfraSystem.committed(sim)) * float(style.max_burn_share)


## Campus: mesa para todos, mais espaço quando não cabe e um móvel coletivo
## por mês, do mais barato para o mais caro, quando pesa pouco no caixa.
func _manage_campus(sim: Simulation) -> void:
	if not CampusSystem.without_desk(sim).is_empty() and CampusSystem.find_spot(sim, "mesa_simples").is_empty():
		_grow_office(sim)
	if not CampusSystem.without_desk(sim).is_empty():
		sim.furnish()
	if RoomSystem.noise_loss(sim) > 0.01:
		sim.seat_by_team()
	var options := sim.data.get_all("campus_item").filter(func(d): return d.has("serves"))
	options.sort_custom(func(a, b): return a.price < b.price)
	for def in options:
		if sim.state.campus.items.any(func(i): return i.item_id == def.id) or CampusSystem.block_reason(sim, def.id) != "" \
				or int(def.price) > sim.state.cash * float(CampusSystem.cfg(sim).bot_item_cash_share):
			continue
		var spot := CampusSystem.find_spot(sim, def.id)
		if not spot.is_empty():
			sim.buy_item(def.id, spot.x, spot.z, spot.rot)
			return


## Equipes: líder quando há gente bastante, o foco do estilo e mediação para
## quem está em conflito.
func _manage_teams(sim: Simulation) -> void:
	for id in TeamSystem.IDS:
		var members := PeopleSystem.team(sim, id)
		if members.size() >= int(TeamSystem.cfg(sim).bot_leader_from) and TeamSystem.leader_of(sim, id).is_empty():
			var best: Dictionary = members[0]
			for e in members:
				if int(e.leadership) > int(best.leadership):
					best = e
			sim.set_team_leader(id, best.id)
		if style.team_focus.has(id):
			sim.set_team_focus(id, style.team_focus[id])
	for pair in TeamSystem.conflicts(sim):
		if TeamSystem.mediate_cost(sim, pair.a, pair.b) <= sim.state.cash * float(CampusSystem.cfg(sim).bot_item_cash_share):
			sim.mediate(pair.a.id, pair.b.id)


## Autonomia: o modelo mais capaz trabalha no lab, e cada equipe sobe até onde
## ele alcança, enquanto o compute interno couber em `bot_max_share`. O
## cauteloso fica no copiloto.
func _manage_automation(sim: Simulation) -> void:
	var best := {}
	for m in AutomationSystem.usable_models(sim):
		if best.is_empty() or m.capability > best.capability:
			best = m
	if best.is_empty():
		return
	if AutomationSystem.max_level(sim, "training", best) == 0:
		return
	if best.id != sim.state.automation.model_id:
		sim.set_house_model(best.id)
	var room := ComputeSystem.total_pflops(sim) * float(AutomationSystem.cfg(sim).bot_max_share)
	for team in ["training", "research", "product"]:
		var level := mini(AutomationSystem.max_level(sim, team), int(style.max_autonomy))
		while level > 0 and AutomationSystem.team_need(sim, team, level) > room:
			level -= 1
		room -= AutomationSystem.team_need(sim, team, level)
		if level != AutomationSystem.level_of(sim, team):
			sim.set_autonomy(team, level)
	_buy_stations(sim, room)
	sim.set_internal_share(AutomationSystem.share_needed(sim))


## Laço: liga assim que pode. Quem confere audita cada geração antes de soltar;
## o agressivo solta direto. Anuncia a AGI no mês em que alcança.
func _manage_loop(sim: Simulation) -> void:
	if int(style.max_autonomy) < int(LoopSystem.cfg(sim).training_level):
		return
	sim.start_loop()
	var m := LoopSystem.waiting(sim)
	if not m.is_empty() and LoopSystem.decision_block_reason(sim) == "":
		if float(style.review) <= 0.0 or AuditSystem.audit_block_reason(sim, m.id) != "" or sim.start_audit(m.id) != "":
			sim.release_generation()
	if LoopSystem.agi_block_reason(sim) == "" and (LoopSystem.agi_is_safe(sim) or float(style.review) <= 0.0):
		sim.declare_agi()


## Uma estação de agentes por mês, até o número do estilo em cada equipe
## autônoma, se couber no caixa e no compute que sobrou.
func _buy_stations(sim: Simulation, room: float) -> void:
	if CampusSystem.station_block_reason(sim) != "":
		return
	var def := sim.data.get_item("campus_item", CampusSystem.STATION)
	if int(def.price) > sim.state.cash * float(CampusSystem.cfg(sim).bot_item_cash_share):
		return
	for team in AutomationSystem.TEAMS:
		var level := AutomationSystem.level_of(sim, team)
		if AutomationSystem.uses_stations(sim, level) and AutomationSystem.posts(sim, team) < int(style.stations) * int(def.agents) \
				and AutomationSystem.seat_need(sim, level) * int(def.agents) <= room:
			sim.add_station(team)
			return


## Disputa de talentos: cobre a proposta se o aumento cabe no orçamento; o
## agressivo manda o headhunter atrás de rivais quando sobra caixa.
func _manage_talent(sim: Simulation) -> void:
	for o in sim.state.poach_offers.duplicate():
		var e := sim.state.find_by_id(sim.state.employees, str(o.employee_id))
		if not e.is_empty() and _budget_ok(sim, int(o.salary) - int(e.salary)):
			sim.counter_poach(o.id)
		else:
			sim.release_to_rival(o.id)
	if not style.hunt:
		return
	var fee := TalentSystem.hunt_fee(sim)
	if sim.state.cash < fee * int(TalentSystem.cfg(sim).bot_hunt_cash_mult):
		return
	for r in RivalSystem.active_rivals(sim):
		if TalentSystem.hunt_block_reason(sim, r.id) == "":
			sim.hunt_talent(r.id)
			var p: Dictionary = sim.state.candidates[0]
			if _budget_ok(sim, int(p.salary)):
				sim.hire(p.id, "research")
			return


func _manage_people(sim: Simulation) -> void:
	var s := sim.state
	for team in style.team:
		var want: int = style.team[team]
		if team == "product" and sim.clock.date.year > sim.clock.start_date.year:
			want += int(style.project_people)
		if team == "research":
			want = _research_size(sim, want)
		while PeopleSystem.team(sim, team).size() < want and not s.candidates.is_empty():
			var best: Dictionary = _best_candidate(sim, team)
			if not _budget_ok(sim, int(best.salary)):
				break
			sim.hire(best.id, team)
	_manage_review(sim)
	# Aumento para quem está desmotivado por salário.
	for e in s.employees:
		if e.morale < 45:
			var fair := PeopleSystem.market_salary(sim, e)
			if e.salary < fair:
				sim.set_salary(e.id, fair)
	# Se o caixa apertar, demite a pessoa mais cara.
	if FinanceSystem.runway_months(sim) >= 0 and FinanceSystem.runway_months(sim) < 3 and s.employees.size() > 2:
		var priciest: Dictionary = s.employees[0]
		for e in s.employees:
			if e.salary > priciest.salary:
				priciest = e
		sim.fire(priciest.id)


## Contrata para a Segurança até ela conferir a parte do estilo. O agressivo
## não confere nada, para medir o que isso custa.
func _manage_review(sim: Simulation) -> void:
	var goal := AuditSystem.need(sim) * float(style.review)
	while AuditSystem.power(sim) < goal and not sim.state.candidates.is_empty():
		var best := _best_candidate(sim, "safety")
		if not _budget_ok(sim, int(best.salary)) or sim.hire(best.id, "safety") != "":
			break


## A pesquisa cresce com a receita: um lab maior que não investe em técnicas
## fica para trás dos rivais.
func _research_size(sim: Simulation, base: int) -> int:
	if sim.state.statements.is_empty():
		return base
	var scale := float(sim.state.statements.back().revenue) / float(sim.cfg.people.bot_revenue_per_scale)
	return base + int(base * minf(scale, float(sim.cfg.people.bot_research_max_scale)))


func _best_candidate(sim: Simulation, team: String) -> Dictionary:
	var key: String = {"research": "research", "training": "engineering", "product": "engineering", "safety": "safety"}[team]
	var best: Dictionary = sim.state.candidates[0]
	for c in sim.state.candidates:
		if float(c.skills[key]) / c.salary > float(best.skills[key]) / best.salary:
			best = c
	return best


func _manage_compute(sim: Simulation) -> void:
	var best: Dictionary = ComputeSystem.available_offers(sim).back()
	_manage_infra(sim, best)
	_retire_old_gpus(sim, best)
	# A previsão de treino exige algum compute de treino.
	if ComputeSystem.total_pflops(sim) <= 0.0:
		sim.rent_compute(best.id, 1)
	_split_compute(sim)
	_fit_compute(sim, best)
	_split_compute(sim)
	# Aperto de caixa: primeiro para de treinar e põe todo o compute na API
	# (que gera receita); só devolve GPUs se ainda assim estiver queimando caixa.
	var runway := FinanceSystem.runway_months(sim)
	if runway >= 0 and runway < 4:
		if _training_left(sim) > 0.0:
			sim.cancel_training()
		sim.set_training_share(0.0)
		if runway < 2:
			for c in sim.state.clusters.duplicate():
				if c.qty > 1 and not SupplierSystem.is_term(c):
					sim.release_compute(c.id, int(c.qty / 4) + 1)
			# Último recurso: vende um quarto do hardware próprio, mais velho primeiro.
			if not sim.state.owned_gpus.is_empty():
				var lot: Dictionary = sim.state.owned_gpus[0]
				sim.sell_gpus(lot.id, int(lot.qty / 4) + 1)


## Aluga o que falta para a API e o treino, e devolve o que sobra. Compute
## parado durante o prazo mínimo do treino é o jeito mais rápido de quebrar.
func _fit_compute(sim: Simulation, best: Dictionary) -> void:
	var need := _inference_need(sim) + _training_need(sim, best) + AutomationSystem.compute_need(sim)
	var gap := need - ComputeSystem.total_pflops(sim)
	if gap > 0.0:
		_rent(sim, best, gap)
		return
	var spare := -gap - need * float(sim.cfg.market.bot_spare_compute)
	for c in sim.state.clusters.duplicate():
		if SupplierSystem.is_term(c):
			continue
		var qty := mini(int(spare / float(c.pflops_each)), int(c.qty))
		if qty > 0:
			spare -= qty * float(c.pflops_each)
			sim.release_compute(c.id, qty)


## Aluga `pflops` no avulso da oferta mais barata por PFLOPS que ainda entrega.
## Sem nenhuma, fica com a geração `best` da fornecedora de referência.
func _rent(sim: Simulation, best: Dictionary, pflops: float) -> void:
	var pick := {}
	for def in sim.data.get_all("supplier"):
		for g in ComputeSystem.all_offers(sim):
			if not SupplierSystem.has_launched(sim, def.id, g.id):
				continue
			var each := SupplierSystem.pflops_each(sim, def.id, g.id)
			var qty := int(ceilf(pflops / each))
			var cost := SupplierSystem.unit_price(sim, def.id, SupplierSystem.COMPUTE, g.id, SupplierSystem.SPOT) * qty
			if (pick.is_empty() or cost < pick.cost) and SupplierSystem.sign_block_reason(sim, def.id, SupplierSystem.COMPUTE, g.id, qty, SupplierSystem.SPOT) == "":
				pick = {"supplier": def.id, "gpu": g.id, "qty": qty, "cost": cost}
	if pick.is_empty():
		sim.rent_compute(best.id, int(ceilf(pflops / float(best.pflops))))
	else:
		sim.rent_compute(pick.gpu, pick.qty, pick.supplier)


## Fornecedoras: prende em contrato parte das GPUs de geração recém-lançada,
## contrata o armazenamento que passou do espaço do lab, trata os dados sujos e
## cuida da relação com quem mais recebe do lab.
func _manage_suppliers(sim: Simulation) -> void:
	var c := SupplierSystem.cfg(sim)
	var plan: String = style.supply_plan
	for row in sim.state.clusters.duplicate():
		var n := int(int(row.qty) * float(c.bot_commit_share))
		var launched := SimDate.from_iso(str(SupplierSystem.launch(sim, row.supplier_id, row.gpu_id).get("date", "")))
		if SupplierSystem.is_term(row) or n < 2 or launched == null or sim.clock.date.months_since(launched) > int(c.bot_fresh_months):
			continue
		if sim.release_compute(row.id, n) == "":
			sim.sign_supply(row.supplier_id, SupplierSystem.COMPUTE, row.gpu_id, n, plan)
	var over := int(SupplierSystem.storage_overflow(sim))
	if over >= int(c.free_storage_btokens):
		sim.sign_supply(_cheapest(sim, SupplierSystem.STORAGE), SupplierSystem.STORAGE, "", over, plan)
	_manage_processing(sim)
	var top := ""
	for def in sim.data.get_all("supplier"):
		if SupplierSystem.spend(sim, def.id) > (SupplierSystem.spend(sim, top) if top != "" else 0):
			top = def.id
	if top != "":
		sim.publish_supplier_case(top)
		if SupplierSystem.meeting_cost(sim, top) < sim.state.cash * float(style.max_burn_share) * 0.1:
			sim.meet_supplier(top)


func _manage_processing(sim: Simulation) -> void:
	for row in SupplierSystem.rows(sim, SupplierSystem.PROCESSING):
		if SupplierSystem.processable(sim, row.supplier_id) <= 0.0:
			sim.release_compute(row.id)
		return
	var id := _cheapest(sim, SupplierSystem.PROCESSING)
	var qty := int(SupplierSystem.processable(sim, id) / 12.0)
	if qty >= 10 and _budget_ok(sim, int(qty * SupplierSystem.list_price(sim, id, SupplierSystem.PROCESSING))):
		sim.sign_supply(id, SupplierSystem.PROCESSING, "", qty, SupplierSystem.SPOT)


func _cheapest(sim: Simulation, kind: String) -> String:
	var ids := sim.data.get_all("supplier").filter(func(d): return d.services.has(kind)).map(func(d): return d.id)
	ids.sort_custom(func(a, b): return SupplierSystem.list_price(sim, a, kind) < SupplierSystem.list_price(sim, b, kind))
	return ids[0]


## Compute que o treino em andamento ainda precisa (PFLOPS-dia).
func _training_left(sim: Simulation) -> float:
	var job := sim.state.training
	return float(job.compute_needed) - float(job.compute_done) if not job.is_empty() else 0.0


## PFLOPS para o treino: o que falta no prazo mínimo, ou o próximo modelo, se
## o treino inteiro couber em `bot_train_cash_share` do caixa.
func _training_need(sim: Simulation, best: Dictionary) -> float:
	var speed := maxf(ModelSystem.training_speed(sim), 0.01)
	var job := sim.state.training
	if not job.is_empty():
		return _training_left(sim) / speed / maxf(float(job.min_days) - float(job.days), 30.0)
	var day_cost := float(best.monthly_cost) / float(best.pflops) / 30.0 * float(SupplierSystem.cfg(sim).gpu_price_mult)
	for spec in _specs(sim):
		var est := ModelSystem.estimate(sim, spec)
		if est.errors.is_empty() and _worth_training(sim, est) \
				and float(est.compute_pflop_days) / speed * day_cost <= sim.state.cash * float(sim.cfg.market.bot_train_cash_share):
			return float(est.compute_pflop_days) / speed / float(style.max_eta)
	return 0.0


## PFLOPS que a demanda do último mês pede, com 20% de folga.
func _inference_need(sim: Simulation) -> float:
	var model := sim.state.active_model()
	if model.is_empty():
		return 0.0
	var market := sim.state.last_market
	var demand := maxf(float(market.get("player_demand", 0.0)), float(market.get("player_demand_target", 0.0)))
	return (demand * 1.2 + ProductSystem.reserved_tokens(sim)) / maxf(MarketSystem.capacity_per_pflops(sim, model), 0.0001)


## Troca aluguel velho pelo mesmo tanto de compute na geração nova, quando o
## PFLOPS dela custa bem menos.
func _retire_old_gpus(sim: Simulation, best: Dictionary) -> void:
	var new_cost := float(best.monthly_cost) / float(best.pflops)
	for c in sim.state.clusters.duplicate():
		if SupplierSystem.is_term(c):
			continue
		var old := sim.data.get_item("gpu", c.gpu_id)
		var old_cost := float(old.monthly_cost) / float(old.pflops)
		if old_cost < new_cost * float(sim.cfg.market.bot_retire_ratio):
			continue
		var units := int(ceilf(float(c.qty) * float(old.pflops) / float(best.pflops)))
		if units * int(best.monthly_cost) >= int(c.qty) * int(old.monthly_cost):
			continue
		if sim.rent_compute(best.id, units) == "":
			sim.release_compute(c.id, int(c.qty))


## Servir um milhão de tokens deste modelo na geração mais nova custa no máximo
## `bot_max_serving_share` do preço que o bot cobra.
func _pays_off(sim: Simulation, inference_cost: float) -> bool:
	var best: Dictionary = ComputeSystem.available_offers(sim).back()
	var per_token := float(best.monthly_cost) * float(SupplierSystem.cfg(sim).gpu_price_mult) / float(best.pflops) / float(sim.cfg.market.tokens_m_per_pflops_month) * inference_cost
	var price := MarketSystem.reference_price(sim, sim.clock.date) * float(style.price_mult)
	return per_token <= price * float(sim.cfg.market.bot_max_serving_share)


## Mais espaço: aluga o próximo do prédio e, quando acabam, muda para um maior.
func _grow_office(sim: Simulation) -> void:
	var budget := sim.state.cash * float(CampusSystem.cfg(sim).bot_move_cash_share)
	var spec: Dictionary = CampusSystem.office(sim).block
	var block := SpaceSystem.next_block(sim)
	if block >= 0:
		if int(spec.price) <= budget and _budget_ok(sim, int(spec.monthly_cost)):
			sim.add_office_block(block)
		return
	var next := CampusSystem.next_office(sim)
	if next.is_empty():
		return
	var quote := SpaceSystem.move_quote(sim, next.id)
	if int(quote.custo) <= budget and _budget_ok(sim, int(quote.aluguel) - CampusSystem.monthly_cost(sim)):
		if sim.move_office(next.id) == "":
			sim.arrange_stored()


## Datacenter próprio: o bot só troca aluguel por hardware próprio, nunca
## aumenta o parque. Constrói quando já aluga `bot_min_rented` unidades da geração mais
## nova e o caixa paga a obra, um lote de `bot_first_lot` e ainda guarda
## `bot_reserve_months` meses de gasto
## (prédio vazio é só custo). Pronto, compra até trocar o que aluga, enquanto
## houver lugar e o caixa cobrir a reserva. O aluguel só sai quando os racks
## chegam, em `_fit_compute`.
func _manage_infra(sim: Simulation, best: Dictionary) -> void:
	var tier := sim.data.get_item("datacenter", "datacenter_pequeno")
	var icfg := InfraSystem.cfg(sim)
	var reserve := FinanceSystem.run_rate(sim) * int(icfg.bot_reserve_months)
	var rented := 0
	for c in sim.state.clusters:
		if c.gpu_id == best.id and not SupplierSystem.is_term(c):
			rented += int(c.qty)
	if sim.state.datacenters.is_empty() and not tier.is_empty() and int(tier.unlock_year) <= sim.clock.date.year:
		var first_lot := InfraSystem.unit_price(sim, best) * int(icfg.bot_first_lot)
		if rented >= int(icfg.bot_min_rented) and sim.state.cash - InfraSystem.committed(sim) - int(tier.build_cost) - first_lot >= reserve:
			sim.build_datacenter(tier.id)
		return
	var coming := 0
	for lot in sim.state.owned_gpus:
		if not RackSystem.has_arrived(sim, lot):
			coming += int(lot.qty)
	for i in mini(10, rented - coming):
		var price := InfraSystem.unit_price(sim, best)
		if sim.state.cash - InfraSystem.committed(sim) - price < reserve or sim.buy_gpus(best.id, 1) != "":
			break


## Reserva para a API o compute que a demanda do último mês pediria (+20% de
## folga) e manda o resto para o treino.
func _split_compute(sim: Simulation) -> void:
	var total := ComputeSystem.total_pflops(sim) - ComputeSystem.internal_pflops(sim)
	var model := sim.state.active_model()
	if total <= 0.0 or model.is_empty():
		sim.set_training_share(1.0)
		return
	sim.set_training_share(clampf(1.0 - _inference_need(sim) / total, float(sim.cfg.market.bot_min_training_share), 0.95))


func _manage_research(sim: Simulation) -> void:
	if ResearchSystem.current_target(sim) != "":
		return
	# Melhor valor por ponto: capacidade pesa mais; segurança, custo e
	# velocidade entram com pesos menores. Assim o bot não gasta a equipe só
	# nas técnicas baratas e fracas da árvore maior.
	var best := {}
	var best_score := -1.0
	for t in sim.data.get_all("tech"):
		if ResearchSystem.status(sim, t.id) == ResearchSystem.Status.AVAILABLE:
			var fx: Dictionary = t.get("effects", {})
			var value := 1.0 + maxf(float(fx.get("capability", 0.0)), 0.0) + 0.3 * maxf(float(fx.get("safety", 0.0)), 0.0) \
				+ 10.0 * maxf(-float(fx.get("inference", 0.0)), 0.0) + 10.0 * float(fx.get("training_speed", 0.0)) \
				+ 10.0 * maxf(-float(fx.get("train_cost", 0.0)), 0.0)
			if AutomationSystem.phases(sim).any(func(p): return p.tech == t.id):
				value += float(AutomationSystem.cfg(sim).bot_tech_value)
			var score := value / ResearchSystem.cost_of(sim, t.id)
			if score > best_score:
				best_score = score
				best = t
	if not best.is_empty():
		sim.enqueue_research(best.id)


func _manage_models(sim: Simulation) -> void:
	var s := sim.state
	# Lança o melhor modelo treinado se ele supera o que está no ar.
	for m in s.models:
		if m.launched or ModelSystem.stage(m) != "pronto":
			continue
		if m.capability <= s.active_model().get("capability", 0.0):
			continue
		# Cauteloso passa por red teaming antes de lançar.
		if int(m.get("red_team_rounds", 0)) < int(style.get("red_team", 0)):
			sim.red_team_model(m.id)
		elif float(style.review) > 0.0 and AuditSystem.current_audit(sim).get("model_id", "") == m.id:
			continue
		elif float(style.review) > 0.0 and AuditSystem.audit_block_reason(sim, m.id) == "":
			sim.start_audit(m.id)
		else:
			sim.launch_model(m.id, style.get("open", false))
	var ref := MarketSystem.reference_price(sim, sim.clock.date)
	sim.set_api_price(ref * float(style.price_mult))
	if not s.training.is_empty():
		return
	for spec in _specs(sim):
		var est := ModelSystem.estimate(sim, spec)
		if est.errors.is_empty() and est.compute_days <= int(style.max_eta) and _worth_training(sim, est):
			sim.start_training(spec)
			return


## Specs que o bot considera, do maior modelo para o menor.
func _specs(sim: Simulation) -> Array:
	var techs := ResearchSystem.model_techs(sim, sim.state.researched).filter(
		func(id): return float(sim.data.get_item("tech", id).effects.get("capability", 0.0)) > 0.0)
	var sizes := sim.data.get_all("model_size").filter(func(z): return int(z.unlock_year) <= sim.clock.date.year)
	sizes.sort_custom(func(a, b): return a.params_b > b.params_b)
	return sizes.map(func(z): return {"size_id": z.id, "budget_mult": style.budget, "alignment_share": style.alignment, "techs": techs, "focus": _focus(sim)})


## Vale treinar: supera o modelo no ar e se paga ao servir.
func _worth_training(sim: Simulation, est: Dictionary) -> bool:
	return est.capability > sim.state.active_model().get("capability", 0.0) + 3.0 and _pays_off(sim, float(est.inference_cost))


## Primeiro foco da lista do estilo que já está liberado.
func _focus(sim: Simulation) -> String:
	var open := ProductSystem.available_focuses(sim).map(func(f): return f.id)
	for id in style.focus:
		if id in open:
			return id
	return ProductSystem.FOCUS_DEFAULT


## Produtos: lança o chat no preço de referência quando a obra cabe no caixa
## e o custo fixo cabe no orçamento; aceita contratos que o modelo cumpre e
## que não tomam mais que `bot_max_capacity_share` da capacidade de inferência.
func _manage_products(sim: Simulation) -> void:
	var c := ProductSystem.cfg(sim)
	if ProductSystem.chat_block_reason(sim) == "" and sim.state.cash > int(c.chat_launch_cost) * int(c.bot_chat_cash_mult) \
			and _budget_ok(sim, int(c.chat_monthly_fixed)):
		sim.launch_chat(float(c.chat_reference_price))
	var capacity := MarketSystem.player_capacity(sim, sim.state.active_model())
	for o in sim.state.enterprise_offers.duplicate():
		if ProductSystem.requirement_gap(sim, o) == "" and ProductSystem.reserved_tokens(sim) + float(o.tokens_m) <= capacity * float(c.bot_max_capacity_share):
			sim.accept_enterprise(o.id)


## Projetos: lança o que ficou pronto, cria o produto mais avançado que o modelo
## sustenta, renova o que envelhece e, sem nada disso, melhora o lab. Usa só a
## gente contratada a mais para o produto, e um projeto por vez.
func _manage_projects(sim: Simulation) -> void:
	var s := sim.state
	var c := ProjectSystem.cfg(sim)
	for p in s.products:
		var t := ProjectSystem.type_of(sim, p)
		if ProjectSystem.launch_block_reason(sim, p) == "" and s.cash > int(t.launch_cost) * int(c.bot_launch_cash_mult) and _budget_ok(sim, int(t.monthly_fixed)):
			sim.launch_product(p.id, float(t.reference_price) * float(style.price_mult))
	if not s.projects.is_empty():
		return
	var people := PeopleSystem.available(sim, "product").filter(func(e): return ProjectSystem.assign_block_reason(sim, e) == "")
	people.sort_custom(func(a, b): return ProjectSystem.fit(sim, a) > ProjectSystem.fit(sim, b))
	people = people.slice(0, int(style.project_people)).map(func(e): return e.id)
	if people.is_empty():
		return
	var spec := {"people": people, "pace": "normal"}
	var m := s.active_model()
	var types := ProjectSystem.available_types(sim).filter(func(t):
		return ProjectSystem.start_block_reason(sim, "novo", t.id) == "" and float(m.get("capability", 0.0)) >= float(t.min_capability) \
			and s.cash > int(t.launch_cost) * int(c.bot_launch_cash_mult))
	types.sort_custom(func(a, b): return a.min_capability > b.min_capability)
	var full := ProductSystem.reserved_tokens(sim) > MarketSystem.player_capacity(sim, m) * float(c.bot_max_capacity_share)
	var old := ProjectSystem.live(sim).filter(func(p): return ProjectSystem.staleness(sim, p) > 0.0)
	if not types.is_empty() and not full:
		spec.merge({"kind": "novo", "target": types[0].id, "features": ["memoria", "integracoes"] if sim.clock.date.year >= 2019 else ["memoria"]})
	elif not old.is_empty():
		old.sort_custom(func(a, b): return ProjectSystem.staleness(sim, a) > ProjectSystem.staleness(sim, b))
		spec.merge({"kind": "versao", "target": old[0].id, "features": old[0].features})
	else:
		var next := ["ferramentas", "esteira", "bateria", "demo"].filter(func(id): return ProjectSystem.start_block_reason(sim, "interno", id) == "")
		spec.merge({"kind": "interno", "target": next[0]})
	sim.start_project(spec)


## Fase 2, no básico: filosofia do estilo, dados até cobrir o maior modelo
## viável (da fonte mais barata que der), rodadas quando abrirem e IPO.
func _manage_strategy(sim: Simulation) -> void:
	var s := sim.state
	if style.philosophy != "" and s.philosophy == "":
		sim.choose_philosophy(style.philosophy)
	_manage_data(sim)
	if s.round_offers.is_empty() and InvestorSystem.round_status(sim).errors.is_empty():
		sim.open_funding_round()
	if not s.round_offers.is_empty():
		var pick := -1
		for i in s.round_offers.size():
			var inv := sim.data.get_item("investor", s.round_offers[i].investor_id)
			# Quem mira o final de código aberto nunca vende a maioria.
			var left := s.founder_equity * (1.0 - float(s.round_offers[i].dilution))
			if style.has("ending") and left < InvestorSystem.cfg(sim).founder_control_equity:
				continue
			if style.accept_vetoes or inv.vetoes.is_empty():
				pick = i
				break
		if pick >= 0:
			sim.accept_round_offer(pick)
		else:
			sim.decline_round_offers()
	if style.ipo and InvestorSystem.ipo_errors(sim).is_empty():
		sim.go_public()


func _manage_data(sim: Simulation) -> void:
	var sizes := sim.data.get_all("model_size").filter(func(z): return int(z.unlock_year) <= sim.clock.date.year)
	var biggest := 0.0
	for z in sizes:
		biggest = maxf(biggest, float(z.params_b))
	var gap := DataSystem.needed_btokens(sim, biggest) - DataSystem.total_btokens(sim)
	var budget := float(sim.state.cash) * float(style.data_budget_share)
	var sources := sim.data.get_all("data_source").filter(func(src): return src.kind != "public")
	sources.sort_custom(func(a, b): return float(a.cost_per_btoken) < float(b.cost_per_btoken))
	for src in sources:
		if gap <= 1.0 or budget <= 0.0:
			return
		var amount := floorf(minf(minf(gap, DataSystem.available_this_month(sim, src)), budget / maxf(float(src.cost_per_btoken), 1.0)))
		if amount < 1.0 or not DataSystem.quote(sim, src.id, amount).errors.is_empty():
			continue
		if sim.buy_data(src.id, amount) == "":
			gap -= amount
			budget -= amount * float(src.cost_per_btoken)
