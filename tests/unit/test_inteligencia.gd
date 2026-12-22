extends TestCase
## Inteligência e relações com rivais: fontes de inteligência, níveis, aviso de
## lançamento, relação, parceria e histórico.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 3)
	sim.open_jobs()


func _rival() -> String:
	return RivalSystem.active_rivals(sim)[0].id


func _st(id: String) -> Dictionary:
	return sim.state.rivals[id]


func _settle(id: String, months: int = 30) -> void:
	for i in months:
		IntelSystem.tick_month(sim)


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))


func test_comeca_sem_inteligencia_e_sobe_ate_a_base() -> void:
	var id := _rival()
	assert_eq(IntelSystem.intel(sim, id), 0.0)
	_settle(id)
	assert_almost_eq(IntelSystem.intel(sim, id), IntelSystem.target(sim, id), 0.5)
	assert_false(IntelSystem.knows(sim, id, "cash"), "só a base não revela o caixa")


func test_analistas_revelam_o_caixa_e_custam_na_dre() -> void:
	var id := _rival()
	assert_eq(sim.set_rival_analysts(id, true), "")
	_settle(id)
	assert_true(IntelSystem.knows(sim, id, "cash"))
	var v := IntelSystem.view(sim, id)
	assert_true(v.has("cash_low") and int(v.cash_low) <= int(_st(id).cash) and int(_st(id).cash) <= int(v.cash_high))
	assert_eq(IntelSystem.monthly_cost(sim), int(sim.cfg.strategy.intel.analysts_cost))
	sim.advance_months(1)
	assert_eq(int(sim.state.statements.back().intel), int(sim.cfg.strategy.intel.analysts_cost))


func test_sem_inteligencia_a_view_esconde_tudo() -> void:
	var v := IntelSystem.view(sim, _rival())
	for k in ["cash_low", "branches", "techs", "next_release"]:
		assert_false(v.has(k), k)


func test_ex_funcionario_soma_inteligencia_e_irrita_o_rival() -> void:
	var id := _rival()
	var c: Dictionary = sim.state.candidates[0]
	c["from_lab"] = id
	var before := IntelSystem.target(sim, id)
	assert_eq(sim.hire(c.id, "research"), "")
	assert_almost_eq(IntelSystem.target(sim, id), before + float(sim.cfg.strategy.intel.per_ex_employee), 0.001)
	assert_almost_eq(IntelSystem.relation(sim, id), float(sim.cfg.strategy.relations.hire_ex), 0.001)
	assert_false(IntelSystem.history(sim, id).is_empty(), "o rival registra a perda")


func test_candidatos_de_rivais_aparecem_com_salario_maior() -> void:
	sim.advance_months(12)
	var found := 0
	for i in 20:
		PeopleSystem.refresh_candidates(sim)
		for c in sim.state.candidates:
			if c.get("from_lab", "") != "":
				found += 1
				assert_true(RivalSystem.is_active(sim, c.from_lab))
	assert_true(found > 0, "algum candidato veio de rival")


func test_aviso_antes_do_lancamento() -> void:
	var id := _rival()
	_st(id).intel = 100.0
	sim.cfg.strategy.intel.adjust_rate = 0.0
	var due := sim.clock.date.copy()
	for i in 2:
		due = RivalSystem._add_month(due)
	_st(id).next_release = due.to_iso()
	var n := sim.state.notifications.size()
	IntelSystem.tick_month(sim)
	var texts := sim.state.notifications.slice(n).map(func(x): return x.message)
	assert_true(texts.any(func(t): return t.contains("Fontes dizem")), str(texts))
	n = sim.state.notifications.size()
	IntelSystem.tick_month(sim)
	assert_false(sim.state.notifications.slice(n).any(func(x): return x.message.contains("Fontes dizem")), "avisa uma vez só")


func test_relacao_volta_para_zero() -> void:
	var id := _rival()
	IntelSystem.change_relation(sim, id, -50.0)
	assert_eq(IntelSystem.relation_label(sim, id), "hostil")
	_settle(id, 40)
	assert_true(absf(IntelSystem.relation(sim, id)) < 10.0)


func test_rival_hostil_reage_mais_ao_preco() -> void:
	var id := _rival()
	IntelSystem.change_relation(sim, id, -60.0)
	assert_true(IntelSystem.price_reaction_mult(sim, id) > 1.0)
	IntelSystem.change_relation(sim, id, 120.0)
	assert_true(IntelSystem.price_reaction_mult(sim, id) < 1.0)


func test_parceria_acelera_pesquisa_e_compartilha_tecnicas() -> void:
	var id := _rival()
	sim.state.researched.append("attention")
	var base := IntelSystem.research_mult(sim)
	assert_eq(sim.propose_partnership(id), "")
	assert_true(IntelSystem.is_partner(sim, id))
	assert_true(IntelSystem.research_mult(sim) > base)
	assert_true("attention" in IntelSystem.shared_techs(sim, id))
	var rival := sim.data.get_item("rival", id)
	assert_true("attention" in RivalSystem.techs_for(sim, rival, _st(id), sim.clock.date))
	assert_eq(int(sim.state.month_acc.intel), int(sim.cfg.strategy.relations.partnership_cost))
	var other: String = RivalSystem.active_rivals(sim)[1].id
	assert_ne(sim.propose_partnership(other), "", "uma parceria por vez")


func test_parceria_termina_no_prazo() -> void:
	var id := _rival()
	sim.propose_partnership(id)
	for i in int(sim.cfg.strategy.relations.partnership_months) + 1:
		sim.clock.date = RivalSystem._add_month(sim.clock.date)
		IntelSystem.tick_month(sim)
	assert_false(IntelSystem.is_partner(sim, id))


func test_parceria_exige_relacao() -> void:
	var id := _rival()
	IntelSystem.change_relation(sim, id, -20.0)
	assert_ne(sim.propose_partnership(id), "")


func test_lancamento_que_passa_o_rival_piora_a_relacao() -> void:
	var beaten := []
	for r in RivalSystem.active_rivals(sim):
		beaten.append(r.id)
	var m := {"id": "mx", "capability": 999.0}
	IntelSystem.on_player_launch(sim, m, beaten)
	assert_true(IntelSystem.relation(sim, beaten[0]) < 0.0)


func test_historico_registra_lancamentos_dos_rivais() -> void:
	sim.advance_months(24)
	var any := false
	for r in sim.data.get_all("rival"):
		if not IntelSystem.history(sim, r.id).is_empty():
			any = true
	assert_true(any)


func test_save_preserva_inteligencia() -> void:
	var id := _rival()
	sim.set_rival_analysts(id, true)
	sim.propose_partnership(id)
	sim.advance_months(3)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	assert_eq(JSON.stringify(loaded.state.rivals), JSON.stringify(sim.state.rivals))
	sim.advance_months(3)
	loaded.advance_months(3)
	assert_eq(JSON.stringify(loaded.state.rivals), JSON.stringify(sim.state.rivals), "segue igual")


func test_save_antigo_sem_campos_de_inteligencia() -> void:
	var d := sim.to_dict()
	for id in d.state.rivals:
		for k in ["intel", "relation", "history", "analysts", "partner_until", "warned_release"]:
			d.state.rivals[id].erase(k)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(d)), data)
	assert_eq(IntelSystem.intel(loaded, _rival()), 0.0)
	loaded.advance_months(2)
	assert_false(loaded.state.is_game_over())
