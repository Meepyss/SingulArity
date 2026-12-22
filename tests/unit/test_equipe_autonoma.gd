extends TestCase
## Equipe autônoma e estações de agentes: com pouca gente ou nenhuma.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 23)
	sim.state.cash = 5000000000
	sim.clock.date = SimDate.new(2028, 3, 1)
	sim.state.clusters.append({"id": "c", "gpu_id": "h4", "name": "H", "qty": 1000, "pflops_each": 200.0, "monthly_cost": 0, "since": "2025-01-01"})
	sim.state.campus.office = CampusSystem.offices(sim)[-1].id


func _pessoa(equipe: String) -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"team": equipe, "trait": "resiliente", "wish": "", "hired": "2025-01-01", "star": false, "research_area": "dados",
		"skills": {"research": 60, "engineering": 60, "data": 60, "safety": 60}, "morale": 70.0}, true)
	sim.state.employees.append(p)
	return p


func _modelo(extra: Dictionary = {}) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": 210.0, "safety": 60.0, "gap": 0.0,
		"inference_cost": 5.0, "techs": [], "trained": "2028-01-01", "launched": false, "launch_date": "", "stage": "pronto", "focus": "generalista"}
	m.merge(extra, true)
	sim.state.models.append(m)
	return m


## Pesquisa autônoma já adaptada, com o número de pessoas e de estações dado.
func _autonoma(pessoas: int, estacoes: int, extra: Dictionary = {}) -> void:
	sim.state.researched.append_array(["tool_use", "code_assistants", "computer_use", "agent_orchestration"])
	for i in pessoas:
		_pessoa("research")
	assert_eq(sim.set_house_model(_modelo(extra).id), "")
	assert_eq(sim.set_autonomy("research", 4), "")
	for i in estacoes:
		assert_eq(sim.add_station("research"), "")
	assert_eq(sim.set_internal_share(0.5), "")
	for i in 400:
		AutomationSystem.tick_day(sim)


func test_so_gente_rende_quase_sete_vezes() -> void:
	_autonoma(2, 0)
	assert_eq(AutomationSystem.coverage(sim), 1.0)
	assert_almost_eq(AutomationSystem.output_mult(sim, "research"), 6.9, 0.1)


func test_equipe_vazia_com_estacao_rende_a_velocidade_do_modelo() -> void:
	_autonoma(0, 1)
	assert_true(AutomationSystem.is_unmanned(sim, "research"))
	assert_almost_eq(AutomationSystem.output_mult(sim, "research"), AutomationSystem.speed_of(sim, "research", 4), 0.01)
	assert_true(ResearchSystem.points_per_day(sim) > 0.0)


func test_estacao_so_funciona_na_equipe_autonoma() -> void:
	_autonoma(0, 1)
	assert_eq(sim.set_autonomy("research", 3), "")
	assert_false(AutomationSystem.staffed(sim, "research"))
	assert_eq(ResearchSystem.points_per_day(sim), 0.0)


func test_gente_por_perto_deixa_mais_lento_e_corta_erro_compute_e_lacuna() -> void:
	_autonoma(0, 1)
	var antes := {"mult": AutomationSystem.output_mult(sim, "research"), "erro": AutomationSystem.error_points(sim, "research"),
		"compute": AutomationSystem.compute_need(sim), "lacuna": AuditSystem.gap_change(sim)}
	_pessoa("research")
	_pessoa("research")  # duas pessoas acompanham os quatro postos
	assert_eq(AutomationSystem.alone(sim, "research", 4), 0)
	assert_true(AutomationSystem.output_mult(sim, "research") < antes.mult)
	assert_almost_eq(AutomationSystem.error_points(sim, "research"), antes.erro / 2.0, 0.01)
	assert_true(AutomationSystem.compute_need(sim) < antes.compute)
	assert_almost_eq(AuditSystem.gap_change(sim), antes.lacuna / 2.0, 0.01)


func test_equipe_vazia_abre_lacuna_e_pede_revisao() -> void:
	_autonoma(0, 2)
	assert_true(AuditSystem.at_risk(sim))
	assert_true(AuditSystem.need(sim) > 0.0)


