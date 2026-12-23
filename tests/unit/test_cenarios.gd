extends TestCase
## Cenários (começos com objetivo), finais escolhidos e a linha do tempo.

var data: DataRegistry


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()


func _criar(id: String, seed_value: int = 5, dificuldade: String = "") -> Simulation:
	var r := WorldSetup.default_draft(data)
	r.scenario = id
	if dificuldade != "":
		r.difficulty = dificuldade
	return Simulation.create_new(data, seed_value, WorldSetup.overrides(data, r))


## Meses fechados de mentira, terminando no mês passado.
func _meses(sim: Simulation, n: int, valores: Dictionary) -> void:
	for i in n:
		var m := sim.clock.start_date.month - 1 + i
		sim.state.history.append({"month": "%04d-%02d" % [sim.clock.start_date.year + m / 12, m % 12 + 1]}.merged(valores))


func test_dados_validos() -> void:
	assert_eq(data.errors, [] as Array[String])
	var sim := _criar("livre")
	var row := sim.build_metrics_row(sim.clock.date)
	for tipo in ["scenario", "ending"]:
		for def in data.get_all(tipo):
			for c in def.conditions:
				assert_true(row.has(c.metric), "%s: %s" % [def.id, c.metric])
			assert_true(FileAccess.file_exists("res://assets/conquistas/%s.svg" % def.icon), def.id)
	for def in data.get_all("ending"):
		for lado in ["win", "lose"]:
			if def.has(lado):
				assert_ne(TelaFinal.conquista_do_final(data, def[lado].reason), "secreta", "%s sem emblema" % def.id)


func test_todo_cenario_com_objetivo_vira_conquista() -> void:
	for def in data.get_all("scenario"):
		assert_eq(data.get_item("achievement", "cenario_" + def.id).is_empty(), def.conditions.is_empty(), def.id)


func test_caminhos_multiplicados_existem() -> void:
	var base := Simulation.build_config(data, {})
	for def in data.get_all("scenario"):
		for path in def.get("multiply", {}):
			assert_true(WorldSetup.read(base, path) > 0.0, path)


func test_livre_comeca_como_antes() -> void:
	var sim := _criar("livre")
	assert_true(ScenarioSystem.is_free(sim))
	assert_eq(sim.clock.date.to_iso(), "2017-01-01")
	assert_eq(sim.state.history, [])
	assert_false(ScenarioSystem.awaits_founder(sim))


func test_multiplica_o_que_a_dificuldade_deixou() -> void:
	var normal := _criar("inverno", 5)
	for d in WorldSetup.cfg(data).difficulties:
		var sim := _criar("inverno", 5, d.id)
		var sem := Simulation.build_config(data, d.overrides)
		assert_almost_eq(float(sim.cfg.market.growth_per_year), float(sem.market.growth_per_year) * 0.85, 0.0001, d.id)
	assert_almost_eq(float(FinanceSystem.seed_offer(normal, "fundo_vc").amount), float(data.get_item("funding_offer", "fundo_vc").amount) * 0.6, 1.0)


func test_rodada_aceita_paga_o_valor_do_cenario() -> void:
	var sim := _criar("universidade")
	var antes := sim.state.cash
	var valor := int(FinanceSystem.seed_offer(sim, "fundo_vc").amount)
	assert_eq(sim.accept_funding("fundo_vc"), "")
	assert_eq(sim.state.cash - antes, valor)


func test_universidade_comeca_com_ciencia_aberta() -> void:
	var sim := _criar("universidade")
	assert_eq(sim.state.philosophy, "codigo_aberto")
	assert_almost_eq(ReputationSystem.value(sim, "scientific"), 55.0, 0.01)
	assert_true("attention" in sim.state.researched and "subword_tokens" in sim.state.researched)


func test_sem_chips_encarece_para_todos() -> void:
	var livre := _criar("livre")
	var chips := _criar("chips")
	assert_almost_eq(RivalSystem.pflop_day_cost(chips, chips.clock.date), RivalSystem.pflop_day_cost(livre, livre.clock.date) * 2.5, 0.01)
	var gpu: Dictionary = ComputeSystem.available_offers(livre)[0]
	for sim in [livre, chips]:
		sim.accept_funding("fundo_vc")
		assert_eq(sim.rent_compute(gpu.id, 1), "")
	assert_almost_eq(ComputeSystem.monthly_cost(chips) / float(ComputeSystem.monthly_cost(livre)), 2.5, 0.01)
	assert_almost_eq(InfraSystem.unit_price(chips, gpu) / float(InfraSystem.unit_price(livre, gpu)), 2.5, 0.01)


