extends TestCase
## Fundador: criação, efeitos, foco, experiência, especializações e save.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 7)
	sim.open_jobs()


func _spec(origem: String = "academia", pontos: Dictionary = {"pesquisa": 2, "engenharia": 3}, foco: String = "pesquisa") -> Dictionary:
	return {"name": "Ada", "origin": origem, "look": FounderSystem.default_look(sim), "points": pontos, "focus": foco}


func test_dados_do_fundador_sao_validos() -> void:
	assert_false(data.has_errors(), "\n".join(data.errors))
	var habilidades := data.get_all("founder_skill").map(func(s): return s.id)
	for o in data.get_all("founder_origin"):
		assert_eq(o.skills.size(), habilidades.size(), o.id)
		for id in o.skills:
			assert_true(id in habilidades, "%s em %s" % [id, o.id])
			assert_true(int(o.skills[id]) <= int(sim.cfg.founder.start_max), o.id)
	for item in data.get_all("founder_skill") + data.get_all("founder_perk"):
		for k in item.effects:
			assert_true(FounderSystem.EFFECT_NAMES.has(k), "%s em %s" % [k, item.id])
	# Todo nível de toda habilidade oferece exatamente dois caminhos.
	for s in habilidades:
		for n in sim.cfg.founder.perk_levels:
			assert_eq(data.get_all("founder_perk").filter(func(p): return p.skill == s and p.level == n).size(), 2, "%s %d" % [s, int(n)])


func test_toda_opcao_de_aparencia_tem_peca() -> void:
	var opcoes := data.get_config("founder_look")
	assert_eq(opcoes.size(), FounderSystem.LOOK_KEYS.size())
	for chave in ["rosto", "cabelo", "barba", "roupa", "acessorio"]:
		for o in opcoes[chave]:
			assert_true(o.id == "" or Pecas.LIMITES.has(o.id), "%s sem peça" % o.id)
	# A amostra de cor da tela tem que ser a cor que a peça usa.
	var paleta: Image = load("res://assets/modelos/paleta.png").get_image()
	for i in 4:
		assert_eq(paleta.get_pixel(4 + i, 3).to_html(false), opcoes.pele[i].color)
		assert_eq(paleta.get_pixel(4 + i, 6).to_html(false), opcoes.cor_roupa[i].color)
	for i in 8:
		assert_eq(paleta.get_pixel(i, 4 if i < 4 else 5).to_html(false), opcoes.cor_cabelo[i].color)


func test_criar_aplica_origem_e_pontos() -> void:
	var caixa := sim.state.cash
	var reputacao := ReputationSystem.value(sim, "scientific")
	assert_eq(sim.create_founder(_spec()), "")
	var f := sim.state.founder
	assert_eq([f.skills.pesquisa, f.skills.engenharia, f.skills.negocios], [6, 5, 0])
	assert_eq(sim.state.cash, caixa - 100000)
	assert_almost_eq(ReputationSystem.value(sim, "scientific"), reputacao + 8.0, 0.01)
	assert_true(sim.create_founder(_spec()) != "", "só um fundador por partida")


func test_criar_recusa_rascunho_invalido() -> void:
	var ruins := [_spec("academia", {"pesquisa": 2}), _spec("academia", {"pesquisa": 3, "engenharia": 2}),
		_spec("academia", {"engenharia": 4, "pesquisa": 2}), _spec("lua"), _spec("academia", {"pesquisa": 2, "engenharia": 3}, "x"),
		_spec("academia", {"pesquisa": -1, "engenharia": 4, "negocios": 2})]
	var sem_nome := _spec()
	sem_nome.name = "  "
	var visual := _spec()
	visual.look.roupa = "roupa_que_nao_existe"
	for spec in ruins + [sem_nome, visual]:
		assert_true(sim.create_founder(spec) != "", str(spec))
	assert_true(sim.state.founder.is_empty())


func test_criar_no_meio_da_partida_nao_mexe_no_caixa() -> void:
	sim.accept_funding("anjos")
	var caixa := sim.state.cash
	assert_eq(sim.create_founder(_spec()), "")
	assert_eq(sim.state.cash, caixa)


func test_sem_fundador_tudo_neutro() -> void:
	for k in FounderSystem.EFFECT_NAMES:
		assert_eq(FounderSystem.mult(sim, k), 1.0, k)


func test_foco_vale_inteiro_e_tem_espera() -> void:
	sim.create_founder(_spec())
	var fora := float(sim.cfg.founder.off_focus_share)
	assert_almost_eq(FounderSystem.bonus(sim, "research_speed"), 6 * 0.015, 1e-9)
	assert_almost_eq(FounderSystem.bonus(sim, "training_speed"), 5 * 0.02 * fora, 1e-9)
	assert_eq(sim.set_founder_focus("engenharia"), "")
	assert_almost_eq(FounderSystem.bonus(sim, "training_speed"), 5 * 0.02, 1e-9)
	assert_true(sim.set_founder_focus("pesquisa") != "", "agenda presa")
	sim.advance_months(int(sim.cfg.founder.focus_cooldown_months))
	assert_eq(sim.set_founder_focus("pesquisa"), "")


func test_experiencia_sobe_nivel_e_para_no_maximo() -> void:
	sim.create_founder(_spec())
	var precisa := FounderSystem.xp_needed(sim, 6)
	var meses := ceili(float(precisa) / float(sim.cfg.founder.xp_focus_month))
	for i in meses:
		FounderSystem.tick_month(sim)
	assert_eq(sim.state.founder.skills.pesquisa, 7)
	assert_eq(sim.state.founder.skills.engenharia, 5, "fora do foco não ganha por mês")
	for i in 200:
		FounderSystem.tick_month(sim)
	assert_eq(sim.state.founder.skills.pesquisa, int(sim.cfg.founder.level_max))
	assert_eq(sim.state.founder.xp.pesquisa, 0)


