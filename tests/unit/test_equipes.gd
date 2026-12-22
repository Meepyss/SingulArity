extends TestCase
## Equipes: líder, foco, relações, desejos, aprendizado e saída de colegas.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 21)
	sim.open_jobs()
	sim.state.cash = 50000000


## Pessoas iguais e neutras, para cada teste mudar só o que mede.
func _pessoa(equipe: String = "research", lideranca: int = 50) -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"team": equipe, "leadership": lideranca, "trait": "resiliente", "wish": "", "hired": "2017-01-01", "star": false,
		"skills": {"research": 60, "engineering": 60, "data": 50, "safety": 50}, "morale": 70.0}, true)
	sim.state.employees.append(p)
	return p


func _relacao(a: Dictionary, b: Dictionary, valor: float) -> void:
	sim.state.bonds[TeamSystem.bond_key(a.id, b.id)] = {"value": valor, "chemistry": 0.0, "mediated": ""}
	TeamSystem.refresh(sim)


func test_perfil_nao_muda_e_vai_para_todos() -> void:
	for c in sim.state.candidates:
		assert_true(c.leadership >= 10 and c.leadership <= 95)
		assert_ne(c.wish, "")
		assert_ne(c.story, "")
	var antes: Dictionary = sim.state.candidates[0].duplicate(true)
	TeamSystem.assign_profile(sim, sim.state.candidates[0])
	assert_eq(sim.state.candidates[0], antes)


func test_lider_troca_producao_propria_pela_dos_outros() -> void:
	var a := _pessoa("research", 80)
	var b := _pessoa()
	TeamSystem.refresh(sim)
	assert_almost_eq(b.teamwork, 1.0, 0.0001)
	assert_eq(sim.set_team_leader("research", a.id), "")
	assert_almost_eq(a.teamwork, 0.75, 0.0001)
	assert_almost_eq(b.teamwork, 1.2, 0.0001)
	assert_ne(sim.set_team_leader("training", a.id), "", "é de outra equipe")


func test_lider_compensa_na_equipe_grande_e_nao_na_pequena() -> void:
	var a := _pessoa("research", 60)
	_pessoa()
	var pequena := ResearchSystem.points_per_day(sim)
	sim.set_team_leader("research", a.id)
	assert_true(ResearchSystem.points_per_day(sim) < pequena)
	sim.set_team_leader("research", "")
	for i in 5:
		_pessoa()
	TeamSystem.refresh(sim)
	var grande := ResearchSystem.points_per_day(sim)
	sim.set_team_leader("research", a.id)
	assert_true(ResearchSystem.points_per_day(sim) > grande)


func test_lider_que_troca_de_equipe_deixa_o_cargo() -> void:
	var a := _pessoa()
	sim.set_team_leader("research", a.id)
	sim.assign_team(a.id, "product")
	assert_eq(sim.state.teams.research.leader, "")


func test_foco_so_da_equipe_certa_e_fica_preso() -> void:
	assert_ne(sim.set_team_focus("research", "prazo"), "")
	assert_eq(sim.set_team_focus("training", "prazo"), "")
	assert_ne(sim.set_team_focus("training", "excelencia"), "")
	sim.advance_months(3)
	assert_eq(sim.set_team_focus("training", "excelencia"), "")


func test_seletor_de_foco_destrava_no_dia_certo() -> void:
	sim.set_team_focus("training", "prazo")
	var fichas := Equipes.fichas(sim)
	var seletor: OptionButton = fichas.find_children("*", "OptionButton", true, false).filter(func(o): return o.get_meta("equipe", "") == "training")[0]
	assert_true(seletor.disabled)
	for i in 59:
		sim.clock.advance_day()
	Equipes.atualizar_prazos(sim, fichas)
	assert_true(seletor.disabled)
	sim.clock.advance_day()
	Equipes.atualizar_prazos(sim, fichas)
	assert_false(seletor.disabled)
	fichas.free()


func test_todo_foco_ganha_e_paga() -> void:
	for f in data.get_all("team_focus"):
		if f.id == TeamSystem.DEFAULT_FOCUS:
			continue
		assert_true(f.effects.values().any(func(v): return v > 0.0), f.id)
		assert_true(f.effects.values().any(func(v): return v < 0.0), f.id)


func test_foco_do_treino_muda_o_modelo() -> void:
	_pessoa("training")
	var antes := ModelSystem.team_quality(sim)
	sim.set_team_focus("training", "seguranca")
	assert_almost_eq(ModelSystem.team_quality(sim).safety_skill, antes.safety_skill + 20.0, 0.001)