func test_virada_entrega_um_lab_em_crise() -> void:
	var sim := _criar("virada")
	var s := sim.state
	assert_eq(sim.clock.date.to_iso(), "2021-01-01")
	assert_true(s.is_funded() and not s.is_game_over())
	assert_true(s.employees.size() > 3 and not s.models.is_empty(), "o lab já tem equipe e modelos")
	assert_eq(s.cash, 15000000)
	assert_eq(s.enterprise_contracts, [])
	assert_true(s.model_offline_until > "2021-04", "API fora do ar: %s" % s.model_offline_until)
	assert_true(ScenarioSystem.awaits_founder(sim), "o fundador ainda vai ser criado")
	assert_eq(s.achievements, {}, "o que o lab já tinha feito não é conquista do jogador")
	assert_false(s.scenario.inherited.is_empty())
	assert_eq(GoalSystem.played(sim), [], "meses do fundador anterior não contam")
	sim.advance_months(1)
	assert_false("primeiro_modelo" in s.achievements)
	assert_eq(GoalSystem.played(sim).size(), 1)


func test_tardia_entra_no_mundo_de_2022() -> void:
	var sim := _criar("tardia")
	var s := sim.state
	assert_eq(sim.clock.date.to_iso(), "2022-01-01")
	assert_false(s.is_funded())
	assert_eq([s.models, s.history, s.statements, s.employees], [[], [], [], []])
	assert_true(s.leaderboard.size() > 5, "os rivais lançaram nesses anos")
	for t in data.get_all("tech"):
		if t.id in s.researched:
			assert_true(int(t.unlock_year) <= 2020, t.id)
	for b in data.get_all("research_branch"):
		assert_false(b.techs.any(func(t): return t in s.researched), "ramo é escolha do jogador")
	assert_eq(sim.accept_funding("fundo_vc"), "")
	sim.advance_months(1)
	assert_eq(s.history.size(), 1)


func test_mesma_seed_mesma_historia() -> void:
	assert_eq(_criar("tardia", 9).state.to_dict(), _criar("tardia", 9).state.to_dict())


func test_save_guarda_o_cenario() -> void:
	var sim := _criar("universidade")
	var path := "user://test_tmp/cenario.json"
	assert_eq(SaveSystem.save_to_file(sim, path), OK)
	var r := SaveSystem.load_from_file(path, data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.scenario, sim.state.scenario)
	assert_almost_eq(float(r.sim.cfg.funding.seed_mult), 0.5, 0.0001)


func test_save_antigo_vira_partida_livre() -> void:
	var d: Dictionary = SaveSystem.serialize(_criar("livre"))
	d.save_version = 32
	d.sim.state.erase("scenario")
	var r := SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(r.ok, r.error)
	assert_true(ScenarioSystem.is_free(r.sim))
	assert_eq(ScenarioSystem.start_date(r.sim), "2017-01-01")


func test_objetivo_cumprido_vale_conquista_e_nao_encerra() -> void:
	var sim := _criar("universidade")
	var fim := []
	sim.scenario_ended.connect(func(r): fim.append(r))
	_meses(sim, 11, {"ecosystem": 45.0})
	ScenarioSystem.tick_month(sim)
	assert_eq(fim, [], "faltava um mês")
	sim.state.history.clear()
	_meses(sim, 12, {"ecosystem": 45.0})
	ScenarioSystem.tick_month(sim)
	assert_eq(fim, [ScenarioSystem.DONE])
	AchievementSystem.check(sim, true)
	assert_true(AchievementSystem.has(sim, "cenario_universidade"))
	assert_false(sim.state.is_game_over())
	ScenarioSystem.tick_month(sim)
	assert_eq(fim.size(), 1, "só avisa uma vez")


func test_telemetria_marca_o_mes_em_que_cumpriu() -> void:
	var sim := _criar("universidade")
	# Meta que qualquer mês cumpre: o assunto aqui é a linha, não o objetivo.
	var facil: Dictionary = ScenarioSystem.def_of(sim)
	facil.conditions = [{"metric": "founder_equity", "min": 0.1, "label": "x"}]
	var linhas := []
	sim.month_closed.connect(func(row): linhas.append(row.scenario_done))
	sim.advance_months(1)
	assert_eq(linhas, [true])


