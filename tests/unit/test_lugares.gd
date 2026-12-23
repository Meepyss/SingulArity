extends TestCase
## Datacenters fora do campus: terreno, licença e o que cada lugar muda.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 4)
	sim.state.cash = 200000000


func _open(id: String) -> void:
	assert_eq(sim.buy_site(id), "")
	SiteSystem.owned(sim, id).ready = sim.clock.date.to_iso()


## Sala de servidores com 10 racks ligados no lugar.
func _room(site: String) -> Dictionary:
	if site != SiteSystem.HOME:
		_open(site)
	assert_eq(sim.build_datacenter("sala_servidores", site), "")
	var dc: Dictionary = sim.state.datacenters.back()
	for x in 5:
		assert_eq(sim.place_rack_item(dc.id, "k1", x, 0, 0), "")
		assert_eq(sim.place_rack_item(dc.id, "k1", x, 2, 2), "")
	for lot in sim.state.owned_gpus:
		lot.arrives = sim.clock.date.to_iso()
	RackSystem.refresh(sim)
	return dc


func test_o_campus_e_o_ponto_de_partida() -> void:
	var c := SiteSystem.def_of(sim, SiteSystem.HOME)
	for key in ["build_mult", "energy_mult", "cooling_mult", "outage_mult", "serving"]:
		assert_eq(float(c[key]), 1.0, key)
	assert_true(SiteSystem.is_open(sim, SiteSystem.HOME))
	assert_eq(SiteSystem.all(sim).size(), 5)
	assert_ne(sim.buy_site(SiteSystem.HOME), "")


func test_nenhum_lugar_e_melhor_em_tudo() -> void:
	# Maior é melhor nos positivos; menor, nos negativos.
	var score := func(s: Dictionary) -> Array: return [-float(s.land_price), -float(s.license_months), float(s.grid_kw), -float(s.build_mult), -float(s.energy_mult),
		float(s.cooling_mult), -float(s.outage_mult), float(s.serving), -float(s.crew_monthly), -float(s.tax_chance)]
	for a in SiteSystem.all(sim):
		for b in SiteSystem.all(sim):
			if a.id != b.id:
				var pa: Array = score.call(a)
				var pb: Array = score.call(b)
				assert_true(range(pa.size()).any(func(i): return pb[i] > pa[i]), "%s ganha de %s em tudo" % [a.id, b.id])


func test_terreno_espera_a_licenca() -> void:
	assert_ne(sim.build_datacenter("sala_servidores", "serra"), "", "sem terreno")
	assert_eq(sim.buy_site("serra"), "")
	assert_eq(InfraSystem.committed(sim), 4000000)
	assert_ne(sim.buy_site("serra"), "", "não compra duas vezes")
	assert_ne(sim.build_datacenter("sala_servidores", "serra"), "", "a licença não saiu")
	sim.advance_months(3)
	assert_true(SiteSystem.owned(sim, "serra").announced)
	assert_eq(sim.build_datacenter("sala_servidores", "serra"), "")
	assert_eq(sim.state.datacenters[0].site, "serra")


func test_a_rede_do_lugar_limita_os_predios() -> void:
	sim.clock.date = SimDate.new(2024, 1, 1)
	assert_ne(sim.build_datacenter("campus"), "", "72 MW não cabem no bairro")
	for i in 2:
		assert_eq(sim.build_datacenter("datacenter_pequeno"), "")
	assert_ne(sim.build_datacenter("datacenter_pequeno"), "", "o terceiro passa da rede")
	_open("deserto")
	assert_eq(sim.build_datacenter("campus", "deserto"), "")


func test_incentivo_barateia_a_construcao() -> void:
	_open("litoral")
	var antes := InfraSystem.committed(sim)
	assert_eq(sim.build_datacenter("sala_servidores", "litoral"), "")
	assert_eq(InfraSystem.committed(sim) - antes, 210000)


func test_distancia_pesa_na_api_e_nao_no_treino() -> void:
	var dc := _room("serra")
	var perto := 0.0
	for it in dc.items:
		perto += 0.5 * RackSystem.performance(sim, it)
	assert_almost_eq(float(dc.out.pflops), perto * 0.85, 0.001)
	assert_almost_eq(float(dc.out.training), perto * float(sim.cfg.infra.network_off), 0.001)


func test_clima_muda_o_que_o_refrigerador_rende() -> void:
	RackSystem.def_of(sim, "ar").cooling_kw = 60.0
	var cool := {}
	for site in ["serra", "deserto"]:
		var dc := _room(site)
		sim.place_rack_item(dc.id, "ar", 5, 0, 0)
		RackSystem.refresh(sim)
		cool[site] = dc.items.reduce(func(acc, it): return acc + float(it.cool), 0.0)
	assert_true(cool.serra > cool.deserto, str(cool))


func test_clima_divide_as_quebras() -> void:
	var it: Dictionary = _room("serra").items[0]
	assert_almost_eq(FaultSystem.failure_chance(sim, it, 1.4) * 1.4, FaultSystem.failure_chance(sim, it), 0.00001)


