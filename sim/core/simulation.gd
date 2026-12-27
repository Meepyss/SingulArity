class_name Simulation
extends RefCounted
## A partida inteira, sem nenhuma dependência de cena ou de autoload.
##
## Junta relógio, estado, RNG e dados, e orquestra os sistemas de sim/systems.
## O jogo usa uma instância dentro do autoload GameState; testes e o
## tools/simulate.gd criam a sua direto. É isso que permite rodar 100 partidas
## headless para balancear.
##
## Ações do jogador são métodos daqui (hire, rent_compute, start_training...).
## Todas devolvem "" quando dá certo ou a mensagem de erro para mostrar na tela,
## e emitem `changed` para a interface se atualizar mesmo com o jogo pausado.

## Emitido depois de fechar cada mês, com a linha pronta para a telemetria.
signal month_closed(row: Dictionary)
## Algo mudou por ação do jogador (a interface redesenha).
signal changed
## Mensagem para o jogador. level: info, success, warning, error, rival.
signal notified(entry: Dictionary)
## Saiu uma conquista. def = item de data/achievements.
signal achieved(def: Dictionary)
## Um modelo do jogador estreou. report = LaunchSystem.relatorio().
signal launched(report: Dictionary)
## O objetivo do cenário acabou. result = ScenarioSystem.DONE ou LOST.
signal scenario_ended(result: String)
## A partida terminou (falência). Os detalhes estão em state.game_over.
signal game_over(info: Dictionary)

var clock: SimClock
var state: WorldState
var rng: SeededRng
var data: DataRegistry
## Balance em uso: data/config/balance.json com os overrides aplicados.
var cfg: Dictionary = {}
## Overrides do balance (testes e tools/simulate.gd). Vão para o save.
var overrides: Dictionary = {}
## Planta e equipe da última conta do RoomSystem. Não vai para o save.
var layout_key := 0


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Aplica overrides sobre o balance. Chaves com ponto mexem em valores
## aninhados: {"market.growth_per_year": 3.0}.
static func build_config(p_data: DataRegistry, p_overrides: Dictionary) -> Dictionary:
	var cfg: Dictionary = p_data.get_config("balance").duplicate(true)
	# Fase 2: o config "strategy" entra como cfg.strategy, para os overrides
	# também alcançarem ele ("strategy.investors.revenue_multiple").
	cfg["strategy"] = p_data.get_config("strategy").duplicate(true)
	for key in p_overrides:
		var path: PackedStringArray = str(key).split(".")
		var node: Dictionary = cfg
		for i in path.size() - 1:
			node = node.get_or_add(path[i], {})
		node[path[path.size() - 1]] = p_overrides[key]
	return cfg


## Cria uma partida nova a partir do config "balance" e de uma seed.
## `overrides` permite trocar qualquer valor do balance (útil em testes).
static func create_new(p_data: DataRegistry, p_seed: int, p_overrides: Dictionary = {}) -> Simulation:
	var sim := Simulation.new()
	sim.data = p_data
	sim.overrides = p_overrides.duplicate(true)
	sim.cfg = build_config(p_data, sim.overrides)
	sim.rng = SeededRng.new(p_seed)
	var start := SimDate.new(int(sim.cfg.get("start_year", 2017)), int(sim.cfg.get("start_month", 1)), 1)
	sim.clock = SimClock.new(start, sim.cfg.get("clock_speeds", []))
	sim.clock.configure(sim.cfg.get("clock", {}))
	sim.state = WorldState.new()
	sim.state.company_name = str(sim.cfg.get("company_name", "Novo Lab"))
	sim.state.cash = int(sim.cfg.get("start_cash", 0))
	sim.state.api_price = float(sim.cfg.market.reference_price)
	ReputationSystem.init(sim)
	RivalSystem.init_rivals(sim)
	WorldSystem.ensure_state(sim)
	InfraSystem.ensure_state(sim)
	SupplierSystem.ensure_state(sim)
	ProductSystem.ensure_state(sim)
	TalentSystem.ensure_state(sim)
	CampusSystem.ensure_state(sim)
	AutomationSystem.ensure_state(sim)
	TeamSystem.ensure_state(sim)
	LogoSystem.ensure_state(sim)
	StorySystem.ensure_state(sim)
	BetSystem.ensure_state(sim)
	CustomerSystem.ensure_state(sim)
	sim.state.monthly_fixed_costs = FinanceSystem.run_rate(sim)
	sim._update_summary()
	sim._connect_clock()
	ScenarioSystem.begin(sim)
	return sim


