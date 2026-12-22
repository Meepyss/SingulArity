extends TestCase
## Projetos em paralelo e os produtos que saem deles.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 31)
	sim.state.cash = 50000000
	sim.clock.date = SimDate.new(2021, 3, 1)
	sim.state.spotlight["player"] = 50.0


func _pessoa(equipe: String = "product", nota: int = 70) -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"team": equipe, "trait": "resiliente", "wish": "", "hired": "2021-01-01", "star": false,
		"skills": {"research": nota, "engineering": nota, "data": nota, "safety": nota}, "morale": 70.0}, true)
	sim.state.employees.append(p)
	return p


func _modelo(capacidade: float, foco: String = "generalista") -> void:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": capacidade, "safety": 50.0,
		"inference_cost": 0.01, "techs": [], "trained": "2021-01-01", "launched": true, "launch_date": "2021-01-01", "stage": "pronto", "focus": foco}
	sim.state.models.append(m)
	sim.state.active_model_id = m.id


func _entregar(spec: Dictionary) -> void:
	assert_eq(sim.start_project(spec), "")
	var p: Dictionary = sim.state.projects[-1]
	p.done = float(p.work)
	p.fit_sum = float(p.work) * 70.0
	ProjectSystem.tick_day(sim)


func _produto(tipo: String = "tradutor", recursos: Array = []) -> Dictionary:
	_entregar({"kind": "novo", "target": tipo, "features": recursos, "people": [_pessoa().id]})
	return sim.state.products[-1]


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))


func test_quem_entra_sai_da_equipe_e_volta_na_entrega() -> void:
	var a := _pessoa("research")
	var antes := ResearchSystem.points_per_day(sim)
	assert_true(antes > 0.0)
	assert_eq(sim.start_project({"kind": "interno", "target": "ferramentas", "people": [a.id]}), "")
	assert_eq(ResearchSystem.points_per_day(sim), 0.0)
	sim.state.projects[0].done = 1000.0
	ProjectSystem.tick_day(sim)
	assert_true(sim.state.projects.is_empty())
	assert_eq(a.project, "")
	assert_true(ResearchSystem.points_per_day(sim) > antes, "a ferramenta acelera a pesquisa")


func test_projetos_correm_em_paralelo_ate_o_limite() -> void:
	for alvo in ["ferramentas", "esteira", "bateria", "demo"]:
		assert_eq(sim.start_project({"kind": "interno", "target": alvo, "people": [_pessoa().id]}), "")
	assert_ne(sim.start_project({"kind": "novo", "target": "tradutor"}), "")
	ProjectSystem.tick_day(sim)
	assert_true(sim.state.projects.all(func(p): return p.done > 0.0))


func test_projeto_sem_gente_nao_anda() -> void:
	sim.start_project({"kind": "interno", "target": "demo"})
	ProjectSystem.tick_day(sim)
	assert_eq(sim.state.projects[0].done, 0.0)
	assert_eq(ProjectSystem.eta_days(sim, sim.state.projects[0]), -1)


func test_gente_a_mais_ajuda_cada_vez_menos() -> void:
	var gente := []
	var ganhos := []
	for i in 3:
		gente.append(_pessoa())
		ganhos.append(ProjectSystem.output_of(sim, gente))
	assert_true(ganhos[1] > ganhos[0] and ganhos[2] > ganhos[1])
	assert_true(ganhos[1] < ganhos[0] * 2.0)


func test_lider_nao_entra_e_quem_esta_em_projeto_nao_lidera() -> void:
	var a := _pessoa()
	var b := _pessoa()
	sim.set_team_leader("product", a.id)
	assert_ne(sim.start_project({"kind": "interno", "target": "demo", "people": [a.id]}), "")
	assert_true(sim.state.projects.is_empty(), "erro não deixa projeto pela metade")
	assert_eq(sim.start_project({"kind": "interno", "target": "demo", "people": [b.id]}), "")
	assert_ne(sim.set_team_leader("product", b.id), "")


func test_ritmo_troca_prazo_por_qualidade() -> void:
	var gente := [_pessoa()]
	var conta := {}
	for r in ["rapido", "normal", "caprichado"]:
		conta[r] = ProjectSystem.forecast(sim, {"kind": "novo", "target": "tradutor", "pace": r}, ProjectSystem.work_for(sim, "novo", "tradutor", [], r), gente)
	assert_true(conta.rapido.days < conta.normal.days and conta.normal.days < conta.caprichado.days)
	assert_true(conta.rapido.quality < conta.normal.quality and conta.normal.quality < conta.caprichado.quality)


func test_previsao_bate_com_a_entrega() -> void:
	var a := _pessoa()
	TeamSystem.refresh(sim)
	CampusSystem.refresh(sim)
	var spec := {"kind": "novo", "target": "tradutor", "pace": "normal", "features": ["memoria"], "people": [a.id]}
	var conta := ProjectSystem.forecast(sim, spec, ProjectSystem.work_for(sim, "novo", "tradutor", ["memoria"], "normal"), [a])
	sim.start_project(spec)
	assert_eq(ProjectSystem.eta_days(sim, sim.state.projects[0]), conta.days)
	for i in conta.days:
		assert_eq(sim.state.products.size(), 0)
		ProjectSystem.tick_day(sim)
	assert_almost_eq(sim.state.products[0].quality, conta.quality, 0.1)


