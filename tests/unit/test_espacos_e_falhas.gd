extends TestCase
## Espaços alugados, terreno próprio, quebras, queda de energia,
## reserva e manutenção.

var data: DataRegistry
var sim: Simulation
var dc: Dictionary


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 4)
	sim.state.cash = 2000000000
	assert_eq(sim.build_datacenter("sala_servidores"), "")
	dc = sim.state.datacenters[0]


## Compra o terreno e já recebe a escritura.
func _terreno(id: String = "terreno_bairro") -> void:
	assert_eq(sim.buy_land(id, false), "")
	sim.state.campus.plot.ready = sim.clock.date.to_iso()


func _put(item_id: String, x: int, z: int, rot: int = 0) -> Dictionary:
	assert_eq(sim.place_rack_item(dc.id, item_id, x, z, rot), "", "%s em %d,%d" % [item_id, x, z])
	for lot in sim.state.owned_gpus:
		lot.arrives = sim.clock.date.to_iso()
	RackSystem.refresh(sim)
	return dc.items.back()


## Avança com a rede elétrica e as peças sem sorteio de falha.
func _quiet() -> void:
	for key in ["rack_failure", "outage_chance"]:
		sim.cfg.infra[key] = 0.0
	sim.data.get_item("maintenance_plan", "padrao").failure_mult = 0.0


func _days(n: int) -> void:
	for i in n:
		sim.clock.advance_day()


func _dark(days: int) -> void:
	dc.blackout = {"since": sim.clock.date.to_iso(), "until": sim._plus_days(days)}
	RackSystem.refresh(sim)


# --- Alugar -----------------------------------------------------------------------

func test_comeca_com_meia_garagem_e_o_resto_apagado() -> void:
	assert_eq(SpaceSystem.blocks(sim).size(), 1)
	assert_eq(CampusSystem.monthly_cost(sim), 8000)
	assert_ne(sim.buy_item("mesa_simples", 5, 0), "", "espaço apagado")
	assert_false(RoomSystem._inside(sim, Vector3i(4, 0, 0)), "a divisa conta como parede de fora")
	assert_eq(sim.add_office_block(1), "")
	assert_eq(sim.buy_item("mesa_simples", 5, 0), "")
	assert_eq(CampusSystem.monthly_cost(sim), 12000)
	assert_eq(SpaceSystem.next_block(sim), -1, "a garagem acabou")


func test_espaco_precisa_encostar_no_que_ja_e_do_lab() -> void:
	assert_eq(sim.move_office("predio"), "")  # 4 x 2 blocos; o fundo é 0 a 3
	sim.state.campus.blocks = [SpaceSystem._new_block(sim, 4, 0)]
	assert_ne(sim.add_office_block(1), "", "fundo sem passagem")
	assert_eq(sim.add_office_block(0), "", "atrás do que já tem")
	assert_ne(sim.return_office_block(4), "", "o do fundo ficaria sem passagem")
	assert_eq(sim.return_office_block(0), "")
	assert_ne(sim.return_office_block(4), "", "o último fica")


func test_nao_devolve_espaco_com_movel() -> void:
	SpaceSystem.open_all(sim)
	sim.buy_item("mesa_simples", 5, 0)
	assert_ne(sim.return_office_block(1), "")
	sim.sell_item(sim.state.campus.items[-1].id)
	assert_eq(sim.return_office_block(1), "")


## No andar inteiro, uma sala no canto com a porta na parede da direita.
func _sala_com_porta_para_o_lado(largura: int) -> void:
	assert_eq(sim.move_office("andar"), "")
	SpaceSystem.open_all(sim)
	assert_eq(sim.build_room("copa", 0, 0, largura, 5), "")
	sim.state.campus.rooms[0].door = [largura, 2, 0]


func test_nao_devolve_espaco_que_da_na_porta_de_uma_sala() -> void:
	_sala_com_porta_para_o_lado(7)
	assert_ne(sim.return_office_block(1), "", "a porta abriria para o apagado")
	sim.state.campus.rooms[0].door = [3, 5, 1]
	assert_eq(sim.return_office_block(1), "")


