extends TestCase
## Segurança e incidentes: chance pela segurança, efeito imediato, respostas,
## prazo com resposta padrão, API fora do ar e incidentes dos rivais.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 9)


func _model(safety: float) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": 40.0,
		"safety": safety, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(), "launched": true,
		"launch_date": sim.clock.date.to_iso(), "stage": "pronto"}
	sim.state.models.append(m)
	sim.state.active_model_id = m.id
	return m


func _force(incident_id: String, model: Dictionary) -> Dictionary:
	IncidentSystem._start(sim, data.get_item("incident", incident_id), model)
	return sim.state.pending_incidents.back()


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("incident") >= 4)


func test_chance_cai_com_a_seguranca() -> void:
	var low := IncidentSystem.api_chance(sim, 30.0)
	var mid := IncidentSystem.api_chance(sim, 60.0)
	var high := IncidentSystem.api_chance(sim, 90.0)
	assert_true(low > mid and mid > high)
	assert_almost_eq(IncidentSystem.api_chance(sim, 100.0), 0.0, 0.000001)


func test_incidente_tira_reputacao_e_pausa() -> void:
	var m := _model(40.0)
	var before := ReputationSystem.value(sim, "public")
	sim.state.auto_pause = true
	sim.clock.set_paused(false)
	_force("jailbreak", m)
	assert_true(ReputationSystem.value(sim, "public") < before)
	assert_true(sim.clock.paused, "incidente pausa o jogo")
	assert_eq(sim.state.incidents_total, 1)
	assert_true(sim.state.press.back().kind == "incident")


func test_resposta_com_correcao_soma_seguranca_e_custa() -> void:
	var m := _model(40.0)
	var p := _force("jailbreak", m)
	assert_eq(sim.respond_incident(p.key, "corrigir"), "")
	assert_almost_eq(float(m.safety), 44.0, 0.001)
	assert_eq(int(sim.state.month_acc.incidents), 60000)
	assert_true(sim.state.pending_incidents.is_empty())
	sim.advance_months(1)
	assert_eq(int(sim.state.statements.back().incidents), 60000)


func test_tirar_do_ar_zera_a_oferta_do_jogador() -> void:
	var m := _model(40.0)
	var p := _force("jailbreak", m)
	sim.respond_incident(p.key, "tirar_do_ar")
	assert_true(IncidentSystem.is_offline(sim))
	var offers := MarketSystem.offerings(sim, 1.0)
	assert_false(offers.any(func(o): return o.lab_id == "player"), "fora do ar")
	sim.advance_months(2)
	assert_false(IncidentSystem.is_offline(sim), "volta depois do prazo")


## O incidente nasce no fechamento (dia 1); o mês seguinte inteiro fica sem
## receita da API, mesmo que o prazo termine no dia do fechamento.
func test_mes_fora_do_ar_nao_tem_receita() -> void:
	var m := _model(40.0)
	sim.state.cash = 100000000
	sim.advance_months(1)
	assert_true(sim.state.last_market.get("fractions", {}).has("player"), "antes do incidente o jogador está no mercado")
	var p := _force("jailbreak", m)
	sim.respond_incident(p.key, "tirar_do_ar")
	sim.advance_months(1)
	assert_false(sim.state.last_market.get("fractions", {}).has("player"), "o mês fechado não teve oferta do jogador")


func test_sem_resposta_vale_a_padrao() -> void:
	var m := _model(40.0)
	_force("alucinacao_publica", m)
	sim.advance_months(2)
	assert_true(sim.state.pending_incidents.is_empty())
	var last: Dictionary = sim.state.incident_log.back()
	assert_eq(last.response_id, "ignorar")
	assert_true(bool(last.default))


func test_intervalo_entre_incidentes() -> void:
	var m := _model(0.0)
	sim.cfg.incidents.base_chance = 1.0
	sim.cfg.incidents.rival_chance_mult = 0.0
	var p := _force("jailbreak", m)
	sim.respond_incident(p.key, "corrigir")
	m.safety = 0.0
	IncidentSystem.tick_month(sim)
	assert_true(sim.state.pending_incidents.is_empty(), "dentro do intervalo não acontece outro")


func test_modelo_inseguro_sofre_incidente_com_o_tempo() -> void:
	sim.clock.date = SimDate.new(2020, 1, 1)  # os primeiros tipos começam em 2018
	_model(10.0)
	sim.cfg.incidents.base_chance = 1.0
	sim.cfg.incidents.cooldown_months = 0
	IncidentSystem.tick_month(sim)
	assert_eq(sim.state.pending_incidents.size(), 1)


func test_resposta_bloqueada_sem_caixa() -> void:
	var m := _model(40.0)
	var p := _force("vazamento_dados", m)
	sim.state.cash = 0
	assert_ne(sim.respond_incident(p.key, "acordo"), "")
	assert_eq(sim.state.pending_incidents.size(), 1)


func test_rivais_tambem_tem_incidentes() -> void:
	sim.advance_months(12)
	sim.cfg.incidents.base_chance = 50.0
	IncidentSystem.tick_month(sim)
	assert_true(sim.state.press.any(func(h): return h.kind == "rival_incident"))


func test_save_preserva_incidentes() -> void:
	var m := _model(40.0)
	var p := _force("jailbreak", m)
	sim.respond_incident(p.key, "tirar_do_ar")
	_force("alucinacao_publica", m)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["pending_incidents", "incident_log", "incidents_total", "last_incident", "model_offline_until"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)


func test_save_antigo_migra() -> void:
	var save := SaveSystem.serialize(sim)
	save.save_version = 8
	for key in ["pending_incidents", "incident_log", "incidents_total", "last_incident", "model_offline_until"]:
		save.sim.state.erase(key)
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(loaded.state.incidents_total, 0)
	assert_false(IncidentSystem.is_offline(loaded))
