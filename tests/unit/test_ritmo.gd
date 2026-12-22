extends TestCase
## Ritmo base: prazo mínimo do pré-treino, avaliação, red teaming, anúncio e
## pausa automática.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 3)
	sim.open_jobs()


func _hire(team: String) -> void:
	var c: Dictionary = sim.state.candidates[0]
	sim.hire(c.id, team)


func _setup_training() -> void:
	sim.accept_funding("fundo_vc")
	_hire("training")
	_hire("training")
	sim.rent_compute("k1", 4)
	sim.set_training_share(1.0)
	sim.state.researched.append_array(["attention", "subword_tokens"])


## Modelo recém-treinado, pronto (sem passar pela avaliação).
func _ready_model(capability: float = 40.0, safety: float = 50.0) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste %d" % sim.state.models.size(), "size_name": "1B",
		"capability": capability, "safety": safety, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(),
		"launched": false, "launch_date": "", "stage": "pronto", "stage_days_left": 0, "red_team_rounds": 0,
		"announced": "", "announce_days": 0}
	sim.state.models.append(m)
	return m


func _days(n: int) -> void:
	for i in n:
		sim.clock.advance_day()


func test_prazo_minimo_cresce_com_o_tamanho() -> void:
	var small := ModelSystem.min_days(sim, data.get_item("model_size", "s0_1b"))
	var big := ModelSystem.min_days(sim, data.get_item("model_size", "s1t"))
	assert_eq(small, int(sim.cfg.training.min_days_base))
	assert_true(big > small + 90, "%d vs %d" % [big, small])


func test_estimativa_separa_compute_e_prazo_minimo() -> void:
	_setup_training()
	var est := ModelSystem.estimate(sim, {"size_id": "s0_1b", "budget_mult": 1.0})
	assert_true(est.compute_days < est.min_days, "6 PF-dias acabam antes do prazo mínimo")
	assert_eq(est.eta_days, est.min_days)


func test_pre_treino_respeita_prazo_minimo_e_vai_para_avaliacao() -> void:
	_setup_training()
	assert_eq(sim.start_training({"name": "A", "size_id": "s0_1b", "budget_mult": 1.0}), "")
	_days(int(sim.cfg.training.min_days_base) - 1)
	assert_true(sim.state.models.is_empty())
	assert_eq(ModelSystem.eta_days(sim), 1)
	_days(1)
	assert_eq(sim.state.models.size(), 1)
	var m: Dictionary = sim.state.models[0]
	assert_eq(ModelSystem.stage(m), "avaliacao")
	assert_ne(sim.launch_model(m.id), "")


func test_avaliacao_revela_capacidade_dentro_da_margem() -> void:
	_setup_training()
	sim.start_training({"name": "A", "size_id": "s0_1b", "budget_mult": 1.0})
	_days(int(sim.cfg.training.min_days_base))
	var m: Dictionary = sim.state.models[0]
	var expected := float(m.expected_capability)
	_days(int(sim.cfg.training.eval_days))
	assert_eq(ModelSystem.stage(m), "pronto")
	var noise := float(sim.cfg.training.eval_noise)
	assert_true(absf(float(m.capability) / expected - 1.0) <= noise + 0.01, "%f vs %f" % [m.capability, expected])


func test_red_teaming_sobe_seguranca_com_retorno_decrescente() -> void:
	var m := _ready_model(40.0, 50.0)
	var days := int(sim.cfg.training.red_team_days)
	assert_eq(sim.red_team_model(m.id), "")
	assert_eq(ModelSystem.stage(m), "red_teaming")
	assert_ne(sim.launch_model(m.id), "", "não lança no meio do red teaming")
	_days(days)
	var first := float(m.safety) - 50.0
	assert_almost_eq(first, float(sim.cfg.training.red_team_safety), 0.01)
	sim.red_team_model(m.id)
	_days(days)
	var second := float(m.safety) - 50.0 - first
	assert_true(second < first)
	sim.red_team_model(m.id)
	_days(days)
	assert_ne(sim.red_team_model(m.id), "", "limite de rodadas")


func test_anuncio_cumprido_rende_holofote() -> void:
	var m := _ready_model()
	assert_eq(sim.announce_model(m.id), "")
	var after_announce := SpotlightSystem.value(sim)
	assert_true(after_announce > 0.0)
	assert_ne(sim.announce_model(m.id), "", "só anuncia uma vez")
	sim.launch_model(m.id)
	assert_true(sim.state.spotlight_log.any(func(e): return e.source.begins_with("Entregou")))


func test_anuncio_vencido_custa_reputacao() -> void:
	var m := _ready_model()
	sim.announce_model(m.id)
	var rep := ReputationSystem.value(sim, "public")
	_days(int(sim.cfg.training.announce_window_days))
	assert_true(ReputationSystem.value(sim, "public") < rep - 1.0)
	sim.launch_model(m.id)
	assert_false(sim.state.spotlight_log.any(func(e): return e.source.begins_with("Entregou")), "atrasado não ganha o bônus")


func test_pausa_automatica_em_marco_e_desligavel() -> void:
	sim.clock.set_paused(false)
	sim.notify("nada", "info")
	assert_false(sim.clock.paused)
	sim.notify("marco", "info", true)
	assert_true(sim.clock.paused)
	sim.clock.set_paused(false)
	sim.set_auto_pause(false)
	sim.notify("marco", "info", true)
	assert_false(sim.clock.paused)


func test_pausa_automatica_para_o_frame_no_meio() -> void:
	# Frame lento em 3x: vários dias acumulados. A pausa do dia 2 deve
	# parar o laço ali, sem avançar os outros dias do mesmo frame.
	var clock := SimClock.new()
	clock.day_seconds = 1.0
	var seen := [0]
	clock.day_passed.connect(func(_d):
		seen[0] += 1
		if seen[0] == 2:
			clock.set_paused(true))
	clock.set_paused(false)
	var days := clock.update(10.0)
	assert_eq(days, 2)
	assert_true(clock.paused)
	assert_eq(clock.update(1.0), 0)


func test_save_preserva_etapas_e_pausa() -> void:
	var m := _ready_model()
	sim.red_team_model(m.id)
	sim.set_auto_pause(false)
	_days(5)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	assert_eq(loaded.state.auto_pause, false)
	var lm := loaded.state.get_model(m.id)
	assert_eq(ModelSystem.stage(lm), "red_teaming")
	assert_true(lm.stage_days_left is int)


func test_save_da_versao_3_migra() -> void:
	var save := SaveSystem.serialize(sim)
	save.save_version = 3
	save.sim.state.models = [{"id": "m1", "lab_id": "player", "name": "Velho", "size_name": "1B", "capability": 30.0, "safety": 40.0,
		"inference_cost": 1.0, "techs": [], "trained": "2017-03-01", "launched": false, "launch_date": ""}]
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(ModelSystem.stage(loaded.state.get_model("m1")), "pronto")
	assert_eq(loaded.launch_model("m1"), "")


func test_primeiro_treino_pede_fundamentos() -> void:
	sim.accept_funding("fundo_vc")
	_hire("training")
	sim.rent_compute("k1", 4)
	sim.set_training_share(1.0)
	var err := sim.start_training({"name": "A", "size_id": "s0_1b", "budget_mult": 1.0})
	assert_true(err.contains("Mecanismo de atenção"), err)
