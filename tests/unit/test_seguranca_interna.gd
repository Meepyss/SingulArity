extends TestCase
## Equipe mista, revisão dos modelos, lacuna de segurança e auditoria.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 23)
	sim.state.cash = 500000000
	sim.clock.date = SimDate.new(2027, 3, 1)
	sim.state.clusters.append({"id": "c", "gpu_id": "h4", "name": "H", "qty": 1000, "pflops_each": 50.0, "monthly_cost": 0, "since": "2027-01-01"})
	sim.state.researched.append_array(["tool_use", "code_assistants", "computer_use"])


func _pessoa(equipe: String) -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"team": equipe, "trait": "resiliente", "wish": "", "hired": "2027-01-01", "star": false, "research_area": "dados",
		"skills": {"research": 70, "engineering": 70, "data": 70, "safety": 70}, "morale": 70.0}, true)
	sim.state.employees.append(p)
	return p


func _modelo(extra: Dictionary = {}) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": 180.0, "safety": 60.0,
		"inference_cost": 1.0, "techs": [], "trained": "2027-01-01", "launched": false, "launch_date": "", "stage": "pronto", "focus": "generalista"}
	m.merge(extra, true)
	sim.state.models.append(m)
	return m


## Três pessoas por equipe, todas já adaptadas à fase.
func _automatizar(nivel: int = 3) -> Dictionary:
	for t in AutomationSystem.TEAMS:
		for i in 3:
			_pessoa(t)
	var m := _modelo()
	assert_eq(sim.set_house_model(m.id), "")
	for t in AutomationSystem.TEAMS:
		assert_eq(sim.set_autonomy(t, nivel), "")
	sim.set_internal_share(0.5)
	for i in 300:
		AutomationSystem.tick_day(sim)
	return m


func test_equipe_mista_triplica_a_producao() -> void:
	_automatizar()
	assert_almost_eq(AutomationSystem.amdahl(0.75, 10.0), 3.077, 0.001)
	assert_true(AutomationSystem.output_mult(sim, "training") >= 3.0)


func test_seguranca_nao_tem_autonomia() -> void:
	_modelo()
	assert_ne(sim.set_autonomy("safety", 1), "")
	assert_true(sim.state.teams.has("safety"))
	assert_eq(AutomationSystem.side_effect(sim, "safety", "morale"), 0.0)


func test_lacuna_so_cresce_da_equipe_mista_em_diante_e_sem_revisao() -> void:
	_automatizar(2)
	AuditSystem.tick_month(sim)
	assert_eq(sim.state.automation.gap, 0.0, "estagiário não abre lacuna")
	for t in AutomationSystem.TEAMS:
		sim.set_autonomy(t, 3)
	for i in 300:
		AutomationSystem.tick_day(sim)
	AuditSystem.tick_month(sim)
	var sem_revisao: float = sim.state.automation.gap
	assert_almost_eq(sem_revisao, 1.6, 0.01)
	for i in 6:
		_pessoa("safety")
	assert_eq(AuditSystem.coverage(sim), 1.0)
	AuditSystem.tick_month(sim)
	assert_true(sim.state.automation.gap < sem_revisao, "revisão sobrando fecha a lacuna")


func test_revisao_corta_erros() -> void:
	_automatizar()
	var antes := AutomationSystem.error_points(sim, "research")
	for i in 6:
		_pessoa("safety")
	assert_almost_eq(AutomationSystem.error_points(sim, "research"), antes * 0.5, 0.001)


func test_modelo_novo_herda_a_lacuna() -> void:
	var m := _automatizar()
	sim.state.automation.gap = 10.0
	m.gap = 8.0
	assert_almost_eq(AuditSystem.gap_for_new_model(sim), 13.0, 0.05)
	sim.state.automation.gap = 100.0
	assert_eq(AuditSystem.gap_for_new_model(sim), float(sim.cfg.audit.gap_max))


func test_faixa_contem_a_seguranca_real_sem_mostrar_o_valor() -> void:
	for lacuna in [0.1, 4.9, 5.0, 12.3]:
		var m := {"safety": 70.0, "gap": lacuna}
		var faixa := AuditSystem.safety_range(sim, m)
		var real := AuditSystem.real_safety(m)
		assert_true(real > faixa[0] and real < faixa[1], "lacuna %s" % lacuna)
	assert_eq(AuditSystem.safety_range(sim, {"safety": 70.0}), [70.0, 70.0])


func test_incidente_usa_a_seguranca_real() -> void:
	assert_true(IncidentSystem.api_chance(sim, AuditSystem.real_safety({"safety": 80.0, "gap": 30.0})) > IncidentSystem.api_chance(sim, 80.0))


