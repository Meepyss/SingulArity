extends TestCase
## Simulação, save/load e reprodutibilidade.

var data: DataRegistry


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")


func test_partida_nova_usa_o_balance() -> void:
	var sim := Simulation.create_new(data, 42)
	sim.open_jobs()
	var cfg := data.get_config("balance")
	assert_eq(sim.state.cash, int(cfg.start_cash))
	assert_eq(sim.clock.date.to_iso(), "2017-01-01")
	assert_eq(sim.rng.master_seed, 42)


func test_overrides_do_balance() -> void:
	var sim := Simulation.create_new(data, 1, {"start_cash": 10, "start_year": 2020})
	sim.open_jobs()
	assert_eq(sim.state.cash, 10)
	assert_eq(sim.clock.date.year, 2020)


func test_tick_mensal_desconta_custos() -> void:
	var sim := Simulation.create_new(data, 1, {"start_cash": 1000, "campus.rent_mult": 100.0 / 12000.0})
	sim.open_jobs()
	var rows := []
	sim.month_closed.connect(func(r): rows.append(r))
	sim.advance_months(3)
	assert_eq(sim.state.cash, 700)
	assert_eq(rows.size(), 3)
	assert_eq(rows[0].month, "2017-01")
	assert_eq(rows[0].month_index, 0)
	assert_eq(rows[2].cash, 700)


func test_salvar_e_carregar_mantem_a_partida() -> void:
	var sim := Simulation.create_new(data, 99)
	sim.open_jobs()
	sim.advance_months(5)
	sim.rng.stream("market").randi()
	var path := temp_dir().path_join("slot.json")
	assert_eq(SaveSystem.save_to_file(sim, path), OK)

	var result := SaveSystem.load_from_file(path, data)
	assert_true(result.ok, result.error)
	var loaded: Simulation = result.sim
	assert_true(loaded.clock.date.equals(sim.clock.date))
	assert_eq(loaded.state.cash, sim.state.cash)
	assert_eq(loaded.rng.stream("market").randi(), sim.rng.stream("market").randi())


func test_partida_carregada_segue_igual_a_original() -> void:
	# A garantia central: salvar no meio e continuar dá o mesmo resultado
	# que nunca ter salvo.
	# Com um bot jogando, o teste cobre todos os sistemas (pessoas, compute,
	# pesquisa, treino, mercado e rivais), não só o relógio.
	var a := Simulation.create_new(data, 5)
	a.open_jobs()
	var bot_a := AutoPlayer.new()
	bot_a.act(a)
	a.month_closed.connect(bot_a.on_month_closed.bind(a))
	a.advance_months(14)
	var b: Simulation = SaveSystem.load_from_text(SaveSystem.to_text(a), data).sim
	var bot_b := AutoPlayer.new()
	b.month_closed.connect(bot_b.on_month_closed.bind(b))
	a.advance_months(10)
	b.advance_months(10)
	assert_true(a.state.models.size() > 0, "o bot deveria ter treinado algum modelo")
	var diffs := []
	_compare(_plain(a.to_dict()), _plain(b.to_dict()), "", diffs)
	assert_eq(diffs, [], "\n".join(diffs.slice(0, 10)))
	a.month_closed.disconnect(bot_a.on_month_closed)
	b.month_closed.disconnect(bot_b.on_month_closed)


## Passa por JSON para os dois lados terem os mesmos tipos (todo número vira float).
static func _plain(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d, "", true, true))


## Igualdade exata para textos, inteiros e decisões; floats podem diferir no
## último bit. Motivo: o String.to_float do Godot 4.6 não arredonda certo e
## ~27% dos doubles voltam do JSON com 1 ulp de diferença (testado com 10 mil
## valores). A diferença fica nessa escala e não muda nenhuma decisão do jogo.
static func _compare(x, y, path: String, out: Array) -> void:
	if typeof(x) != typeof(y):
		out.append("%s: tipos diferentes" % path)
	elif x is Dictionary:
		for k in x:
			if not y.has(k):
				out.append("%s/%s ausente" % [path, k])
			else:
				_compare(x[k], y[k], "%s/%s" % [path, k], out)
		if x.size() != y.size():
			out.append("%s: chaves a mais" % path)
	elif x is Array:
		if x.size() != y.size():
			out.append("%s: tamanho %d vs %d" % [path, x.size(), y.size()])
		for i in mini(x.size(), y.size()):
			_compare(x[i], y[i], "%s/%d" % [path, i], out)
	elif x is float:
		if absf(x - y) > 1e-9 * maxf(1.0, absf(x)):
			out.append("%s: %s vs %s" % [path, x, y])
	elif x != y:
		out.append("%s: %s vs %s" % [path, x, y])


func test_dinheiro_volta_como_int_depois_de_carregar() -> void:
	var sim := Simulation.create_new(data, 3)
	sim.open_jobs()
	sim.accept_funding("anjos")
	sim.hire(sim.state.candidates[0].id, "research")
	sim.rent_compute("k1", 2)
	sim.advance_months(1)
	var loaded: Simulation = SaveSystem.load_from_text(SaveSystem.to_text(sim), data).sim
	assert_eq(typeof(loaded.state.employees[0].salary), TYPE_INT)
	assert_eq(typeof(loaded.state.clusters[0].monthly_cost), TYPE_INT)
	assert_eq(typeof(loaded.state.statements[0].net_income), TYPE_INT)


func test_save_da_fase_0_migra() -> void:
	var v1 := {"save_version": 1, "sim": {
		"clock": {"date": "2017-03-01", "start_date": "2017-01-01", "speed_index": 0},
		"state": {"company_name": "Antigo", "cash": 4700000, "monthly_fixed_costs": 150000},
		"rng": {"master_seed": 7, "streams": {}},
	}}
	var result := SaveSystem.load_from_text(JSON.stringify(v1), data)
	assert_true(result.ok, result.error)
	var sim: Simulation = result.sim
	assert_eq(sim.state.cash, 4700000)
	assert_eq(sim.state.rivals.size(), 3, "rivais criados na migração")
	sim.advance_months(2)
	assert_eq(sim.state.statements.size(), 2)


func test_save_atomico_mantem_backup() -> void:
	var sim := Simulation.create_new(data, 1)
	sim.open_jobs()
	var path := temp_dir().path_join("slot.json")
	SaveSystem.save_to_file(sim, path)
	SaveSystem.save_to_file(sim, path)
	assert_true(FileAccess.file_exists(path + ".bak"))
	assert_false(FileAccess.file_exists(path + ".tmp"))


func test_versoes_de_save() -> void:
	assert_false(SaveSystem.migrate({}).ok, "sem versão")
	var future := SaveSystem.migrate({"save_version": SaveSystem.CURRENT_SAVE_VERSION + 1})
	assert_false(future.ok)
	assert_true(future.error.contains("mais nova"))
	assert_true(SaveSystem.migrate({"save_version": SaveSystem.CURRENT_SAVE_VERSION, "sim": {}}).ok)


func test_save_corrompido_nao_quebra() -> void:
	assert_false(SaveSystem.load_from_text("{{{", data).ok)
	assert_false(SaveSystem.load_from_text("{\"save_version\":1,\"sim\":{}}", data).ok)
	assert_false(SaveSystem.load_from_file("user://nao_existe.json", data).ok)
