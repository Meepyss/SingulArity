extends TestCase
## Sistemas da Fase 2: identidade, reputação, aberto/fechado, dados e investidores.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 11)
	sim.open_jobs()


func _new_sim(overrides: Dictionary) -> Simulation:
	return Simulation.create_new(data, 11, overrides)


## Modelo pronto (sem treinar), para testar lançamento e pesos.
func _model(s: Simulation, capability: float, safety: float) -> Dictionary:
	var m := {"id": s.state.new_id("m"), "lab_id": "player", "name": "Teste %d" % s.state.models.size(), "size_name": "1B",
		"capability": capability, "safety": safety, "inference_cost": 1.0, "techs": [], "trained": s.clock.date.to_iso(),
		"launched": false, "launch_date": ""}
	s.state.models.append(m)
	return m


## Mês fechado de mentira, para métricas que leem a DRE.
func _fake_revenue(s: Simulation, monthly: int, months: int = 1) -> void:
	for i in months:
		s.state.statements.append({"month": "x", "revenue": monthly, "total_costs": 0, "net_income": monthly})


# --- Dados e validação ----------------------------------------------------------

func test_dados_da_fase2_carregam_sem_erro() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_eq(data.count("philosophy"), 3)
	assert_true(data.count("research_branch") >= 4)
	assert_true(data.count("data_source") >= 4)
	assert_true(data.count("investor") >= 4)
	assert_false(sim.cfg.strategy.is_empty(), "config strategy entra em sim.cfg")