func test_mudanca_abre_um_lugar_maior_que_o_antigo_inteiro() -> void:
	var q := SpaceSystem.move_quote(sim, "andar")
	assert_eq(q.erro, "")
	assert_eq([q.area, q.aluguel, q.custo], [70, 20000, 105000])
	assert_eq(sim.state.campus.office, "garagem", "olhar o preço não muda nada")
	assert_eq(sim.move_office("andar"), "")
	assert_eq(SpaceSystem.blocks(sim).map(func(b): return b.block), [2, 3], "a fileira da frente")
	assert_eq(CampusSystem.monthly_cost(sim), 20000)
	assert_ne(sim.move_office("garagem"), "", "não tem volta")


func test_aviso_da_mudanca_soma_o_que_nao_volta() -> void:
	assert_eq(sim.move_office("andar"), "")
	var espacos := SpaceSystem._paid(SpaceSystem.blocks(sim))
	assert_eq(SpaceSystem.lost_on_move(sim), espacos, "móvel não entra: vai para o inventário")
	assert_eq(sim.build_room("simples", 0, 5, 3, 3), "")
	assert_eq(SpaceSystem.lost_on_move(sim), espacos + int(sim.state.campus.rooms[0].paid))
	sim.state.campus.land = 1000000
	assert_eq(SpaceSystem.lost_on_move(sim), espacos + int(sim.state.campus.rooms[0].paid) + 200000, "a venda da terra devolve 80%")


# --- Terreno próprio --------------------------------------------------------------

func test_terreno_tem_preco_prazo_e_negociacao() -> void:
	assert_eq(sim.buy_land("terreno_bairro", true), "")
	assert_eq(int(SpaceSystem.plot(sim).paid), 765000, "15% a menos")
	assert_ne(sim.add_office_block(4, true), "", "sem escritura")
	assert_ne(sim.sell_land(), "")
	assert_ne(sim.buy_land("terreno_avenida", false), "", "um por vez")
	_days(40)
	assert_ne(sim.add_office_block(4, true), "", "negociar demora")
	_days(55)
	assert_eq(sim.add_office_block(4, true), "")
	assert_ne(sim.add_office_block(3, true), "", "fundo sem ligação")
	assert_eq(sim.add_office_block(0, true), "", "constrói na ordem que quiser")


func test_construir_e_mudar_para_o_terreno() -> void:
	_quiet()
	_terreno()
	var aluguel := CampusSystem.monthly_cost(sim)
	assert_ne(sim.move_office("terreno_bairro"), "", "nada construído")
	assert_eq(sim.add_office_block(4, true), "")
	assert_eq(sim.add_office_block(0, true), "")
	assert_eq(CampusSystem.monthly_cost(sim), aluguel + 2 * 3000, "bloco de pé já paga conta")
	var moveis: Array = sim.state.campus.items.map(func(i): return i.id)
	var investido := SpaceSystem.invested(sim)
	assert_eq(sim.move_office("terreno_bairro"), "")
	assert_eq(CampusSystem.stored(sim).map(func(i): return i.id), moveis)
	assert_eq(SpaceSystem.invested(sim), investido, "terreno e obra continuam sendo patrimônio")
	assert_eq(CampusSystem.monthly_cost(sim), 6000 + 2 * 3000)
	assert_true(SpaceSystem.plot(sim).is_empty())
	# Construir mais, já morando lá.
	assert_eq(sim.add_office_block(5), "")
	assert_ne(sim.return_office_block(4), "", "é próprio")


func test_sair_do_terreno_devolve_so_a_terra() -> void:
	_terreno()
	sim.add_office_block(4, true)
	assert_eq(sim.move_office("terreno_bairro"), "")
	var q := SpaceSystem.move_quote(sim, "andar")
	assert_eq(int(q.volta), 720000, "80% do terreno; a construção fica para trás")
	assert_eq(sim.move_office("andar"), "")
	assert_eq(int(sim.state.campus.land), 0)


## Mudar tem de valer a pena: cada prédio já abre maior do que o anterior inteiro.
func test_cada_predio_abre_maior_que_o_anterior_inteiro() -> void:
	var todos := CampusSystem.offices(sim)
	for i in todos.size() - 1:
		var antes := SpaceSystem.area_of(todos[i], SpaceSystem.total(todos[i]))
		assert_true(SpaceSystem.area_of(todos[i + 1], int(todos[i + 1].start_blocks)) > antes, todos[i + 1].id)
		assert_eq(SpaceSystem.first_blocks(todos[i + 1]).size(), int(todos[i + 1].start_blocks))