func _connect_clock() -> void:
	clock.day_passed.connect(_on_day_passed)
	clock.month_passed.connect(_on_month_passed)
	clock.year_passed.connect(_on_year_passed)


func _on_day_passed(date: SimDate) -> void:
	if state.is_game_over():
		return
	SpaceSystem.tick_day(self)
	SiteSystem.tick_day(self)
	RackSystem.tick_day(self)
	FinanceSystem.accrue_day(self, date)
	AutomationSystem.tick_day(self)
	AuditSystem.tick_day(self)
	ResearchSystem.tick_day(self)
	LoopSystem.tick_day(self)
	ModelSystem.tick_day(self)
	ProjectSystem.tick_day(self)
	TalentSystem.tick_day(self)
	StorySystem.tick_day(self)
	CampusSystem.refresh(self)  # alguém pode ter saído hoje
	TeamSystem.refresh(self)


## Ordem do fechamento: mercado do mês que acabou (com as ofertas que valiam
## nele), DRE e caixa, pessoas, e só então os rivais lançam (valendo a partir
## do mês novo).
func _on_month_passed(date: SimDate) -> void:
	if state.is_game_over():
		return
	var closed := date.previous_month()
	var revenue := MarketSystem.tick_month(self, closed)
	ProductSystem.tick_month(self, closed, date)
	SpotlightSystem.tick_month(self, closed)
	DataSystem.tick_month(self, closed)
	BetSystem.charge(self)
	FinanceSystem.close_month(self, closed, revenue)
	TeamSystem.tick_month(self)
	PeopleSystem.tick_month(self)
	TalentSystem.tick_month(self)
	StorySystem.tick_month(self)
	FounderSystem.tick_month(self)
	RivalSystem.tick_month(self, date)
	CustomerSystem.tick_month(self)
	BetSystem.tick_month(self)
	IntelSystem.tick_month(self)
	ReputationSystem.tick_month(self)
	OpennessSystem.tick_month(self, date)
	InvestorSystem.tick_month(self, date)
	WorldSystem.tick_month(self, date)
	AuditSystem.tick_month(self)
	IncidentSystem.tick_month(self)
	LoopSystem.tick_month(self)
	InfraSystem.tick_month(self, date)
	SupplierSystem.tick_month(self, date)
	AutomationSystem.tick_month(self)
	CampusSystem.refresh(self)
	TeamSystem.refresh(self)
	_update_summary()
	var row := build_metrics_row(closed)
	state.history.append(row)
	ScenarioSystem.tick_month(self)
	# O objetivo olha a linha já no histórico; o resultado volta para a mesma linha.
	row["scenario_done"] = ScenarioSystem.result(self) == ScenarioSystem.DONE
	AchievementSystem.check(self)
	row["achievements"] = state.achievements.size()
	state.research_points_month = 0.0
	month_closed.emit(row)
	if state.is_game_over():
		clock.set_paused(true)
		game_over.emit(state.game_over)


