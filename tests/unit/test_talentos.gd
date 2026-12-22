extends TestCase
## Pessoas avançado: rivais levando talentos, headhunter, estrelas com
## habilidades únicas e cultura da empresa.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 13)
	sim.open_jobs()
	sim.state.cash = 50000000
	sim.clock.date = SimDate.new(2021, 1, 1)
	RivalSystem.ensure_all(sim)


func _employee(star: bool = false, perk: String = "", team: String = "research", specialty: String = "research") -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.star = star
	p.specialty = specialty
	p.skills[specialty] = 95 if star else 85
	p.perk = perk
	p.team = team
	p.morale = 60.0
	sim.state.employees.append(p)
	return p


func _rival() -> Dictionary:
	var r: Dictionary = RivalSystem.active_rivals(sim)[0]
	sim.state.rivals[r.id].cash = 100000000
	return r


func _offer(e: Dictionary, r: Dictionary, salary: int) -> Dictionary:
	var o := {"id": sim.state.new_id("po"), "employee_id": e.id, "name": e.name, "rival_id": r.id, "rival_name": r.name,
		"salary": salary, "deadline": "2021-01-31"}
	sim.state.poach_offers.append(o)
	return o


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("star_perk") >= 5)


func test_estrela_ganha_habilidade() -> void:
	var p := {"star": true}
	TalentSystem.assign_perk(sim, p)
	assert_ne(str(p.get("perk", "")), "")
	var q := {"star": false}
	TalentSystem.assign_perk(sim, q)
	assert_false(q.has("perk"))


func test_habilidade_so_vale_na_equipe_certa() -> void:
	var base := TalentSystem.modifier(sim, "research_speed")
	var e := _employee(true, "visionaria", "training")
	assert_almost_eq(TalentSystem.modifier(sim, "research_speed"), base, 0.0001, "fora da pesquisa não vale")
	e.team = "research"
	assert_true(TalentSystem.modifier(sim, "research_speed") > base)


func test_estrela_guardia_soma_seguranca_no_treino() -> void:
	var size: Dictionary = data.get_all("model_size")[0]
	var spec := {"size_id": size.id, "budget_mult": 1.0, "alignment_share": 0.0, "techs": []}
	var before := float(ModelSystem.estimate(sim, spec).safety)
	_employee(true, "guardia", "training", "safety")
	assert_true(float(ModelSystem.estimate(sim, spec).safety) > before)


func test_mal_pago_recebe_mais_propostas() -> void:
	var e := _employee()
	e.salary = PeopleSystem.market_salary(sim, e)
	var fair := TalentSystem.poach_chance(sim, e)
	e.salary = int(e.salary * 0.6)
	assert_true(TalentSystem.poach_chance(sim, e) > fair)
	e.perk = "fiel"
	e.star = true
	assert_true(TalentSystem.poach_chance(sim, e) < fair, "estrela fiel resiste")


func test_rival_faz_proposta() -> void:
	_rival()
	var e := _employee()
	e.salary = int(PeopleSystem.market_salary(sim, e) * 0.5)
	for i in 60:
		TalentSystem._poach_month(sim)
		if not sim.state.poach_offers.is_empty():
			break
	assert_eq(sim.state.poach_offers.size(), 1)
	assert_true(int(sim.state.poach_offers[0].salary) > int(e.salary))


func test_cobrir_proposta_mantem_e_aumenta() -> void:
	var r := _rival()
	var e := _employee()
	var o := _offer(e, r, int(e.salary) * 2)
	assert_eq(sim.counter_poach(o.id), "")
	assert_eq(int(e.salary), int(o.salary))
	assert_true(sim.state.employees.has(e))
	assert_true(sim.state.poach_offers.is_empty())


func test_liberar_perde_a_pessoa() -> void:
	var r := _rival()
	var e := _employee()
	var o := _offer(e, r, int(e.salary) * 2)
	assert_eq(sim.release_to_rival(o.id), "")
	assert_false(sim.state.employees.has(e))
	assert_eq(int(sim.state.talent_lost), 1)


