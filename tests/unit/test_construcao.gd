extends TestCase
## Campus construído pelo jogador: prédio, móveis, mesas, conforto e marca.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	SpaceSystem.open_all(sim)  # o aluguel por espaços está no test_espacos_e_falhas
	sim.open_jobs()
	sim.accept_funding("fundo_vc")


func _contratar(n: int, equipe: String = "research") -> void:
	for i in n:
		if sim.state.candidates.is_empty():
			PeopleSystem.refresh_candidates(sim)
		assert_eq(sim.hire(sim.state.candidates[0].id, equipe), "")


func test_comeca_na_garagem_com_poucas_mesas() -> void:
	assert_eq(sim.state.campus.office, "garagem")
	assert_eq(CampusSystem.desks(sim).size(), 2)
	assert_eq(FinanceSystem.office_cost(sim), 12000)
	assert_eq(CampusSystem.assets_value(sim), 0, "o que veio com a garagem não é patrimônio comprado")


func test_comprar_sai_do_caixa_no_fechamento_e_fica_fora_da_dre() -> void:
	var antes := sim.state.cash
	assert_eq(sim.buy_item("copa", 0, 5), "")
	assert_eq(InfraSystem.committed(sim), 9000)
	assert_eq(CampusSystem.assets_value(sim), 9000)
	sim.advance_months(1)
	var dre: Dictionary = sim.state.statements[0]
	assert_eq(dre.capex, 9000)
	assert_eq(sim.state.cash, antes + int(dre.net_income) - 9000)


func test_nao_compra_sem_caixa_fora_da_area_nem_em_cima_de_outro() -> void:
	assert_ne(sim.buy_item("planta", 0, 0), "", "ocupado por mesa")
	assert_ne(sim.buy_item("planta", 0, 6), "", "recepção")
	assert_ne(sim.buy_item("planta", -1, 0), "")
	assert_ne(sim.buy_item("mesa_reuniao", 6, 3), "", "passa da parede")
	assert_ne(sim.buy_item("estacao_pesquisa", 5, 3), "", "só em 2020")
	assert_eq(sim.buy_item("tapete", 0, 0), "", "tapete vai embaixo da mesa")
	sim.state.cash = 100
	assert_ne(sim.buy_item("planta", 5, 5), "")
	assert_eq(sim.state.campus.items.size(), 3)


func test_girar_troca_largura_e_profundidade() -> void:
	assert_ne(sim.buy_item("copa", 7, 4), "")
	assert_eq(sim.buy_item("copa", 7, 4, 1), "")
	var it: Dictionary = sim.state.campus.items[-1]
	assert_eq(sim.move_item(it.id, 7, 3, 1), "", "o próprio lugar não atrapalha")
	assert_ne(sim.move_item(it.id, 0, 0, 0), "")
	assert_eq([it.x, it.z, it.rot], [7, 3, 1])


func test_vender_no_dia_devolve_tudo_depois_so_a_metade() -> void:
	sim.buy_item("copa", 0, 5)
	assert_eq(sim.sell_item(sim.state.campus.items[-1].id), "")
	assert_eq(InfraSystem.committed(sim), 0)
	sim.buy_item("copa", 0, 5)
	sim.clock.advance_day()
	sim.sell_item(sim.state.campus.items[-1].id)
	assert_eq(InfraSystem.committed(sim), 4500)


func test_sem_mesa_rende_menos_e_perde_moral() -> void:
	_contratar(3)
	var sem: Dictionary = CampusSystem.without_desk(sim)[0]
	assert_almost_eq(float(sem.workplace), 0.85, 0.0001)
	assert_true(CampusSystem.morale_term(sim, sem) < CampusSystem.morale_term(sim, sim.state.employees[0]))
	assert_eq(sim.furnish(), "")
	assert_eq(CampusSystem.without_desk(sim).size(), 0)
	assert_almost_eq(float(sem.workplace), 1.0, 0.0001)
	assert_ne(sim.furnish(), "", "nada a fazer")


func test_quem_sai_libera_a_mesa() -> void:
	_contratar(3)
	var sem: Dictionary = CampusSystem.without_desk(sim)[0]
	sim.fire(sim.state.employees[0].id)
	assert_false(CampusSystem.desk_of(sim, sem.id).is_empty())
	sim.assign_team(sem.id, "")
	assert_true(CampusSystem.desk_of(sim, sem.id).is_empty())


func test_escolher_quem_senta_troca_as_mesas() -> void:
	_contratar(2)
	sim.buy_item("estacao_dupla", 5, 0)
	var boa: Dictionary = sim.state.campus.items[-1]
	var a: Dictionary = sim.state.employees[0]
	assert_eq(boa.person, "", "ninguém troca de mesa sozinho")
	assert_eq(sim.seat_person(boa.id, a.id), "")
	assert_almost_eq(float(a.workplace), 1.04, 0.0001)
	var outra := CampusSystem.desk_of(sim, sim.state.employees[1].id)
	assert_eq(sim.seat_person(outra.id, a.id), "")
	assert_eq(boa.person, sim.state.employees[1].id)


func test_conforto_depende_de_variedade_e_do_tamanho_da_equipe() -> void:
	sim.buy_item("planta", 0, 5)
	_contratar(5)
	assert_almost_eq(CampusSystem.comfort(sim), 1.0, 0.0001)
	sim.buy_item("planta", 1, 5)
	assert_almost_eq(CampusSystem.comfort(sim), 1.0, 0.0001, "repetir não soma quando já cobre todos")
	_contratar(15)
	assert_almost_eq(CampusSystem.comfort(sim), 0.5, 0.0001)
	assert_almost_eq(CampusSystem.comfort_expected(sim), 7.0, 0.0001)