func test_todo_endereco_tem_foto() -> void:
	for o in data.get_all("office"):
		assert_true(Pecas.LIMITES.has(o.piece) and Pecas.existe(o.piece), o.piece)


func test_campus_mostra_o_apagado_e_o_terreno() -> void:
	var p := PlantaCampus.montar(sim)
	assert_true(p.pecas.has("piso_apagado") and p.pecas.has("divisa_apagada") and p.pecas.has("placa_aluga"))
	assert_false(p.caminhos.livre(Vector3(5.5, 0.01, 1.5)), "ninguém anda no escuro")
	_terreno()
	for id in ["espaco", "lote"]:
		p = PlantaCampus.montar(sim)
		assert_eq(p.zonas.filter(func(z): return z.id == id and z.painel == "Construir").size(), 1, id)
		assert_true(Etiquetas.conteudo(sim, id).valor != "", id)
	var antes: int = p.pecas.parede_janela.onde.size()
	assert_eq(sim.add_office_block(4, true), "")
	assert_true(PlantaCampus.montar(sim).pecas.parede_janela.onde.size() > antes, "o bloco aparece no terreno")


# --- Quebras ----------------------------------------------------------------------

func test_peca_quebrada_para_e_volta_no_prazo() -> void:
	_quiet()
	var rack := _put("k1", 0, 0)
	_put("ar", 1, 0)
	var inteiro := float(dc.out.pflops)
	FaultSystem._break(sim, rack)
	RackSystem.refresh(sim)
	assert_almost_eq(float(dc.out.pflops), 0.0, 0.0001)
	assert_true(float(sim.state.month_acc.infra) > 0.0, "peças do conserto")
	_days(29)
	assert_true(FaultSystem.is_down(rack))
	_days(1)
	assert_almost_eq(float(dc.out.pflops), inteiro, 0.0001)


func test_conserto_expresso() -> void:
	var rack := _put("k1", 0, 0)
	FaultSystem._break(sim, rack)
	assert_eq(sim.repair_now(dc.id, rack.id), "")
	assert_true(rack.on)
	assert_ne(sim.repair_now(dc.id), "", "nada quebrado")


func test_refrigerador_e_switch_quebrados_afetam_os_vizinhos() -> void:
	var rack := _put("k1", 0, 0)
	var ar := _put("ar", 1, 0)
	var sw := _put("switch", 2, 0)
	assert_true(rack.net and rack.cool == 1.0)
	FaultSystem._break(sim, ar)
	FaultSystem._break(sim, sw)
	RackSystem.refresh(sim)
	assert_true(rack.on and not rack.net and rack.cool == 0.0)
	assert_almost_eq(RackSystem.cooling(sim, dc.items)[0], 1.0, 0.001, "a planta em si continua boa")


func test_vazamento_da_liquida_para_os_encostados() -> void:
	sim.clock.date.year = 2023
	var perto := _put("k1", 1, 0)
	var longe := _put("k1", 5, 0)
	_put("liquida", 0, 0)
	sim.cfg.infra.rack_failure = 0.0
	sim.data.get_item("dc_item", "liquida").failure = 1.0
	FaultSystem._wear(sim, dc, sim.rng.stream("faults"))
	assert_true(FaultSystem.is_down(perto) and not FaultSystem.is_down(longe))


func test_calor_idade_e_plano_mudam_a_chance() -> void:
	var rack := _put("k1", 0, 0)
	var quente := FaultSystem.failure_chance(sim, rack)
	_put("ar", 1, 0)
	var frio := FaultSystem.failure_chance(sim, rack)
	assert_almost_eq(quente / frio, float(sim.cfg.infra.failure_heat_mult), 0.001)
	var custo := InfraSystem.maintenance_cost(sim)
	assert_eq(sim.set_maintenance_plan("preventiva"), "")
	assert_true(FaultSystem.failure_chance(sim, rack) < frio and InfraSystem.maintenance_cost(sim) > custo)
	sim.clock.date.year += 2
	assert_almost_eq(FaultSystem.failure_chance(sim, rack), frio * 0.4 * 1.5, 0.0001)