func _on_year_passed(date: SimDate) -> void:
	var fresh := data.get_all("tech").filter(func(t): return int(t.unlock_year) == date.year)
	if not fresh.is_empty():
		notify("Novo ano, novas ideias: %s já podem ser pesquisadas." % ", ".join(fresh.map(func(t): return t.name)), "info")
	for g in data.get_all("gpu"):
		if int(g.unlock_year) == date.year:
			notify("Nova oferta de nuvem na %s: %s (%s PFLOPS por unidade)." % [SupplierSystem.get_def(self, SupplierSystem.reference_id(self)).name, g.name, Simulation.fmt(float(g.pflops))], "info")
	for s in data.get_all("model_size"):
		if int(s.unlock_year) == date.year:
			notify("Modelos de %s parâmetros agora são viáveis." % s.name, "info")


func _update_summary() -> void:
	state.compute_pflops = ComputeSystem.total_pflops(self)
	var m := state.active_model()
	state.capability_score = m.get("capability", 0.0)
	state.safety_score = m.get("safety", 0.0)
	state.summary = {
		"office": state.campus.get("office", ""),
		"comfort": CampusSystem.comfort(self),
		"noise_loss": RoomSystem.noise_loss(self),
		"rooms": state.campus.get("rooms", []).size(),
		"without_desk": CampusSystem.without_desk(self).size(),
		"assets_value": CampusSystem.assets_value(self),
		"bond_partners": TeamSystem.partners(self).size(),
		"bond_conflicts": TeamSystem.conflicts(self).size(),
		"leaders": TeamSystem.IDS.filter(func(id): return not TeamSystem.leader_of(self, id).is_empty()).size(),
		"autonomy_research": AutomationSystem.work_of(self, "research"),
		"autonomy_training": AutomationSystem.work_of(self, "training"),
		"autonomy_product": AutomationSystem.work_of(self, "product"),
		"safety_gap": float(state.automation.gap),
		"review_coverage": AuditSystem.coverage(self),
		"loop_generation": LoopSystem.generation_of(AutomationSystem.model(self)),
		"loop_blind": LoopSystem.blind(self),
		"house_capability": float(AutomationSystem.model(self).get("capability", 0.0)),
		"end_reason": str(state.game_over.get("reason", "")),
		"scenario": ScenarioSystem.id_of(self),
		"scenario_done": ScenarioSystem.result(self) == ScenarioSystem.DONE,
		"internal_pflops": ComputeSystem.internal_pflops(self),
		"supplier_contracts": (state.clusters + state.supply_contracts).filter(SupplierSystem.is_term).size(),
		"supplier_relation_max": state.suppliers.values().reduce(func(a, st): return maxf(a, float(st.relation)), 0.0),
		"supplier_partners": state.suppliers.keys().filter(func(id): return SupplierSystem.has_perk(self, id)).size(),
		"dc_cooling": RackSystem.average(self, "cool"),
		"dc_linked": RackSystem.average(self, "net"),
		"wishes_done": state.employees.filter(func(e): return str(e.get("wish_done", "")) != "").size(),
	}


func build_metrics_row(closed_month: SimDate) -> Dictionary:
	var row := {
		"month_index": closed_month.months_since(clock.start_date),
		"month": closed_month.to_year_month(),
	}
	row.merge(state.metrics())
	row["game_over"] = state.is_game_over()
	return row


## Número com vírgula decimal, para mensagens ao jogador.
static func fmt(value: float, decimals: int = 1) -> String:
	return String.num(value, decimals).replace(".", ",")


## `pause`: marco que pede decisão. Com a pausa automática ligada, o relógio
## para, para o jogador poder correr em 3x sem perder nada.
func notify(message: String, level: String = "info", pause: bool = false) -> void:
	var entry := {"date": clock.date.to_iso(), "message": message, "level": level, "pause": pause}
	if pause and state.auto_pause and not clock.paused:
		clock.set_paused(true)
	state.notifications.append(entry)
	while state.notifications.size() > WorldState.MAX_NOTIFICATIONS:
		state.notifications.pop_front()
	notified.emit(entry)


## Avança `months` meses completos de uma vez (headless, ignora pausa).
## Para antes se a partida acabar.
func advance_months(months: int) -> void:
	var target := clock.months_elapsed() + months
	while clock.months_elapsed() < target and not state.is_game_over():
		clock.advance_day()