func test_proposta_vencida_decide_sozinha() -> void:
	var r := _rival()
	var e := _employee()
	e.morale = 10.0
	_offer(e, r, int(e.salary) * 3)
	sim.clock.date = SimDate.new(2021, 2, 1)
	TalentSystem.tick_day(sim)
	assert_true(sim.state.poach_offers.is_empty())
	assert_false(sim.state.employees.has(e), "moral baixa e proposta alta: vai embora")


func test_headhunter_traz_candidato_e_atrasa_rival() -> void:
	var r := _rival()
	var due := str(sim.state.rivals[r.id].next_release)
	var rel := IntelSystem.relation(sim, r.id)
	assert_eq(sim.hunt_talent(r.id), "")
	var p: Dictionary = sim.state.candidates[0]
	assert_eq(p.from_lab, r.id)
	assert_true(p.get("hunted", false))
	assert_true(str(sim.state.rivals[r.id].next_release) > due)
	assert_true(IntelSystem.relation(sim, r.id) < rel)
	assert_eq(int(sim.state.month_acc.talent), TalentSystem.hunt_fee(sim))
	assert_ne(sim.hunt_talent(r.id), "", "espera entre abordagens")


func test_cultura_anda_com_decisoes() -> void:
	var start := float(sim.state.culture)
	TalentSystem.on_training_done(sim, 0.2)
	assert_true(float(sim.state.culture) > start)
	var mid := float(sim.state.culture)
	TalentSystem.on_incident_response(sim, "minimizar")
	assert_true(float(sim.state.culture) < mid)


func test_crunch_puxa_para_velocidade() -> void:
	sim.state.work_pace = "crunch"
	var start := float(sim.state.culture)
	TalentSystem.tick_month(sim)
	assert_true(float(sim.state.culture) < start)


func test_cultura_troca_seguranca_por_velocidade() -> void:
	sim.state.culture = 90.0
	var safe_bonus := TalentSystem.modifier(sim, "safety")
	var safe_speed := TalentSystem.modifier(sim, "research_speed")
	sim.state.culture = 10.0
	assert_true(TalentSystem.modifier(sim, "safety") < safe_bonus)
	assert_true(TalentSystem.modifier(sim, "research_speed") > safe_speed)


func test_cultura_mexe_na_moral_por_especialidade() -> void:
	sim.state.culture = 90.0
	assert_true(TalentSystem.morale_term(sim, {"specialty": "safety"}) > 0.0)
	assert_true(TalentSystem.morale_term(sim, {"specialty": "engineering"}) < 0.0)


func test_save_preserva_talentos() -> void:
	var r := _rival()
	var e := _employee(true, "celebridade")
	_offer(e, r, int(e.salary) * 2)
	sim.hunt_talent(r.id)
	TalentSystem.shift_culture(sim, 7.0, "teste")
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["culture", "culture_log", "poach_offers", "hunt_last", "talent_lost"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)


func test_save_antigo_migra() -> void:
	var save := SaveSystem.serialize(sim)
	save.save_version = 11
	for key in ["culture", "culture_log", "poach_offers", "hunt_last", "talent_lost"]:
		save.sim.state.erase(key)
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_almost_eq(float(loaded.state.culture), float(sim.cfg.talent.culture_start), 0.001)
	assert_eq(loaded.state.poach_offers.size(), 0)


func test_comecar_e_cancelar_treino_nao_mexe_na_cultura() -> void:
	sim.rent_compute("t3", 10)
	_employee(false, "", "training", "engineering")
	sim.state.researched.append_array(Array(sim.cfg.training.get("required_techs", [])))
	var size: Dictionary = data.get_all("model_size")[0]
	var start := float(sim.state.culture)
	for i in 3:
		assert_eq(sim.start_training({"size_id": size.id, "budget_mult": 1.0, "alignment_share": 0.3, "techs": []}), "")
		sim.cancel_training()
	assert_almost_eq(float(sim.state.culture), start, 0.0001)
