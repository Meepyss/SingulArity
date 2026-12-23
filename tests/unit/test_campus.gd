extends TestCase
## Planta do campus: o mundo 3D mostra o estado da partida sem mudar a regra.

var sim: Simulation


func before_each() -> void:
	var data := DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	SpaceSystem.open_all(sim)
	sim.open_jobs()
	sim.accept_funding(data.get_all("funding_offer")[0].id)


## Põe `n` pessoas a mais, divididas entre as equipes e a recepção.
func _encher(n: int) -> void:
	for i in n:
		var e := PeopleSystem.generate_candidate(sim)
		e.team = PeopleSystem.TEAMS[i % PeopleSystem.TEAMS.size()]
		sim.state.employees.append(e)


func test_todo_mundo_aparece_em_um_lugar_so_seu() -> void:
	for n in [0, 5, 40, 155]:
		_encher(n)
		var p := PlantaCampus.montar(sim)
		assert_eq(p.pessoas.size(), sim.state.employees.size() + sim.state.candidates.size())
		var usados := {}
		for id in p.pessoas:
			var l: Vector3 = p.pessoas[id].lugar
			assert_false(usados.has(l), "dois no mesmo lugar: %s" % l)
			usados[l] = true
			assert_true(p.escritorio.has_point(Vector2(l.x, l.z)), "%s fora do escritório" % l)


func test_pessoa_senta_na_mesa_dela() -> void:
	assert_eq(sim.hire(sim.state.candidates[0].id, "research"), "")
	var mesa := CampusSystem.desk_of(sim, sim.state.employees[0].id)
	var pessoa: Dictionary = PlantaCampus.montar(sim).pessoas[sim.state.employees[0].id]
	assert_true(pessoa.sentado)
	assert_eq(pessoa.lugar, Vector3(1, 0.01, 1 + PlantaCampus.ASSENTO_Z))
	assert_eq(sim.move_item(mesa.id, 4, 3, 1), "")
	pessoa = PlantaCampus.montar(sim).pessoas[sim.state.employees[0].id]
	assert_true(pessoa.lugar.is_equal_approx(Vector3(5 + PlantaCampus.ASSENTO_Z, 0.01, 4)), str(pessoa.lugar))


func test_todo_movel_cabe_no_espaco_que_ocupa() -> void:
	for def in sim.data.get_all("campus_item"):
		for rot in 4:
			var area := Rect2(CampusSystem.footprint(def, 3, 2, rot)).grow(0.03)
			for peca in PlantaCampus.pecas_do_movel(sim, def, 3, 2, rot):
				var caixa: AABB = peca[1] * Pecas.malha(peca[0]).get_aabb()
				assert_true(area.encloses(Rect2(caixa.position.x, caixa.position.z, caixa.size.x, caixa.size.z)), "%s, giro %d: %s" % [def.id, rot, caixa])


func test_toda_peca_da_marca_existe() -> void:
	for key in ["emblem", "floor"]:
		for o in CampusSystem.style_options(sim, key):
			assert_true(o.piece == Logo3D.PECA or Pecas.LIMITES.has(o.piece), o.piece)


func test_letreiro_leva_a_logo_do_jogador() -> void:
	var p := PlantaCampus.montar(sim)
	assert_true(p.pecas.has(Logo3D.PECA), "a logo é o emblema de quem não escolheu outro")
	var antes := Pecas.malha(Logo3D.PECA)
	assert_true(antes.get_faces().size() > 0)
	PlantaCampus.montar(sim)
	assert_eq(Pecas.malha(Logo3D.PECA), antes, "não refaz sem mudança")
	var logo := LogoSystem.logo_of(sim, "player")
	var forma := "circulo" if logo.shape != "circulo" else "quadrado"
	assert_eq(sim.set_lab_logo(LogoSystem.change(sim.data, logo, "shape", forma)), "")
	PlantaCampus.montar(sim)
	assert_ne(Pecas.malha(Logo3D.PECA), antes)
	sim.set_campus_style("emblem", "chip")
	assert_false(PlantaCampus.montar(sim).pecas.has(Logo3D.PECA))


