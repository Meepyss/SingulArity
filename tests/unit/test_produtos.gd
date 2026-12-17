extends TestCase
## Produtos: chat para consumidor, contratos enterprise, foco dos modelos e
## ecossistema de apps sobre a API.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 11)
	sim.state.cash = 50000000
	sim.clock.date = SimDate.new(2022, 1, 1)


func _model(capability: float, safety: float, focus: String = "generalista") -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste", "size_name": "1B", "capability": capability,
		"safety": safety, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(), "launched": true,
		"launch_date": sim.clock.date.to_iso(), "stage": "pronto", "focus": focus}
	sim.state.models.append(m)
	sim.state.active_model_id = m.id
	return m


func _compute(qty: int) -> void:
	assert_eq(sim.rent_compute("t3", qty), "")
	sim.set_training_share(0.0)


func _offer(client_id: String) -> Dictionary:
	var cl := data.get_item("enterprise_client", client_id)
	var o := cl.duplicate(true)
	o.client_id = cl.id
	o.id = sim.state.new_id("ent")
	o.expires = "2030-01-01"
	sim.state.enterprise_offers.append(o)
	return o


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("model_focus") >= 4)
	assert_true(data.count("enterprise_client") >= 5)


func test_chat_exige_modelo_e_ano() -> void:
	assert_ne(sim.launch_chat(20.0), "", "sem modelo não lança")
	_model(30.0, 40.0)
	assert_ne(sim.launch_chat(20.0), "", "modelo fraco não lança")
	_model(80.0, 40.0)
	sim.clock.date = SimDate.new(2018, 1, 1)
	assert_ne(sim.launch_chat(20.0), "", "cedo demais")
	sim.clock.date = SimDate.new(2022, 1, 1)
	assert_eq(sim.launch_chat(20.0), "")
	assert_eq(int(sim.state.month_acc.products), int(sim.cfg.products.chat_launch_cost))


func test_chat_ganha_usuarios_e_receita() -> void:
	_model(90.0, 50.0)
	_compute(50)
	sim.launch_chat(20.0)
	sim.advance_months(3)
	assert_true(float(sim.state.chat.users) > 0.0)
	var row: Dictionary = sim.state.statements.back()
	assert_true(int(row.chat_revenue) > 0)
	assert_eq(int(row.revenue), int(row.api_revenue) + int(row.chat_revenue) + int(row.enterprise_revenue))


func test_preco_alto_tem_menos_usuarios() -> void:
	_model(90.0, 50.0)
	var cheap := ProductSystem.chat_target(sim, sim.clock.date, 10.0)
	var pricey := ProductSystem.chat_target(sim, sim.clock.date, 40.0)
	assert_true(cheap > pricey)


func test_chat_usa_compute_antes_da_api() -> void:
	var m := _model(90.0, 50.0)
	_compute(10)
	var before := ProductSystem.api_capacity(sim, m)
	sim.launch_chat(20.0)
	sim.state.chat.users = 100000.0
	assert_true(ProductSystem.api_capacity(sim, m) < before)


func test_sem_compute_chat_perde_usuarios() -> void:
	_model(90.0, 50.0)
	sim.launch_chat(20.0)
	sim.state.chat.users = 1000000.0
	sim.advance_months(1)
	assert_true(float(sim.state.chat.users) < 1000000.0 * 0.6)


func test_foco_troca_capacidade() -> void:
	var spec := {"size_id": "s1b", "budget_mult": 1.0, "alignment_share": 0.0, "techs": []}
	var size: Dictionary = data.get_all("model_size")[0]
	spec.size_id = size.id
	var gen := ModelSystem.estimate(sim, spec)
	spec.focus = "codigo"
	var code := ModelSystem.estimate(sim, spec)
	assert_true(code.capability < gen.capability)
	spec.focus = "agentes"
	assert_true(ModelSystem.estimate(sim, spec).errors.any(func(e): return "2023" in e), "agentes só em 2023")


func test_foco_codigo_melhora_a_api() -> void:
	var gen := _model(80.0, 50.0)
	var code := _model(80.0, 50.0, "codigo")
	assert_true(ProductSystem.api_utility(sim, code) > ProductSystem.api_utility(sim, gen))


