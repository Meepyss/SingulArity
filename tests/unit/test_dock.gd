extends TestCase
## Grupos do dock: toda aba tem um lugar só, e o resumo acompanha a partida.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func test_toda_aba_tem_um_lugar_e_um_so() -> void:
	var dock: GDScript = load("res://ui/dock.gd")
	var no_dock: Array = dock.CONSULTA.duplicate()
	for g in dock.GRUPOS:
		no_dock.append_array(g[2])
	var abas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0])
	no_dock.sort()
	abas.sort()
	assert_eq(no_dock, abas)


func test_resumo_acompanha_a_partida() -> void:
	var dock: GDScript = load("res://ui/dock.gd")
	assert_eq(dock.resumo(sim, "Lab"), "Só você")
	assert_eq(dock.resumo(sim, "Criação"), "Nada em andamento")
	assert_eq(dock.resumo(sim, "Empresa"), "Primeiro mês")
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	sim.open_jobs()
	sim.hire(sim.state.candidates[0].id, "research")
	sim.enqueue_research(sim.cfg.training.required_techs[0])
	assert_eq(dock.resumo(sim, "Lab"), "1 pessoa")
	assert_true(str(data.get_item("tech", sim.cfg.training.required_techs[0]).name) in dock.resumo(sim, "Criação"), dock.resumo(sim, "Criação"))
	sim.advance_months(1)
	assert_true(dock.resumo(sim, "Empresa").ends_with("no mês"), dock.resumo(sim, "Empresa"))
	assert_true("º lugar" in dock.resumo(sim, "Setor"), dock.resumo(sim, "Setor"))
