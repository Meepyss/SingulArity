extends TestCase
## Planta do campus: o mundo 3D mostra o estado da partida sem mudar a regra.

var sim: Simulation


func before_each() -> void:
	var data := DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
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


func test_quem_fica_nao_muda_de_mesa_quando_outro_sai() -> void:
	_encher(16)
	var lugares := {}
	PlantaCampus.montar(sim, 45.0, lugares)
	var pesquisa := PeopleSystem.team(sim, "research")
	var antes: Dictionary = lugares[pesquisa[-1].id].duplicate()
	assert_eq(sim.fire(pesquisa[0].id), "")
	PlantaCampus.montar(sim, 45.0, lugares)
	assert_eq(lugares[pesquisa[-1].id], antes)
	assert_false(lugares.has(pesquisa[0].id))


func test_montar_nao_muda_a_partida() -> void:
	_encher(8)
	var antes := str(sim.state.to_dict())
	PlantaCampus.montar(sim)
	assert_eq(str(sim.state.to_dict()), antes)


func test_mesa_acesa_so_com_gente() -> void:
	_encher(8)
	var acesas: Array = PlantaCampus.montar(sim).pecas.mesa.dados.filter(func(d): return int(d.a) == Pecas.Luz.LIGADA)
	assert_eq(acesas.size(), 6)  # duas das oito pessoas estão sem equipe


func test_racks_seguem_a_lotacao_do_datacenter() -> void:
	assert_true(PlantaCampus.montar(sim).pecas.has("placa_terreno"))
	sim.state.cash = 100000000
	assert_eq(InfraSystem.build(sim, "sala_servidores"), "")
	var obra := PlantaCampus.montar(sim)
	assert_true(obra.pecas.has("guindaste") and not obra.pecas.has("rack"))
	sim.state.datacenters[0].ready = sim.clock.date.to_iso()
	assert_false(PlantaCampus.montar(sim).pecas.has("rack"), "sem hardware, prédio vazio")
	var gpu: Dictionary = ComputeSystem.available_offers(sim)[0]
	assert_eq(InfraSystem.buy(sim, gpu.id, 1), "")
	var poucos: int = PlantaCampus.montar(sim).pecas.rack.onde.size()
	assert_true(poucos >= 1)
	assert_eq(InfraSystem.buy(sim, gpu.id, int(InfraSystem.power_capacity(sim) / float(gpu.power_kw)) - 1), "")
	assert_true(PlantaCampus.montar(sim).pecas.rack.onde.size() > poucos)
	assert_true(PlantaCampus.montar(sim).pecas.rack.onde.size() <= 12)


func test_todo_datacenter_tem_vagas_de_rack() -> void:
	for t in sim.data.get_all("datacenter"):
		assert_true(PlantaCampus.VAGAS_RACK.has(t.id), t.id)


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