func test_treino_sem_ninguem_comeca_e_sai_menos_seguro() -> void:
	_autonoma(0, 1)
	assert_true(ModelSystem.training_speed(sim) == 0.0)
	assert_eq(sim.set_autonomy("training", 4), "")
	assert_eq(sim.add_station("training"), "")
	assert_eq(ModelSystem.training_speed(sim), 0.0, "a equipe ainda não se adaptou")
	for i in 400:
		AutomationSystem.tick_day(sim)
	assert_true(ModelSystem.training_speed(sim) > 0.0)
	assert_almost_eq(float(ModelSystem.team_quality(sim).safety_skill), 30.0, 0.01)


func test_sem_compute_a_equipe_vazia_para() -> void:
	_autonoma(0, 1)
	sim.set_internal_share(0.0)
	assert_false(AutomationSystem.staffed(sim, "research"))


func test_pouco_compute_rende_pouco_com_ou_sem_gente() -> void:
	_autonoma(0, 2)
	sim.set_autonomy("training", 4)
	sim.add_station("training")
	for i in 400:
		AutomationSystem.tick_day(sim)
	var treino := ModelSystem.training_speed(sim)
	var pesquisa := ResearchSystem.points_per_day(sim)
	sim.set_internal_share(AutomationSystem.compute_need(sim) * 0.01 / ComputeSystem.total_pflops(sim))
	assert_almost_eq(AutomationSystem.coverage(sim), 0.01, 0.001)
	assert_true(ModelSystem.training_speed(sim) < treino * 0.02, "treino vazio: %s de %s" % [ModelSystem.training_speed(sim), treino])
	assert_true(ResearchSystem.points_per_day(sim) < pesquisa * 0.02)
	_pessoa("research")
	assert_true(AutomationSystem.output_mult(sim, "research") < 2.5, "a pessoa não herda a velocidade de posto parado")


func test_estacao_comprada_no_construir_escolhe_a_equipe_autonoma() -> void:
	_autonoma(1, 0)
	var lugar := CampusSystem.find_spot(sim, "estacao_agentes")
	assert_eq(sim.buy_item("estacao_agentes", lugar.x, lugar.z), "")
	var it: Dictionary = sim.state.campus.items[-1]
	assert_eq(it.team, "research")
	assert_eq(sim.assign_station(it.id, "product"), "")
	assert_eq(AutomationSystem.posts(sim, "product"), 4)
	assert_ne(sim.assign_station(it.id, "safety"), "", "a Segurança não tem agentes")
	assert_ne(sim.assign_station(sim.state.campus.items[0].id, "product"), "", "mesa não é estação")


func test_estacao_precisa_da_tecnica() -> void:
	assert_ne(sim.add_station("research"), "")


func test_foco_em_agentes_acelera_da_equipe_mista_em_diante() -> void:
	_autonoma(1, 0, {"focus": "agentes"})
	assert_almost_eq(AutomationSystem.speed_of(sim, "research", 4), 25.0, 0.01)
	assert_true(AutomationSystem.speed_of(sim, "research", 2) < 6.0 * 1.5 + 0.01)


func test_mesa_de_supervisao_ajuda_a_seguranca() -> void:
	_pessoa("safety")
	var antes := AuditSystem.power(sim)
	var lugar := CampusSystem.find_spot(sim, "mesa_supervisao")
	assert_eq(sim.buy_item("mesa_supervisao", lugar.x, lugar.z), "")
	assert_almost_eq(AuditSystem.power(sim), antes * 1.25, 0.01)


func test_campus_acende_a_estacao_que_trabalha() -> void:
	_autonoma(0, 1)
	var luz := func(): return PlantaCampus.montar(sim).pecas["estacao_agentes"].dados[0]
	assert_eq(luz.call(), Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA))
	sim.set_autonomy("research", 0)
	assert_eq(luz.call(), Pecas.variacao(3, 0, 0, Pecas.Luz.APAGADA))


func test_save_antigo_ganha_a_equipe_da_estacao() -> void:
	var d := SaveSystem.serialize(sim)
	d.save_version = 20
	for it in d.sim.state.campus.items:
		it.erase("team")
	var volta: Simulation = Simulation.from_dict(SaveSystem.migrate(d).data.sim, data)
	assert_true(volta.state.campus.items.all(func(it): return it.team == ""))