func test_transformador_quebrado_desliga_o_que_nao_cabe() -> void:
	_put("transformador", 0, 0)
	sim.clock.date.year = 2028
	var racks := [_put("r6", 2, 0), _put("r6", 3, 0)]
	assert_true(racks[0].on and racks[1].on, "usa os 500 kW")
	racks.append(_put("k1", 4, 0))
	assert_true(racks[2].on, "cabe com o transformador")
	dc.items[0].down = "2099-01-01"
	RackSystem.refresh(sim)
	assert_true(racks[0].on and racks[1].on and not racks[2].on)
	assert_almost_eq(FaultSystem.supply_kw(sim, dc), 500.0, 0.01)
	assert_true(RackSystem.capacity_kw(sim, dc) > 500.0, "a planta continua valendo para colocar peças")


# --- Queda de energia -------------------------------------------------------------

func test_queda_desliga_tudo_sem_reserva() -> void:
	_quiet()
	_put("k1", 0, 0)
	_dark(2)
	assert_almost_eq(float(dc.out.pflops), 0.0, 0.0001)
	assert_almost_eq(RackSystem.running_kw(sim, dc), 0.0, 0.0001)
	_days(2)
	assert_true(float(dc.out.pflops) > 0.0, "voltou")
	assert_true(dc.blackout.is_empty())


func test_bateria_segura_um_dia_e_gerador_ate_o_fim() -> void:
	_quiet()
	var rack := _put("k1", 0, 0)
	_put("baterias", 7, 5)
	_dark(3)
	assert_true(rack.on)
	_days(1)
	assert_false(rack.on, "a bateria acabou")
	_put("gerador", 4, 5)
	assert_true(rack.on)
	_days(1)
	assert_true(rack.on)


func test_queda_sorteada_avisa_e_nao_cancela_treino() -> void:
	_put("k1", 0, 0)
	sim.state.training = {"id": "t"}
	sim.cfg.infra.outage_chance = 1.0
	FaultSystem._grid(sim, dc, sim.rng.stream("faults"))
	assert_true(FaultSystem.in_blackout(dc))
	assert_eq(int(sim.state.upkeep.outages), 1)
	assert_false(sim.state.training.is_empty())


func test_clientes_recebem_de_volta_so_o_que_faltou() -> void:
	sim.state.models = [{"id": "m", "launched": true}]
	sim.state.active_model_id = "m"
	sim.state.statements = [{}]
	sim.state.last_market = {"player_demand": 100.0, "player_capacity": 200.0, "player_revenue": 3000000}
	assert_eq(FaultSystem._customer_credit(sim, 0.4, 3), 0, "a folga absorve")
	assert_eq(FaultSystem._customer_credit(sim, 0.75, 3), 300000, "metade da demanda por 3 dias, em dobro")


# --- Saves ------------------------------------------------------------------------

func test_save_guarda_espacos_falha_e_plano() -> void:
	var rack := _put("k1", 0, 0)
	FaultSystem._break(sim, rack)
	_dark(2)
	sim.set_maintenance_plan("enxuta")
	_terreno()
	sim.add_office_block(4, true)
	SpaceSystem.open_all(sim)
	sim.build_room("reuniao", 5, 0, 3, 4)
	var lido: Simulation = SaveSystem.load_from_text(SaveSystem.to_text(sim), data).sim
	assert_eq(JSON.stringify(lido.state.datacenters), JSON.stringify(sim.state.datacenters))
	assert_eq(lido.state.upkeep, sim.state.upkeep)
	assert_eq(JSON.stringify([lido.state.campus.blocks, lido.state.campus.plot]), JSON.stringify([sim.state.campus.blocks, sim.state.campus.plot]))
	assert_eq(JSON.stringify(lido.state.campus.rooms), JSON.stringify(sim.state.campus.rooms))


func test_save_28_ganha_os_campos_novos() -> void:
	_put("k1", 0, 0)
	var d: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	d.save_version = 28
	d.sim.state.erase("upkeep")
	for k in ["blocks", "land", "plot"]:
		d.sim.state.campus.erase(k)
	d.sim.state.datacenters[0].erase("blackout")
	d.sim.state.datacenters[0].items[0].erase("down")
	var lido: Simulation = SaveSystem.load_from_text(JSON.stringify(d), data).sim
	assert_eq(lido.state.upkeep.plan, "padrao")
	assert_eq(SpaceSystem.blocks(lido).size(), 2, "o prédio inteiro, para nenhum móvel ficar fora")
	assert_eq(lido.state.campus.plot, {})
	assert_eq(lido.state.datacenters[0].items[0].down, "")
	assert_true(float(lido.state.datacenters[0].out.pflops) > 0.0)
