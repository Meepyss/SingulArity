extends TestCase
## Calendário do mundo e eras: metas por era, eventos com decisão, hype e
## inverno.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func _months(n: int) -> void:
	sim.advance_months(n)


func _model(capability: float, safety: float) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "M", "size_name": "1B", "capability": capability,
		"safety": safety, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(), "launched": true,
		"launch_date": sim.clock.date.to_iso(), "stage": "pronto"}
	sim.state.models.append(m)
	sim.state.active_model_id = m.id
	return m


func test_dados_do_mundo_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_eq(data.count("era"), 4)
	assert_true(data.count("world_event") >= 4)
	assert_true(data.count("hype_cycle") >= 4)


func test_evento_com_escolha_padrao_invalida_e_erro() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"world_event","items":[{"id":"e","name":"E","month":5,"from_year":2017,"description":"d",
		"default_choice":"zzz","choices":[{"id":"a","name":"A","cost":0,"effects":{"caixa":1}}]}]}""", "e.json")
	assert_eq(reg.errors.size(), 2, "\n".join(reg.errors))


func test_partida_comeca_na_primeira_era() -> void:
	assert_eq(sim.state.era_id, "transformers")


func test_meta_cumprida_paga_recompensa() -> void:
	_model(30.0, 40.0)
	var spot := SpotlightSystem.value(sim)
	_months(1)
	assert_true(sim.state.era_goals.has("primeiro_modelo"))
	assert_true(SpotlightSystem.value(sim) > spot * 0.5)
	assert_eq(int(sim.state.month_acc.awards), 250000)
	_months(1)
	assert_eq(int(sim.state.statements.back().awards), 250000)


func test_troca_de_era_gera_relatorio_e_zera_metas() -> void:
	sim.state.era_goals["dois_papers"] = "2017-05-01"
	sim.clock.date = SimDate.new(2019, 12, 1)
	_months(1)
	assert_eq(sim.state.era_id, "escala")
	assert_eq(sim.state.era_history.size(), 1)
	assert_eq(int(sim.state.era_history[0].done), 1)
	assert_true(sim.state.era_goals.is_empty())


func test_conferencia_abre_decisao_em_dezembro_e_pausa() -> void:
	sim.clock.date = SimDate.new(2017, 11, 1)
	sim.clock.set_paused(false)
	_months(1)
	assert_eq(sim.state.pending_events.size(), 1)
	assert_eq(sim.state.pending_events[0].event_id, "conferencia_pesquisa")
	assert_true(sim.clock.paused)


func test_escolha_com_requisito_bloqueia() -> void:
	sim.clock.date = SimDate.new(2017, 11, 1)
	_months(1)
	var key: String = sim.state.pending_events[0].key
	assert_ne(sim.resolve_world_event(key, "submeter_paper"), "", "precisa de técnica pesquisada")
	sim.state.researched.append("attention")
	sim.state.cash = 1000000
	assert_eq(sim.resolve_world_event(key, "submeter_paper"), "")
	assert_true(sim.state.pending_events.is_empty())
	assert_eq(int(sim.state.month_acc.events), 30000)
	assert_eq(sim.state.event_log.back().choice_id, "submeter_paper")
	assert_eq(sim.state.metrics().world_events_joined, 1)


func test_participacao_conta_mesmo_com_historico_cortado() -> void:
	sim.state.researched.append("attention")
	sim.state.cash = 100000000
	for year in range(2017, 2062):
		sim.clock.date = SimDate.new(year, 11, 1)
		_months(1)
		for p in sim.state.pending_events.duplicate():
			sim.resolve_world_event(p.key, data.get_item("world_event", p.event_id).choices[1].id)
	assert_eq(sim.state.event_log.size(), WorldSystem.LOG_SIZE)
	assert_true(sim.state.metrics().world_events_joined > WorldSystem.LOG_SIZE)


func test_sem_decisao_fica_a_escolha_padrao() -> void:
	sim.clock.date = SimDate.new(2017, 11, 1)
	_months(2)
	assert_true(sim.state.pending_events.is_empty())
	assert_eq(sim.state.event_log.back().choice_id, "nao_ir")
	assert_true(sim.state.event_log.back().default)


func test_chance_da_demo_cresce_com_a_seguranca() -> void:
	var demo := WorldSystem.choice_of(sim, "feira_produto", "demo_publica")
	_model(60.0, 20.0)
	var low := WorldSystem.choice_chance(sim, demo)
	_model(60.0, 70.0)
	assert_true(WorldSystem.choice_chance(sim, demo) > low)


func test_cupula_e_a_cada_dois_anos() -> void:
	var ev := data.get_item("world_event", "cupula_seguranca")
	assert_true(WorldSystem.occurs_in(ev, 2023, 3))
	assert_false(WorldSystem.occurs_in(ev, 2024, 3))
	assert_true(WorldSystem.occurs_in(ev, 2025, 3))
	assert_false(WorldSystem.occurs_in(ev, 2021, 3))


func test_hype_e_inverno_mexem_em_demanda_e_valuation() -> void:
	assert_eq(WorldSystem.demand_mult(sim, SimDate.new(2018, 1, 1)), 1.0)
	assert_true(WorldSystem.demand_mult(sim, SimDate.new(2019, 6, 1)) > 1.0)
	assert_true(WorldSystem.demand_mult(sim, SimDate.new(2021, 1, 1)) < 1.0)
	sim.state.spotlight["player"] = 50.0
	sim.clock.date = SimDate.new(2018, 1, 1)
	var normal := InvestorSystem.valuation(sim)
	sim.clock.date = SimDate.new(2019, 6, 1)
	assert_true(InvestorSystem.valuation(sim) > normal)


func test_pressao_do_board_so_com_board() -> void:
	WorldSystem.apply_effects(sim, {"board_pressure": 10.0}, "teste")
	assert_eq(sim.state.board_pressure, 0.0)


func test_calendario_mostra_proximos_eventos() -> void:
	sim.clock.date = SimDate.new(2019, 1, 15)
	var texts := WorldSystem.upcoming(sim, 12).map(func(x): return x.text)
	assert_true("Feira de tecnologia" in texts)
	assert_true("Conferência anual de pesquisa" in texts)
	assert_true("Começa a Era da Escala" in texts)


func test_save_preserva_e_migra_da_versao_5() -> void:
	sim.clock.date = SimDate.new(2017, 11, 1)
	_months(1)
	var save := SaveSystem.serialize(sim)
	var res := SaveSystem.migrate(save)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(loaded.state.pending_events.size(), 1)
	var old := SaveSystem.serialize(sim)
	old.save_version = 5
	for k in ["era_id", "era_goals", "era_history", "pending_events", "event_log"]:
		old.sim.state.erase(k)
	var res2 := SaveSystem.migrate(old)
	assert_true(res2.ok, res2.error)
	var loaded2 := Simulation.from_dict(res2.data.sim, data)
	assert_eq(loaded2.state.era_id, "transformers")
	assert_true(loaded2.state.pending_events.is_empty())
