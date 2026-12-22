extends TestCase
## Sistemas da Fase 1: cada regra do loop principal testada sozinha.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 11)
	sim.open_jobs()


func _hire(team: String) -> Dictionary:
	var c: Dictionary = sim.state.candidates[0]
	assert_eq(sim.hire(c.id, team), "")
	return c


# --- Dados ---------------------------------------------------------------------

func test_arvore_tem_cerca_de_60_tecnicas_validas() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	# Pesquisa em profundidade: árvore até 2030, com cerca de 60 técnicas no total.
	var branch_techs := 0
	for b in data.get_all("research_branch"):
		branch_techs += b.techs.size()
	var base := data.count("tech") - branch_techs
	assert_true(data.count("tech") >= 55 and data.count("tech") <= 65, "%d técnicas" % data.count("tech"))
	assert_true(base >= 45, "%d técnicas no tronco comum" % base)
	assert_true(data.count("funding_offer") >= 2, "rodada seed precisa de escolha")


func test_efeito_desconhecido_de_tecnologia_e_erro() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"tech","items":[{"id":"a","name":"A","category":"x","research_cost":1,
		"unlock_year":2017,"requires":[],"effects":{"capacidade":3}}]}""", "t.json")
	assert_eq(reg.errors.size(), 1, "\n".join(reg.errors))
	assert_true(reg.errors[0].contains("capacidade"))


# --- Economia ------------------------------------------------------------------

func test_rodada_seed_so_uma_vez() -> void:
	var before := sim.state.cash
	assert_eq(sim.accept_funding("fundo_vc"), "")
	assert_eq(sim.state.cash, before + 8000000)
	assert_almost_eq(sim.state.founder_equity, 0.75, 0.0001)
	assert_ne(sim.accept_funding("anjos"), "")


func test_creditos_de_nuvem_pagam_compute_primeiro() -> void:
	sim.accept_funding("aceleradora")
	sim.rent_compute("k1", 2)
	sim.advance_months(1)
	var dre: Dictionary = sim.state.statements[0]
	assert_eq(dre.compute, 0, "compute pago pelos créditos")
	assert_eq(dre.compute_credit_used, 30000)
	assert_eq(sim.state.compute_credit, 1500000 - 30000)


func test_salario_e_compute_pro_rata() -> void:
	sim = Simulation.create_new(data, 11, {"start_cash": 1000000, "campus.rent_mult": 0.0})
	sim.open_jobs()
	sim.advance_months(0)
	for i in 15:
		sim.clock.advance_day()  # 16 de janeiro
	var c := _hire("research")
	sim.rent_compute("k1", 1)
	sim.advance_months(1)
	var dre: Dictionary = sim.state.statements[0]
	# 16 dias de 31 em janeiro (do dia 16 até o fechamento)
	assert_almost_eq(dre.salaries, c.salary * 16.0 / 31.0, 1.0)
	assert_almost_eq(dre.compute, 15000 * 16.0 / 31.0, 1.0)
	assert_eq(sim.state.cash, 1000000 - dre.total_costs)


func test_demissao_paga_rescisao_e_abala_a_equipe() -> void:
	var a := _hire("research")
	var b := _hire("research")
	var morale_before: float = b.morale
	assert_eq(sim.fire(a.id), "")
	assert_eq(sim.state.month_acc.severance, a.salary)
	assert_true(sim.state.find_by_id(sim.state.employees, b.id).morale < morale_before)


func test_falencia_depois_do_prazo() -> void:
	sim = Simulation.create_new(data, 1, {"start_cash": 10000})
	sim.open_jobs()
	var over := []
	sim.game_over.connect(func(info): over.append(info))
	sim.advance_months(12)
	assert_true(sim.state.is_game_over())
	assert_eq(over.size(), 1)
	# Mês 1 já negativo, mais 2 de carência: acaba no fechamento do 3º mês.
	assert_eq(sim.state.statements.size(), 3)
	assert_ne(sim.hire(sim.state.candidates[0].id), "", "ações bloqueadas no fim de jogo")


func test_sair_do_vermelho_zera_a_contagem() -> void:
	sim = Simulation.create_new(data, 1, {"start_cash": 10000})
	sim.open_jobs()
	sim.advance_months(1)
	assert_eq(sim.state.months_negative, 1)
	sim.accept_funding("anjos")
	sim.advance_months(1)
	assert_eq(sim.state.months_negative, 0)


# --- Pessoas -------------------------------------------------------------------

func test_candidatos_reproduziveis_pela_seed() -> void:
	var other := Simulation.create_new(data, 11)
	other.open_jobs()
	assert_eq(JSON.stringify(other.state.candidates), JSON.stringify(sim.state.candidates))
	var different := Simulation.create_new(data, 12)
	different.open_jobs()
	assert_ne(JSON.stringify(different.state.candidates), JSON.stringify(sim.state.candidates))


func test_salario_baixo_e_crunch_derrubam_a_moral() -> void:
	var happy := Simulation.create_new(data, 4)
	happy.open_jobs()
	var sad := Simulation.create_new(data, 4)
	sad.open_jobs()
	for s in [happy, sad]:
		s.accept_funding("fundo_vc")
		s.hire(s.state.candidates[0].id, "research")
	var e: Dictionary = sad.state.employees[0]
	sad.set_salary(e.id, int(e.salary * 0.6))
	sad.set_work_pace("crunch")
	happy.set_work_pace("tranquilo")
	happy.advance_months(3)
	sad.advance_months(3)
	if not sad.state.employees.is_empty():
		assert_true(sad.state.employees[0].morale < happy.state.employees[0].morale)
	assert_true(happy.state.employees[0].morale > 65.0)


func test_crunch_aumenta_produtividade() -> void:
	var e := _hire("research")
	var normal := PeopleSystem.productivity(sim, e)
	sim.set_work_pace("crunch")
	assert_true(PeopleSystem.productivity(sim, e) > normal)


# --- Pesquisa ------------------------------------------------------------------

func test_fila_inclui_prerequisitos_na_ordem() -> void:
	sim.enqueue_research("rlhf")
	assert_eq(sim.state.research_queue, ["attention", "scaling_laws", "rlhf"])


func test_pesquisa_respeita_o_ano() -> void:
	assert_eq(ResearchSystem.status(sim, "scaling_laws"), ResearchSystem.Status.LOCKED_YEAR)
	assert_eq(ResearchSystem.status(sim, "attention"), ResearchSystem.Status.AVAILABLE)


func test_equipe_de_pesquisa_conclui_tecnica() -> void:
	sim.accept_funding("fundo_vc")
	_hire("research")
	_hire("research")
	sim.enqueue_research("attention")
	assert_eq(ResearchSystem.status(sim, "attention"), ResearchSystem.Status.RESEARCHING)
	sim.advance_months(3)
	assert_true("attention" in sim.state.researched)
	assert_true(sim.state.research_queue.is_empty())


# --- Compute e modelos --------------------------------------------------------

func test_aluguel_soma_na_mesma_oferta_e_divide_compute() -> void:
	sim.rent_compute("k1", 2)
	sim.rent_compute("k1", 1)
	assert_eq(sim.state.clusters.size(), 1)
	assert_almost_eq(ComputeSystem.total_pflops(sim), 1.5, 0.0001)
	sim.set_training_share(0.6)
	assert_almost_eq(ComputeSystem.inference_pflops(sim), 0.6, 0.0001)
	assert_ne(sim.rent_compute("t3", 1), "", "T-3 só em 2020")


func test_spec_tem_trade_offs() -> void:
	sim.accept_funding("fundo_vc")
	_hire("training")
	sim.rent_compute("k1", 2)
	sim.state.researched.append_array(["attention", "subword_tokens"])
	var base := {"size_id": "s0_3b", "budget_mult": 1.0, "alignment_share": 0.0, "techs": []}
	var bigger := base.duplicate()
	bigger.size_id = "s0_1b"
	var more_budget := base.duplicate()
	more_budget.budget_mult = 2.0
	var aligned := base.duplicate()
	aligned.alignment_share = 0.3
	var e0 := ModelSystem.estimate(sim, base)
	assert_eq(e0.errors, [])
	assert_true(ModelSystem.estimate(sim, bigger).capability < e0.capability, "modelo menor é menos capaz")
	assert_true(ModelSystem.estimate(sim, bigger).inference_cost < e0.inference_cost, "e mais barato de servir")
	assert_true(ModelSystem.estimate(sim, more_budget).capability > e0.capability)
	assert_true(ModelSystem.estimate(sim, more_budget).compute_days > e0.compute_days)
	assert_true(ModelSystem.estimate(sim, aligned).safety > e0.safety)
	assert_true(ModelSystem.estimate(sim, aligned).capability < e0.capability)


func test_treino_sem_equipe_ou_compute_da_erro() -> void:
	var spec := {"size_id": "s0_1b", "budget_mult": 1.0}
	assert_true(ModelSystem.estimate(sim, spec).errors.size() >= 2)
	assert_ne(sim.start_training(spec), "")


func test_treinar_lancar_e_ganhar_receita() -> void:
	sim.accept_funding("fundo_vc")
	_hire("training")
	_hire("training")
	sim.rent_compute("k1", 4)
	sim.set_training_share(1.0)
	sim.state.researched.append_array(["attention", "subword_tokens"])
	assert_eq(sim.start_training({"name": "Alfa", "size_id": "s0_1b", "budget_mult": 1.0}), "")
	sim.advance_months(2)
	assert_eq(sim.state.models.size(), 0, "compute acaba antes, mas o pré-treino tem prazo mínimo")
	sim.advance_months(3)
	assert_eq(sim.state.models.size(), 1, "pré-treino de 100M termina em 150 dias")
	var m: Dictionary = sim.state.models[0]
	assert_eq(m.name, "Alfa")
	assert_ne(sim.launch_model(m.id), "", "em avaliação ainda não lança")
	sim.advance_months(1)
	assert_eq(ModelSystem.stage(m), "pronto")
	assert_eq(sim.launch_model(m.id), "")
	assert_eq(sim.state.leaderboard.back().id, m.id)
	sim.set_training_share(0.0)
	sim.advance_months(1)
	assert_true(sim.state.statements.back().revenue > 0)
	assert_true(sim.state.market_share > 0.0)


# --- Mercado e rivais --------------------------------------------------------

func test_preco_mais_alto_vende_menos_tokens() -> void:
	sim.state.models.append({"id": "mx", "lab_id": "player", "name": "X", "capability": 40.0, "safety": 40.0,
		"inference_cost": 0.1, "launched": true})
	sim.state.active_model_id = "mx"
	sim.rent_compute("k1", 10)
	sim.set_training_share(0.0)
	var cheap := MarketSystem.preview(sim, 1.0)
	var pricey := MarketSystem.preview(sim, 4.0)
	assert_true(cheap.player_demand > pricey.player_demand)


func test_capacidade_limita_o_atendido() -> void:
	sim.state.models.append({"id": "mx", "lab_id": "player", "name": "X", "capability": 40.0, "safety": 40.0,
		"inference_cost": 1000.0, "launched": true})
	sim.state.active_model_id = "mx"
	sim.rent_compute("k1", 1)
	sim.set_training_share(0.0)
	var r := MarketSystem.preview(sim, 2.0)
	assert_almost_eq(r.player_served, r.player_capacity, 0.01)
	assert_true(r.player_demand > r.player_served)


func test_rivais_lancam_e_aparecem_no_leaderboard() -> void:
	sim.advance_months(24)
	var labs := {}
	for m in sim.state.leaderboard:
		labs[m.lab_id] = true
	assert_eq(labs.size(), 3, "os três rivais lançaram em dois anos")
	var ranking := MarketSystem.ranking(sim)
	assert_true(ranking[0].capability >= ranking.back().capability)


func test_benchmark_satura() -> void:
	var bench := {"id": "b", "capability_weight": 1.0, "safety_weight": 0.0, "difficulty": 30}
	var weak := MarketSystem.benchmark_score(bench, {"capability": 10.0, "safety": 0.0, "noise": {}})
	var strong := MarketSystem.benchmark_score(bench, {"capability": 150.0, "safety": 0.0, "noise": {}})
	assert_true(weak < 40.0)
	assert_true(strong > 99.0 and strong <= 100.0)


# --- Integração ------------------------------------------------------------

func test_bot_joga_o_loop_completo() -> void:
	var bot := AutoPlayer.new("equilibrado")
	bot.act(sim)
	sim.month_closed.connect(bot.on_month_closed.bind(sim))
	sim.advance_months(24)
	sim.month_closed.disconnect(bot.on_month_closed)
	assert_true(sim.state.is_funded())
	assert_true(sim.state.employees.size() > 0)
	assert_true(sim.state.researched.size() >= 3)
	assert_true(sim.state.models.filter(func(m): return m.launched).size() >= 1)
	var revenue := 0
	for row in sim.state.statements:
		revenue += row.revenue
	assert_true(revenue > 0)
	assert_eq(sim.state.history.size(), 24)


func test_marcos_do_calendario_em_ordem() -> void:
	sim.accept_funding("fundo_vc")
	_hire("research")
	sim.enqueue_research("attention")
	var ms := sim.upcoming_milestones()
	assert_true(ms.size() >= 3)
	for i in ms.size() - 1:
		assert_true(ms[i].date <= ms[i + 1].date)