## Próximos marcos para o calendário da interface: [{date, text}], em ordem.
func upcoming_milestones() -> Array:
	var out := []
	var d := clock.date
	var next_month := SimDate.new(d.year + (1 if d.month == 12 else 0), 1 if d.month == 12 else d.month + 1, 1)
	out.append({"date": next_month.to_iso(), "text": "Fechamento do mês (DRE e mercado)"})
	var eta := ModelSystem.eta_days(self)
	if eta >= 0:
		out.append({"date": _plus_days(eta), "text": "Fim do treino de %s" % state.training.name})
	var reta := ResearchSystem.eta_days(self)
	if reta >= 0:
		out.append({"date": _plus_days(reta), "text": "Pesquisa: %s" % data.get_item("tech", ResearchSystem.current_target(self)).name})
	var next_year := SimDate.new(d.year + 1, 1, 1).to_iso()
	var unlocks := data.get_all("tech").filter(func(t): return int(t.unlock_year) == d.year + 1)
	if not unlocks.is_empty():
		out.append({"date": next_year, "text": "%d técnicas novas destravam" % unlocks.size()})
	if state.months_negative > 0:
		out.append({"date": next_month.to_iso(), "text": "Prazo para sair do vermelho"})
	# Próximo marco histórico ainda em aberto (vale para quem chegar primeiro).
	var open_ms := data.get_all("milestone").filter(func(m): return not state.milestones.has(m.id))
	open_ms.sort_custom(func(a, b): return str(a.earliest) < str(b.earliest))
	if not open_ms.is_empty():
		var m: Dictionary = open_ms[0]
		var when := str(m.earliest) + "-01"
		if when < next_month.to_iso():
			when = next_month.to_iso()
		out.append({"date": when, "text": "Marco em disputa: %s (capacidade %d)" % [m.name, int(m.capability)]})
	out.append_array(WorldSystem.upcoming(self, 6))
	out.sort_custom(func(a, b): return a.date < b.date)
	return out


func _plus_days(days: int) -> String:
	var d := clock.date.copy()
	for i in mini(days, 3650):
		d.advance_day()
	return d.to_iso()


# --- Ações do jogador --------------------------------------------------------

func _done(err: String) -> String:
	if err == "":
		RackSystem.refresh(self)
		CampusSystem.refresh(self)
		TeamSystem.refresh(self)
		_update_summary()
		AchievementSystem.check(self)
		changed.emit()
		# Uma ação pode encerrar a partida na hora (ex.: ignorar um veto leva o
		# board a afastar o CEO). Mesmo tratamento do fim no fechamento do mês.
		if state.is_game_over():
			clock.set_paused(true)
			game_over.emit(state.game_over)
	return err


func _blocked() -> String:
	return "A partida acabou." if state.is_game_over() else ""


func create_founder(spec: Dictionary) -> String:
	return _done(_blocked() if _blocked() != "" else FounderSystem.create(self, spec))

func set_founder_look(look: Dictionary) -> String:
	return _done(_blocked() if _blocked() != "" else FounderSystem.set_look(self, look))

func set_founder_focus(skill_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else FounderSystem.set_focus(self, skill_id))

func choose_founder_perk(perk_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else FounderSystem.choose_perk(self, perk_id))

func accept_funding(offer_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else FinanceSystem.accept_funding(self, offer_id))

func open_jobs(area: String = "") -> String:
	return _done(_blocked() if _blocked() != "" else PeopleSystem.open_jobs(self, area))

func hire(candidate_id: String, team: String = "") -> String:
	return _done(_blocked() if _blocked() != "" else PeopleSystem.hire(self, candidate_id, team))

func fire(employee_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else PeopleSystem.fire(self, employee_id))

func assign_team(employee_id: String, team: String) -> String:
	return _done(_blocked() if _blocked() != "" else PeopleSystem.assign(self, employee_id, team))

