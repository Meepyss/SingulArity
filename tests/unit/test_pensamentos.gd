extends TestCase
## Pensamentos da equipe: vêm do que mexe de verdade com a pessoa, e todo motivo
## tem frase e símbolo.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 4)
	sim.state.cash = 100000000


func _pessoa(team: String = "research") -> Dictionary:
	var e := PeopleSystem.generate_candidate(sim)
	e.team = team
	e.trait = "resiliente"
	e.wish = ""
	e.salary = PeopleSystem.market_salary(sim, e)
	sim.state.employees.append(e)
	return e


func _motivo(e: Dictionary, id: String) -> float:
	for x in MoodSystem.reasons(sim, e):
		if x.id == id:
			return x.value
	return 0.0


func test_alvo_da_moral_e_a_soma_dos_motivos() -> void:
	var e := _pessoa()
	e.salary = int(e.salary * 0.9)
	sim.set_work_pace("crunch")
	var soma := float(sim.cfg.people.morale_base)
	for x in PeopleSystem.morale_parts(sim, e):
		soma += x.value
	var alvo := PeopleSystem.morale_target(sim, e)
	assert_almost_eq(alvo, clampf(soma, 0.0, 100.0), 0.001)
	var antes: float = e.morale
	PeopleSystem.tick_month(sim)
	assert_almost_eq(e.morale, clampf(antes + (alvo - antes) * float(sim.cfg.people.morale_adjust_rate), 0.0, 100.0), 0.01)


func test_motivo_segue_a_decisao_do_jogador() -> void:
	var e := _pessoa()
	assert_almost_eq(_motivo(e, "salario"), 0.0, 0.1)
	sim.set_salary(e.id, int(e.salary * 1.2))
	assert_true(_motivo(e, "salario") > 1.5)
	assert_almost_eq(_motivo(e, "ritmo"), 0.0, 0.001)
	sim.set_work_pace("crunch")
	assert_true(_motivo(e, "ritmo") < -1.5)
	sim.assign_team(e.id, "")
	assert_true(_motivo(e, "sem_equipe") < 0.0)


func test_ruido_vira_pensamento() -> void:
	assert_eq(sim.move_office("predio"), "")
	SpaceSystem.open_all(sim)
	sim.state.campus.items.clear()
	var e := _pessoa()
	assert_eq(sim.buy_item("mesa_simples", 5, 5), "")
	assert_eq(sim.seat_person(sim.state.campus.items.back().id, e.id), "")
	assert_almost_eq(_motivo(e, "ruido"), 0.0, 0.001)
	assert_eq(sim.buy_item("pebolim", 7, 5), "")
	RoomSystem.refresh(sim)
	assert_true(_motivo(e, "ruido") < 0.0)


func test_pensamento_e_estavel_e_so_de_motivo_forte() -> void:
	var e := _pessoa()
	sim.set_work_pace("crunch")
	var fortes := MoodSystem.strong(sim, e).map(func(x): return x.id)
	for i in 200:
		var p := MoodSystem.thought(sim, e, hash(i))
		assert_true(p.id in fortes)
		assert_eq(p, MoodSystem.thought(sim, e, hash(i)))
		assert_false("{" in p.line, p.line)
		assert_eq(p.good, p.value > 0.0)


func test_todo_motivo_tem_frase_e_simbolo() -> void:
	# Lê os ids do código: motivo novo sem frase deixaria a pessoa muda.
	var ids := {}
	var re := RegEx.create_from_string("\"id\": \"(\\w+)\", \"text\"")
	for arquivo in ["people_system", "campus_system", "team_system", "mood_system", "story_system"]:
		for m in re.search_all(FileAccess.get_file_as_string("res://sim/systems/%s.gd" % arquivo)):
			ids[m.get_string(1)] = true
	assert_true(ids.size() >= 14, str(ids.keys()))
	for id in ids:
		if id in MoodSystem.SILENT:
			continue
		var def := data.get_item("thought", id)
		assert_false(def.is_empty(), id)
		if not def.is_empty():
			assert_false(def.good.is_empty() and def.bad.is_empty(), id)
			assert_true(Pecas.existe(def.piece), def.piece)
