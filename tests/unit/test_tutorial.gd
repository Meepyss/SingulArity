extends TestCase
## Tutorial guiado: roteiro, ordem dos passos, volta atrás, save e guias das abas.
## Quem joga o tutorial inteiro pela tela é tools/tutorial_smoke.gd.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func _passo() -> String:
	Roteiro.avancar(sim)
	return Roteiro.atual(sim).get("id", "")


func _comecar_lab() -> void:
	sim.accept_funding("anjos")
	sim.open_jobs()
	for i in Roteiro.PESQUISADORES:
		sim.hire(sim.state.candidates[0].id, "research")
	for id in sim.cfg.training.required_techs:
		sim.enqueue_research(id)


func test_roteiro_e_valido() -> void:
	assert_eq(data.errors, [] as Array[String])
	var ids := Roteiro.passos(data).map(func(p): return p.id)
	assert_true(ids.size() > 0)
	var janelas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0]) + ["Construir", "Pessoa", "Precisa de você"]
	for p in Roteiro.passos(data):
		assert_true(p.goal in Roteiro.METAS, "%s: meta %s" % [p.id, p.goal])
		assert_true(p.text.length() <= 240, "%s: texto longo demais para o card (%d)" % [p.id, p.text.length()])
		for n in p.get("needs", []):
			assert_true(ids.find(n) in range(ids.find(p.id)), "%s depende de %s, que não vem antes" % [p.id, n])
		for t in p.targets:
			if str(t).get_slice(":", 0) in ["painel", "dock"]:
				assert_true(t.get_slice(":", 1).get_slice("/", 0) in janelas, "%s: alvo %s" % [p.id, t])


func test_desligado_por_padrao() -> void:
	assert_eq(_passo(), "")
	assert_false(Roteiro.ligado(sim))


func test_passo_se_cumpre_pelo_estado_da_partida() -> void:
	Roteiro.comecar(sim)
	assert_eq(_passo(), "fundador")
	sim.accept_funding("anjos")
	assert_eq(_passo(), "vagas")
	sim.open_jobs()
	assert_eq(_passo(), "pesquisadores")


func test_ligar_no_meio_da_partida_pula_o_que_ja_foi_feito() -> void:
	_comecar_lab()
	Roteiro.comecar(sim)
	assert_eq(_passo(), "relogio")


func test_leitura_espera_o_botao() -> void:
	_comecar_lab()
	sim.clock.set_paused(false)
	Roteiro.comecar(sim)
	assert_eq(_passo(), "caixa")
	sim.clock.advance_day()
	assert_eq(_passo(), "caixa")
	Roteiro.entendi(sim)
	assert_eq(_passo(), "avisos")


func test_passo_desfeito_volta_a_aparecer() -> void:
	_comecar_lab()
	sim.set_tutorial("esperar_pesquisa")
	assert_eq(_passo(), "esperar_pesquisa")
	sim.dequeue_research(sim.state.research_queue[0])
	assert_eq(_passo(), "fila", "a fila esvaziou")
	sim.fire(sim.state.employees[0].id)
	assert_eq(_passo(), "pesquisadores", "a pessoa saiu")


## A primeira técnica pronta sobe a área de nível. Com a outra na fila, o relógio
## não pode parar: o card manda esperar, e parado o passo 9 nunca se cumpre.
func test_espera_da_pesquisa_nao_para_entre_as_tecnicas() -> void:
	_comecar_lab()
	sim.set_tutorial("esperar_pesquisa")
	sim.clock.set_paused(false)
	var primeira: String = sim.state.research_queue[0]
	for i in 400:
		if primeira in sim.state.researched:
			break
		sim.clock.advance_day()
	assert_true(primeira in sim.state.researched)
	assert_true(sim.state.area_xp.values().any(func(xp): return xp >= 50.0), "a área subiu de nível")
	assert_false(sim.state.notifications.any(func(n): return n.pause and "chegou ao nível" in n.message))
	assert_eq(_passo(), "esperar_pesquisa")


func test_area_que_sobe_com_a_fila_vazia_para_o_relogio() -> void:
	_comecar_lab()
	while sim.state.research_queue.size() > 1:
		sim.dequeue_research(sim.state.research_queue[-1])
	sim.clock.set_paused(false)
	for i in 400:
		if sim.state.research_queue.is_empty():
			break
		sim.clock.advance_day()
	assert_true(sim.state.notifications.any(func(n): return n.pause and "chegou ao nível" in n.message))


func test_espera_parada_diz_por_que_e_quanto_falta() -> void:
	_comecar_lab()
	sim.set_tutorial("esperar_pesquisa")
	sim.clock.set_paused(false)
	var nome: String = data.get_item("tech", sim.state.research_queue[0]).name
	assert_false("relógio" in Roteiro.andamento(sim, Roteiro.atual(sim)))
	assert_true(nome in Roteiro.andamento(sim, Roteiro.atual(sim)))
	sim.notify("Lab novo.", "rival", true)
	assert_true("O relógio parou: Lab novo." in Roteiro.andamento(sim, Roteiro.atual(sim)))


func test_fim_desliga() -> void:
	sim.set_tutorial(Roteiro.passos(data)[-1].id)
	Roteiro.entendi(sim)
	assert_false(Roteiro.ligado(sim))


func test_save_guarda_o_passo_e_save_antigo_abre_desligado() -> void:
	sim.set_tutorial("caixa")
	assert_eq(SaveSystem.load_from_text(SaveSystem.to_text(sim), data).sim.state.tutorial, "caixa")
	var d: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	d.save_version = 21
	d.sim.state.erase("tutorial")
	var r := SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.tutorial, "")


func test_guias_tem_texto_e_numeros_que_existem() -> void:
	var re := RegEx.create_from_string("\\{(cfg|pct):([A-Za-z0-9_.]+)\\}")
	for g in data.get_all("tab_guide"):
		assert_true(g.points.size() > 0, g.id)
		for p in g.points:
			assert_true(p.title != "" and p.text != "", g.id)
			for m in re.search_all(p.text):
				assert_true(Glossary.lookup(sim.cfg, m.get_string(2)) is float, "%s: %s" % [g.id, m.get_string(0)])
