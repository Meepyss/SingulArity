extends TestCase
## Modelos do lab que assumem parte do trabalho das equipes.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 17)
	sim.state.cash = 500000000
	sim.clock.date = SimDate.new(2025, 3, 1)
	sim.state.clusters.append({"id": "c", "gpu_id": "h4", "name": "H", "qty": 100, "pflops_each": 50.0, "monthly_cost": 0, "since": "2025-01-01"})


func _pessoa(equipe: String) -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"team": equipe, "trait": "resiliente", "wish": "", "hired": "2025-01-01", "star": false, "research_area": "dados",
		"skills": {"research": 70, "engineering": 70, "data": 70, "safety": 70}, "morale": 70.0}, true)
	sim.state.employees.append(p)
	return p


func _modelo(capacidade: float, extra: Dictionary = {}) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": capacidade, "safety": 50.0,
		"inference_cost": 10.0, "techs": [], "trained": "2025-01-01", "launched": false, "launch_date": "", "stage": "pronto", "focus": "generalista"}
	m.merge(extra, true)
	sim.state.models.append(m)
	return m


func _liberar() -> void:
	sim.state.researched.append_array(["tool_use", "code_assistants"])


## Lab já adaptado: uma pessoa por equipe, modelo da casa e compute de sobra.
func _automatizar(nivel: int, extra: Dictionary = {}) -> Dictionary:
	_liberar()
	for t in AutomationSystem.TEAMS:
		_pessoa(t)
	var m := _modelo(140.0, extra)
	assert_eq(sim.set_house_model(m.id), "")
	for t in AutomationSystem.TEAMS:
		assert_eq(sim.set_autonomy(t, nivel), "")
	assert_eq(sim.set_internal_share(0.5), "")
	_dias(200)
	return m


func _dias(n: int) -> void:
	for i in n:
		AutomationSystem.tick_day(sim)


func test_dados_validos() -> void:
	assert_eq(data.errors, [])
	assert_eq(AutomationSystem.phases(sim).map(func(p): return int(p.level)), [1, 2, 3, 4])


func test_lei_de_amdahl() -> void:
	assert_almost_eq(AutomationSystem.amdahl(0.0, 5.0), 1.0, 0.0001)
	assert_almost_eq(AutomationSystem.amdahl(0.25, 3.0), 1.2, 0.001)
	assert_almost_eq(AutomationSystem.amdahl(0.5, 6.0), 1.714, 0.001)
	assert_true(AutomationSystem.amdahl(0.5, 1000000.0) < 2.001, "metade feita por gente limita a 2x")


func test_fase_pede_tecnica_modelo_e_capacidade() -> void:
	var m := _modelo(105.0)
	assert_ne(sim.set_autonomy("training", 1), "", "sem técnica")
	_liberar()
	assert_ne(sim.set_autonomy("training", 1), "", "sem modelo da casa")
	assert_eq(sim.set_house_model(m.id), "")
	assert_eq(sim.set_autonomy("training", 1), "")
	assert_ne(sim.set_autonomy("research", 1), "", "a pesquisa pede um modelo melhor")
	assert_ne(sim.set_autonomy("training", 2), "")
	assert_ne(sim.set_autonomy("training", 9), "")
	assert_ne(sim.set_autonomy("outra", 1), "")


func test_modelo_em_avaliacao_nao_trabalha() -> void:
	var m := _modelo(140.0, {"stage": "avaliacao"})
	assert_ne(sim.set_house_model(m.id), "")
	m.stage = "pronto"
	assert_eq(sim.set_house_model(m.id), "", "pode trabalhar antes de lançar")


func test_trocar_por_modelo_pior_baixa_a_autonomia() -> void:
	_automatizar(2)
	var pior := _modelo(106.0)
	assert_eq(sim.set_house_model(pior.id), "")
	assert_eq(AutomationSystem.level_of(sim, "training"), 1)
	assert_eq(AutomationSystem.level_of(sim, "research"), 0)
	assert_eq(sim.set_house_model(""), "")
	assert_almost_eq(AutomationSystem.output_mult(sim, "training"), 1.0, 0.0001)


func test_adaptacao_sobe_aos_poucos_e_cai_na_hora() -> void:
	_automatizar(1)
	assert_almost_eq(AutomationSystem.work_of(sim, "research"), 0.25, 0.0001)
	assert_eq(sim.set_autonomy("research", 2), "")
	assert_almost_eq(AutomationSystem.work_of(sim, "research"), 0.25, 0.0001, "não salta")
	_dias(30)
	assert_almost_eq(AutomationSystem.work_of(sim, "research"), 0.35, 0.001)
	assert_eq(sim.set_internal_share(0.0), "")
	assert_almost_eq(AutomationSystem.work_of(sim, "research"), 0.0, 0.0001)
	assert_eq(sim.set_internal_share(0.5), "")
	assert_almost_eq(AutomationSystem.work_of(sim, "research"), 0.0, 0.0001, "tem de se adaptar de novo")


