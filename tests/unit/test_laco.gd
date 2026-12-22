extends TestCase
## Laço de autoaperfeiçoamento, crise de controle, pacto de ritmo e finais.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 31)
	sim.state.cash = 5000000000
	sim.clock.date = SimDate.new(2030, 5, 1)
	sim.state.clusters.append({"id": "c", "gpu_id": "h4", "name": "H", "qty": 4000, "pflops_each": 200.0, "monthly_cost": 0, "since": "2029-01-01"})
	sim.state.researched.append_array(["tool_use", "code_assistants", "computer_use", "agent_orchestration", "assisted_self_improvement"])
	_pessoa("training")
	var m := _modelo()
	assert_eq(sim.set_house_model(m.id), "")
	assert_eq(sim.set_autonomy("training", 4), "")
	sim.set_internal_share(0.2)
	sim.set_training_share(0.8)
	for i in 400:
		AutomationSystem.tick_day(sim)


func _pessoa(equipe: String) -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"team": equipe, "trait": "resiliente", "wish": "", "hired": "2029-01-01", "star": false, "research_area": "dados",
		"skills": {"research": 80, "engineering": 80, "data": 80, "safety": 80}, "morale": 70.0}, true)
	sim.state.employees.append(p)
	return p


func _modelo(extra: Dictionary = {}) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1T", "capability": 260.0, "safety": 90.0, "gap": 0.0,
		"inference_cost": 5.0, "techs": [], "trained": "2030-01-01", "launched": false, "launch_date": "", "stage": "pronto", "focus": "generalista"}
	m.merge(extra, true)
	sim.state.models.append(m)
	return m


## Refina e avalia até a geração pedir decisão.
func _ate_decidir() -> Dictionary:
	for i in 400:
		LoopSystem.tick_day(sim)
		ModelSystem.tick_day(sim)
		if not LoopSystem.waiting(sim).is_empty():
			return LoopSystem.waiting(sim)
	return {}


## Põe na casa uma geração com a segurança dada.
func _geracao(extra: Dictionary) -> Dictionary:
	var m := _modelo({"generation": 5, "capability": 410.0})
	m.merge(extra, true)
	sim.state.automation.model_id = m.id
	return m


func test_dados_validos() -> void:
	assert_eq(data.errors, [])


func test_cada_condicao_bloqueia_o_laco() -> void:
	assert_eq(LoopSystem.start_block_reason(sim), "")
	sim.set_autonomy("training", 3)
	assert_ne(sim.start_loop(), "")
	sim.set_autonomy("training", 4)
	AutomationSystem.model(sim).capability = 230.0
	assert_ne(sim.start_loop(), "")
	AutomationSystem.model(sim).capability = 260.0
	sim.state.researched.erase("assisted_self_improvement")
	assert_ne(sim.start_loop(), "")


func test_geracao_sai_em_tres_meses_e_espera_decisao() -> void:
	assert_eq(sim.start_loop(), "")
	assert_ne(sim.start_training({"size_id": "s0_1b"}), "", "a vaga de treino é do laço")
	var dias := 0
	while LoopSystem.waiting(sim).is_empty() and dias < 400:
		LoopSystem.tick_day(sim)
		ModelSystem.tick_day(sim)
		dias += 1
	assert_eq(dias, 90)
	var g := LoopSystem.waiting(sim)
	assert_eq(LoopSystem.generation_of(g), 1)
	assert_true(g.capability > 260.0)
	assert_true(g.gap > 0.0)
	assert_true(sim.state.training.is_empty(), "nada anda até decidir")


func test_soltar_troca_o_modelo_e_segue() -> void:
	sim.start_loop()
	var g := _ate_decidir()
	assert_eq(sim.release_generation(), "")
	assert_eq(sim.state.automation.model_id, g.id)
	assert_eq(LoopSystem.blind(sim), 1)
	assert_eq(int(sim.state.training.generation), 2)
	assert_true(sim.state.training.gap > g.gap, "a lacuna passa adiante")
	assert_eq(sim.state.training.name, "Teste · G2")


