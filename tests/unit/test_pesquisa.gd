extends TestCase
## Pesquisa em profundidade: áreas com nível, projetos com incerteza,
## pesquisadores por área e árvore até 2030.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 5)
	sim.open_jobs()


func _researcher(area: String, star: bool = false) -> Dictionary:
	var e := {"id": sim.state.new_id("p"), "name": "P", "team": "research", "trait": "", "star": star,
		"skills": {"research": 80, "data": 50, "engineering": 40, "safety": 40}, "specialty": "research",
		"salary": 1000, "morale": 70.0, "research_area": area}
	sim.state.employees.append(e)
	return e


func _force(success: float, breakthrough: float) -> void:
	sim.cfg.research.success_min = success
	sim.cfg.research.success_max = success
	sim.cfg.research.breakthrough_base = breakthrough
	sim.cfg.research.breakthrough_fit_bonus = 0.0


func _finish(tech_id: String) -> void:
	sim.state.research_queue = [tech_id]
	sim.state.research_progress[tech_id] = ResearchSystem.cost_of(sim, tech_id) - 0.001
	ResearchSystem.tick_day(sim)


func test_toda_tecnica_tem_area_e_nivel_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_eq(data.count("research_area"), 6)
	var last_year := 0
	for t in data.get_all("tech"):
		assert_false(data.get_item("research_area", t.category).is_empty(), t.id)
		last_year = maxi(last_year, int(t.unlock_year))
	assert_eq(last_year, 2030)