func test_catalogo_mostra_a_logo_com_outro_emblema_em_uso() -> void:
	sim.set_campus_style("emblem", "chip")
	Logo3D._malha = null  # como numa sessão recém-aberta
	Logo3D._feita = ""
	PlantaCampus.montar(sim)
	PlantaCampus.pecas_do_movel(sim, {"width": 1, "depth": 1, "piece": Logo3D.PECA}, 0, 0, 0, true)
	assert_true(Pecas.malha(Logo3D.PECA) != null)


func test_moveis_viram_obstaculo_menos_o_tapete() -> void:
	sim.buy_item("copa", 0, 5)
	sim.buy_item("tapete", 5, 3)
	var grade: AStarGrid2D = PlantaCampus.montar(sim).grade
	assert_true(grade.is_point_solid(Vector2i(1, 5)))
	assert_false(grade.is_point_solid(Vector2i(5, 3)))


func test_montar_nao_muda_a_partida() -> void:
	_encher(8)
	var antes := str(sim.state.to_dict())
	PlantaCampus.montar(sim)
	assert_eq(str(sim.state.to_dict()), antes)


func test_mesa_acesa_so_com_gente() -> void:
	_encher(8)
	sim.furnish()
	var acesas: Array = PlantaCampus.montar(sim).pecas.mesa.dados.filter(func(d): return int(d.a) == Pecas.Luz.LIGADA)
	assert_eq(acesas.size(), 6)  # duas das oito pessoas estão sem equipe


func test_campus_mostra_a_montagem_do_datacenter() -> void:
	assert_true(PlantaCampus.montar(sim).pecas.has("placa_terreno"))
	sim.state.cash = 100000000
	assert_eq(sim.build_datacenter("sala_servidores"), "")
	var obra := PlantaCampus.montar(sim)
	assert_true(obra.pecas.has("guindaste") and not obra.pecas.has("rack"))
	assert_true(obra.predios.is_empty(), "em obra não recebe peça")
	var dc: Dictionary = sim.state.datacenters[0]
	dc.ready = sim.clock.date.to_iso()
	assert_false(PlantaCampus.montar(sim).pecas.has("rack"), "sem hardware, prédio vazio")
	assert_eq(sim.place_rack_item(dc.id, "k1", 0, 0, 0), "")
	assert_eq(sim.place_rack_item(dc.id, "transformador", 6, 4, 0), "")
	assert_true(PlantaCampus.montar(sim).pecas.has("dc_caixote"), "encomendado")
	sim.state.owned_gpus[0].arrives = sim.clock.date.to_iso()
	RackSystem.refresh(sim)
	var p := PlantaCampus.montar(sim)
	assert_eq(p.pecas.rack.onde.size(), 1)
	var predio: Rect2 = p.predios[0].area
	for m in p.moveis.filter(func(m): return dc.items.any(func(it): return it.id == m.id)):
		assert_true(predio.encloses(m.area))
	assert_true(PlantaCampus.camada_de_calor(sim, predio.position, dc.items).has("calor_quente"))


func test_pecas_de_datacenter_existem_e_nao_se_confundem_com_moveis() -> void:
	for def in sim.data.get_all("dc_item"):
		assert_true(Pecas.existe(def.piece), def.piece)
		assert_true(sim.data.get_item("campus_item", def.id).is_empty() and sim.data.get_item("gpu", def.id).is_empty(), def.id)


func test_plaquinhas_apontam_para_abas_que_existem() -> void:
	sim.state.cash = 100000000
	InfraSystem.build(sim, "sala_servidores")
	sim.rent_compute(ComputeSystem.available_offers(sim)[0].id, 1)
	var abas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0])
	var zonas: Array = PlantaCampus.montar(sim).zonas
	assert_eq(zonas.size(), 6)
	for z in zonas:
		assert_true(z.painel in abas, z.painel)
		assert_true(Etiquetas.conteudo(sim, z.id).valor != "", z.id)


func test_placar_sempre_mostra_o_jogador() -> void:
	var labs := Cartoes.ordem_placar(sim)
	assert_eq(labs.filter(func(l): return l.id == "player").size(), 1)
	for i in range(1, labs.size()):
		assert_true(labs[i - 1].share >= labs[i].share)