func test_cada_geracao_rende_menos_e_pede_mais_compute() -> void:
	var a := AutomationSystem.model(sim)
	var b := {"generation": 4}
	assert_true(LoopSystem.next_gain(sim, b) < LoopSystem.next_gain(sim, a))
	assert_true(LoopSystem.next_compute(sim, b) > LoopSystem.next_compute(sim, a) * 6.0)


func test_auditar_antes_de_soltar_zera_a_lacuna() -> void:
	_pessoa("safety")
	sim.start_loop()
	var g := _ate_decidir()
	assert_eq(sim.start_audit(g.id), "")
	assert_ne(sim.release_generation(), "", "espera a auditoria")
	for i in 400:
		AuditSystem.tick_day(sim)
	assert_false(AuditSystem.is_uncertain(g))
	assert_eq(sim.release_generation(), "")
	assert_eq(LoopSystem.blind(sim), 0)


func test_auditoria_cresce_com_a_geracao_e_encurta_com_tecnicas() -> void:
	_pessoa("safety")
	var g := _modelo({"generation": 4, "gap": 10.0})
	var dias := AuditSystem.audit_days(sim, g)
	assert_true(dias > AuditSystem.audit_days(sim))
	sim.state.researched.append("control_protocols")
	assert_true(AuditSystem.audit_days(sim, g) < dias)


func test_descartar_refina_do_mesmo_modelo() -> void:
	sim.start_loop()
	var antes: String = sim.state.automation.model_id
	_ate_decidir()
	assert_eq(sim.discard_generation(), "")
	assert_eq(sim.state.automation.model_id, antes)
	assert_eq(int(sim.state.training.generation), 1)


func test_perder_a_condicao_desliga_o_laco() -> void:
	sim.start_loop()
	sim.set_autonomy("training", 2)
	LoopSystem.tick_day(sim)
	assert_false(LoopSystem.is_on(sim))
	assert_true(sim.state.training.is_empty())


func test_cancelar_o_refino_desliga_o_laco() -> void:
	sim.start_loop()
	assert_eq(sim.cancel_training(), "")
	assert_false(LoopSystem.is_on(sim))


func test_chance_de_crise_segue_a_seguranca_real() -> void:
	sim.start_loop()
	var segura := LoopSystem.crisis_chance(sim)
	AutomationSystem.model(sim).gap = 60.0
	assert_true(LoopSystem.crisis_chance(sim) > segura * 20.0)
	LoopSystem.stop(sim)
	assert_eq(LoopSystem.crisis_chance(sim), 0.0)


func test_crise_tem_etapas_ate_a_intervencao() -> void:
	sim.start_loop()
	var m := AutomationSystem.model(sim)
	sim.cfg.world.chance_min = 0.0
	sim.cfg.world.chance_max = 0.0  # toda aposta falha
	IncidentSystem.start(sim, data.get_item("incident", "modelo_se_protege"), m)
	assert_eq(sim.respond_incident(sim.state.pending_incidents[0].key, "insistir"), "")
	assert_eq(sim.state.pending_incidents.size(), 1)
	assert_eq(sim.state.pending_incidents[0].incident_id, "perda_de_controle")
	assert_false(sim.state.is_game_over())
	assert_eq(sim.respond_incident(sim.state.pending_incidents[0].key, "retomar"), "")
	assert_eq(sim.state.game_over.reason, "government")


func test_desligar_tudo_salva_o_lab() -> void:
	sim.start_loop()
	IncidentSystem.start(sim, data.get_item("incident", "perda_de_controle"), AutomationSystem.model(sim))
	assert_eq(sim.respond_incident(sim.state.pending_incidents[0].key, "desligar_tudo"), "")
	assert_false(LoopSystem.is_on(sim))
	assert_eq(AutomationSystem.level_of(sim, "training"), 2)
	assert_false(sim.state.is_game_over())


