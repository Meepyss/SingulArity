extends TestCase
## Simulação, save/load e reprodutibilidade.

var data: DataRegistry


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")


func test_partida_nova_usa_o_balance() -> void:
	var sim := Simulation.create_new(data, 42)
	var cfg := data.get_config("balance")
	assert_eq(sim.state.cash, int(cfg.start_cash))
	assert_eq(sim.clock.date.to_iso(), "2017-01-01")
	assert_eq(sim.rng.master_seed, 42)


func test_overrides_do_balance() -> void:
	var sim := Simulation.create_new(data, 1, {"start_cash": 10, "start_year": 2020})
	assert_eq(sim.state.cash, 10)
	assert_eq(sim.clock.date.year, 2020)


func test_tick_mensal_desconta_custos() -> void:
	var sim := Simulation.create_new(data, 1, {"start_cash": 1000, "monthly_fixed_costs": 100})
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
	var a := Simulation.create_new(data, 5)
	a.advance_months(2)
	var b: Simulation = SaveSystem.load_from_text(JSON.stringify(SaveSystem.serialize(a)), data).sim
	a.advance_months(4)
	b.advance_months(4)
	assert_eq(JSON.stringify(b.to_dict()), JSON.stringify(a.to_dict()))


func test_save_atomico_mantem_backup() -> void:
	var sim := Simulation.create_new(data, 1)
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