func test_relacao_boa_ajuda_e_ruim_atrapalha() -> void:
	var a := _pessoa()
	var b := _pessoa()
	_relacao(a, b, 100.0)
	assert_almost_eq(a.teamwork, 1.1, 0.0001)
	assert_true(TeamSystem.morale_term(sim, a) > 0.0)
	_relacao(a, b, -100.0)
	assert_almost_eq(a.teamwork, 0.9, 0.0001)
	assert_eq(TeamSystem.conflicts(sim).size(), 1)
	sim.assign_team(b.id, "product")
	assert_eq(TeamSystem.conflicts(sim).size(), 0, "separados, o conflito não pesa")


func test_personalidade_puxa_a_relacao() -> void:
	var a := _pessoa()
	var b := _pessoa()
	a["trait"] = "ambicioso"
	b["trait"] = "leal"
	assert_true(TeamSystem.bond_target(sim, a, b, 0.0) < TeamSystem.bond_target(sim, a, _pessoa(), 0.0))
	assert_almost_eq(TeamSystem.bond_target(sim, a, b, 0.0), TeamSystem.bond_target(sim, b, a, 0.0), 0.0001)


func test_mediar_custa_melhora_e_tem_intervalo() -> void:
	var a := _pessoa()
	var b := _pessoa()
	_relacao(a, b, -60.0)
	var custo := TeamSystem.mediate_cost(sim, a, b)
	assert_eq(sim.mediate(b.id, a.id), "")
	assert_eq(sim.state.month_acc.talent, custo)
	assert_almost_eq(TeamSystem.bond(sim, a.id, b.id), -35.0, 0.001)
	assert_ne(sim.mediate(a.id, b.id), "")


func test_parceiro_sente_a_saida() -> void:
	var a := _pessoa()
	var b := _pessoa()
	var c := _pessoa()
	_relacao(a, b, 80.0)
	sim.fire(b.id)
	assert_almost_eq(c.morale - a.morale, 8.0, 0.001)
	assert_true(sim.state.bonds.is_empty())


func test_desejo_realizado_e_ignorado() -> void:
	var a := _pessoa()
	a["wish"] = "liderar"
	assert_almost_eq(TeamSystem.morale_term(sim, a), 0.0, 0.001)
	sim.clock.date = SimDate.new(2019, 1, 1)
	assert_almost_eq(TeamSystem.morale_term(sim, a), -4.0, 0.001)
	sim.set_team_leader("research", a.id)
	TeamSystem.tick_month(sim)
	assert_almost_eq(TeamSystem.morale_term(sim, a), 5.0, 0.001)
	sim.set_team_leader("research", "")
	assert_almost_eq(TeamSystem.morale_term(sim, a), 5.0, 0.001, "realizado vale para sempre")


func test_todo_desejo_pode_ser_verificado() -> void:
	var a := _pessoa("training")
	for w in data.get_all("wish"):
		a["wish"] = w.id
		assert_false(TeamSystem.wish_met(sim, a), w.id)
	a["wish"] = "lancar_modelo"
	TeamSystem.on_launch(sim)
	assert_true(TeamSystem.wish_met(sim, a))


func test_formacao_ensina_mais_rapido() -> void:
	var a := _pessoa()
	var normal := TeamSystem.growth_per_month(sim, a)
	sim.set_team_focus("research", "formacao")
	assert_almost_eq(TeamSystem.growth_per_month(sim, a), normal * 3.0, 0.0001)
	for i in 12:
		TeamSystem.tick_month(sim)
	assert_true(a.skills.research > 60)


func test_renomear_equipe() -> void:
	assert_eq(sim.rename_team("research", "  Observatório "), "")
	assert_eq(TeamSystem.team_name(sim, "research"), "Observatório")
	assert_ne(sim.rename_team("research", " "), "")
	assert_ne(sim.rename_team("research", "x".repeat(40)), "")


func test_save_antigo_ganha_equipes() -> void:
	_pessoa()
	var save: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	save.save_version = 14
	for key in ["teams", "bonds", "summary"]:
		save.sim.state.erase(key)
	for key in ["leadership", "wish", "wish_done", "story", "xp", "teamwork"]:
		save.sim.state.employees[0].erase(key)
	var r := SaveSystem.load_from_text(JSON.stringify(save), data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.teams.size(), TeamSystem.IDS.size())
	assert_true(r.sim.state.employees[0].leadership >= 10)


func test_metricas_no_mesmo_lugar() -> void:
	for key in ["office", "comfort", "without_desk", "assets_value", "bond_partners", "leaders"]:
		assert_true(sim.state.metrics().has(key), key)
