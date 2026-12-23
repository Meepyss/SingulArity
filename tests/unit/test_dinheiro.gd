extends TestCase
## Dinheiro que aperta: apostas grandes, atendimento, investidas e clientes que
## mudam de lado.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	sim.accept_funding("fundo_vc")
	sim.state.cash = 50000000


func _modelo(capacidade: float, seguranca: float = 60.0) -> void:
	var id := sim.state.new_id("m")
	sim.state.models.append({"id": id, "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": capacidade, "safety": seguranca,
		"inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(), "launched": false, "launch_date": "", "stage": "pronto"})
	assert_eq(sim.launch_model(id), "")


func _rival_no_ar(id: String, capacidade: float) -> void:
	MarketSystem.publish(sim, {"id": "r_" + id, "lab_id": id, "name": "Rival", "capability": capacidade, "safety": 50.0, "inference_cost": 1.0}, id, 2.0)


func _investida(slice: float = 0.2) -> Dictionary:
	var r := {"key": "raid_t", "rival_id": "helix", "slice": slice, "value": 100000, "cost": 300000,
		"created": sim.clock.date.to_iso(), "deadline": RivalSystem._add_month(sim.clock.date).to_iso()}
	sim.state.customers.raids.append(r)
	return r


func _ano(ano: int) -> void:
	sim.clock.date = SimDate.new(ano, 1, 1)


# --- Apostas ------------------------------------------------------------------

func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	var ruim := DataRegistry.new()
	ruim.load_text("""{"type":"bet","items":[{"id":"x","name":"X","order":1,"from_year":2017,"kind":"share","description":"d","goal":"g","gains":"g","pays":"p","months":6,"valuation_share":0.1,"during":{"apeal":1},"reward":{}}]}""")
	assert_eq(ruim.errors.size(), 2, "efeito desconhecido e target_mult faltando")


func test_parcelas_somam_o_total_e_entram_no_caixa_e_no_runway() -> void:
	var antes := FinanceSystem.run_rate(sim)
	var q := BetSystem.quote(sim, "salto_de_pesquisa")
	assert_eq(int(q.upfront) + int(q.installment) * int(q.months), int(q.total))
	assert_eq(sim.start_bet("salto_de_pesquisa"), "")
	assert_eq(FinanceSystem.run_rate(sim) - antes, int(q.installment))
	sim.advance_months(1)
	assert_eq(int(sim.state.statements.back().bets), int(q.upfront) + int(q.installment))
	sim.advance_months(int(q.months) - 1)
	assert_true(BetSystem.active(sim).is_empty(), "acabou no prazo")
	assert_eq(int(sim.state.bets.log.back().paid), int(q.total))
	assert_eq(sim.state.statements.reduce(func(a, r): return a + int(r.bets), 0), int(q.total))


func test_uma_por_vez_e_descanso() -> void:
	sim.start_bet("salto_de_pesquisa")
	assert_ne(sim.start_bet("salto_de_pesquisa"), "")
	var pago := int(BetSystem.active(sim).paid)
	var multa := BetSystem.quit_fee(sim)
	assert_true(multa > 0)
	assert_eq(sim.quit_bet(), "")
	assert_eq(int(sim.state.bets.log.back().paid), pago + multa)
	assert_true(BetSystem.rest_months(sim) > 0)
	assert_ne(sim.start_bet("salto_de_pesquisa"), "")


func test_entrada_precisa_caber_no_caixa() -> void:
	sim.state.cash = 1000
	assert_eq(sim.start_bet("salto_de_pesquisa"), "O caixa não paga nem a entrada.")


func test_treino_recorde_so_vale_com_modelo_na_frente() -> void:
	_ano(2018)
	sim.state.researched.append_array(sim.cfg.training.required_techs)
	_rival_no_ar("helix", 50.0)
	assert_eq(sim.start_bet("treino_recorde"), "")
	_modelo(40.0)
	assert_false(BetSystem.progress(sim).done)
	_modelo(60.0)
	assert_true(BetSystem.progress(sim).done)
	BetSystem.active(sim).months_left = 0
	BetSystem.tick_month(sim)
	assert_eq(sim.state.bets.log.back().result, BetSystem.WON)
	assert_almost_eq(BetSystem.effect(sim, "appeal"), 0.35, 0.001)


func test_contrato_paga_de_volta_fora_da_receita() -> void:
	_ano(2020)
	_modelo(60.0, 80.0)
	sim.state.reputation.government = 90.0
	assert_eq(sim.start_bet("assistente_nacional"), "")
	var total := int(BetSystem.active(sim).total)
	BetSystem.active(sim).months_left = 0
	BetSystem.tick_month(sim)
	var renda := int(sim.state.bets.perks[0].income)
	assert_almost_eq(renda * 24.0, total * 1.7, 24.0)
	sim.advance_months(1)
	var dre: Dictionary = sim.state.statements.back()
	assert_eq(int(dre.bet_income), renda)
	assert_eq(int(dre.revenue), int(dre.api_revenue) + int(dre.chat_revenue) + int(dre.enterprise_revenue) + int(dre.software_revenue))


func test_mes_no_vermelho_derruba_a_aposta() -> void:
	sim.start_bet("salto_de_pesquisa")
	sim.state.cash = -5000000
	sim.advance_months(1)
	assert_eq(sim.state.bets.log.back().result, BetSystem.BROKE)
	assert_eq(BetSystem.monthly_cost(sim), 0)


func test_ultima_parcela_sem_caixa_tambem_derruba() -> void:
	_modelo(60.0)
	sim.start_bet("salto_de_pesquisa")
	BetSystem.active(sim).months_left = 0
	sim.state.cash = -1
	BetSystem.tick_month(sim)
	assert_eq(sim.state.bets.log.back().result, BetSystem.BROKE)
	assert_true(sim.state.bets.perks.is_empty())


func test_previsao_do_caixa_bate_com_a_conta() -> void:
	var q := BetSystem.quote(sim, "salto_de_pesquisa")
	var f := BetSystem.forecast(sim, "salto_de_pesquisa")
	assert_eq(f.months.size(), int(q.months) + 1)
	assert_eq(int(f.without[-1]) - int(f.with[-1]), int(q.total))
	assert_true(f.won.is_empty(), "não devolve dinheiro")
	_ano(2020)
	f = BetSystem.forecast(sim, "assistente_nacional")
	assert_almost_eq(float(f.won[-1] - f.with[-1]), BetSystem.quote(sim, "assistente_nacional").total * 1.7, 24.0)
	var antes: int = BetSystem.forecast(sim, "salto_de_pesquisa").with[0]
	sim.start_bet("salto_de_pesquisa")
	f = BetSystem.forecast(sim, "salto_de_pesquisa")
	assert_eq(int(f.with[0]), antes, "a entrada já saiu da previsão")
	assert_true(f.without.is_empty())


# --- Atendimento --------------------------------------------------------------

func test_atendimento_pesa_mais_no_lab_grande_e_no_nivel_melhor() -> void:
	assert_almost_eq(CustomerSystem.cost_rate(sim, 0.0), 0.0, 0.0001)
	assert_true(CustomerSystem.cost_rate(sim, 1e8) > CustomerSystem.cost_rate(sim, 1e6))
	assert_true(CustomerSystem.cost_rate(sim, 1e6, "dedicado") > CustomerSystem.cost_rate(sim, 1e6, "enxuto"))
	for lv in CustomerSystem.levels(sim):
		assert_true(CustomerSystem.cost_rate(sim, 1e12, lv.id) < 0.9, "sobra alguma margem")


func test_trocar_atendimento_tem_espera() -> void:
	assert_eq(sim.set_service_level("dedicado"), "")
	assert_ne(sim.set_service_level("enxuto"), "")
	assert_ne(sim.set_service_level("nenhum"), "")
	sim.advance_months(3)
	assert_eq(sim.set_service_level("enxuto"), "")


# --- Investidas ---------------------------------------------------------------

func test_cobrir_custa_e_ninguem_sai() -> void:
	_modelo(40.0)
	_investida()
	assert_eq(sim.respond_raid("raid_t", CustomerSystem.COVER), "")
	assert_eq(int(sim.state.month_acc.service), 300000)
	assert_almost_eq(CustomerSystem.gone_share(sim), 0.0, 0.0001)
	assert_ne(sim.respond_raid("raid_t", CustomerSystem.COVER), "", "não responde duas vezes")


func test_cobrir_sem_caixa_nao_da() -> void:
	_modelo(40.0)
	_investida()
	sim.state.cash = 1000
	assert_eq(sim.respond_raid("raid_t", CustomerSystem.COVER), "O caixa não paga.")
	assert_eq(sim.state.customers.raids.size(), 1)


func test_baixar_o_preco_prende_o_teto() -> void:
	_modelo(40.0)
	sim.set_api_price(2.0)
	_investida()
	sim.respond_raid("raid_t", CustomerSystem.CUT)
	assert_almost_eq(sim.state.api_price, 1.7, 0.001)
	assert_ne(sim.set_api_price(2.0), "")
	assert_eq(sim.set_api_price(1.5), "", "abaixo do teto pode")
	assert_true(CustomerSystem.gone_share(sim) < 0.2)
	sim.advance_months(6)
	assert_eq(sim.set_api_price(2.0), "")


func test_sem_resposta_os_clientes_vao_para_o_rival_e_voltam() -> void:
	_modelo(60.0)
	_rival_no_ar("helix", 60.0)
	sim.state.last_market = {"fractions": {"player": 0.4, "helix": 0.1}}
	_investida(0.25)
	CustomerSystem.respond(sim, "raid_t", CustomerSystem.LET_GO)
	assert_almost_eq(sim.state.last_market.fractions.player, 0.3, 0.0001)
	assert_almost_eq(sim.state.last_market.fractions.helix, 0.2, 0.0001)
	var preso := MarketSystem.simulate(sim, sim.clock.date, 2.0)
	sim.state.customers.gone = []
	var livre := MarketSystem.simulate(sim, sim.clock.date, 2.0)
	assert_almost_eq(preso.player_demand_target, livre.player_demand_target * 0.75, 1.0)
	assert_true(preso.demand.helix > livre.demand.helix)


func test_rivais_recebem_so_o_que_o_jogador_perdeu() -> void:
	sim.state.customers.gone = [{"rival_id": "helix", "slice": 0.4, "until": "2099-01-01"}, {"rival_id": "vanta", "slice": 0.4, "until": "2099-01-01"}]
	assert_almost_eq(CustomerSystem.gone_share(sim), 0.6, 0.0001)
	assert_almost_eq(MarketSystem._gone_to(sim, "helix", 0.6), 0.3, 0.0001)
	assert_almost_eq(MarketSystem._gone_to(sim, "vanta", 0.6), 0.3, 0.0001)


func test_prazo_vencido_deixa_ir() -> void:
	_modelo(60.0)
	_investida()
	sim.advance_months(1)
	assert_false(sim.state.customers.raids.any(func(r): return r.key == "raid_t"))
	assert_true(CustomerSystem.gone_share(sim) > 0.0)


func test_chance_de_investida() -> void:
	_modelo(60.0)
	_rival_no_ar("helix", 60.0)
	var base := CustomerSystem.raid_chance(sim, "helix")
	sim.state.market_share = 0.6
	assert_true(CustomerSystem.raid_chance(sim, "helix") > base)
	var padrao := CustomerSystem.raid_chance(sim, "helix")
	sim.state.customers.service = "dedicado"
	assert_almost_eq(CustomerSystem.raid_chance(sim, "helix"), padrao * 0.5, 0.0001)
	_rival_no_ar("vanta", 90.0)
	assert_true(CustomerSystem.edge(sim, "vanta") > CustomerSystem.edge(sim, "helix"))


func test_pedido_sem_resposta_vai_para_os_rivais() -> void:
	_modelo(60.0)
	_rival_no_ar("helix", 60.0)
	sim.state.last_market = {"fractions": {"player": 0.4, "helix": 0.1}}
	var r := MarketSystem.simulate(sim, sim.clock.date, 2.0)
	assert_almost_eq(r.player_served, 0.0, 0.0001, "sem compute não atende ninguém")
	assert_almost_eq(r.served.helix, r.demand.helix + 0.6 * r.player_demand, 1.0)


# --- Save ---------------------------------------------------------------------

func test_save_guarda_e_save_antigo_abre() -> void:
	_modelo(60.0)
	_investida()
	sim.start_bet("salto_de_pesquisa")
	var texto := SaveSystem.to_text(sim)
	var r := SaveSystem.load_from_text(texto, data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.bets, sim.state.bets)
	assert_eq(r.sim.state.customers, sim.state.customers)
	var antigo: Dictionary = JSON.parse_string(texto)
	antigo.save_version = 33
	antigo.sim.state.erase("bets")
	antigo.sim.state.erase("customers")
	r = SaveSystem.load_from_text(JSON.stringify(antigo), data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.customers.service, CustomerSystem.DEFAULT)
	r.sim.advance_months(2)
	assert_eq(r.sim.state.statements.size(), 2)
