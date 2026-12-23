extends TestCase
## Compute avançado: datacenter próprio, hardware comprado, energia e a
## contabilidade (investimento no caixa, depreciação na DRE).

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	# Instalação e obra na hora: aqui interessa a planta (o prazo é do test_obra_e_falhas).
	for def in data.get_all("dc_item"):
		def.install_days = 0
	sim = Simulation.create_new(data, 4)
	sim.state.cash = 50000000


func _ready_room() -> Dictionary:
	assert_eq(sim.build_datacenter("sala_servidores"), "")
	var dc: Dictionary = sim.state.datacenters.back()
	dc.ready = sim.clock.date.to_iso()
	return dc


## Faz chegar hoje o que está encomendado.
func _arrive() -> void:
	for lot in sim.state.owned_gpus:
		lot.arrives = sim.clock.date.to_iso()
	RackSystem.refresh(sim)


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.count("datacenter") >= 3)
	assert_true(data.count("energy_contract") >= 3)


func test_comeca_no_mercado_livre() -> void:
	assert_eq(sim.state.energy.contract_id, "spot")
	assert_true(InfraSystem.energy_price(sim) > 0.0)


func test_obra_leva_meses_e_e_investimento() -> void:
	var cash := sim.state.cash
	assert_eq(sim.build_datacenter("sala_servidores"), "")
	assert_eq(InfraSystem.power_capacity(sim), 0.0, "em obra não dá energia")
	sim.advance_months(1)
	var row: Dictionary = sim.state.statements.back()
	assert_eq(int(row.capex), 300000)
	assert_false(row.total_costs >= 300000 and int(row.net_income) < -300000, "obra não entra como custo na DRE")
	assert_true(sim.state.cash < cash)
	sim.advance_months(2)
	assert_true(InfraSystem.power_capacity(sim) > 0.0, "pronto depois da obra")


func test_tier_travado_por_ano() -> void:
	assert_ne(sim.build_datacenter("campus"), "")


func test_comprar_exige_energia() -> void:
	assert_ne(sim.buy_gpus("k1", 1), "", "sem datacenter pronto")
	_ready_room()
	assert_eq(sim.buy_gpus("k1", 20), "")
	assert_ne(sim.buy_gpus("k1", 3), "", "500 kW não seguram 23 racks de 20 kW e a refrigeração")


func test_hardware_proprio_soma_compute() -> void:
	_ready_room()
	var before := ComputeSystem.total_pflops(sim)
	sim.buy_gpus("k1", 4)
	assert_almost_eq(ComputeSystem.total_pflops(sim), before, 0.001, "ainda na fila de entrega")
	_arrive()
	assert_almost_eq(ComputeSystem.total_pflops(sim), before + 2.0, 0.001)


func test_operar_e_mais_barato_que_alugar() -> void:
	_ready_room()
	sim.buy_gpus("k1", 20)
	_arrive()
	var rent := 20 * int(data.get_item("gpu", "k1").monthly_cost)
	var own := InfraSystem.energy_cost(sim) + InfraSystem.maintenance_cost(sim)
	assert_true(own < rent * 0.5, "operar (%s) deveria custar bem menos que alugar (%s)" % [own, rent])


func test_depreciacao_na_dre_e_caixa_so_no_investimento() -> void:
	_ready_room()
	sim.buy_gpus("k1", 10)
	var price := InfraSystem.unit_price(sim, data.get_item("gpu", "k1")) * 10
	_arrive()
	sim.advance_months(1)
	var row: Dictionary = sim.state.statements.back()
	var years := float(sim.cfg.infra.depreciation_years)
	assert_almost_eq(float(row.depreciation), price / (years * 12.0), 2.0)
	assert_eq(int(row.capex), price + 300000 + 40000, "GPUs, sala e um refrigerador")


