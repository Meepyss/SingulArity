extends TestCase
## Datacenter montado à mão: corredor, energia, calor, rede, fila de entrega,
## montagem automática e conversão de saves.

var data: DataRegistry
var sim: Simulation
var dc: Dictionary


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 4)
	sim.state.cash = 2000000000
	dc = _build("sala_servidores")


func _build(tier: String) -> Dictionary:
	# O prédio grande não cabe na rede do campus: o polo rende igual.
	var site := "polo" if tier == "campus" else SiteSystem.HOME
	if site != SiteSystem.HOME and not SiteSystem.is_open(sim, site):
		sim.state.sites.append({"id": site, "ready": sim.clock.date.to_iso(), "paid": 0, "announced": true, "tax_until": ""})
	assert_eq(sim.build_datacenter(tier, site), "")
	return sim.state.datacenters.back()


func _put(item_id: String, x: int, z: int, rot: int = 0) -> Dictionary:
	assert_eq(sim.place_rack_item(dc.id, item_id, x, z, rot), "", "%s em %d,%d" % [item_id, x, z])
	return dc.items.back()


func _arrive() -> void:
	for lot in sim.state.owned_gpus:
		lot.arrives = sim.clock.date.to_iso()
	RackSystem.refresh(sim)


func test_rack_precisa_de_corredor() -> void:
	_put("k1", 2, 0)
	assert_ne(sim.place_rack_item(dc.id, "switch", 2, 1, 0), "", "o corredor fica livre")
	assert_ne(sim.place_rack_item(dc.id, "k1", 2, 0, 0), "", "ocupado")
	assert_ne(sim.place_rack_item(dc.id, "k1", 3, 5, 0), "", "de cara para a parede")
	assert_ne(sim.place_rack_item(dc.id, "k1", 3, 0, 3), "", "de cara para outro rack")
	_put("k1", 2, 2, 2)  # frente a frente, no mesmo corredor
	_put("k1", 3, 5, 2)
	assert_ne(sim.place_rack_item(dc.id, "k1", 8, 0, 0), "", "fora do prédio")


func test_rack_precisa_de_predio() -> void:
	sim.state.datacenters.clear()
	assert_ne(sim.place_rack_item(dc.id, "k1", 0, 0, 0), "")
	assert_ne(sim.buy_gpus("k1", 1), "")


func test_calor_depende_de_onde_esta_o_ar() -> void:
	_put("k1", 0, 0)
	_put("k1", 7, 0)
	_arrive()
	assert_almost_eq(dc.out.pflops, 2 * 0.5 * float(sim.cfg.infra.hot_performance), 0.001, "sem refrigeração")
	var ar := _put("ar", 1, 0)
	assert_almost_eq(dc.items[0].cool, 1.0, 0.001, "ao alcance")
	assert_almost_eq(dc.items[1].cool, 0.0, 0.001, "longe demais")
	assert_eq(sim.move_rack_item(ar.id, dc.id, 6, 0, 0), "")
	assert_almost_eq(dc.items[1].cool, 1.0, 0.001)
	assert_almost_eq(dc.items[0].cool, 0.0, 0.001)


func test_ar_nao_segura_rack_denso() -> void:
	sim.clock.date = SimDate.new(2024, 1, 1)
	_put("b5", 0, 0)
	_put("ar", 1, 0)
	_arrive()
	assert_almost_eq(dc.items[0].cool, 120.0 / 150.0, 0.001)
	_put("liquida", 2, 0)
	assert_almost_eq(dc.items[0].cool, 1.0, 0.001)


func test_capacidade_da_refrigeracao_acaba() -> void:
	for x in 8:
		_put("k1", x, 0)
		if x != 3:
			_put("k1", x, 2, 2)
	_put("ar", 3, 2)
	var frios: int = dc.items.filter(func(it): return it.lot != "" and it.cool > 0.99).size()
	assert_eq(frios, 12, "240 kW esfriam 12 racks de 20 kW")


func test_rede_muda_so_o_treino() -> void:
	_put("k1", 0, 0)
	_put("ar", 1, 0)
	_arrive()
	sim.set_training_share(0.5)
	var serve := ComputeSystem.inference_pflops(sim)
	var treino := ComputeSystem.training_pflops(sim)
	assert_almost_eq(treino, serve * float(sim.cfg.infra.network_off), 0.0001)
	_put("switch", 2, 0)
	assert_almost_eq(ComputeSystem.training_pflops(sim), serve * float(sim.cfg.infra.network_on), 0.0001)
	assert_almost_eq(ComputeSystem.inference_pflops(sim), serve, 0.0001)


func test_energia_limita_e_transformador_aumenta() -> void:
	sim.clock.date = SimDate.new(2024, 1, 1)
	for x in 3:
		_put("b5", x, 0)
	assert_ne(sim.place_rack_item(dc.id, "b5", 3, 0, 0), "", "500 kW não seguram 4 racks de 150")
	var t := _put("transformador", 6, 3)
	_put("t3", 3, 0)
	_put("t3", 4, 0)
	assert_ne(sim.sell_rack_item(t.id), "", "o prédio ficaria sem energia")


func test_entrega_demora_e_so_depois_rende_e_gasta() -> void:
	_put("k1", 0, 0)
	_put("ar", 1, 0)
	var luz := InfraSystem.energy_cost(sim)
	assert_eq(InfraSystem.owned_pflops(sim), 0.0)
	assert_eq(InfraSystem.maintenance_cost(sim), 0.0)
	assert_eq(InfraSystem.depreciation(sim), 0)
	sim.advance_months(4)
	assert_almost_eq(InfraSystem.owned_pflops(sim), 0.5, 0.001)
	assert_true(InfraSystem.energy_cost(sim) > luz)
	assert_true(InfraSystem.maintenance_cost(sim) > 0.0)
	assert_eq(InfraSystem.delivery_months(sim, "k1"), 4)
	sim.clock.date = SimDate.new(2021, 1, 1)
	assert_eq(InfraSystem.delivery_months(sim, "k1"), 1, "geração velha sai logo")