func set_team_leader(team: String, person_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else TeamSystem.set_leader(self, team, person_id))

func set_team_focus(team: String, focus_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else TeamSystem.set_focus(self, team, focus_id))

func rename_team(team: String, text: String) -> String:
	return _done(TeamSystem.rename(self, team, text))

func mediate(a_id: String, b_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else TeamSystem.mediate(self, a_id, b_id))

func set_salary(employee_id: String, salary: int) -> String:
	return _done(_blocked() if _blocked() != "" else PeopleSystem.set_salary(self, employee_id, salary))

func set_work_pace(pace: String) -> String:
	return _done(_blocked() if _blocked() != "" else PeopleSystem.set_work_pace(self, pace))

func rent_compute(gpu_id: String, qty: int, supplier_id: String = "") -> String:
	return _done(_blocked() if _blocked() != "" else ComputeSystem.rent(self, gpu_id, qty, supplier_id))

# Fornecedoras: contratos e relacionamento (ver SupplierSystem).

func sign_supply(supplier_id: String, kind: String, gpu_id: String, qty: int, plan_id: String, exclusive: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else SupplierSystem.sign(self, supplier_id, kind, gpu_id, qty, plan_id, exclusive))

func commit_supply(row_id: String, plan_id: String, exclusive: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else SupplierSystem.commit(self, row_id, plan_id, exclusive))

func meet_supplier(supplier_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SupplierSystem.meet(self, supplier_id))

func publish_supplier_case(supplier_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SupplierSystem.publish_case(self, supplier_id))

func negotiate_supplier(supplier_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SupplierSystem.negotiate(self, supplier_id))

func codevelop_gpu(supplier_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SupplierSystem.codevelop(self, supplier_id))

func build_datacenter(tier_id: String, site_id: String = SiteSystem.HOME) -> String:
	return _done(_blocked() if _blocked() != "" else InfraSystem.build(self, tier_id, site_id))

func buy_site(site_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SiteSystem.buy(self, site_id))

func sell_site(site_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SiteSystem.sell(self, site_id))

## `site_id` vazio usa o primeiro prédio com espaço, em qualquer lugar.
func buy_gpus(gpu_id: String, qty: int, site_id: String = "") -> String:
	return _done(_blocked() if _blocked() != "" else InfraSystem.buy(self, gpu_id, qty, site_id))

func sell_gpus(lot_id: String, qty: int = 0) -> String:
	return _done(_blocked() if _blocked() != "" else InfraSystem.sell(self, lot_id, qty))

func sign_energy_contract(contract_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else InfraSystem.sign_contract(self, contract_id))

# Datacenter montado à mão.

func place_rack_item(dc_id: String, item_id: String, x: int, z: int, rot: int = 0) -> String:
	return _done(_blocked() if _blocked() != "" else RackSystem.place(self, dc_id, item_id, x, z, rot))

func move_rack_item(uid: String, dc_id: String, x: int, z: int, rot: int) -> String:
	return _done(_blocked() if _blocked() != "" else RackSystem.move(self, uid, dc_id, x, z, rot))

func sell_rack_item(uid: String) -> String:
	return _done(_blocked() if _blocked() != "" else RackSystem.sell(self, uid))

func tidy_datacenter(dc_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else RackSystem.tidy(self, dc_id))

# Campus: construir e personalizar.

func move_office(office_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else SpaceSystem.move(self, office_id))

func buy_item(item_id: String, x: int, z: int, rot: int = 0) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.buy_item(self, item_id, x, z, rot))

func move_item(uid: String, x: int, z: int, rot: int) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.move_item(self, uid, x, z, rot))

func sell_item(uid: String) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.sell_item(self, uid))

func store_item(uid: String) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.store_item(self, uid))

func place_stored(uid: String, x: int, z: int, rot: int = 0) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.place_stored(self, uid, x, z, rot))

func arrange_stored() -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.arrange_stored(self))

func furnish() -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.furnish(self))

func seat_person(uid: String, person_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.seat_person(self, uid, person_id))

