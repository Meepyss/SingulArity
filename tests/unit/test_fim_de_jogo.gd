extends TestCase
## O jogo precisa se sustentar até o fim da linha do tempo (dezembro de 2030).

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 17)


func test_gpu_nova_a_cada_dois_anos_e_sempre_mais_barata() -> void:
	var ofertas := ComputeSystem.all_offers(sim)
	assert_eq(int(ofertas.back().unlock_year), 2030)
	for i in range(1, ofertas.size()):
		assert_true(int(ofertas[i].unlock_year) - int(ofertas[i - 1].unlock_year) <= 2, "buraco antes da %s" % ofertas[i].name)
		assert_true(float(ofertas[i].monthly_cost) / float(ofertas[i].pflops) < float(ofertas[i - 1].monthly_cost) / float(ofertas[i - 1].pflops),
			"%s custa mais por PFLOPS que a anterior" % ofertas[i].name)


func test_mercado_desacelera_sem_encolher() -> void:
	var c := MarketSystem.cfg(sim)
	assert_almost_eq(MarketSystem.growth_years(sim, SimDate.new(2023, 1, 1)), 6.0, 0.001, "ritmo cheio antes da virada")
	var antes := MarketSystem.growth_years(sim, SimDate.new(2024, 1, 1))
	assert_almost_eq(antes, float(c.growth_full_years), 0.001)
	var ganho := 1.0
	for ano in range(2025, 2032):
		var agora := MarketSystem.growth_years(sim, SimDate.new(ano, 1, 1))
		assert_true(agora > antes, "o mercado ainda cresce em %d" % ano)
		assert_true(agora - antes < ganho, "mas menos que no ano anterior")
		ganho = agora - antes
		antes = agora


func test_meta_de_receita_acompanha_o_mercado() -> void:
	sim.clock.date = SimDate.new(2022, 1, 1)
	InvestorSystem.add_goal(sim, "receita_1_5x_12m", "aurora_ventures")
	sim.clock.date = SimDate.new(2029, 1, 1)
	InvestorSystem.add_goal(sim, "receita_1_5x_12m", "aurora_ventures")
	var cedo: Dictionary = sim.state.board_goals[0]
	var tarde: Dictionary = sim.state.board_goals[1]
	assert_almost_eq(float(cedo.target), 1500000.0, 1.0)
	assert_true(float(tarde.target) > 1000000.0 and float(tarde.target) < float(cedo.target))
	assert_ne(tarde.name, cedo.name, "o nome mostra a meta de verdade")


func test_bot_devolve_o_compute_que_sobra() -> void:
	var bot := AutoPlayer.new("equilibrado")
	bot.act(sim)
	sim.rent_compute("k1", 200)
	var antes := ComputeSystem.total_pflops(sim)
	bot.act(sim)
	assert_true(ComputeSystem.total_pflops(sim) < antes / 2.0, "compute parado volta para a nuvem")


func test_bot_nao_cancela_treino_que_ja_gastou_o_compute() -> void:
	var bot := AutoPlayer.new("equilibrado")
	sim.accept_funding("aceleradora")
	sim.rent_compute("k1", 10)
	sim.state.training = {"name": "T", "size_id": "s0_1b", "compute_needed": 10.0, "compute_done": 10.0, "min_days": 200, "days": 50}
	sim.state.cash = 1000
	bot._manage_compute(sim)
	assert_false(sim.state.training.is_empty())
