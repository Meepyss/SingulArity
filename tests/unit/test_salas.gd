extends TestCase
## Planta do escritório: paredes, porta, função, ruído, alcance e lugares.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 4)
	# Obra na hora: aqui interessa a planta (o prazo é do test_obra_e_falhas).
	sim.cfg.works.room_days = 0
	sim.cfg.works.room_days_per_cell = 0
	sim.state.cash = 100000000
	assert_eq(sim.move_office("predio"), "")  # 20 x 14 de área útil
	SpaceSystem.open_all(sim)
	sim.state.campus.items.clear()


func _gente(team: String, n: int) -> Array:
	var out := []
	for i in n:
		var e := PeopleSystem.generate_candidate(sim)
		e.team = team
		sim.state.employees.append(e)
		out.append(e)
	return out


func _mesa(e: Dictionary, x: int, z: int, id: String = "mesa_simples") -> Dictionary:
	assert_eq(sim.buy_item(id, x, z), "", "mesa em %d,%d" % [x, z])
	var it: Dictionary = sim.state.campus.items.back()
	assert_eq(sim.seat_person(it.id, e.id), "")
	return it


func _ultima() -> Dictionary:
	return sim.state.campus.rooms.back()


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))


func test_sala_no_canto_paga_so_as_paredes_novas() -> void:
	# 4 x 4 no canto: 8 m de linha nova, 1 deles é a porta.
	assert_eq(sim.build_room("simples", 0, 0, 4, 4), "")
	assert_eq(int(_ultima().paid), 7 * 1500 + 1000)
	# Encostada na primeira: divide 4 m de parede.
	assert_eq(sim.build_room("simples", 4, 0, 4, 4), "")
	assert_eq(int(_ultima().paid), 7 * 1500 + 1000)
	assert_ne(sim.build_room("simples", 3, 3, 4, 4), "", "por cima de outra")
	assert_ne(sim.build_room("simples", 10, 0, 1, 4), "", "estreita")
	assert_ne(sim.build_room("pesquisa", 10, 0, 2, 3), "", "menor que o mínimo")
	assert_ne(sim.build_room("simples", 10, 12, 4, 4), "", "invade a recepção")


func test_derrubar_no_dia_devolve_tudo() -> void:
	var antes := InfraSystem.committed(sim)
	sim.build_room("simples", 0, 0, 4, 4)
	assert_eq(sim.remove_room(_ultima().id), "")
	assert_eq(InfraSystem.committed(sim), antes)
	assert_true(RoomSystem.walls(sim).is_empty())


func test_parede_nao_corta_movel_nem_movel_atravessa_parede() -> void:
	sim.buy_item("copa", 3, 0)
	assert_ne(sim.build_room("simples", 0, 0, 4, 4), "")
	assert_eq(sim.build_room("simples", 0, 0, 5, 4), "")
	assert_ne(sim.buy_item("copa", 4, 2), "", "atravessa a parede")
	var porta: Array = _ultima().door
	for c in RoomSystem.sides(Vector3i(porta[0], porta[1], porta[2])):
		assert_ne(sim.buy_item("planta", c.x, c.y), "", "tapa a porta")


func test_porta_da_para_a_recepcao_e_muda_de_lugar() -> void:
	sim.build_room("simples", 2, 2, 4, 4)
	var porta: Array = _ultima().door
	assert_eq(porta[2], 1)
	assert_eq(porta[1], 6, "na parede da frente")
	var vistas := {}
	for i in 16:
		vistas[str(_ultima().door)] = true
		assert_eq(sim.move_room_door(_ultima().id), "")
	assert_eq(vistas.size(), 16, "dá a volta inteira")


func test_sala_nao_prende_ninguem() -> void:
	# Um corredor de 2 m na lateral, com saída só pela frente, seria fechado.
	assert_eq(sim.build_room("simples", 2, 0, 18, 4), "")
	assert_ne(sim.build_room("simples", 0, 4, 20, 3), "", "tamparia o corredor da esquerda")
	assert_eq(sim.build_room("simples", 0, 5, 19, 3), "", "com passagem, pode")