func test_auditoria_revela_corrige_e_ocupa_a_equipe() -> void:
	var m := _modelo({"gap": 10.0})
	assert_ne(sim.start_audit(m.id), "", "sem equipe")
	for i in 2:
		_pessoa("safety")
	var livre := AuditSystem.capacity(sim)
	assert_eq(sim.start_audit(m.id), "")
	assert_ne(sim.start_audit(m.id), "", "uma por vez")
	assert_true(AuditSystem.capacity(sim) < livre)
	for i in AuditSystem.audit_days(sim) + 1:
		AuditSystem.tick_day(sim)
	assert_true(AuditSystem.current_audit(sim).is_empty())
	assert_almost_eq(m.safety, 55.0, 0.01)
	assert_true(not AuditSystem.is_uncertain(m) and m.audited)
	assert_ne(sim.start_audit(m.id), "", "já conhecida")


func test_incidente_interno_e_recuo() -> void:
	_automatizar()
	assert_true(AuditSystem.internal_chance(sim) > 0.0)
	var chance := AuditSystem.internal_chance(sim)
	for i in 6:
		_pessoa("safety")
	assert_true(AuditSystem.internal_chance(sim) < chance)
	sim.state.automation.gap = 10.0
	IncidentSystem._start(sim, data.get_item("incident", "agente_fora_do_escopo"), AutomationSystem.model(sim))
	assert_eq(sim.state.last_incident, "", "não segura os incidentes da API")
	assert_eq(sim.respond_incident(sim.state.pending_incidents[0].key, "recuar"), "")
	assert_eq(AutomationSystem.level_of(sim, "research"), 2)
	assert_almost_eq(sim.state.automation.gap, 8.0, 0.01)


func test_equipe_vazia_nao_abre_lacuna() -> void:
	_automatizar()
	for e in sim.state.employees:
		e.team = ""
	assert_eq(AuditSystem.internal_chance(sim), 0.0)
	assert_eq(AuditSystem.gap_change(sim), 0.0)


func test_auditoria_corrige_a_nota_no_leaderboard() -> void:
	var m := _modelo({"gap": 10.0, "launched": true})
	MarketSystem.publish(sim, m, "Lab")
	AuditSystem.reveal(sim, m, 5.0)
	assert_almost_eq(sim.state.leaderboard.back().safety, 55.0, 0.01)


func test_sem_autonomia_nao_ha_incidente_interno() -> void:
	assert_eq(AuditSystem.internal_chance(sim), 0.0)
	assert_eq(AuditSystem.gap_change(sim), 0.0)


func test_demitir_substituido_custa_mais_que_realocar() -> void:
	_automatizar()
	var alvo: Dictionary = PeopleSystem.team(sim, "research")[0]
	var colega: Dictionary = PeopleSystem.team(sim, "training")[0]
	var publico := ReputationSystem.value(sim, "public")
	assert_eq(sim.assign_team(alvo.id, "safety"), "")
	assert_eq(ReputationSystem.value(sim, "public"), publico, "realocar não custa reputação")
	sim.assign_team(alvo.id, "research")
	assert_eq(sim.fire(alvo.id), "")
	assert_true(ReputationSystem.value(sim, "public") < publico)
	assert_almost_eq(colega.morale, 70.0 - float(sim.cfg.people.morale_hit_on_fire) - float(sim.cfg.audit.replaced_morale), 0.01)


func test_rivais_automatizam_no_ritmo_do_arquetipo() -> void:
	var rival: Dictionary = RivalSystem.active_rivals(sim)[0]
	var st: Dictionary = sim.state.rivals[rival.id]
	sim.state.leaderboard.append({"id": "x", "lab_id": rival.id, "capability": 200.0, "safety": 40.0, "price": 1.0, "date": "2027-01-01", "name": "X"})
	for i in 3:
		RivalSystem._automate(sim, rival, st, SimDate.new(2030, 1, 1))
	assert_eq(st.autonomy, 3)
	assert_true(st.gap > 0.0)


func test_save_antigo_ganha_a_equipe() -> void:
	var d := SaveSystem.serialize(sim)
	d.save_version = 19
	d.sim.state.teams.erase("safety")
	for k in ["gap", "audit", "last_incident"]:
		d.sim.state.automation.erase(k)
	var volta: Simulation = Simulation.from_dict(SaveSystem.migrate(d).data.sim, data)
	assert_true(volta.state.teams.has("safety"))
	assert_eq(volta.state.automation.gap, 0.0)


func test_save_preserva_auditoria() -> void:
	var m := _modelo({"gap": 10.0})
	_pessoa("safety")
	sim.start_audit(m.id)
	AuditSystem.tick_day(sim)
	var volta := Simulation.from_dict(JSON.parse_string(SaveSystem.to_text(sim)).sim, data)
	assert_eq(AuditSystem.current_audit(volta).done, AuditSystem.current_audit(sim).done)