func test_agi_segura_so_com_auditoria() -> void:
	assert_ne(sim.declare_agi(), "", "modelo de fora do laço não vale")
	_geracao({"safety": 80.0})
	assert_true(LoopSystem.agi_is_safe(sim))
	assert_eq(sim.declare_agi(), "")
	assert_eq(sim.state.game_over.reason, "agi_segura")
	assert_true(sim.state.game_over.won)


func test_agi_sem_garantia_e_aposta() -> void:
	_geracao({"safety": 85.0, "gap": 85.0})
	assert_false(LoopSystem.agi_is_safe(sim))
	assert_eq(sim.declare_agi(), "")
	assert_eq(sim.state.game_over.reason, "government", "segurança real zero nunca dá certo")


func test_pacto_limita_e_some_com_o_laco() -> void:
	sim.start_loop()
	LoopSystem.sign_pact(sim, 24)
	assert_true(LoopSystem.pact_active(sim))
	assert_false(LoopSystem.is_on(sim))
	assert_eq(AutomationSystem.level_of(sim, "training"), 3)
	assert_ne(sim.set_autonomy("training", 4), "")
	sim.clock.date = SimDate.new(2032, 6, 1)
	assert_false(LoopSystem.pact_active(sim))
	assert_eq(sim.set_autonomy("training", 4), "")


func test_sair_do_pacto_custa_reputacao_so_se_ninguem_trapaceou() -> void:
	LoopSystem.sign_pact(sim, 24)
	var antes := ReputationSystem.value(sim, "government")
	sim.state.automation.pact.broken = true
	assert_eq(sim.leave_pact(), "")
	assert_eq(ReputationSystem.value(sim, "government"), antes)
	LoopSystem.sign_pact(sim, 24)
	assert_eq(sim.leave_pact(), "")
	assert_true(ReputationSystem.value(sim, "government") < antes)


func test_save_antigo_e_ida_e_volta() -> void:
	sim.start_loop()
	var volta: Simulation = Simulation.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.serialize(sim).sim)), data)
	assert_true(LoopSystem.is_on(volta))
	assert_eq(volta.state.training.name, "Teste · G1")
	var d := SaveSystem.serialize(sim)
	d.save_version = 22
	d.sim.state.automation.erase("loop")
	d.sim.state.automation.erase("pact")
	volta = Simulation.from_dict(SaveSystem.migrate(d).data.sim, data)
	assert_false(LoopSystem.is_on(volta))
	assert_false(LoopSystem.pact_active(volta))


func test_geracao_de_um_laco_desligado_nao_entra_no_novo() -> void:
	sim.start_loop()
	while not sim.state.training.is_empty():
		ModelSystem.tick_day(sim)
	sim.stop_loop()
	assert_eq(sim.start_loop(), "")
	for i in 40:
		ModelSystem.tick_day(sim)
	assert_eq(LoopSystem.waiting(sim), {}, "a geração antiga vira um modelo qualquer")
	assert_true(float(sim.state.training.compute_done) > 0.0, "o refino novo continua")


func test_pacto_rebaixa_rival_que_ja_era_autonomo() -> void:
	sim.advance_months(1)
	LoopSystem.sign_pact(sim, 24)
	sim.state.automation.pact.cheats = []
	var r: Dictionary = RivalSystem.active_rivals(sim).filter(func(x): return not RivalSystem.latest_entry(sim, x.id).is_empty())[0]
	var st: Dictionary = sim.state.rivals[r.id]
	st.autonomy = 4
	RivalSystem._automate(sim, r, st, sim.clock.date)
	assert_eq(int(st.autonomy), 3)
	sim.state.automation.pact.cheats = [r.id]
	st.autonomy = 4
	RivalSystem._automate(sim, r, st, sim.clock.date)
	assert_eq(int(st.autonomy), 4, "quem trapaceia segue em segredo")