func test_ruido_de_outra_equipe_e_parede_segura() -> void:
	var a: Dictionary = _gente("research", 1)[0]
	var b: Dictionary = _gente("product", 1)[0]
	_mesa(a, 0, 0)
	_mesa(b, 2, 0)
	var com_ruido: float = a.noise
	assert_almost_eq(com_ruido, 0.25 * (1.0 - 2.0 / 5.0), 0.0001)
	assert_almost_eq(float(a.workplace), 1.0 - 0.03 * com_ruido, 0.0001)
	assert_eq(sim.build_room("simples", 0, 0, 2, 3), "")
	assert_almost_eq(float(a.noise), com_ruido * 0.15, 0.0001)
	sim.assign_team(b.id, "research")
	assert_almost_eq(float(a.noise), 0.0, 0.0001, "a própria equipe não incomoda")


func test_copa_perto_da_mesa_faz_barulho() -> void:
	var a: Dictionary = _gente("research", 1)[0]
	_mesa(a, 0, 0)
	sim.buy_item("copa", 2, 0)
	assert_true(a.noise > 0.4)
	assert_eq(sim.move_item(sim.state.campus.items.back().id, 7, 0, 0), "")
	assert_almost_eq(float(a.noise), 0.0, 0.0001, "longe não incomoda")
	assert_almost_eq(float(a.comfort), 3.0, 0.0001, "e ainda atende")


func test_movel_so_atende_quem_esta_perto() -> void:
	var g := _gente("research", 2)
	_mesa(g[0], 0, 0)
	_mesa(g[1], 18, 0)
	sim.buy_item("planta", 0, 3)
	assert_almost_eq(float(g[0].comfort), 1.0, 0.0001)
	assert_almost_eq(float(g[1].comfort), 0.0, 0.0001)
	assert_almost_eq(CampusSystem.comfort(sim), 0.5, 0.0001, "a média da equipe")
	assert_eq(RoomSystem.served(sim, sim.state.campus.items.back()), 1)


func test_funcao_pede_moveis_e_so_ajuda_a_equipe_dela() -> void:
	var g := _gente("research", 1) + _gente("product", 1)
	_mesa(g[0], 0, 0)
	_mesa(g[1], 2, 0)
	assert_eq(sim.build_room("pesquisa", 0, 0, 5, 5), "")
	assert_ne(RoomSystem.missing(sim, _ultima()), "")
	var antes := float(g[0].workplace)
	var antes_outro := float(g[1].workplace)
	sim.buy_item("estante", 0, 3)
	assert_eq(RoomSystem.missing(sim, _ultima()), "")
	assert_almost_eq(float(g[0].workplace) - antes, 0.06 + 0.01, 0.0001)
	assert_almost_eq(float(g[1].workplace) - antes_outro, 0.01, 0.0001)


func test_copa_fechada_rende_mais_conforto() -> void:
	var a: Dictionary = _gente("research", 1)[0]
	_mesa(a, 0, 0)
	sim.buy_item("copa", 5, 0)
	sim.buy_item("sofa", 5, 2)
	var antes := float(a.comfort)
	assert_eq(sim.build_room("copa", 5, 0, 4, 4), "")
	assert_almost_eq(float(a.comfort), antes * 1.5, 0.0001)


func test_bonus_da_sala_nao_vaza_para_o_movel_de_fora() -> void:
	var serve := int(data.get_item("campus_item", "planta").serves)
	var g := _gente("research", serve * 2)
	for i in g.size():
		_mesa(g[i], i % 6 * 2, i / 6 * 3)
	sim.buy_item("copa", 13, 0)
	sim.buy_item("sofa", 13, 2)
	assert_eq(sim.build_room("copa", 13, 0, 4, 4), "")
	var antes := float(g[5].comfort)
	assert_eq(sim.buy_item("planta", 12, 5), "")
	assert_eq(sim.buy_item("planta", 13, 3), "")
	var plantas: Array = sim.state.campus.items.filter(func(it): return it.item_id == "planta")
	var parte := plantas.map(func(it): return float(serve) / RoomSystem.served(sim, it))
	assert_true(parte[0] + parte[1] > 1.0 and parte[1] < 1.0, "as duas somam mais que uma pessoa: %s" % [parte])
	assert_almost_eq(float(g[5].comfort) - antes, parte[1] * 1.5 + (1.0 - parte[1]), 0.0001, "só a de dentro rende mais")


func test_trocar_de_funcao_custa_reforma() -> void:
	sim.build_room("simples", 0, 0, 4, 3)
	var antes := InfraSystem.committed(sim)
	assert_eq(sim.set_room_kind(_ultima().id, "copa"), "")
	assert_eq(InfraSystem.committed(sim) - antes, 12 * 500)