func test_area_invalida_e_erro() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"research_area","items":[{"id":"dados","name":"Dados"}]}""", "a.json")
	reg.load_text("""{"type":"tech","items":[{"id":"t","name":"T","category":"dadso","research_cost":1,"unlock_year":2017,"requires":[]}]}""", "t.json")
	reg.validate_references()
	assert_eq(reg.errors.size(), 1, "\n".join(reg.errors))


func test_nivel_da_area_sai_da_experiencia() -> void:
	assert_eq(ResearchSystem.area_level(sim, "treino"), 0)
	sim.state.area_xp["treino"] = 400.0
	assert_eq(ResearchSystem.area_level(sim, "treino"), 2)
	sim.state.area_xp["treino"] = 99999.0
	assert_eq(ResearchSystem.area_level(sim, "treino"), 5)


func test_tecnica_profunda_pede_nivel_na_area() -> void:
	sim.clock.date = SimDate.new(2023, 1, 1)
	sim.state.researched.append_array(["attention", "scaling_laws", "mixture_of_experts"])
	# Densidade extrema é nível 3 em arquitetura: precisa da área no nível 2.
	sim.state.area_xp["arquitetura"] = 60.0
	assert_eq(ResearchSystem.status(sim, "densidade_extrema"), ResearchSystem.Status.LOCKED_AREA)
	sim.state.area_xp["arquitetura"] = 710.0
	assert_eq(ResearchSystem.status(sim, "densidade_extrema"), ResearchSystem.Status.AVAILABLE)


func test_estrela_da_area_abre_um_nivel() -> void:
	sim.clock.date = SimDate.new(2023, 1, 1)
	sim.state.researched.append_array(["attention", "scaling_laws", "mixture_of_experts"])
	sim.state.area_xp["arquitetura"] = 60.0
	_researcher("arquitetura", true)
	assert_eq(ResearchSystem.effective_area_level(sim, "arquitetura"), 2)
	assert_eq(ResearchSystem.status(sim, "densidade_extrema"), ResearchSystem.Status.AVAILABLE)


func test_pesquisador_da_area_rende_mais() -> void:
	_researcher("dados")
	var other := ResearchSystem.points_per_day(sim, "treino")
	var same := ResearchSystem.points_per_day(sim, "dados")
	assert_almost_eq(same, other * (1.0 + float(sim.cfg.research.area_match_bonus)), 0.0001)
	assert_almost_eq(ResearchSystem.area_fit(sim, "dados"), 1.0, 0.0001)
	assert_almost_eq(ResearchSystem.area_fit(sim, "treino"), 0.0, 0.0001)


func test_custo_triplicado_pelo_multiplicador() -> void:
	assert_almost_eq(ResearchSystem.base_cost(sim, "attention"), 60.0 * float(sim.cfg.research.cost_mult), 0.001)


func test_falha_guarda_metade_e_melhora_a_chance() -> void:
	_researcher("arquitetura")
	var before := ResearchSystem.success_chance(sim, "attention")
	_force(0.0, 0.0)
	_finish("attention")
	assert_false("attention" in sim.state.researched)
	assert_eq(int(sim.state.research_attempts.get("attention", 0)), 1)
	assert_almost_eq(sim.state.research_progress.attention, ResearchSystem.cost_of(sim, "attention") * 0.5, 0.01)
	sim.cfg.research.success_max = 1.0
	sim.cfg.research.success_min = 0.0
	assert_true(ResearchSystem.success_chance(sim, "attention") > before, "tentativa seguinte tem mais chance")


func test_sucesso_soma_experiencia_e_zera_tentativas() -> void:
	_researcher("arquitetura")
	sim.state.research_attempts["attention"] = 2
	_force(1.0, 0.0)
	_finish("attention")
	assert_true("attention" in sim.state.researched)
	assert_false(sim.state.research_attempts.has("attention"))
	assert_almost_eq(float(sim.state.area_xp.arquitetura), 60.0, 0.001)
	assert_eq(ResearchSystem.area_level(sim, "arquitetura"), 1)


func test_descoberta_rende_experiencia_extra_e_holofote() -> void:
	_researcher("arquitetura")
	_force(1.0, 1.0)
	var spot := SpotlightSystem.value(sim)
	_finish("attention")
	assert_almost_eq(float(sim.state.area_xp.arquitetura), 60.0 * (1.0 + float(sim.cfg.research.breakthrough_xp_share)), 0.001)
	assert_true(SpotlightSystem.value(sim) > spot)


func test_chance_de_sucesso_sobe_com_nivel_e_equipe_da_area() -> void:
	sim.clock.date = SimDate.new(2020, 1, 1)
	sim.state.researched.append_array(["attention", "scaling_laws"])
	_researcher("treino")
	sim.cfg.research.success_max = 1.0
	var base := ResearchSystem.success_chance(sim, "multimodality")
	sim.state.employees[0].research_area = "arquitetura"
	var fit := ResearchSystem.success_chance(sim, "multimodality")
	sim.state.area_xp["arquitetura"] = 6000.0
	var deep := ResearchSystem.success_chance(sim, "multimodality")
	assert_true(fit > base and deep > fit, "%s < %s < %s" % [base, fit, deep])


func test_rivais_conhecem_tecnicas_profundas_mais_tarde() -> void:
	var t := data.get_item("tech", "reasoning_models")
	var unlock := SimDate.new(int(t.unlock_year), 1, 1)
	assert_false("reasoning_models" in ResearchSystem.known_by(sim, unlock, 0))
	var delay := int(sim.cfg.research.rival_months_per_tier) * (ResearchSystem.tier_of(t) - 1)
	var later := SimDate.new(int(t.unlock_year) + ceili(delay / 12.0), 1, 1)
	assert_true("reasoning_models" in ResearchSystem.known_by(sim, later, 0))


func test_candidatos_tem_area_de_pesquisa() -> void:
	for c in sim.state.candidates:
		assert_false(data.get_item("research_area", c.research_area).is_empty())


func test_save_da_versao_4_refaz_experiencia() -> void:
	sim.state.researched.append_array(["attention", "subword_tokens"])
	var save := SaveSystem.serialize(sim)
	save.save_version = 4
	save.sim.state.erase("area_xp")
	save.sim.state.erase("research_attempts")
	for c in save.sim.state.candidates:
		c.erase("research_area")
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_almost_eq(float(loaded.state.area_xp.arquitetura), 60.0, 0.001)
	assert_almost_eq(float(loaded.state.area_xp.dados), 80.0, 0.001)
	assert_true(loaded.state.research_attempts.is_empty())
	for c in loaded.state.candidates:
		assert_true(c.has("research_area"))