func test_produto_espera_modelo_e_lancamento() -> void:
	var p := _produto()
	assert_ne(sim.launch_product(p.id, 8.0), "", "sem modelo")
	_modelo(60.0)
	assert_eq(sim.launch_product(p.id, 8.0), "")
	assert_eq(sim.state.month_acc.products, 60000)
	assert_ne(sim.launch_product(p.id, 8.0), "")


func test_receita_entra_na_dre_e_consome_compute() -> void:
	_modelo(60.0)
	sim.state.clusters.append({"id": "c1", "gpu_id": data.get_all("gpu")[0].id, "name": "T", "qty": 100, "pflops_each": 1.0, "monthly_cost": 0})
	sim.state.training_share = 0.0
	var p := _produto()
	sim.launch_product(p.id, 8.0)
	sim.advance_months(3)
	assert_true(p.users > 0.0)
	var dre: Dictionary = sim.state.statements[-1]
	assert_true(dre.software_revenue > 0)
	assert_eq(int(dre.revenue), int(dre.api_revenue) + int(dre.chat_revenue) + int(dre.enterprise_revenue) + int(dre.software_revenue))
	assert_almost_eq(ProductSystem.reserved_tokens(sim), float(p.users) * 0.5, 0.01)


func test_preco_qualidade_e_recursos_mudam_o_publico() -> void:
	_modelo(60.0)
	var p := _produto()
	var hoje := sim.clock.date
	var base := ProjectSystem.target_users(sim, p, 8.0, hoje)
	assert_true(ProjectSystem.target_users(sim, p, 16.0, hoje) < base)
	p.quality += 20.0
	assert_true(ProjectSystem.target_users(sim, p, 8.0, hoje) > base)
	p.quality -= 20.0
	p.features = ["gratuito"]
	assert_true(ProjectSystem.target_users(sim, p, 8.0, hoje) > base)
	assert_true(ProjectSystem.revenue_per_user(sim, p, 8.0) < 8.0)


func test_versao_nova_renova_e_cobra_so_o_recurso_que_entra() -> void:
	_modelo(60.0)
	var p := _produto("tradutor", ["memoria"])
	sim.launch_product(p.id, 8.0)
	assert_almost_eq(ProjectSystem.work_for(sim, "versao", p.id, ["memoria"], "normal"), 150 * 0.35, 0.01)
	assert_almost_eq(ProjectSystem.work_for(sim, "versao", p.id, ["leve"], "normal"), 150 * 0.55, 0.01)
	sim.clock.date = SimDate.new(2023, 3, 1)
	assert_true(ProjectSystem.staleness(sim, p) > 0.0)
	_entregar({"kind": "versao", "target": p.id, "features": ["leve"], "people": [_pessoa().id]})
	assert_eq([p.version, p.features, ProjectSystem.staleness(sim, p)], [2, ["leve"], 0.0])


func test_encerrar_devolve_a_gente_da_versao() -> void:
	_modelo(60.0)
	var p := _produto()
	sim.launch_product(p.id, 8.0)
	p.users = 1000.0
	var a := _pessoa()
	sim.start_project({"kind": "versao", "target": p.id, "people": [a.id]})
	var antes := ReputationSystem.value(sim, "public")
	assert_eq(sim.retire_product(p.id), "")
	assert_eq(a.project, "")
	assert_true(sim.state.projects.is_empty() and sim.state.products.is_empty())
	assert_true(ReputationSystem.value(sim, "public") < antes)


func test_projeto_interno_tem_nivel_maximo() -> void:
	for i in 3:
		_entregar({"kind": "interno", "target": "bateria", "people": [_pessoa().id]})
	assert_almost_eq(ProjectSystem.bonus(sim, "safety"), 6.0, 0.001)
	assert_ne(sim.start_project({"kind": "interno", "target": "bateria"}), "")


func test_recursos_invalidos() -> void:
	assert_ne(sim.start_project({"kind": "novo", "target": "tradutor", "features": ["memoria", "memoria"]}), "")
	assert_ne(sim.start_project({"kind": "novo", "target": "tradutor", "features": ["memoria", "leve", "gratuito", "protecao"]}), "")
	assert_ne(sim.start_project({"kind": "novo", "target": "operador"}), "", "só em 2023")


func test_todo_recurso_ganha_e_paga() -> void:
	for f in data.get_all("product_feature"):
		assert_true(f.gains != "" and f.pays != "" and f.work > 0.0, f.id)


func test_save_vai_e_volta() -> void:
	_modelo(60.0)
	var p := _produto("tradutor", ["memoria"])
	sim.launch_product(p.id, 8.0)
	sim.start_project({"kind": "interno", "target": "demo", "people": [_pessoa().id]})
	ProjectSystem.tick_day(sim)
	var r := SaveSystem.load_from_text(SaveSystem.to_text(sim), data)
	assert_true(r.ok, r.error)
	for campo in ["projects", "products", "internal", "projects_done"]:
		assert_eq(r.sim.state.get(campo), sim.state.get(campo), campo)


func test_save_anterior_abre_sem_projetos() -> void:
	_pessoa()
	var save: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	save.save_version = 15
	for campo in ["projects", "products", "internal", "projects_done"]:
		save.sim.state.erase(campo)
	var r := SaveSystem.load_from_text(JSON.stringify(save), data)
	assert_true(r.ok, r.error)
	assert_true(r.sim.state.projects.is_empty())
	assert_eq(PeopleSystem.available(r.sim, "product").size(), 1)