func test_validacao_pega_erros_da_fase2() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"philosophy","items":[{"id":"p","name":"P","description":"","modifiers":{"velocidade":1.2}}]}""", "p.json")
	assert_eq(reg.errors.size(), 1, "\n".join(reg.errors))
	assert_true(reg.errors[0].contains("velocidade"))
	reg = DataRegistry.new()
	reg.load_text("""{"type":"tech","items":[{"id":"t","name":"T","category":"x","research_cost":1,"unlock_year":2017,"requires":[]}]}""")
	reg.load_text("""{"type":"research_branch","items":[
		{"id":"a","name":"A","techs":["t"],"excludes":["b"],"exclusion":"delay","delay_cost_mult":2},
		{"id":"b","name":"B","techs":["nao_existe"],"excludes":[],"exclusion":"delay","delay_cost_mult":2}]}""")
	reg.load_text("""{"type":"investor","items":[{"id":"i","name":"I","archetype":"vc","valuation_premium":1,"min_round":0,
		"board_seat":true,"patience":1,"goals":["meta_fantasma"],"vetoes":["vender_a_alma"]}]}""")
	assert_eq(reg.errors.size(), 1, "veto inválido é pego no carregamento: " + "\n".join(reg.errors))
	reg.validate_references()
	var all := "\n".join(reg.errors)
	assert_true(all.contains("nao_existe"), all)
	assert_true(all.contains("não o contrário"), all)


# --- Reputação ------------------------------------------------------------------

func test_reputacao_tem_limites_e_volta_para_50() -> void:
	ReputationSystem.apply(sim, {"public": 500})
	assert_eq(ReputationSystem.value(sim, "public"), 100.0)
	ReputationSystem.tick_month(sim)
	assert_true(ReputationSystem.value(sim, "public") < 100.0)
	ReputationSystem.apply(sim, {"scientific": -500})
	assert_eq(ReputationSystem.value(sim, "scientific"), 0.0)


func test_filosofia_multiplica_so_ganhos() -> void:
	sim.choose_philosophy("codigo_aberto")
	# Isola o multiplicador da filosofia: sem retorno decrescente nem cicatriz.
	sim.cfg.strategy.reputation.gain_diminishing = 0.0
	sim.cfg.strategy.reputation.scar_threshold = 100.0
	var before := ReputationSystem.value(sim, "scientific")
	var up := ReputationSystem.apply(sim, {"scientific": 4})
	assert_almost_eq(up.scientific, 6.0, 0.001, "ciência aberta: ganhos científicos x1,5")
	var down := ReputationSystem.apply(sim, {"scientific": -4})
	assert_almost_eq(down.scientific, -4.0, 0.001, "perdas não passam pelo multiplicador")
	assert_almost_eq(ReputationSystem.value(sim, "scientific"), before + 2.0, 0.001)


func test_reputacao_mexe_no_mercado_no_talento_e_no_risco() -> void:
	var base_u := ReputationSystem.market_utility(sim)
	var base_t := ReputationSystem.talent_mult(sim)
	var base_l := ReputationSystem.legal_risk_mult(sim)
	ReputationSystem.apply(sim, {"public": 40, "scientific": 40, "government": 40})
	assert_true(ReputationSystem.market_utility(sim) > base_u)
	assert_true(ReputationSystem.talent_mult(sim) > base_t)
	assert_true(ReputationSystem.legal_risk_mult(sim) < base_l)


# --- Identidade -----------------------------------------------------------------

func test_primeira_filosofia_e_gratis_e_trocar_custa() -> void:
	var rep := sim.state.reputation.duplicate()
	assert_eq(sim.choose_philosophy("seguranca_primeiro"), "")
	assert_eq(sim.state.reputation, rep, "primeira escolha não custa reputação")
	assert_true(sim.choose_philosophy("comercial_agressivo").contains("meses"), "carência para trocar")
	sim.advance_months(24)
	sim.hire(sim.state.candidates[0].id, "research")
	var morale: float = sim.state.employees[0].morale
	var pub := ReputationSystem.value(sim, "public")
	assert_eq(sim.choose_philosophy("comercial_agressivo"), "")
	assert_true(ReputationSystem.value(sim, "public") < pub)
	assert_almost_eq(sim.state.employees[0].morale, morale - 10.0, 0.001)
	assert_eq(sim.state.philosophy_history.size(), 2)


func test_filosofia_muda_velocidade_de_pesquisa() -> void:
	var c: Dictionary = sim.state.candidates[0]
	sim.hire(c.id, "research")
	var base := ResearchSystem.points_per_day(sim)
	sim.choose_philosophy("seguranca_primeiro")
	assert_almost_eq(ResearchSystem.points_per_day(sim), base * 0.9, 0.0001)


func test_ramo_escolhido_atrasa_o_rival() -> void:
	var s := _new_sim({"start_year": 2023})
	s.state.researched.append_array(["attention", "subword_tokens", "distributed_training", "scaling_laws", "mixed_precision", "generative_pretraining", "rlhf", "red_teaming"])
	assert_eq(IdentitySystem.branch_state(s, "escala_agressiva"), "open")
	var base := ResearchSystem.base_cost(s, "interpretabilidade_mecanicista")
	assert_eq(ResearchSystem.cost_of(s, "interpretabilidade_mecanicista"), base)
	IdentitySystem.on_research_started(s, "treino_acelerado")
	assert_eq(IdentitySystem.branch_state(s, "escala_agressiva"), "chosen")
	assert_eq(IdentitySystem.branch_state(s, "interpretabilidade"), "delayed")
	assert_eq(ResearchSystem.cost_of(s, "interpretabilidade_mecanicista"), base * 2.0, "ramo rival custa 2x")
	IdentitySystem.on_research_started(s, "interpretabilidade_mecanicista")
	assert_eq(IdentitySystem.branch_state(s, "interpretabilidade"), "delayed", "pesquisar o atrasado não o torna escolhido")


func test_ramo_com_lock_fecha_o_rival() -> void:
	var s := _new_sim({"start_year": 2024})
	s.state.researched.append_array(["instruction_tuning", "chain_of_thought", "tool_use", "rlhf", "scaling_laws", "attention", "in_context_learning", "generative_pretraining", "subword_tokens"])
	IdentitySystem.on_research_started(s, "autonomia_agentica")
	assert_eq(ResearchSystem.status(s, "supervisao_humana"), ResearchSystem.Status.LOCKED_BRANCH)
	assert_true(s.enqueue_research("supervisao_humana").contains("fechado"))
	assert_false(IdentitySystem.can_research(s, "supervisao_humana"))


func test_pesquisa_de_ramo_escolhe_o_ramo_no_primeiro_ponto() -> void:
	var s := _new_sim({"start_year": 2023})
	s.state.researched.append_array(["attention", "scaling_laws", "mixture_of_experts"])
	s.state.area_xp["arquitetura"] = 710.0
	s.state.research_queue.append("densidade_extrema")
	s.state.employees.append({"id": "e1", "team": "research", "skills": {"research": 80, "data": 50, "engineering": 50, "safety": 50},
		"salary": 1000, "morale": 70.0, "trait": ""})
	ResearchSystem.tick_day(s)
	assert_true("fronteira_densa" in s.state.branches)


func test_filosofia_de_seguranca_barra_lancamento_inseguro() -> void:
	sim.choose_philosophy("seguranca_primeiro")
	var bad := _model(sim, 30.0, 20.0)
	assert_true(sim.launch_model(bad.id).contains("segurança"))
	var good := _model(sim, 30.0, 60.0)
	assert_eq(sim.launch_model(good.id), "")


func test_ciencia_aberta_cobra_lancamento_fechado() -> void:
	sim.choose_philosophy("codigo_aberto")
	var sci := ReputationSystem.value(sim, "scientific")
	sim.launch_model(_model(sim, 30.0, 60.0).id)
	assert_true(ReputationSystem.value(sim, "scientific") < sci, "lançar fechado custa reputação")
	sci = ReputationSystem.value(sim, "scientific")
	var m := _model(sim, 31.0, 60.0)
	assert_eq(sim.launch_model(m.id, true), "")
	assert_true(OpennessSystem.is_open(m))
	assert_true(ReputationSystem.value(sim, "scientific") > sci, "lançar aberto rende reputação")


# --- Aberto ou fechado ----------------------------------------------------------

func test_paper_da_reputacao_talento_e_vaza_para_rivais() -> void:
	assert_true(sim.publish_paper("attention").contains("pesquisou"))
	sim.state.researched.append("attention")
	var sci := ReputationSystem.value(sim, "scientific")
	var talent := PeopleSystem.talent_mult(sim)
	assert_eq(sim.publish_paper("attention"), "")
	assert_true(ReputationSystem.value(sim, "scientific") > sci)
	assert_true(PeopleSystem.talent_mult(sim) > talent)
	assert_true(sim.publish_paper("attention").contains("já foi"))
	assert_false("attention" in OpennessSystem.leaked_techs(sim, sim.clock.date))
	sim.advance_months(2)
	assert_true("attention" in OpennessSystem.leaked_techs(sim, sim.clock.date), "rivais usam a técnica 2 meses depois")
	sim.advance_months(12)
	assert_eq(sim.state.talent_boosts.size(), 0, "bônus de talento expira")


func test_pesos_abertos_reduzem_a_receita_da_api() -> void:
	sim.rent_compute("k1", 2)
	sim.set_training_share(0.0)
	var m := _model(sim, 40.0, 60.0)
	sim.launch_model(m.id)
	var closed: int = MarketSystem.simulate(sim, sim.clock.date, 2.0).player_revenue
	assert_true(closed > 0)
	var rep := sim.state.reputation.duplicate()
	assert_eq(sim.release_weights(m.id), "")
	sim.state.reputation = rep  # isola o efeito na receita do ganho de reputação
	var open: int = MarketSystem.simulate(sim, sim.clock.date, 2.0).player_revenue
	assert_almost_eq(float(open), closed * 0.5, 2.0)
	assert_true(sim.release_weights(m.id).contains("já são abertos"))


func test_pesos_inseguros_irritam_o_governo() -> void:
	var gov := ReputationSystem.value(sim, "government")
	var m := _model(sim, 40.0, 20.0)
	sim.launch_model(m.id)
	sim.release_weights(m.id)
	assert_true(ReputationSystem.value(sim, "government") < gov)


func test_ecossistema_cresce_com_modelo_aberto_e_decai() -> void:
	var m := _model(sim, 40.0, 60.0)
	sim.launch_model(m.id, true)
	OpennessSystem.tick_month(sim, sim.clock.date)
	var eco := sim.state.ecosystem
	assert_true(eco > 0.0)
	assert_true(OpennessSystem.market_utility(sim) > 0.0)
	m.open_weights = false
	OpennessSystem.tick_month(sim, sim.clock.date)
	assert_true(sim.state.ecosystem < eco)


# --- Dados de treino ------------------------------------------------------------

func test_comprar_dados_melhora_o_fator_e_entra_na_dre() -> void:
	sim.accept_funding("fundo_vc")
	var s := _new_sim({"start_year": 2019})
	s.state.cash = 10000000
	var before := DataSystem.capability_factor(s, 10.0)
	assert_eq(s.buy_data("licenca_editoras", 25), "")
	assert_true(DataSystem.capability_factor(s, 10.0) > before)
	assert_true(s.buy_data("licenca_editoras", 1).contains("só dá para comprar"), "cota mensal")
	s.advance_months(1)
	assert_eq(int(s.state.statements.back().data), 200000)
	assert_eq(s.buy_data("licenca_editoras", 10), "", "cota renova no mês seguinte")


func test_compras_no_mes_respeitam_o_caixa() -> void:
	var s := _new_sim({"start_year": 2019})
	s.state.cash = 80000
	assert_eq(s.buy_data("coleta_web", 150), "")
	assert_true(s.buy_data("coleta_web", 150).contains("Caixa"), "a segunda compra soma com a primeira")


func test_fontes_tem_requisitos() -> void:
	assert_true(sim.buy_data("sinteticos", 10).contains("2021"))
	var s := _new_sim({"start_year": 2021})
	s.state.cash = 10000000
	assert_true(s.buy_data("sinteticos", 10).contains("capacidade"))
	s.launch_model(_model(s, 100.0, 60.0).id)
	assert_eq(s.buy_data("sinteticos", 10), "")
	assert_almost_eq(float(s.state.data_stock.sinteticos.quality), 0.8, 0.001, "qualidade sintética acompanha a capacidade")
	s.state.cash = 0
	assert_true(s.buy_data("coleta_web", 10).contains("Caixa"))
	assert_true(s.buy_data("dados_publicos", 10) != "")


func test_qualidade_dos_dados_muda_a_seguranca_prevista() -> void:
	var s := _new_sim({"start_year": 2019})
	s.state.cash = 100000000
	var low_before := DataSystem.safety_delta(s)
	s.buy_data("coleta_web", 500)
	assert_true(DataSystem.safety_delta(s) < low_before, "dado raspado é sujo")


func test_processo_por_dados_raspados() -> void:
	var src: Dictionary = data.get_item("data_source", "coleta_web")
	src.legal_risk_per_100b = 1.0
	var s := _new_sim({"start_year": 2021})
	s.state.cash = 10000000
	assert_eq(s.buy_data("coleta_web", 200), "")
	var pub := ReputationSystem.value(s, "public")
	s.advance_months(1)
	assert_eq(s.state.lawsuits.size(), 1)
	assert_true(int(s.state.statements.back().legal) >= 1000000)
	assert_almost_eq(float(s.state.data_stock.coleta_web.btokens), 100.0, 0.001, "metade apagada por ordem judicial")
	assert_true(ReputationSystem.value(s, "public") < pub)


func test_sem_risco_antes_de_2020() -> void:
	var src: Dictionary = data.get_item("data_source", "coleta_web")
	sim.state.cash = 10000000
	sim.buy_data("coleta_web", 200)
	assert_eq(DataSystem.lawsuit_chance(sim, src, sim.clock.date), 0.0)


# --- Investidores ---------------------------------------------------------------

func _ready_for_round(s: Simulation) -> void:
	s.advance_months(9)
	_fake_revenue(s, 200000)


func test_rodada_tem_requisitos_e_propostas_reproduziveis() -> void:
	assert_false(InvestorSystem.round_status(sim).errors.is_empty(), "cedo demais e sem receita")
	_ready_for_round(sim)
	assert_eq(InvestorSystem.round_status(sim).errors, [])
	assert_eq(sim.open_funding_round(), "")
	var offers := sim.state.round_offers.duplicate(true)
	assert_true(offers.size() >= 1)
	for o in offers:
		assert_true(o.dilution > 0.1 and o.dilution < 0.3, str(o.dilution))
	var other := Simulation.create_new(data, 11)
	other.open_jobs()
	_ready_for_round(other)
	other.open_funding_round()
	assert_eq(other.state.round_offers, offers, "mesma seed, mesmas propostas")


func test_aceitar_proposta_dilui_e_traz_board() -> void:
	_ready_for_round(sim)
	sim.open_funding_round()
	var offer: Dictionary = sim.state.round_offers[0]
	var cash := sim.state.cash
	var equity := sim.state.founder_equity
	assert_eq(sim.accept_round_offer(0), "")
	assert_eq(sim.state.cash, cash + int(offer.amount))
	assert_almost_eq(sim.state.founder_equity, equity * (1.0 - offer.dilution), 0.0001)
	assert_eq(sim.state.round_offers, [])
	assert_eq(sim.state.funding_rounds.size(), 1)
	var inv := data.get_item("investor", offer.investor_id)
	assert_eq(sim.state.board_goals.size(), inv.goals.size())
	assert_eq(InvestorSystem.round_status(sim).round.id, "serie_b")


func test_propostas_expiram_e_podem_ser_recusadas() -> void:
	_ready_for_round(sim)
	sim.open_funding_round()
	assert_eq(sim.decline_round_offers(), "")
	assert_eq(sim.state.round_offers, [])
	sim.open_funding_round()
	sim.advance_months(2)
	assert_eq(sim.state.round_offers, [], "propostas expiram")


func test_investidor_exige_filosofia_e_reputacao() -> void:
	var lumen := data.get_item("investor", "fundacao_lumen")
	assert_false(InvestorSystem.eligible(sim, lumen, 0))
	sim.choose_philosophy("seguranca_primeiro")
	assert_false(InvestorSystem.eligible(sim, lumen, 0), "falta reputação científica")
	ReputationSystem.apply(sim, {"scientific": 30})
	assert_true(InvestorSystem.eligible(sim, lumen, 0))


func _take_helix(s: Simulation) -> void:
	s.state.round_offers = [{"round_id": "serie_b", "round_name": "Série B", "investor_id": "helix_estrategico",
		"amount": 1000000, "pre_money": 9000000, "dilution": 0.1, "expires": "2099-01-01"}]
	s.accept_round_offer(0)


func test_veto_e_desobediencia() -> void:
	_take_helix(sim)
	sim.state.researched.append("attention")
	var err := sim.publish_paper("attention")
	assert_true(err.contains("veta"), err)
	assert_false(OpennessSystem.is_published(sim, "attention"))
	assert_eq(sim.publish_paper("attention", true), "")
	assert_eq(sim.state.board_pressure, 20.0)
	var m := _model(sim, 30.0, 60.0)
	assert_true(sim.launch_model(m.id, true).contains("veta"))
	assert_false(m.launched, "lançamento aberto vetado não lança nada")


func test_meta_perdida_aumenta_pressao_e_cumprida_alivia() -> void:
	_take_helix(sim)
	InvestorSystem.add_goal(sim, "lancar_modelo_9m", "aurora_ventures")
	sim.advance_months(10)
	# Com o mercado imaturo o board cobra menos (SpotlightSystem.board_mult).
	assert_almost_eq(sim.state.board_pressure, 12.0 * SpotlightSystem.board_mult(sim) - 1.0, 0.2, "meta perdida (+12 × cobrança) e um mês de alívio (-1)")
	assert_eq(sim.state.board_goals.size(), 1, "meta recorrente volta com base nova")
	sim.launch_model(_model(sim, 30.0, 60.0).id)
	var p := sim.state.board_pressure
	sim.advance_months(1)
	assert_true(sim.state.board_pressure < p)


func test_board_afasta_ceo_sem_maioria() -> void:
	_take_helix(sim)
	sim.state.founder_equity = 0.3
	sim.state.board_pressure = 95.0
	sim.state.researched.append("attention")
	sim.publish_paper("attention", true)
	sim.advance_months(1)
	assert_true(sim.state.is_game_over())
	assert_eq(sim.state.game_over.reason, "board")


func test_afastamento_por_veto_encerra_na_hora() -> void:
	_take_helix(sim)
	sim.state.founder_equity = 0.3
	sim.state.board_pressure = 95.0
	sim.state.researched.append("attention")
	var ended := []
	sim.game_over.connect(func(info): ended.append(info))
	assert_eq(sim.publish_paper("attention", true), "")
	assert_eq(ended.size(), 1, "emite game_over na hora")
	assert_true(sim.clock.paused)


func test_fundador_com_maioria_nao_e_afastado() -> void:
	_take_helix(sim)
	sim.state.founder_equity = 0.6
	sim.state.board_pressure = 100.0
	sim.advance_months(1)
	assert_false(sim.state.is_game_over())
	assert_true(InvestorSystem.is_locked_down(sim))
	assert_false(InvestorSystem.vetoed_by(sim, "change_philosophy").is_empty(), "em crise o board veta tudo")
	assert_false(InvestorSystem.round_status(sim).errors.is_empty(), "em crise ninguém investe")


func test_ipo_tem_requisitos_e_cobra_trimestre() -> void:
	assert_false(InvestorSystem.ipo_errors(sim).is_empty())
	_fake_revenue(sim, 15000000, 3)
	assert_eq(InvestorSystem.ipo_errors(sim), [])
	var cash := sim.state.cash
	assert_eq(sim.go_public(), "")
	assert_true(sim.state.cash > cash + 100000000)
	assert_almost_eq(sim.state.founder_equity, 0.85, 0.0001)
	assert_true(InvestorSystem.ipo_errors(sim)[0].contains("já é"))
	sim.state.round_offers = [{"round_id": "serie_a", "round_name": "Série A", "investor_id": "aurora_ventures",
		"amount": 1, "pre_money": 1, "dilution": 0.1, "expires": "2099-01-01"}]
	assert_true(sim.accept_round_offer(0).contains("capital aberto"), "proposta privada não vale depois do IPO")
	var val := sim.state.valuation
	sim.state.ipo.date = "2016-10-01"
	_fake_revenue(sim, 10000000, 3)
	InvestorSystem.tick_month(sim, sim.clock.date)
	assert_true(sim.state.valuation < val, "trimestre ruim derruba o valor de mercado")
	assert_true(sim.state.board_pressure > 0.0)


func test_ipo_exige_governo() -> void:
	_fake_revenue(sim, 15000000)
	ReputationSystem.apply(sim, {"government": -30})
	assert_true(InvestorSystem.ipo_errors(sim)[0].contains("regulador"))


# --- Integração -----------------------------------------------------------------

func test_save_preserva_a_fase2() -> void:
	sim.choose_philosophy("codigo_aberto")
	sim.state.researched.append("attention")
	sim.publish_paper("attention")
	sim.launch_model(_model(sim, 40.0, 60.0).id, true)
	_take_helix(sim)
	sim.state.cash = 10000000
	sim.buy_data("coleta_web", 100)
	sim.advance_months(1)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["funding_rounds", "reputation", "data_stock", "papers", "board", "philosophy", "ecosystem", "talent_boosts"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)
	sim.advance_months(6)
	loaded.advance_months(6)
	assert_eq(_canon(loaded.state.to_dict()), _canon(sim.state.to_dict()), "segue igual depois de carregar")


## JSON normalizado (int e float viram o mesmo número), para comparar estados.
func _canon(d: Dictionary) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(d)))


func test_save_antigo_sem_fase2_carrega() -> void:
	var d := sim.to_dict()
	for key in ["reputation", "philosophy", "board", "data_stock", "ipo"]:
		d.state.erase(key)
	var loaded := Simulation.from_dict(d, data)
	assert_eq(ReputationSystem.value(loaded, "government"), 50.0)
	loaded.advance_months(2)
	assert_false(loaded.state.is_game_over())


func test_bot_usa_os_sistemas_da_fase2() -> void:
	var bot := AutoPlayer.new("cauteloso")
	bot.act(sim)
	sim.month_closed.connect(bot.on_month_closed.bind(sim))
	sim.advance_months(36)
	assert_eq(sim.state.philosophy, "seguranca_primeiro")
	assert_true(DataSystem.total_btokens(sim) > DataSystem.public_btokens(sim), "comprou dados")
	assert_false(sim.state.funding_rounds.is_empty(), "levantou pelo menos uma rodada")