func test_mudar_de_predio_leva_os_moveis_para_o_inventario() -> void:
	sim.buy_item("copa", 0, 5)
	assert_eq(sim.build_room("simples", 5, 0, 3, 3), "")
	var ids: Array = sim.state.campus.items.map(func(i): return i.id)
	assert_eq(sim.move_office("andar"), "")
	assert_true(sim.state.campus.items.is_empty() and RoomSystem.rooms(sim).is_empty(), "o prédio novo está vazio")
	assert_eq(CampusSystem.stored(sim).map(func(i): return i.id), ids)
	assert_eq(FinanceSystem.office_cost(sim), 8000 + 2 * 6000)
	assert_eq(CampusSystem.assets_value(sim), 9000 + 60000 + 2 * 22500, "os móveis guardados seguem do lab, a sala não")
	assert_ne(sim.move_office("garagem"), "", "não tem volta")
	sim.state.cash = 200000
	assert_ne(sim.move_office("predio"), "")


func test_inventario_guarda_devolve_e_vende() -> void:
	_contratar(2)
	sim.buy_item("copa", 5, 0)
	sim.clock.advance_day()
	var copa: Dictionary = sim.state.campus.items[-1]
	assert_true(CampusSystem.comfort(sim) > 0.0)
	assert_eq(sim.store_item(copa.id), "")
	assert_almost_eq(CampusSystem.comfort(sim), 0.0, 0.0001, "guardado não atende ninguém")
	assert_ne(sim.store_item(copa.id), "", "já está guardado")
	assert_ne(sim.place_stored(copa.id, 0, 0), "", "lugar ocupado")
	var gasto := InfraSystem.committed(sim)
	assert_eq(sim.place_stored(copa.id, 5, 0, 1), "")
	assert_eq(InfraSystem.committed(sim), gasto, "pôr de volta é grátis")
	assert_eq(int(copa.rot), 1)
	sim.store_item(copa.id)
	assert_eq(sim.sell_item(copa.id), "")
	assert_eq(InfraSystem.committed(sim), gasto - 4500)
	assert_true(CampusSystem.stored(sim).is_empty())


func test_mesa_guardada_volta_antes_de_comprar_outra() -> void:
	_contratar(2)
	sim.buy_item("estacao_dupla", 5, 0)
	var boa: Dictionary = sim.state.campus.items[-1]
	assert_eq(sim.move_office("andar"), "")
	assert_eq(CampusSystem.without_desk(sim).size(), 2)
	assert_eq(CampusSystem.desks_to_buy(sim), 0)
	var gasto := InfraSystem.committed(sim)
	assert_eq(sim.furnish(), "")
	assert_eq(InfraSystem.committed(sim), gasto)
	assert_true(CampusSystem.without_desk(sim).is_empty() and boa in sim.state.campus.items, "a melhor primeiro")


func test_arrumar_por_mim_poe_tudo_o_que_cabe() -> void:
	for x in [0, 1, 2]:
		assert_eq(sim.buy_item("planta", 5 + x, 0), "")
	var total: int = sim.state.campus.items.size()
	sim.move_office("andar")
	assert_eq(sim.arrange_stored(), "")
	assert_eq(sim.state.campus.items.size(), total)
	assert_ne(sim.arrange_stored(), "", "inventário vazio")


func test_cada_predio_e_maior_que_o_anterior() -> void:
	var antes := {"width": 0, "depth": 0, "move_cost": -1, "monthly_cost": 0}
	for o in CampusSystem.offices(sim):
		for k in ["width", "depth", "move_cost", "monthly_cost"]:
			assert_true(o[k] > antes[k], "%s: %s" % [o.id, k])
		antes = o


func test_conquista_libera_um_objeto_unico() -> void:
	assert_ne(sim.buy_item("trofeu_equipe", 0, 5), "")
	_contratar(10)
	sim.advance_months(1)
	assert_true(AchievementSystem.has(sim, "dez_pessoas"))
	assert_eq(sim.buy_item("trofeu_equipe", 0, 5), "")
	assert_ne(sim.buy_item("trofeu_equipe", 1, 5), "", "só existe um")
	sim.sell_item(sim.state.campus.items[-1].id)
	assert_eq(sim.buy_item("trofeu_equipe", 1, 5), "", "guardado, pode voltar")


func test_marca_do_lab() -> void:
	assert_eq(sim.rename_lab("  Aurora  "), "")
	assert_eq(sim.state.company_name, "Aurora")
	assert_ne(sim.rename_lab(" "), "")
	assert_ne(sim.rename_lab("x".repeat(40)), "")
	assert_eq(sim.set_campus_style("color", "azul"), "")
	assert_ne(sim.set_campus_style("color", "invisivel"), "")
	assert_ne(sim.set_campus_style("office", "campus"), "", "prédio não é estilo")
	assert_eq(CampusSystem.style_of(sim, "color").id, "azul")


func test_save_guarda_o_campus() -> void:
	_contratar(3)
	sim.buy_item("copa", 0, 5, 0)
	sim.set_campus_style("emblem", "orbita")
	var r := SaveSystem.load_from_text(SaveSystem.to_text(sim), data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.campus, sim.state.campus)
	assert_eq(r.sim.state.employees, sim.state.employees)


func test_save_antigo_ganha_predio_e_mesas() -> void:
	_contratar(18)
	var d := SaveSystem.serialize(sim)
	d.save_version = 12
	d.sim.state.erase("campus")
	var r := SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(r.ok, r.error)
	assert_eq(CampusSystem.without_desk(r.sim).size(), 0)
	assert_eq(r.sim.state.campus.office, "andar")
	assert_eq(CampusSystem.assets_value(r.sim), 0)
