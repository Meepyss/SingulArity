extends TestCase
## Começo da partida: configurações do mundo, lab sem equipe e vagas.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func test_partida_comeca_so_com_o_fundador() -> void:
	assert_eq(sim.state.employees.size(), 0)
	assert_eq(sim.state.candidates.size(), 0)
	sim.advance_months(2)
	assert_eq(sim.state.candidates.size(), 0, "sem vaga aberta ninguém aparece")


func test_contratar_e_o_primeiro_trabalho() -> void:
	sim.accept_funding("anjos")
	var textos := func(): return Pendencias.listar(sim).map(func(p): return p.texto)
	assert_eq(textos.call(), ["Abra as vagas do lab", "Crie seu fundador"])
	assert_eq(sim.open_jobs(), "")
	assert_eq(sim.state.candidates.size(), int(sim.cfg.people.candidate_pool_size), "chegam na hora")
	assert_eq(textos.call(), ["Contrate a primeira pessoa", "Crie seu fundador"])
	sim.hire(sim.state.candidates[0].id, "research")
	assert_true("Escolha uma pesquisa" in textos.call(), "o resto da lista aparece depois")


func test_pedir_uma_area_traz_mais_gente_dela() -> void:
	var contar := func(area: String) -> int:
		sim.state.jobs = {"area": area, "since": ""}
		return range(400).filter(func(_i): return PeopleSystem.generate_candidate(sim).specialty == "safety").size()
	var normal: int = contar.call("")
	var pedida: int = contar.call("safety")
	assert_true(pedida > normal * 1.5, "%d contra %d" % [pedida, normal])
	assert_true(pedida < 280, "ainda vem gente das outras áreas: %d" % pedida)
	assert_ne(sim.open_jobs("vendas"), "")


func test_trocar_de_area_nao_sorteia_a_lista_de_novo() -> void:
	sim.open_jobs()
	var antes := sim.state.candidates.map(func(c): return c.id)
	sim.open_jobs("research")
	assert_eq(sim.state.candidates.map(func(c): return c.id), antes)
	assert_eq(sim.state.jobs.area, "research")


func test_save_antigo_continua_com_vagas_abertas() -> void:
	sim.open_jobs()
	var d: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	d.save_version = 16
	d.sim.state.erase("jobs")
	var r := SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(r.ok, r.error)
	assert_true(PeopleSystem.jobs_open(r.sim))
	r.sim.advance_months(1)
	assert_true(r.sim.state.candidates.size() > 0)


func test_mundo_padrao_e_valido_e_igual_ao_balance() -> void:
	var d := WorldSetup.default_draft(data)
	assert_eq(WorldSetup.error(data, d), "")
	assert_eq(WorldSetup.seed_of(d), -1)
	var s := Simulation.create_new(data, 7, WorldSetup.overrides(data, d))
	assert_true(JSON.parse_string(JSON.stringify(s.cfg)) == JSON.parse_string(JSON.stringify(sim.cfg)), "o padrão do menu mudou o balance")


func test_configuracoes_do_mundo_valem_e_vao_para_o_save() -> void:
	var d := WorldSetup.default_draft(data)
	d.merge({"lab": " Órion ", "difficulty": "dura", "rivals": 3, "days": 5, "seed": "42"}, true)
	assert_eq(WorldSetup.error(data, d), "")
	assert_eq(WorldSetup.seed_of(d), 42)
	var s := Simulation.create_new(data, 42, WorldSetup.overrides(data, d))
	s = SaveSystem.load_from_text(SaveSystem.to_text(s), data).sim
	assert_eq(s.state.company_name, "Órion")
	assert_eq(int(s.cfg.clock.visible_days_per_month), 5)
	assert_eq(int(s.cfg.bankruptcy.grace_months), 1)
	s.state.cash = 1000000000
	s.advance_months(48)
	assert_eq(s.state.rivals.keys(), ["helix", "meridian", "vanta"], "os três de 2017; Kairo e Aegis não entram")


func test_limite_de_rivais_escolhe_quem_entra_primeiro() -> void:
	var ids := func(n: int) -> Array:
		var s := Simulation.create_new(data, 7, {"strategy.rivals.max_labs": n})
		return RivalSystem.in_game(s).map(func(r): return r.id)
	assert_eq(ids.call(2), ["helix", "meridian"])
	assert_eq(ids.call(4), ["helix", "kairo", "meridian", "vanta"])
	assert_eq(ids.call(6), data.get_all("rival").map(func(r): return r.id))


func test_toda_dificuldade_mexe_em_chaves_que_existem() -> void:
	for dif in WorldSetup.cfg(data).difficulties:
		for chave in dif.overrides:
			var no = sim.cfg
			for parte in str(chave).split("."):
				assert_true(no.has(parte), "%s: %s" % [dif.id, chave])
				no = no.get(parte, {})


func test_mundo_invalido_diz_o_que_corrigir() -> void:
	for ruim in [{"lab": "  "}, {"lab": "x".repeat(60)}, {"seed": "abc"}, {"seed": "-3"}, {"rivals": 1}, {"days": 11}, {"difficulty": "x"}]:
		var d := WorldSetup.default_draft(data)
		d.merge(ruim, true)
		assert_ne(WorldSetup.error(data, d), "", str(ruim))


func test_resumo_do_save_para_o_menu() -> void:
	var path := temp_dir().path_join("x.json")
	assert_eq(SaveSystem.peek(path), {})
	assert_eq(SaveSystem.save_to_file(sim, path), OK)
	var r := SaveSystem.peek(path)
	assert_eq([r.lab, r.date, r.cash, r.error], [sim.state.company_name, "2017-01-01", sim.state.cash, ""])
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{quebrado")
	f.close()
	assert_ne(SaveSystem.peek(path).error, "")