func test_um_mes_ruim_zera_a_conta() -> void:
	var sim := _criar("universidade")
	_meses(sim, 12, {"ecosystem": 45.0})
	sim.state.history[8].ecosystem = 10.0
	var st: Dictionary = GoalSystem.all(sim, ScenarioSystem.def_of(sim).conditions)[0]
	assert_eq([st.streak, st.done], [3, false])


func test_prazo_perdido_depois_do_ultimo_mes() -> void:
	var sim := _criar("chips")
	sim.clock.date = SimDate.new(2023, 12, 1)
	assert_eq(ScenarioSystem.months_left(sim), 1)
	ScenarioSystem.tick_month(sim)
	assert_eq(ScenarioSystem.result(sim), "")
	sim.clock.date = SimDate.new(2024, 1, 1)
	ScenarioSystem.tick_month(sim)
	assert_eq(ScenarioSystem.result(sim), ScenarioSystem.LOST)
	assert_false(sim.state.is_game_over())


func test_dominio_pede_dois_anos_seguidos() -> void:
	var sim := _criar("livre")
	_meses(sim, 23, {"market_share": 0.8})
	assert_ne(sim.claim_ending("dominio"), "")
	assert_false(sim.state.is_game_over())


func test_dominio_com_confianca_e_certo() -> void:
	var sim := _criar("livre")
	_meses(sim, 24, {"market_share": 0.8})
	sim.state.reputation.public = 60.0
	sim.state.reputation.government = 40.0
	assert_almost_eq(EndingSystem.chance(sim, "dominio"), 1.0, 0.001)
	assert_eq(sim.claim_ending("dominio"), "")
	assert_eq([sim.state.game_over.reason, sim.state.game_over.won], ["dominio", true])
	assert_true(AchievementSystem.has(sim, "fim_dominio"))
	assert_ne(sim.claim_ending("dominio"), "", "a partida já acabou")


func test_dominio_sem_confianca_divide_o_lab() -> void:
	var sim := _criar("livre")
	_meses(sim, 24, {"market_share": 0.8})
	sim.state.reputation.public = 0.0
	sim.state.reputation.government = 0.0
	assert_eq(sim.claim_ending("dominio"), "")
	assert_eq([sim.state.game_over.reason, sim.state.game_over.won], ["antitruste", false])


func test_aberto_nao_tem_sorteio() -> void:
	var sim := _criar("livre")
	_meses(sim, 24, {"ecosystem": 90.0})
	sim.state.reputation.scientific = 70.0
	assert_eq(EndingSystem.block_reason(sim, "aberto"), "Falta cumprir 1 condição.")
	for i in 5:
		sim.state.models.append({"id": "m%d" % i, "name": "M%d" % i, "capability": 10.0 + i, "open_weights": true, "open_date": "2020-01-01", "launched": true, "status": "retired"})
	sim._update_summary()
	assert_eq(EndingSystem.block_reason(sim, "aberto"), "")
	assert_almost_eq(EndingSystem.chance(sim, "aberto"), 1.0, 0.001)
	assert_eq(sim.claim_ending("aberto"), "")
	assert_eq(sim.state.game_over.reason, "aberto")


func test_agi_nao_se_declara_pela_lista() -> void:
	assert_ne(_criar("livre").claim_ending("agi"), "")


func test_linha_do_tempo_em_ordem_e_dentro_do_limite() -> void:
	var sim := _criar("livre", 3)
	var bot := AutoPlayer.new("agressivo")
	bot.act(sim)
	for i in 40:
		sim.advance_months(1)
		bot.act(sim)
	EndingSystem.finish(sim, "bankruptcy", "Fim de teste", false, "")
	var todos := TimelineSystem.moments(sim, 999)
	var poucos := TimelineSystem.moments(sim, 8)
	assert_true(todos.size() > 8, "%d momentos" % todos.size())
	assert_eq(poucos.size(), 8)
	assert_eq([poucos[0].kind, poucos[-1].kind], ["comeco", "fim"])
	for i in range(1, todos.size()):
		assert_true(str(todos[i - 1].date) <= str(todos[i].date), "fora de ordem: %s" % todos[i].text)
	assert_true(todos.any(func(m): return str(m.text).begins_with("Primeiro modelo")))


func test_linha_do_tempo_ignora_o_dono_anterior() -> void:
	var sim := _criar("virada")
	var m := TimelineSystem.moments(sim, 99)
	assert_eq(m.size(), 1)
	assert_true(str(m[0].text).begins_with("Você assume"), m[0].text)