func test_revenda_cai_com_a_geracao_nova_e_desfaz_no_dia() -> void:
	var antes := InfraSystem.committed(sim)
	var it := _put("k1", 0, 0)
	assert_eq(sim.sell_rack_item(it.id), "")
	assert_eq(InfraSystem.committed(sim), antes, "no mesmo dia volta tudo")
	assert_true(sim.state.owned_gpus.is_empty())
	_put("k1", 0, 0)
	var lot: Dictionary = sim.state.owned_gpus[0]
	sim.clock.date = SimDate.new(2017, 12, 1)
	var v := InfraSystem.resale_value(sim, lot)
	assert_true(v < int(lot.unit_price) * 0.85)
	sim.clock.date = SimDate.new(2018, 1, 1)
	assert_true(InfraSystem.resale_value(sim, lot) < v * 0.7, "saiu a K-2")


func test_comprar_montado_poe_refrigeracao() -> void:
	assert_eq(sim.buy_gpus("k1", 20), "")
	_arrive()
	assert_eq(RackSystem.racks(sim, dc).size(), 20)
	assert_almost_eq(dc.out.pflops, 10.0, 0.001, "todos frios")
	assert_true(dc.out.training < dc.out.pflops, "sem rede")


func test_comprar_montado_ao_lado_de_racks_quentes_deixa_o_novo_frio() -> void:
	for x in range(0, 7):
		if x > 0:
			_put("k1", x, 0)
		if x != 3:
			_put("k1", x, 2, 2)
	assert_eq(sim.buy_gpus("k1", 1), "")
	assert_almost_eq(RackSystem.racks(sim, dc).back().cool, 1.0, 0.001, "os vizinhos quentes não podem ficar com a refrigeração dele")


func test_comprar_montado_e_tudo_ou_nada() -> void:
	var antes := JSON.stringify([dc.items, sim.state.owned_gpus, sim.state.month_acc, sim.state.next_id])
	assert_ne(sim.buy_gpus("k1", 90), "")
	assert_eq(JSON.stringify([dc.items, sim.state.owned_gpus, sim.state.month_acc, sim.state.next_id]), antes)


func test_vender_lote_tira_os_racks() -> void:
	sim.buy_gpus("k1", 5)
	assert_eq(sim.sell_gpus(sim.state.owned_gpus[0].id, 2), "")
	assert_eq(RackSystem.racks(sim, dc).size(), 3)
	assert_eq(int(sim.state.owned_gpus[0].qty), 3)
	assert_eq(sim.sell_gpus(sim.state.owned_gpus[0].id), "")
	assert_eq(RackSystem.racks(sim, dc).size(), 0)


func test_montar_por_mim_resolve_o_calor() -> void:
	for x in 8:
		_put("k1", x, 0)
	_put("switch", 0, 5)
	_arrive()
	assert_eq(RackSystem.hot_racks(sim, dc), 8)
	assert_eq(sim.tidy_datacenter(dc.id), "")
	assert_eq(RackSystem.hot_racks(sim, dc), 0)
	assert_eq(RackSystem.racks(sim, dc).size(), 8)
	assert_eq(dc.items.filter(func(it): return it.item_id == "switch").size(), 1, "não perde peças")
	var uma := InfraSystem.committed(sim)
	assert_eq(sim.tidy_datacenter(dc.id), "")
	assert_eq(InfraSystem.committed(sim), uma, "montar de novo não cobra outra vez")


func test_montagem_automatica_nunca_quebra_as_regras() -> void:
	sim.clock.date = SimDate.new(2024, 1, 1)
	dc = _build("campus")
	for gpu in ["k1", "h4", "b5"]:
		assert_eq(sim.buy_gpus(gpu, 30), "", gpu)
	_arrive()
	assert_true(RackSystem.used_kw(sim, dc) <= RackSystem.capacity_kw(sim, dc))
	for d in sim.state.datacenters:
		for it in d.items:
			assert_eq(RackSystem.placement_error(sim, d, it.item_id, it.x, it.z, it.rot, it.id), "")
		assert_eq(RackSystem.hot_racks(sim, d), 0)


func test_save_antigo_ganha_racks_sem_perder_gpus() -> void:
	dc = _build("sala_servidores")
	var save := SaveSystem.serialize(sim)
	save.save_version = 25
	for d in save.sim.state.datacenters:
		d.erase("items")
		d.erase("out")
	save.sim.state.owned_gpus = [{"id": "hw900", "gpu_id": "k1", "name": "Nuvem K-1", "qty": 120, "pflops_each": 0.5, "power_kw": 20.0,
		"unit_price": 270000, "bought": "2017-01-01"}]
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_almost_eq(InfraSystem.owned_pflops(loaded), 60.0, 0.001, "nenhuma GPU perdida nem quente")
	var n := 0
	for d in loaded.state.datacenters:
		n += RackSystem.racks(loaded, d).size()
	assert_eq(n, 120)


func test_save_preserva_a_montagem() -> void:
	sim.buy_gpus("k1", 6)
	_put("switch", 7, 5)
	sim.advance_months(2)
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	assert_eq(JSON.stringify(loaded.state.datacenters), JSON.stringify(sim.state.datacenters))
	sim.advance_months(4)
	loaded.advance_months(4)
	assert_eq(loaded.state.cash, sim.state.cash)
	assert_eq(JSON.stringify(loaded.state.datacenters), JSON.stringify(sim.state.datacenters))