func test_especializacao_fecha_a_outra() -> void:
	sim.create_founder(_spec())
	assert_true(sim.choose_founder_perk("referencia") != "", "pede nível 8")
	assert_eq(sim.choose_founder_perk("faro"), "")
	assert_true(sim.choose_founder_perk("bancada") != "", "caminho fechado")
	assert_true(sim.choose_founder_perk("faro") != "", "já escolhida")
	assert_almost_eq(FounderSystem.bonus(sim, "research_success"), 0.06, 1e-9)
	sim.set_founder_focus("engenharia")
	assert_almost_eq(FounderSystem.bonus(sim, "research_success"), 0.06, 1e-9, "vale com qualquer foco")


## Cada efeito precisa chegar ao sistema que diz mudar: um nome certo sem gancho
## passaria calado.
func test_efeitos_chegam_nos_sistemas() -> void:
	sim.accept_funding("anjos")
	sim.create_founder(_spec())
	for t in ["research", "training"]:
		var e := PeopleSystem.generate_candidate(sim)
		e.team = t
		sim.state.employees.append(e)
	sim.rent_compute("k1", 10)
	sim.state.data_stock["coleta_web"] = {"btokens": 500.0, "quality": 0.5}
	var web := data.get_item("data_source", "coleta_web")
	var depois := SimDate.new(2022, 1, 1)
	var pessoa: Dictionary = sim.state.employees[0]
	var medidas := {
		"research_speed": func(): return ResearchSystem.points_per_day(sim),
		"research_success": func(): return ResearchSystem.success_chance(sim, "attention"),
		"training_speed": func(): return ModelSystem.training_speed(sim),
		"safety": func(): return ModelSystem.estimate(sim, {"size_id": data.get_all("model_size")[0].id}).safety,
		"talent": func(): return PeopleSystem.talent_mult(sim),
		"paper_reputation": func(): return OpennessSystem.paper_reputation(sim, "attention"),
		"compute_cost": func(): return ComputeSystem.monthly_cost(sim),
		"board_pressure": func(): return InvestorSystem.pressure_mult(sim, data.get_all("investor")[0].id),
		"lawsuit_risk": func(): return DataSystem.lawsuit_chance(sim, web, depois),
		"poach_resist": func(): return -TalentSystem.poach_chance(sim, pessoa),
	}
	for k in medidas:
		var habilidade := data.get_item("founder_skill", "pesquisa")
		var original: Dictionary = habilidade.effects
		habilidade.effects = {}
		var antes: float = medidas[k].call()
		habilidade.effects = {k: -0.01}
		var agora: float = medidas[k].call()
		habilidade.effects = original
		assert_true(agora < antes, "%s: %s -> %s" % [k, antes, agora])


func test_save_guarda_o_fundador() -> void:
	sim.create_founder(_spec())
	sim.accept_funding("anjos")
	sim.choose_founder_perk("faro")
	sim.advance_months(3)
	var volta: Simulation = SaveSystem.load_from_text(SaveSystem.to_text(sim), data).sim
	assert_eq(volta.state.founder, sim.state.founder)
	assert_eq(typeof(volta.state.founder.look.cor_roupa), TYPE_INT)


func test_save_sem_rosto_ganha_o_primeiro() -> void:
	sim.create_founder(_spec())
	var antigo := SaveSystem.serialize(sim)
	antigo.save_version = 17
	antigo.sim.state.founder.look.erase("rosto")
	var res := SaveSystem.migrate(antigo)
	assert_true(res.ok, res.error)
	var look: Dictionary = res.data.sim.state.founder.look
	assert_eq(FounderSystem.look_error(sim, look), "")
	assert_eq(look.rosto, "rosto_redondo")


func test_save_antigo_abre_sem_fundador_e_pode_criar() -> void:
	sim.accept_funding("anjos")
	var antigo := SaveSystem.serialize(sim)
	antigo.save_version = 13
	antigo.sim.state.erase("founder")
	var volta := SaveSystem.load_from_text(JSON.stringify(antigo), data)
	assert_true(volta.ok, volta.error)
	assert_true(volta.sim.state.founder.is_empty())
	assert_true("Crie seu fundador" in Pendencias.listar(volta.sim).map(func(p): return p.texto))
	assert_eq(volta.sim.create_founder(_spec()), "")


func test_fundador_tem_lugar_so_dele_no_campus() -> void:
	sim.create_founder(_spec())
	sim.accept_funding("anjos")
	for n in [0, 9, 60]:
		for i in n:
			var e := PeopleSystem.generate_candidate(sim)
			e.team = PeopleSystem.TEAMS[i % PeopleSystem.TEAMS.size()]
			sim.state.employees.append(e)
		var p := PlantaCampus.montar(sim)
		assert_eq(p.pessoas.size(), sim.state.employees.size() + sim.state.candidates.size() + 1)
		var eu: Vector3 = p.pessoas[PlantaCampus.FUNDADOR].lugar
		assert_true(p.escritorio.has_point(Vector2(eu.x, eu.z)))
		for id in p.pessoas:
			if id != PlantaCampus.FUNDADOR:
				assert_true(p.pessoas[id].lugar.distance_to(eu) > 0.9, "%s em cima do fundador" % id)