func test_compute_interno_sai_do_treino_e_da_inferencia() -> void:
	sim.set_training_share(0.6)
	var total := ComputeSystem.total_pflops(sim)
	assert_eq(sim.set_internal_share(0.2), "")
	assert_almost_eq(ComputeSystem.internal_pflops(sim), total * 0.2, 0.01)
	assert_almost_eq(ComputeSystem.training_pflops(sim), total * 0.48, 0.01)
	assert_almost_eq(ComputeSystem.internal_pflops(sim) + ComputeSystem.training_pflops(sim) + ComputeSystem.inference_pflops(sim), total, 0.01)
	sim.set_internal_share(0.9)
	assert_almost_eq(ComputeSystem.internal_share(sim), 0.5, 0.0001, "tem teto")


func test_falta_de_compute_limita_o_trabalho() -> void:
	_automatizar(2, {"inference_cost": 5000.0})
	var falta := AutomationSystem.coverage(sim)
	assert_true(falta > 0.0 and falta < 1.0, "cobertura %f" % falta)
	assert_almost_eq(AutomationSystem.work_of(sim, "training"), 0.5 * falta, 0.001)


func test_fatia_sugerida_cobre_o_pedido() -> void:
	_automatizar(2)
	sim.set_internal_share(AutomationSystem.share_needed(sim))
	assert_almost_eq(AutomationSystem.coverage(sim), 1.0, 0.0001)


func _producao() -> Array:
	return [ResearchSystem.points_per_day(sim, "treino"), ModelSystem.training_speed(sim), MarketSystem.product_bonus(sim),
		ProjectSystem.output_of(sim, PeopleSystem.team(sim, "product"))]


func test_producao_sobe_em_todas_as_equipes() -> void:
	_automatizar(2)
	var com := _producao()
	sim.set_house_model("")
	var sem := _producao()
	for i in com.size():
		assert_true(com[i] > sem[i] * 1.7, "%d: %f -> %f" % [i, sem[i], com[i]])


func test_foco_em_codigo_acelera_o_treino() -> void:
	var m := _automatizar(2)
	var geral := AutomationSystem.output_mult(sim, "training")
	m.focus = "codigo"
	assert_true(AutomationSystem.output_mult(sim, "training") > geral)


func test_modelo_inseguro_erra_mais() -> void:
	var m := _automatizar(2)
	var erro := AutomationSystem.error_points(sim, "research")
	assert_almost_eq(erro, 6.0, 0.01)
	var chance := ResearchSystem.success_chance(sim, "state_space")
	m.safety = 100.0
	assert_almost_eq(AutomationSystem.error_points(sim, "research"), 0.0, 0.0001)
	assert_almost_eq(ResearchSystem.success_chance(sim, "state_space") - chance, 0.06, 0.001)


func test_quem_delega_aprende_menos() -> void:
	_automatizar(2)
	var e: Dictionary = PeopleSystem.team(sim, "research")[0]
	var com := TeamSystem.growth_per_month(sim, e)
	sim.set_autonomy("research", 0)
	assert_true(com < TeamSystem.growth_per_month(sim, e))


func test_avisa_uma_vez_a_fase_nova() -> void:
	_liberar()
	_modelo(135.0)
	var n := sim.state.notifications.size()
	AutomationSystem.tick_month(sim)
	AutomationSystem.tick_month(sim)
	assert_eq(sim.state.notifications.size(), n + 1)


func test_save_ida_e_volta_e_migracao() -> void:
	_automatizar(2)
	var volta := SaveSystem.load_from_text(SaveSystem.to_text(sim), data)
	assert_true(volta.ok)
	assert_eq(volta.sim.state.automation, sim.state.automation)
	assert_almost_eq(ResearchSystem.points_per_day(volta.sim), ResearchSystem.points_per_day(sim), 0.0001)
	var antigo: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	antigo.save_version = 16
	antigo.sim.state.erase("automation")
	var aberto := SaveSystem.load_from_text(JSON.stringify(antigo), data)
	assert_true(aberto.ok)
	assert_almost_eq(AutomationSystem.output_mult(aberto.sim, "training"), 1.0, 0.0001)
	assert_almost_eq(ComputeSystem.training_pflops(aberto.sim), ComputeSystem.total_pflops(aberto.sim) * aberto.sim.state.training_share, 0.01)
