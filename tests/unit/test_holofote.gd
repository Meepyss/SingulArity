extends TestCase
## Mercado que amadurece e holofote: curva de maturidade, marcos, ganhos com
## retorno decrescente, decaimento, bolsas, rodadas por tração e save.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 5)


func _model(capability: float) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste %d" % sim.state.models.size(), "size_name": "1B",
		"capability": capability, "safety": 60.0, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(),
		"launched": false, "launch_date": ""}
	sim.state.models.append(m)
	return m


func test_marcos_carregam_sem_erro() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("milestone") >= 4)


func test_validacao_pega_data_errada_de_marco() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"milestone","items":[{"id":"m","name":"M","description":"","earliest":"2019","capability":1,"maturity_boost":1,"spotlight":1}]}""")
	reg.validate_references()
	assert_true("\n".join(reg.errors).contains("AAAA-MM"), "\n".join(reg.errors))


func test_maturidade_sobe_com_o_tempo_e_com_marcos() -> void:
	var m2017 := SpotlightSystem.maturity_at(sim, SimDate.new(2017, 1, 1))
	var m2024 := SpotlightSystem.maturity_at(sim, SimDate.new(2024, 1, 1))
	assert_true(m2017 < 5.0, "2017 é curiosidade acadêmica: %f" % m2017)
	assert_true(m2024 > m2017 * 5.0)
	sim.state.maturity_bonus = 10.0
	assert_almost_eq(SpotlightSystem.maturity_at(sim, SimDate.new(2017, 1, 1)), m2017 + 10.0, 0.001)
	sim.state.maturity_bonus = 500.0
	assert_eq(SpotlightSystem.maturity_at(sim, SimDate.new(2017, 1, 1)), 100.0, "limite de 100")


func test_mercado_imaturo_e_menor() -> void:
	var early := SpotlightSystem.market_mult(sim, SimDate.new(2017, 1, 1))
	var late := SpotlightSystem.market_mult(sim, SimDate.new(2030, 1, 1))
	assert_true(early < 0.15, str(early))
	assert_true(late > 1.0, str(late))


func test_ganho_tem_retorno_decrescente() -> void:
	var first := SpotlightSystem.gain(sim, "player", 10.0, "a")
	sim.state.spotlight["player"] = 80.0
	var later := SpotlightSystem.gain(sim, "player", 10.0, "b")
	assert_eq(first, 10.0)
	assert_true(later < first * 0.6, "com 80 de holofote, +10 rende menos: %f" % later)
	assert_eq(sim.state.spotlight_log.back().source, "b")


func test_holofote_decai_no_fechamento() -> void:
	sim.state.spotlight["player"] = 50.0
	SpotlightSystem.tick_month(sim, SimDate.new(2017, 1, 1))
	assert_almost_eq(SpotlightSystem.value(sim), 50.0 * (1.0 - float(SpotlightSystem.cfg(sim).decay)), 0.01)


func test_paper_e_lancamento_dao_holofote() -> void:
	sim.state.researched.append("attention")
	sim.publish_paper("attention")
	var after_paper := SpotlightSystem.value(sim)
	assert_true(after_paper > 0.0)
	sim.launch_model(_model(500.0).id)
	var gained := SpotlightSystem.value(sim) - after_paper
	assert_true(gained > float(SpotlightSystem.gains(sim).launch), "recorde vale mais que lançamento comum: %f" % gained)


func test_marco_vai_para_quem_chega_primeiro_a_partir_da_data() -> void:
	sim.launch_model(_model(200.0).id)
	assert_true(sim.state.milestones.is_empty(), "em jan/2017 nenhum marco está liberado")
	sim.advance_months(13)
	var before := SpotlightSystem.maturity(sim)
	sim.launch_model(_model(200.0).id)
	assert_true(sim.state.milestones.has("texto_coerente"))
	assert_eq(sim.state.milestones.texto_coerente.lab_id, "player")
	assert_false(sim.state.milestones.has("conversa_util"), "esse só a partir de 2019-06")
	assert_true(SpotlightSystem.maturity(sim) > before)
	var bonus := sim.state.maturity_bonus
	sim.launch_model(_model(210.0).id)
	assert_eq(sim.state.maturity_bonus, bonus, "marco batido não conta de novo")


func test_rival_tambem_bate_marco_e_ganha_holofote() -> void:
	var date := SimDate.new(2018, 3, 1)
	sim.clock.date = date
	var helix := data.get_item("rival", "helix")
	var st: Dictionary = sim.state.rivals.helix
	sim.state.leaderboard.clear()
	RivalSystem.release(sim, helix, st, date)
	assert_true(SpotlightSystem.value(sim, "helix") > 0.0)
	var cap := float(RivalSystem.latest_entry(sim, "helix").capability)
	assert_eq(sim.state.milestones.has("texto_coerente"), cap >= 45.0)


func test_bolsas_dividem_o_bolo_pela_atencao() -> void:
	var date := SimDate.new(2017, 6, 1)
	sim.state.spotlight = {"player": 30.0, "helix": 10.0}
	var cash_helix := int(sim.state.rivals.helix.cash)
	SpotlightSystem.tick_month(sim, date)
	var expected := SpotlightSystem.grant_pool(sim, date) * 30.0 / (30.0 + 10.0 + float(SpotlightSystem.cfg(sim).background))
	assert_almost_eq(float(sim.state.month_acc.grants), expected, 1.0)
	assert_true(int(sim.state.rivals.helix.cash) > cash_helix, "rival também recebe a parte dele")
	assert_true(SpotlightSystem.grant_pool(sim, SimDate.new(2030, 1, 1)) < SpotlightSystem.grant_pool(sim, date) * 0.1, "bolo encolhe com a maturidade")


func test_bolsas_entram_na_dre() -> void:
	sim.state.spotlight["player"] = 40.0
	sim.advance_months(1)
	var row: Dictionary = sim.state.statements.back()
	assert_true(int(row.grants) > 0)
	assert_eq(int(row.net_income), int(row.revenue) + int(row.grants) - int(row.total_costs))


func test_rodada_abre_por_holofote_sem_receita() -> void:
	sim.advance_months(10)
	var st := InvestorSystem.round_status(sim)
	assert_true(st.errors.any(func(e): return e.contains("tração")), str(st.errors))
	sim.state.spotlight["player"] = float(st.round.min_spotlight)
	st = InvestorSystem.round_status(sim)
	assert_false(st.errors.any(func(e): return e.contains("tração")), str(st.errors))


func test_holofote_soma_no_valuation_e_no_talento() -> void:
	var v := InvestorSystem.valuation(sim)
	var t := PeopleSystem.talent_mult(sim)
	sim.state.spotlight["player"] = 60.0
	assert_true(InvestorSystem.valuation(sim) >= v)
	assert_true(PeopleSystem.talent_mult(sim) > t)


func test_board_cobra_menos_com_mercado_imaturo() -> void:
	var early := SpotlightSystem.board_mult(sim)
	sim.state.maturity_bonus = 100.0
	assert_true(early < 0.6)
	assert_eq(SpotlightSystem.board_mult(sim), 1.0)


func test_save_preserva_holofote_e_marcos() -> void:
	sim.advance_months(13)
	sim.launch_model(_model(200.0).id)
	sim.advance_months(1)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["spotlight", "milestones", "maturity_bonus", "spotlight_log"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)
	sim.advance_months(6)
	loaded.advance_months(6)
	assert_eq(JSON.stringify(JSON.parse_string(JSON.stringify(loaded.state.spotlight))),
		JSON.stringify(JSON.parse_string(JSON.stringify(sim.state.spotlight))), "segue igual depois de carregar")


func test_save_da_versao_2_migra() -> void:
	var save := SaveSystem.serialize(sim)
	save.save_version = 2
	for key in ["spotlight", "spotlight_log", "milestones", "maturity_bonus"]:
		save.sim.state.erase(key)
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(loaded.state.spotlight, {})
	loaded.advance_months(2)
	assert_false(loaded.state.is_game_over())


func test_liberar_pesos_depois_tambem_da_holofote() -> void:
	var m := _model(30.0)
	sim.launch_model(m.id)
	var before := SpotlightSystem.value(sim)
	assert_eq(sim.release_weights(m.id), "")
	assert_true(SpotlightSystem.value(sim) > before)
	var after := SpotlightSystem.value(sim)
	var m2 := _model(31.0)
	sim.launch_model(m2.id, true)
	var opened := sim.state.spotlight_log.filter(func(e): return e.source.begins_with("Pesos abertos"))
	assert_eq(opened.size(), 2, "uma vez por modelo, sem duplicar no lançamento aberto")


func test_autonomia_conta_as_bolsas() -> void:
	sim.state.statements.append({"month": "x", "revenue": 0, "grants": 10000000, "total_costs": 0, "net_income": 10000000})
	assert_eq(FinanceSystem.runway_months(sim), -1.0, "bolsas cobrem o gasto: sem queima")


func test_maturidade_vai_para_a_telemetria() -> void:
	sim.advance_months(1)
	assert_true(sim.state.history.back().has("maturity"))
	assert_almost_eq(float(sim.state.history.back().maturity), SpotlightSystem.maturity_at(sim, SimDate.new(2017, 1, 1)), 0.2)