func test_energia_equipe_e_taxa() -> void:
	_room("deserto")
	var kw := RackSystem.running_kw(sim, sim.state.datacenters[0])
	var cheio := kw * float(sim.cfg.infra.hours_per_month) / 1000.0 * InfraSystem.energy_price(sim)
	assert_almost_eq(InfraSystem.energy_cost(sim), cheio * 0.4, 0.01)
	assert_eq(InfraSystem.fixed_cost(sim), 10000.0 + 70000.0)
	SiteSystem.owned(sim, "deserto").tax_until = "2017-06-01"
	assert_almost_eq(InfraSystem.energy_cost(sim), cheio * 0.6, 0.01)
	sim.clock.date = SimDate.new(2017, 6, 1)
	assert_false(SiteSystem.is_taxed(sim, "deserto"))


func test_governo_amigo_diminui_a_chance_de_taxa() -> void:
	sim.state.reputation.government = 100.0
	var amigo := SiteSystem.tax_chance(sim, "litoral")
	sim.state.reputation.government = 0.0
	assert_almost_eq(SiteSystem.tax_chance(sim, "litoral"), amigo * 3.0, 0.0001)


func test_taxa_so_onde_ha_predio() -> void:
	SiteSystem.def_of(sim, "litoral").tax_chance = 1000.0
	_open("litoral")
	SiteSystem.tick_month(sim)
	assert_false(SiteSystem.is_taxed(sim, "litoral"))
	assert_eq(sim.build_datacenter("sala_servidores", "litoral"), "")
	SiteSystem.tick_month(sim)
	assert_true(SiteSystem.is_taxed(sim, "litoral"))


func test_vender_o_terreno() -> void:
	_open("polo")
	assert_eq(sim.build_datacenter("sala_servidores", "polo"), "")
	assert_ne(sim.sell_site("polo"), "", "tem prédio")
	sim.state.datacenters.clear()
	var antes := InfraSystem.committed(sim)
	assert_eq(sim.sell_site("polo"), "")
	assert_eq(antes - InfraSystem.committed(sim), 6400000)
	assert_true(sim.state.sites.is_empty())


func test_peca_nao_viaja_entre_lugares() -> void:
	var dc := _room("deserto")
	assert_eq(sim.build_datacenter("sala_servidores"), "")
	var casa: Dictionary = sim.state.datacenters.back()
	assert_ne(sim.move_rack_item(dc.items[0].id, casa.id, 0, 0, 0), "")
	assert_eq(sim.build_datacenter("sala_servidores", "deserto"), "")
	assert_eq(sim.move_rack_item(dc.items[0].id, sim.state.datacenters.back().id, 0, 0, 0), "")


func test_save_antigo_fica_no_campus() -> void:
	sim.build_datacenter("sala_servidores")
	var save := SaveSystem.serialize(sim)
	save.save_version = 29
	save.sim.state.erase("sites")
	save.sim.state.datacenters[0].erase("site")
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	var loaded := Simulation.from_dict(res.data.sim, data)
	assert_eq(loaded.state.datacenters[0].site, SiteSystem.HOME)
	assert_eq(loaded.state.sites, [])


func test_salvar_e_carregar_guarda_os_terrenos() -> void:
	_open("serra")
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var loaded := Simulation.from_dict(d, data)
	assert_eq(loaded.state.sites, sim.state.sites)
	assert_eq(typeof(loaded.state.sites[0].paid), TYPE_INT)


func test_compra_montada_vai_para_o_lugar_escolhido() -> void:
	assert_eq(sim.build_datacenter("sala_servidores"), "")
	_open("serra")
	assert_ne(sim.buy_gpus("k1", 1, "serra"), "", "sem prédio lá")
	assert_eq(sim.build_datacenter("sala_servidores", "serra"), "")
	assert_eq(sim.buy_gpus("k1", 2, "serra"), "")
	assert_eq(RackSystem.racks(sim, sim.state.datacenters[0]).size(), 0)
	assert_eq(RackSystem.racks(sim, sim.state.datacenters[1]).size(), 2)


func test_todo_lugar_tem_foto_e_paisagem() -> void:
	for s in SiteSystem.all(sim):
		assert_true(ResourceLoader.exists("res://assets/lugares/%s.jpg" % s.id), s.id)
		if s.id == SiteSystem.HOME:
			continue
		_open(s.id)
		for giro in [45.0, 135.0, 225.0, 315.0]:
			var vazio := PlantaCampus.montar(sim, giro, s.id)
			assert_true(vazio.predios.is_empty() and vazio.pessoas.is_empty(), "só o terreno")
			for peca in vazio.pecas:
				assert_true(Pecas.LIMITES.has(peca) or peca == Logo3D.PECA, peca)
		assert_eq(sim.build_datacenter("sala_servidores", s.id), "")
		assert_eq(PlantaCampus.montar(sim, 45.0, s.id).predios.size(), 1)
	assert_true(PlantaCampus.montar(sim).predios.is_empty(), "o campus não mostra os de fora")
