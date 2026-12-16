extends TestCase
## Rivais com personalidade: arquétipos, caixa, falência, entrada, reação a
## preço e a lançamento, ramos exclusivos, papers e save.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func _rival(id: String) -> Dictionary:
	return data.get_item("rival", id)


func _st(id: String) -> Dictionary:
	return sim.state.rivals[id]


func _model(capability: float) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B",
		"capability": capability, "safety": 60.0, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(),
		"launched": false, "launch_date": ""}
	sim.state.models.append(m)
	return m


func test_arquetipos_carregam_e_todo_rival_tem_um() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("rival_archetype") >= 4)
	for r in data.get_all("rival"):
		assert_false(RivalSystem.archetype(sim, r).is_empty(), r.id)


func test_validacao_pega_arquetipo_inexistente() -> void:
	var reg := DataRegistry.new()
	reg.load_dir("res://data")
	reg._items["rival"]["helix"].archetype = "nao_existe"
	reg.validate_references()
	assert_true("\n".join(reg.errors).contains("nao_existe"), "\n".join(reg.errors))


func test_rival_com_entrada_so_aparece_na_data() -> void:
	assert_false(sim.state.rivals.has("kairo"), "kairo entra só em 2019")
	assert_true(sim.state.rivals.has("helix"))
	RivalSystem.tick_month(sim, SimDate.new(2019, 3, 1))
	assert_false(sim.state.rivals.has("kairo"))
	RivalSystem.tick_month(sim, SimDate.new(2019, 4, 1))
	assert_true(sim.state.rivals.has("kairo"))
	assert_true(sim.state.notifications.back().message.contains("Kairo"))


func test_startup_sem_caixa_quebra_e_sai_do_mercado() -> void:
	var date := SimDate.new(2018, 1, 1)
	var vanta := _rival("vanta")
	RivalSystem.release(sim, vanta, _st("vanta"), date)
	_st("vanta").cash = -50000000
	_st("vanta").last_raise = "2017-12-01"
	for i in 3:
		RivalSystem._finances(sim, vanta, _st("vanta"), date)
	assert_false(_st("vanta").alive)
	assert_false(RivalSystem.is_active(sim, "vanta"))
	for o in MarketSystem.offerings(sim, 1.0):
		assert_ne(o.lab_id, "vanta", "rival quebrado não vende")


func test_big_tech_nunca_quebra() -> void:
	var helix := _rival("helix")
	_st("helix").cash = -1000000000
	RivalSystem._finances(sim, helix, _st("helix"), SimDate.new(2018, 1, 1))
	assert_true(_st("helix").alive)
	assert_true(int(_st("helix").months_negative) <= 1)


func test_startup_corta_preco_quando_voce_ganha_mercado() -> void:
	var date := SimDate.new(2018, 1, 1)
	var vanta := _rival("vanta")
	RivalSystem.release(sim, vanta, _st("vanta"), date)
	var before := float(RivalSystem.latest_entry(sim, "vanta").price)
	sim.launch_model(_model(30.0).id)
	sim.state.api_price = before * 0.5
	sim.state.last_market = {"shares": {"player": 0.5, "vanta": 0.1}, "revenue": {}}
	RivalSystem._react_price(sim, vanta, _st("vanta"), date)
	var after := float(RivalSystem.latest_entry(sim, "vanta").price)
	assert_true(after < before, "%f < %f" % [after, before])
	var floor_price := MarketSystem.reference_price(sim, date) * float(RivalSystem.cfg(sim).price_floor_mult)
	assert_true(after >= floor_price - 0.01, "não passa do piso")


func test_preco_volta_ao_normal_sem_pressao() -> void:
	var date := SimDate.new(2018, 1, 1)
	var vanta := _rival("vanta")
	RivalSystem.release(sim, vanta, _st("vanta"), date)
	var entry := RivalSystem.latest_entry(sim, "vanta")
	entry.price = 0.01
	RivalSystem._react_price(sim, vanta, _st("vanta"), date)
	assert_true(float(entry.price) > 0.01)


func test_lancamento_melhor_faz_rival_antecipar() -> void:
	var due_before := str(_st("vanta").next_release)
	var helix_before := str(_st("helix").next_release)
	sim.launch_model(_model(9999.0).id)
	assert_true(str(_st("vanta").next_release) < due_before, "startup antecipa")
	assert_true(str(_st("helix").next_release) <= helix_before)
	assert_eq(float(_st("meridian").budget_boost), 1.0, "pesquisa aberta não reage")


func test_ramos_respeitam_exclusao_e_limite() -> void:
	var helix := _rival("helix")
	var techs := RivalSystem.techs_for(sim, helix, _st("helix"), SimDate.new(2032, 1, 1))
	var branches: Array = _st("helix").branches
	assert_true(branches.size() >= 1 and branches.size() <= int(RivalSystem.cfg(sim).max_branches), str(branches))
	for b in data.get_all("research_branch"):
		if b.id in branches:
			for ex in b.excludes:
				assert_false(ex in branches, "%s exclui %s" % [b.id, ex])
	for id in techs:
		var b := IdentitySystem.branch_of(sim, id)
		assert_true(b.is_empty() or b.id in branches, id)


func test_paper_de_rival_barateia_pesquisa() -> void:
	var tech: String = data.get_all("tech").filter(func(t): return not t.id in sim.state.researched)[0].id
	var before := ResearchSystem.cost_of(sim, tech)
	sim.state.rival_papers.append(tech)
	var after := ResearchSystem.cost_of(sim, tech)
	assert_almost_eq(after, before * (1.0 - float(RivalSystem.cfg(sim).paper_discount)), 0.5)


func test_save_preserva_rivais() -> void:
	sim.advance_months(14)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["rivals", "rival_papers", "leaderboard"]:
		assert_eq(JSON.stringify(JSON.parse_string(JSON.stringify(loaded.state.get(key)))),
			JSON.stringify(JSON.parse_string(JSON.stringify(sim.state.get(key)))), key)
	sim.advance_months(6)
	loaded.advance_months(6)
	assert_eq(JSON.stringify(JSON.parse_string(JSON.stringify(loaded.state.rivals))),
		JSON.stringify(JSON.parse_string(JSON.stringify(sim.state.rivals))), "segue igual depois de carregar")


func test_save_antigo_ganha_campos_novos() -> void:
	var d := sim.to_dict()
	d.state.rivals = {"helix": {"next_release": "2018-06-01", "releases": 0}}
	d.state.erase("rival_papers")
	var loaded := Simulation.from_dict(d, data)
	assert_true(loaded.state.rivals.helix.has("cash"), "campos novos já no carregamento, antes do primeiro mês")
	assert_true(loaded.state.rivals.helix.alive)
	for key in ["cash", "months_negative", "branches", "budget_boost", "last_raise"]:
		assert_true(loaded.state.rivals.helix.has(key), key)
	loaded.advance_months(1)
	assert_true(loaded.state.rivals.helix.has("cash"))