func test_relacao_anda_mais_devagar_atras_da_parede() -> void:
	var g := _gente("research", 3)
	for i in 3:
		_mesa(g[i], i * 3, 0)
	assert_almost_eq(RoomSystem.bond_rate(sim, g[0], g[1]), 1.0, 0.0001)
	sim.build_room("simples", 0, 0, 5, 3)
	assert_almost_eq(RoomSystem.bond_rate(sim, g[0], g[1]), 0.7, 0.0001, "mesma sala")
	assert_almost_eq(RoomSystem.bond_rate(sim, g[0], g[2]), 0.5, 0.0001, "um fora")


func test_sentar_por_equipe_diminui_o_ruido() -> void:
	var g := []
	for i in 6:
		g.append_array(_gente("research", 1) + _gente("product", 1))
	for i in 12:
		_mesa(g[i], (i % 6) * 3, i / 6 * 4)
	var antes := RoomSystem.noise_loss(sim)
	assert_eq(sim.seat_by_team(), "")
	assert_true(RoomSystem.noise_loss(sim) < antes * 0.6, "%s -> %s" % [antes, RoomSystem.noise_loss(sim)])
	assert_true(CampusSystem.without_desk(sim).is_empty())


func test_quem_chega_senta_perto_da_equipe() -> void:
	var g := _gente("research", 1) + _gente("product", 1)
	_mesa(g[0], 0, 0)
	_mesa(g[1], 18, 0)
	sim.buy_item("mesa_simples", 3, 0)
	sim.buy_item("mesa_simples", 15, 0)
	var novo: Dictionary = _gente("product", 1)[0]
	CampusSystem.refresh(sim)
	assert_eq(int(CampusSystem.desk_of(sim, novo.id).x), 15)


func test_save_guarda_as_salas_e_o_antigo_abre_sem_elas() -> void:
	sim.build_room("simples", 0, 0, 4, 4)
	_gente("research", 2)
	sim.furnish()
	var loaded := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	assert_eq(JSON.stringify(loaded.state.campus), JSON.stringify(sim.state.campus))
	assert_eq(RoomSystem.walls(loaded), RoomSystem.walls(sim))
	var save := SaveSystem.serialize(sim)
	save.save_version = 27
	save.sim.state.campus.erase("rooms")
	var res := SaveSystem.migrate(save)
	assert_true(res.ok, res.error)
	assert_eq(Simulation.from_dict(res.data.sim, data).state.campus.rooms, [])


# --- No campus --------------------------------------------------------------------

func test_caminho_passa_pela_porta() -> void:
	assert_eq(sim.build_room("simples", 0, 0, 5, 5), "")
	var p := PlantaCampus.montar(sim)
	var caminho: Array = p.grade.get_id_path(Vector2i(10, 2), Vector2i(1, 1), true)
	var porta: Array = _ultima().door
	var lados := RoomSystem.sides(Vector3i(porta[0], porta[1], porta[2]))
	for i in caminho.size() - 1:
		assert_false(p.grade.separa(caminho[i], caminho[i + 1]), "atravessou a parede em %s" % caminho[i])
	assert_true(lados.all(func(c): return c in caminho), "usou a porta")


func test_planta_desenha_paredes_porta_e_placa() -> void:
	assert_eq(sim.build_room("copa", 0, 0, 4, 4), "")
	var p := PlantaCampus.montar(sim)
	assert_eq(p.pecas.divisoria.onde.size(), 7)
	assert_eq(p.pecas.divisoria_porta.onde.size(), 1)
	assert_eq(p.pecas.placa_copa.onde.size(), 1)
	assert_eq(p.pecas.divisoria_poste.onde.size(), 3, "a quina e as duas pontas")


func test_ninguem_usa_movel_do_outro_lado_da_parede() -> void:
	sim.buy_item("copa", 0, 3)  # a frente da copa fica na linha da parede
	var antes: int = PlantaCampus.montar(sim).vagas.size()
	assert_true(antes > 0)
	assert_eq(sim.build_room("simples", 0, 0, 4, 4), "")
	for v in PlantaCampus.montar(sim).vagas:
		assert_true(v.lugar.z < 4.0)


func test_marca_de_ruido_some_com_a_sala_que_esta_sendo_marcada() -> void:
	_mesa(_gente("research", 1)[0], 0, 0)
	sim.buy_item("pebolim", 3, 0)
	assert_eq(PlantaCampus.camada_de_ruido(sim).values()[0].size(), 4, "o espaço da mesa")
	assert_true(PlantaCampus.camada_de_ruido(sim, Rect2i(0, 0, 2, 3)).is_empty())