func test_depreciacao_soma_o_preco_em_48_parcelas() -> void:
	_ready_room()
	sim.buy_gpus("k1", 10)
	var price := float(InfraSystem.unit_price(sim, data.get_item("gpu", "k1")) * 10)
	var months := int(float(sim.cfg.infra.depreciation_years) * 12.0)
	var start := sim.state.statements.size()
	sim.advance_months(months + 6)
	var total := 0.0
	var charged := 0
	for row in sim.state.statements.slice(start):
		total += float(row.depreciation)
		if int(row.depreciation) > 0:
			charged += 1
	assert_eq(charged, months, "uma parcela por mês, nem mais nem menos")
	assert_almost_eq(total, price, float(months))


func test_revenda_cai_com_a_idade() -> void:
	_ready_room()
	sim.buy_gpus("k1", 2)
	var lot: Dictionary = sim.state.owned_gpus.back()
	var new_value := InfraSystem.resale_value(sim, lot)
	lot.bought = "2010-01-01"
	lot.arrives = "2010-01-01"
	assert_true(InfraSystem.resale_value(sim, lot) < new_value)
	assert_almost_eq(float(InfraSystem.resale_value(sim, lot)), float(lot.unit_price) * float(sim.cfg.infra.resale_floor), 1.0)
	var acc := int(sim.state.month_acc.capex)
	assert_eq(sim.sell_gpus(lot.id, 1), "")
	assert_true(int(sim.state.month_acc.capex) < acc, "revenda volta para o caixa")
	assert_eq(int(lot.qty), 1)


func test_contrato_fixo_trava_o_preco() -> void:
	assert_eq(sim.sign_energy_contract("fixo"), "")
	var p := InfraSystem.energy_price(sim)
	sim.advance_months(6)
	assert_almost_eq(InfraSystem.energy_price(sim), p, 0.001)


func test_mercado_livre_oscila() -> void:
	var prices := {}
	for i in 6:
		sim.advance_months(1)
		prices[InfraSystem.energy_price(sim)] = true
	assert_true(prices.size() > 1)


func test_renovavel_da_reputacao() -> void:
	var before := ReputationSystem.value(sim, "government")
	assert_eq(sim.sign_energy_contract("renovavel"), "")
	assert_true(ReputationSystem.value(sim, "government") > before)
	assert_true(InfraSystem.energy_price(sim) > InfraSystem.base_energy_price(sim, sim.clock.date) * 1.2)


func test_contrato_com_prazo_nao_troca_antes_de_vencer() -> void:
	assert_eq(sim.sign_energy_contract("renovavel"), "")
	var gov := ReputationSystem.value(sim, "government")
	assert_ne(sim.sign_energy_contract("spot"), "", "renovável é compromisso de 3 anos")
	assert_ne(sim.sign_energy_contract("fixo"), "")
	assert_eq(sim.state.energy.contract_id, "renovavel")
	assert_almost_eq(ReputationSystem.value(sim, "government"), gov, 0.0001)


func test_contrato_vence_e_volta_ao_mercado_livre() -> void:
	sim.sign_energy_contract("fixo")
	sim.advance_months(37)
	assert_eq(sim.state.energy.contract_id, "spot")


func test_save_preserva_infra() -> void:
	_ready_room()
	sim.buy_gpus("k1", 3)
	sim.sign_energy_contract("fixo")
	sim.advance_months(2)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	for key in ["datacenters", "owned_gpus", "energy"]:
		assert_eq(JSON.stringify(loaded.state.get(key)), JSON.stringify(sim.state.get(key)), key)
	sim.advance_months(3)
	loaded.advance_months(3)
	assert_eq(loaded.state.cash, sim.state.cash, "segue igual")


func test_save_antigo_migra() -> void:
	var save := SaveSystem.serialize(sim)
	save.save_version = 9
	for key in ["datacenters", "owned_gpus", "energy"]:
		save.sim.state.erase(key)
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(loaded.state.energy.contract_id, "spot")
	assert_eq(loaded.state.datacenters.size(), 0)
