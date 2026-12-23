extends TestCase
## Rotina do campus: horários da equipe e lugares onde ela para.

const NORMAL := Vector2(9, 18)

var sim: Simulation


func before_each() -> void:
	var data := DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	sim.accept_funding(data.get_all("funding_offer")[0].id)


func test_agenda_em_ordem_em_todo_ritmo() -> void:
	for ritmo in sim.cfg.people.work_paces:
		sim.set_work_pace(ritmo)
		for i in 200:
			var a := Rotina.agenda("p%d" % i, i % 7, Rotina.jornada(sim))
			for j in range(1, a.size()):
				assert_true(a[j][0] > a[j - 1][0], "%s: %s" % [ritmo, a])
			assert_eq(a[-1][1], Rotina.CASA)
			assert_true(a[-1][0] < sim.clock.day_start + SimClock.HOURS)


func test_dia_de_trabalho() -> void:
	for i in 50:
		var a := Rotina.agenda("p%d" % i, 0, NORMAL)
		assert_eq(Rotina.agora(a, 7.9).fazer, Rotina.CASA)
		assert_eq(Rotina.agora(a, 9.7).fazer, Rotina.TRABALHO)
		assert_eq(Rotina.agora(a, 22.0).fazer, Rotina.CASA)
		assert_eq(a.filter(func(l): return l[1] == Rotina.REFEICAO).size(), 1)
		assert_eq(a.filter(func(l): return l[1] == Rotina.PAUSA).size(), 2)


func test_chegada_adiantada_e_diferente_a_cada_dia() -> void:
	var antes := 0
	var mudou := 0
	for i in 200:
		var h := Rotina.chegada("p%d" % i, 0, NORMAL)
		assert_true(h >= NORMAL.x - Rotina.ADIANTA and h <= NORMAL.x + Rotina.ATRASA)
		assert_eq(h, Rotina.chegada("p%d" % i, 0, NORMAL), "carregar a partida não muda a hora")
		antes += int(h < NORMAL.x)
		mudou += int(absf(h - Rotina.chegada("p%d" % i, 1, NORMAL)) > 0.05)
	assert_true(antes > 150, "quase todos chegam antes: %d" % antes)
	assert_true(mudou > 150, "a hora varia com o dia: %d" % mudou)


func test_crunch_janta_no_lab() -> void:
	sim.set_work_pace("crunch")
	var a := Rotina.agenda("p1", 0, Rotina.jornada(sim))
	assert_eq(a.filter(func(l): return l[1] == Rotina.REFEICAO).size(), 2)


func test_fundador_abre_e_fecha_o_escritorio() -> void:
	var f := Rotina.agenda(PlantaCampus.FUNDADOR, 0, NORMAL)
	assert_eq(Rotina.agora(f, 6.0).fazer, Rotina.TRABALHO)
	for i in 50:
		assert_true(Rotina.agenda("p%d" % i, 0, NORMAL)[-1][0] < f[-1][0])


func test_ate_diz_quando_muda() -> void:
	var a := Rotina.agenda("p1", 3, NORMAL)
	for linha in a:
		assert_eq(Rotina.agora(a, linha[0]).fazer, linha[1])
	assert_eq(Rotina.agora(a, 0.0).ate, a[0][0])


func test_vagas_dentro_do_escritorio_e_sem_repetir() -> void:
	sim.state.cash = 100000000
	while not CampusSystem.next_office(sim).is_empty() and CampusSystem.office(sim).width < 20:
		assert_eq(sim.move_office(CampusSystem.next_office(sim).id), "")
	for id in ["copa", "sofa", "mesa_reuniao", "pebolim", "quadro"]:
		var onde := CampusSystem.find_spot(sim, id)
		assert_false(onde.is_empty(), id)
		assert_eq(sim.buy_item(id, onde.x, onde.z, onde.rot), "")
	var p := PlantaCampus.montar(sim)
	assert_true(p.vagas.filter(func(v): return v.come).size() >= 6)
	var usados := {}
	for v in p.vagas:
		assert_true(p.escritorio.has_point(Vector2(v.lugar.x, v.lugar.z)), str(v))
		assert_false(usados.has(v.lugar), str(v))
		usados[v.lugar] = true


func test_ceu_escurece_a_noite_e_fecha_o_ciclo() -> void:
	assert_eq(Ceu.quadro(12.5), Ceu.QUADROS[1])
	assert_true(Ceu.quadro(23.0)[3] < Ceu.quadro(12.5)[3])
	assert_eq(Ceu.quadro(23.0)[7], 1.0)
	assert_eq(Ceu.quadro(6.0).slice(1), Ceu.quadro(30.0).slice(1))


func test_volta_do_cafe_antes_do_almoco() -> void:
	# A pausa inclui a ida e a volta: não pode encostar no que vem depois.
	assert_true(Rotina.CAFES[0][0] + Rotina.CAFES[0][1] + Rotina.CAFE_DURA < Rotina.ALMOCO)
	for ritmo in sim.cfg.people.work_paces:
		assert_true(Rotina.CAFES[1][0] + Rotina.CAFES[1][1] + Rotina.CAFE_DURA < float(sim.cfg.people.work_paces[ritmo].end_hour), ritmo)