func assign_station(uid: String, team: String) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.assign_station(self, uid, team))

func add_station(team: String) -> String:
	return _done(_blocked() if _blocked() != "" else CampusSystem.add_station(self, team))

# Obras, falhas e manutenção.

## Aluga (prédio pronto) ou constrói (terreno próprio) um espaço do escritório.
func add_office_block(block: int, on_plot: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else SpaceSystem.add_block(self, block, on_plot))

func return_office_block(block: int) -> String:
	return _done(_blocked() if _blocked() != "" else SpaceSystem.return_block(self, block))

func buy_land(office_id: String, haggle: bool) -> String:
	return _done(_blocked() if _blocked() != "" else SpaceSystem.buy_land(self, office_id, haggle))

func sell_land() -> String:
	return _done(_blocked() if _blocked() != "" else SpaceSystem.sell_land(self))

## Conserto na hora: uma peça, ou todas do prédio com `uid` vazio.
func repair_now(dc_id: String, uid: String = "") -> String:
	return _done(_blocked() if _blocked() != "" else FaultSystem.repair_now(self, dc_id, uid))

func set_maintenance_plan(id: String) -> String:
	return _done(_blocked() if _blocked() != "" else FaultSystem.set_plan(self, id))

# Salas do escritório.

func build_room(kind: String, x: int, z: int, w: int, d: int, door_step: int = 0) -> String:
	return _done(_blocked() if _blocked() != "" else RoomSystem.build(self, kind, Rect2i(x, z, w, d), door_step))

func remove_room(uid: String) -> String:
	return _done(_blocked() if _blocked() != "" else RoomSystem.remove(self, uid))

func set_room_kind(uid: String, kind: String) -> String:
	return _done(_blocked() if _blocked() != "" else RoomSystem.set_kind(self, uid, kind))

func move_room_door(uid: String) -> String:
	return _done(_blocked() if _blocked() != "" else RoomSystem.move_door(self, uid))

func seat_by_team() -> String:
	return _done(_blocked() if _blocked() != "" else RoomSystem.seat_by_team(self))

func set_campus_style(key: String, id: String) -> String:
	return _done(CampusSystem.set_style(self, key, id))

func set_lab_logo(logo: Dictionary) -> String:
	return _done(LogoSystem.set_logo(self, logo))

func start_with_logo(logo: Dictionary) -> String:
	return _done(LogoSystem.start_with(self, logo))

func rename_lab(text: String) -> String:
	return _done(CampusSystem.rename_lab(self, text))

func counter_poach(offer_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else TalentSystem.counter_offer(self, offer_id))

func release_to_rival(offer_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else TalentSystem.release(self, offer_id))

func hunt_talent(rival_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else TalentSystem.hunt(self, rival_id))

# Modelo da casa e autonomia das equipes.

func set_house_model(model_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else AutomationSystem.set_model(self, model_id))

func set_autonomy(team: String, level: int) -> String:
	return _done(_blocked() if _blocked() != "" else AutomationSystem.set_level(self, team, level))

func set_internal_share(share: float) -> String:
	return _done(_blocked() if _blocked() != "" else AutomationSystem.set_compute_share(self, share))

func start_audit(model_id: String) -> String:
	return _done(AuditSystem.start_audit(self, model_id))

func cancel_audit() -> String:
	return _done(AuditSystem.cancel_audit(self))

# Laço de autoaperfeiçoamento.

func start_loop() -> String:
	return _done(_blocked() if _blocked() != "" else LoopSystem.start(self))

func stop_loop() -> String:
	return _done(LoopSystem.stop(self))

func release_generation() -> String:
	return _done(_blocked() if _blocked() != "" else LoopSystem.release(self))

func discard_generation() -> String:
	return _done(_blocked() if _blocked() != "" else LoopSystem.discard(self))

func declare_agi() -> String:
	return _done(_blocked() if _blocked() != "" else LoopSystem.declare_agi(self))

