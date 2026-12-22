extends TestCase
## Regras de UX da interface: pendências, progresso do treino e preferências.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	sim.open_jobs()


func after_each() -> void:
	Preferencias.path = Preferencias.PATH


func _textos() -> Array:
	return Pendencias.listar(sim).map(func(p): return p.texto)


func test_sem_rodada_seed_nao_ha_pendencia() -> void:
	assert_eq(Pendencias.listar(sim).size(), 0)


func test_comeco_da_partida_guia_os_primeiros_passos() -> void:
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	assert_true("Contrate a primeira pessoa" in _textos(), str(_textos()))
	assert_eq(sim.hire(sim.state.candidates[0].id, "research"), "")
	assert_true("Nenhuma GPU alugada" in _textos(), str(_textos()))
	assert_true("Escolha uma pesquisa" in _textos(), str(_textos()))
	assert_false("Contrate a primeira pessoa" in _textos(), "some depois de resolver")


func test_urgente_vem_primeiro_e_todo_painel_existe() -> void:
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	sim.state.pending_events.append({"key": "x", "event_id": data.get_all("world_event")[0].id, "created": "2017-01-01"})
	sim.state.cash = -1
	var lista := Pendencias.listar(sim)
	assert_eq(lista[0].nivel, Pendencias.URGENTE)
	assert_eq(lista[1].nivel, Pendencias.ATENCAO)
	var abas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0]) + [Pendencias.CONSTRUIR]
	for p in lista:
		assert_true(p.painel in abas, p.painel)


func test_lista_funciona_ao_longo_de_uma_partida() -> void:
	var bot := AutoPlayer.new("equilibrado")
	bot.act(sim)
	sim.month_closed.connect(bot.on_month_closed.bind(sim))
	var abas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0]) + [Pendencias.CONSTRUIR]
	var vistas := 0
	for i in 36:
		sim.advance_months(1)
		for p in Pendencias.listar(sim):
			vistas += 1
			assert_true(p.painel in abas, p.painel)
	sim.month_closed.disconnect(bot.on_month_closed)
	assert_true(vistas > 0)


func test_progresso_do_treino_usa_o_mais_atrasado() -> void:
	var job := {"compute_done": 100.0, "compute_needed": 100.0, "days": 60, "min_days": 240}
	assert_almost_eq(ModelSystem.progress(job), 0.25, 0.001)
	assert_true(ModelSystem.compute_pronto(job))
	job.compute_done = 10.0
	assert_almost_eq(ModelSystem.progress(job), 0.1, 0.001)
	assert_almost_eq(ModelSystem.progress({"compute_done": 5.0, "compute_needed": 10.0}), 0.5, 0.001)


## Um nível sem cor ou símbolo aparece no log como texto comum, sem gravidade.
func test_todo_nivel_usado_na_simulacao_tem_cor_e_simbolo() -> void:
	for level in UIKit.LEVEL_COLORS:
		assert_true(UIKit.LEVEL_SYMBOLS.has(level), level)
	var re := RegEx.create_from_string("sim\\.notify\\(.*\"([a-z]+)\"(, (true|false|gap == \"\"))?\\)\\s*$")
	var usados := {}
	for f in DirAccess.get_files_at("res://sim/systems"):
		if f.ends_with(".gd"):
			for line in FileAccess.get_file_as_string("res://sim/systems/" + f).split("\n"):
				var m := re.search(line)
				if m != null:
					usados[m.get_string(1)] = f
	assert_true(usados.size() >= 4, str(usados))
	for level in usados:
		assert_true(UIKit.LEVEL_COLORS.has(level), "%s em %s" % [level, usados[level]])


func test_escala_invalida_volta_ao_padrao() -> void:
	Preferencias.path = "user://teste_interface.cfg"
	assert_almost_eq(Preferencias.escala(), 1.0, 0.001)
	Preferencias.gravar("escala", 1.25)
	assert_almost_eq(Preferencias.escala(), 1.25, 0.001)
	Preferencias.gravar("escala", 9.0)
	assert_almost_eq(Preferencias.escala(), 1.0, 0.001)
	DirAccess.remove_absolute(Preferencias.path)


func test_sem_tela_a_confirmacao_roda_a_acao() -> void:
	var rodou := [false]
	UIKit.confirmer = Callable()
	UIKit.confirm("t", "x", "a", func(): rodou[0] = true)
	assert_true(rodou[0])