func test_contrato_exige_requisitos() -> void:
	_model(60.0, 30.0)
	var o := _offer("banco")
	assert_ne(sim.accept_enterprise(o.id), "", "segurança baixa")
	var o2 := _offer("software")
	assert_ne(sim.accept_enterprise(o2.id), "", "precisa de foco em código")
	_model(60.0, 30.0, "codigo")
	assert_eq(sim.accept_enterprise(o2.id), "")
	assert_eq(sim.state.enterprise_contracts.size(), 1)


func test_contrato_paga_e_conclui() -> void:
	_model(95.0, 70.0)
	_compute(50)
	var o := _offer("varejista")
	assert_eq(sim.accept_enterprise(o.id), "")
	sim.advance_months(1)
	assert_eq(int(sim.state.statements.back().enterprise_revenue), int(o.monthly_value))
	sim.advance_months(int(o.months))
	assert_true(sim.state.enterprise_contracts.is_empty())
	assert_true(sim.state.enterprise_log.back().text.begins_with("Concluído"))


func test_contrato_quebrado_cobra_multa() -> void:
	var m := _model(95.0, 70.0)
	_compute(50)
	var o := _offer("banco")
	assert_eq(sim.accept_enterprise(o.id), "")
	m.safety = 20.0
	var rep := ReputationSystem.value(sim, "public")
	sim.advance_months(1)
	assert_true(sim.state.enterprise_contracts.is_empty())
	assert_eq(int(sim.state.statements.back().products), int(o.penalty))
	assert_true(ReputationSystem.value(sim, "public") < rep)


func test_ofertas_aparecem_e_vencem() -> void:
	_model(95.0, 70.0)
	_compute(20)
	sim.advance_months(24)
	var seen := sim.state.enterprise_offers.size() + sim.state.enterprise_log.size()
	for n in sim.state.notifications:
		if "Proposta enterprise" in n.message:
			seen += 1
	assert_true(seen > 0, "em 2 anos alguma proposta aparece")
	assert_true(sim.state.enterprise_offers.size() <= int(sim.cfg.products.enterprise_max_offers))


func test_apps_crescem_com_share_e_preco_baixo() -> void:
	sim.state.market_share = 0.2
	sim.state.api_price = MarketSystem.reference_price(sim, sim.clock.date)
	ProductSystem._tick_apps(sim, sim.clock.date)
	var normal := float(sim.state.api_apps)
	sim.state.api_apps = 0.0
	sim.state.api_price *= 0.5
	ProductSystem._tick_apps(sim, sim.clock.date)
	assert_true(normal > 0.0 and float(sim.state.api_apps) > normal)


func test_save_preserva_produtos() -> void:
	_model(95.0, 70.0)
	_compute(50)
	sim.launch_chat(25.0)
	var o := _offer("varejista")
	sim.accept_enterprise(o.id)
	sim.advance_months(2)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["chat", "enterprise_contracts", "enterprise_offers", "api_apps"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)


func test_save_antigo_migra() -> void:
	var save := SaveSystem.serialize(sim)
	save.save_version = 10
	for key in ["chat", "enterprise_offers", "enterprise_contracts", "enterprise_log", "api_apps"]:
		save.sim.state.erase(key)
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(loaded.state.chat.launched, false)
	assert_eq(loaded.state.enterprise_contracts.size(), 0)


func test_chat_entra_no_run_rate() -> void:
	_model(90.0, 50.0)
	var before := FinanceSystem.run_rate(sim)
	sim.launch_chat(20.0)
	assert_eq(FinanceSystem.run_rate(sim) - before, int(sim.cfg.products.chat_monthly_fixed))


func test_previsao_de_atendimento_com_contrato() -> void:
	_model(95.0, 70.0)
	_compute(1)
	var o := _offer("orgao_publico")
	assert_almost_eq(ProductSystem.served_after(sim, float(o.tokens_m)), 1.0, 0.0001, "compute sobrando")
	var cap := MarketSystem.player_capacity(sim, sim.state.active_model())
	assert_true(ProductSystem.served_after(sim, cap * 2.0) < float(sim.cfg.products.enterprise_min_served),
		"contrato maior que a capacidade: a previsão mostra o risco antes de aceitar")