## Encerra a partida por um final de data/endings (menos a AGI, em declare_agi).
func claim_ending(id: String) -> String:
	return _done(_blocked() if _blocked() != "" else EndingSystem.claim(self, id))

func leave_pact() -> String:
	return _done(_blocked() if _blocked() != "" else LoopSystem.leave_pact(self))

# Apostas grandes e clientes.

func start_bet(bet_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else BetSystem.start(self, bet_id))

func quit_bet() -> String:
	return _done(_blocked() if _blocked() != "" else BetSystem.quit(self))

func set_service_level(id: String) -> String:
	return _done(_blocked() if _blocked() != "" else CustomerSystem.set_level(self, id))

func respond_raid(key: String, choice: String) -> String:
	return _done(_blocked() if _blocked() != "" else CustomerSystem.respond(self, key, choice))

# Projetos e produtos.

func start_project(spec: Dictionary) -> String:
	return _done(_blocked() if _blocked() != "" else ProjectSystem.start(self, spec))

func assign_project(person_id: String, project_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ProjectSystem.assign(self, person_id, project_id))

func cancel_project(project_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ProjectSystem.cancel(self, project_id))

func launch_product(product_id: String, price: float) -> String:
	return _done(_blocked() if _blocked() != "" else ProjectSystem.launch(self, product_id, price))

func set_product_price(product_id: String, price: float) -> String:
	return _done(_blocked() if _blocked() != "" else ProjectSystem.set_price(self, product_id, price))

func retire_product(product_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ProjectSystem.retire(self, product_id))

func launch_chat(price: float) -> String:
	return _done(_blocked() if _blocked() != "" else ProductSystem.launch_chat(self, price))

func set_chat_price(price: float) -> String:
	return _done(_blocked() if _blocked() != "" else ProductSystem.set_chat_price(self, price))

func accept_enterprise(offer_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ProductSystem.accept_offer(self, offer_id))

func decline_enterprise(offer_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ProductSystem.decline_offer(self, offer_id))

## `accept_fee`: devolve mesmo pagando a multa de um contrato com prazo. Serve
## também para armazenamento e processamento.
func release_compute(cluster_id: String, qty: int = 0, accept_fee: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else ComputeSystem.release(self, cluster_id, qty, accept_fee))

func set_training_share(share: float) -> String:
	return _done(_blocked() if _blocked() != "" else ComputeSystem.set_training_share(self, share))

func enqueue_research(tech_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ResearchSystem.enqueue(self, tech_id))

func prioritize_research(tech_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ResearchSystem.prioritize(self, tech_id))

func dequeue_research(tech_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ResearchSystem.dequeue(self, tech_id))

func start_training(spec: Dictionary) -> String:
	return _done(_blocked() if _blocked() != "" else ModelSystem.start_training(self, spec))

func cancel_training() -> String:
	return _done(_blocked() if _blocked() != "" else ModelSystem.cancel_training(self))

## `open_weights`: lança já com pesos abertos (mesmo efeito de liberar depois,
## mas sem a cobrança de filosofias abertas por lançamento fechado).
func launch_model(model_id: String, open_weights: bool = false, override: bool = false) -> String:
	# Lançar de novo só troca o modelo que está na API: não é dia de lançamento.
	var estreia: bool = not state.get_model(model_id).get("launched", true)
	var antes := LaunchSystem.antes(self) if estreia else {}
	var err := _done(_blocked() if _blocked() != "" else ModelSystem.launch(self, model_id, open_weights, override))
	if err == "" and estreia:
		launched.emit(LaunchSystem.relatorio(self, model_id, antes, open_weights))
	return err

func red_team_model(model_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ModelSystem.red_team(self, model_id))

func announce_model(model_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ModelSystem.announce(self, model_id))

func respond_incident(key: String, response_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else IncidentSystem.respond(self, key, response_id))

func resolve_world_event(key: String, choice_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else WorldSystem.resolve(self, key, choice_id))

