extends TestCase
## Reputação com memória: retorno decrescente, cicatrizes, causas, limiares e
## imprensa.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 5)


func _put(axis: String, v: float) -> void:
	sim.state.reputation[axis] = v


func test_dados_de_reputacao_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("reputation_threshold") >= 4)
	assert_true(data.count("headline") >= 20)


func test_ganho_vale_menos_perto_do_topo() -> void:
	_put("public", 20.0)
	var low: float = ReputationSystem.apply(sim, {"public": 5}).public
	_put("public", 80.0)
	var high: float = ReputationSystem.apply(sim, {"public": 5}).public
	assert_true(high < low, "ganho em 80 (%s) deveria ser menor que em 20 (%s)" % [high, low])
	assert_true(high > 0.0)


func test_perda_grande_deixa_cicatriz_e_baixa_o_teto() -> void:
	var c: Dictionary = sim.cfg.strategy.reputation
	_put("public", 70.0)
	ReputationSystem.apply(sim, {"public": -float(c.scar_threshold) - 1.0}, "Escândalo")
	assert_eq(sim.state.reputation_scars.size(), 1)
	var top := ReputationSystem.ceiling(sim, "public")
	assert_true(top < 100.0)
	_put("public", top - 1.0)
	ReputationSystem.apply(sim, {"public": 50})
	assert_true(ReputationSystem.value(sim, "public") <= top + 0.001, "não passa do teto")


func test_perda_pequena_nao_deixa_cicatriz() -> void:
	ReputationSystem.apply(sim, {"public": -1})
	assert_eq(sim.state.reputation_scars.size(), 0)


func test_cicatriz_cura_com_o_tempo() -> void:
	ReputationSystem.apply(sim, {"government": -10}, "Teste")
	var top := ReputationSystem.ceiling(sim, "government")
	# Direto no sistema: sem jogador, o lab quebra antes de a cicatriz curar.
	for i in 3:
		ReputationSystem.tick_month(sim)
	assert_true(ReputationSystem.ceiling(sim, "government") > top)
	for i in 40:
		ReputationSystem.tick_month(sim)
	var left := sim.state.reputation_scars.filter(func(sc): return sc.source == "Teste")
	assert_eq(left.size(), 0, "a cicatriz do teste sumiu")


func test_causas_recentes_por_eixo() -> void:
	ReputationSystem.apply(sim, {"scientific": 3}, "Paper A")
	ReputationSystem.apply(sim, {"public": 3}, "Lançamento")
	ReputationSystem.apply(sim, {"scientific": -2}, "Paper B")
	var causes := ReputationSystem.recent_causes(sim, "scientific", 5)
	assert_eq(causes.size(), 2)
	assert_eq(causes[0].source, "Paper B", "mais nova primeiro")
	assert_eq(causes[1].source, "Paper A")


func test_log_tem_tamanho_maximo() -> void:
	var n := int(sim.cfg.strategy.reputation.log_size)
	for i in n + 10:
		ReputationSystem.apply(sim, {"public": 0.5 if i % 2 == 0 else -0.5}, "x")
	assert_eq(sim.state.reputation_log.size(), n)


func test_limiar_liga_e_desliga_com_histerese() -> void:
	var t := data.get_item("reputation_threshold", "contrato_governo")
	var hyst := float(sim.cfg.strategy.reputation.threshold_hysteresis)
	_put("government", float(t.min))
	ThresholdSystem.check(sim)
	assert_true(ThresholdSystem.is_active(sim, "contrato_governo"))
	_put("government", float(t.min) - hyst + 0.5)
	ThresholdSystem.check(sim)
	assert_true(ThresholdSystem.is_active(sim, "contrato_governo"), "dentro da histerese continua ligado")
	_put("government", float(t.min) - hyst - 0.5)
	ThresholdSystem.check(sim)
	assert_false(ThresholdSystem.is_active(sim, "contrato_governo"))


func test_contrato_entra_na_dre() -> void:
	var t := data.get_item("reputation_threshold", "contrato_governo")
	sim.cfg.strategy.reputation.drift_per_month = 0.0
	_put("government", 90.0)
	ThresholdSystem.check(sim)
	sim.advance_months(1)
	var last: Dictionary = sim.state.statements.back()
	assert_eq(int(last.contracts), int(t.value))


func test_parceria_da_desconto_em_dados_licenciados() -> void:
	var base := int(DataSystem.quote(sim, "parcerias_foruns", 10).cost)
	_put("public", 90.0)
	ThresholdSystem.check(sim)
	var t := data.get_item("reputation_threshold", "parceria_editoras")
	var off := int(DataSystem.quote(sim, "parcerias_foruns", 10).cost)
	assert_eq(off, int(roundf(base * (1.0 - float(t.value)))))


func test_investidores_premium_sobem_valuation() -> void:
	var base := InvestorSystem.valuation(sim)
	_put("scientific", 95.0)
	ThresholdSystem.check(sim)
	assert_true(InvestorSystem.valuation(sim) >= base)
	assert_almost_eq(ThresholdSystem.valuation_mult(sim), 1.1, 0.0001)


func test_convite_aumenta_chance_da_conferencia() -> void:
	var ev := data.get_item("world_event", "conferencia_pesquisa")
	var choice := WorldSystem.choice_of(sim, ev.id, "submeter_paper")
	var before := WorldSystem.choice_chance(sim, choice, ev.id)
	_put("scientific", 90.0)
	var mid := WorldSystem.choice_chance(sim, choice, ev.id)
	ThresholdSystem.check(sim)
	assert_true(WorldSystem.choice_chance(sim, choice, ev.id) > mid, "o convite soma chance")
	assert_true(mid >= before)


func test_imprensa_segue_o_tom_da_reputacao() -> void:
	_put("public", 90.0)
	PressSystem.report(sim, "launch", {"lab": "Lab X", "model": "M1"})
	assert_eq(sim.state.press.back().tone, "good")
	_put("public", 10.0)
	PressSystem.report(sim, "launch", {"lab": "Lab X", "model": "M2"})
	assert_eq(sim.state.press.back().tone, "bad")
	assert_true(sim.state.press.back().text.contains("M2"), "placeholders trocados")
	assert_false(sim.state.press.back().text.contains("{"))


func test_feed_da_imprensa_tem_limite() -> void:
	for i in PressSystem.FEED_SIZE + 5:
		PressSystem.report(sim, "rival_launch", {"lab": "R", "model": str(i)})
	assert_eq(sim.state.press.size(), PressSystem.FEED_SIZE)


func test_lancamento_vira_manchete() -> void:
	sim.advance_months(24)
	assert_false(sim.state.press.is_empty(), "rivais lançam e publicam em dois anos")


func test_save_antigo_liga_limiares_sem_avisar() -> void:
	_put("government", 90.0)
	var d := sim.to_dict()
	d.state.erase("thresholds_active")
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(d)), data)
	assert_true(ThresholdSystem.is_active(loaded, "contrato_governo"))
	assert_eq(loaded.state.press.size(), sim.state.press.size(), "nenhuma manchete nova ao carregar")


func test_save_preserva_memoria() -> void:
	ReputationSystem.apply(sim, {"public": -8}, "Escândalo")
	_put("government", 90.0)
	ThresholdSystem.check(sim)
	sim.advance_months(2)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["reputation", "reputation_scars", "reputation_log", "thresholds_active", "press"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)
	sim.advance_months(4)
	loaded.advance_months(4)
	assert_eq(JSON.stringify(loaded.state.reputation), JSON.stringify(sim.state.reputation), "segue igual")