func resolve_story(key: String, choice_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else StorySystem.resolve(self, key, choice_id))

func read_story(story_id: String) -> String:
	return _done(StorySystem.read_news(self, story_id))

func set_auto_pause(value: bool) -> void:
	state.auto_pause = value

func set_tutorial(step_id: String) -> void:
	state.tutorial = step_id

func set_active_model(model_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else ModelSystem.set_active(self, model_id))

func set_api_price(price: float) -> String:
	return _done(_blocked() if _blocked() != "" else MarketSystem.set_price(self, price))


# Fase 2: estratégia. `override` = fazer mesmo contra o veto de investidores
# (sobe a pressão do board).

func choose_philosophy(philosophy_id: String, override: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else IdentitySystem.choose(self, philosophy_id, override))

func publish_paper(tech_id: String, override: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else OpennessSystem.publish_paper(self, tech_id, override))

func release_weights(model_id: String, override: bool = false) -> String:
	return _done(_blocked() if _blocked() != "" else OpennessSystem.release_weights(self, model_id, override))

func set_rival_analysts(rival_id: String, on: bool) -> String:
	return _done(_blocked() if _blocked() != "" else IntelSystem.set_analysts(self, rival_id, on))

func propose_partnership(rival_id: String) -> String:
	return _done(_blocked() if _blocked() != "" else IntelSystem.propose_partnership(self, rival_id))

func buy_data(source_id: String, btokens: float) -> String:
	return _done(_blocked() if _blocked() != "" else DataSystem.buy(self, source_id, btokens))

func open_funding_round() -> String:
	return _done(_blocked() if _blocked() != "" else InvestorSystem.open_round(self))

func accept_round_offer(index: int) -> String:
	return _done(_blocked() if _blocked() != "" else InvestorSystem.accept_offer(self, index))

func decline_round_offers() -> String:
	return _done(_blocked() if _blocked() != "" else InvestorSystem.decline_offers(self))

func go_public() -> String:
	return _done(_blocked() if _blocked() != "" else InvestorSystem.go_public(self))


# --- Save --------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"clock": clock.to_dict(),
		"state": state.to_dict(),
		"rng": rng.to_dict(),
		"overrides": overrides.duplicate(true),
	}


static func from_dict(d: Dictionary, p_data: DataRegistry) -> Simulation:
	var sim := Simulation.new()
	sim.data = p_data
	sim.overrides = d.get("overrides", {})
	sim.cfg = build_config(p_data, sim.overrides)
	var clock := SimClock.from_dict(d.get("clock", {}), sim.cfg.get("clock_speeds", []))
	if clock == null:
		return null
	sim.clock = clock
	sim.clock.configure(sim.cfg.get("clock", {}))
	sim.state = WorldState.from_dict(d.get("state", {}))
	sim.rng = SeededRng.from_dict(d.get("rng", {}))
	if sim.state.rivals.is_empty():
		RivalSystem.init_rivals(sim)
	RivalSystem.ensure_all(sim)
	ResearchSystem.ensure_state(sim, not d.get("state", {}).has("area_xp"))
	WorldSystem.ensure_state(sim)
	if sim.state.reputation.is_empty():
		ReputationSystem.init(sim)
	InfraSystem.ensure_state(sim)
	SupplierSystem.ensure_state(sim)
	ProductSystem.ensure_state(sim)
	TalentSystem.ensure_state(sim)
	CampusSystem.ensure_state(sim)
	AutomationSystem.ensure_state(sim)
	TeamSystem.ensure_state(sim)
	LogoSystem.ensure_state(sim)
	StorySystem.ensure_state(sim)
	BetSystem.ensure_state(sim)
	CustomerSystem.ensure_state(sim)
	if not d.get("state", {}).has("achievements"):
		AchievementSystem.init_silent(sim)
	if not d.get("state", {}).has("thresholds_active"):
		ThresholdSystem.init_silent(sim)
	sim._connect_clock()
	return sim
