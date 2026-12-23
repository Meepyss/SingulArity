extends TestCase
## Espaços alugados, terreno próprio, obra em etapas, quebras, queda de energia,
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


func _pronto(blocos: Array) -> void:
	for b in blocos:
		b.ready = sim.clock.date.to_iso()


func _open() -> void:
	dc.ready = sim.clock.date.to_iso()
	dc.announced = true


func _put(item_id: String, x: int, z: int, rot: int = 0) -> Dictionary:
	assert_eq(sim.place_rack_item(dc.id, item_id, x, z, rot), "", "%s em %d,%d" % [item_id, x, z])
	for lot in sim.state.owned_gpus:
		lot.arrives = sim.clock.date.to_iso()
	dc.items.back().setup = ""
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


# --- Obra -------------------------------------------------------------------------

func test_obra_passa_pelas_etapas() -> void:
	assert_eq(WorksSystem.stage(sim, dc), 0)
	_days(30)
	assert_eq(WorksSystem.stage(sim, dc), 1, "metade do prazo de dois meses")
	_days(20)
	assert_eq(WorksSystem.stage(sim, dc), 2)
	_days(12)
	assert_true(InfraSystem.is_ready(sim, dc) and dc.announced)


func test_acelerar_corta_metade_do_que_falta() -> void:
	var left := WorksSystem.days_left(sim, dc)
	assert_eq(sim.rush_work(dc.id), "")
	assert_eq(WorksSystem.days_left(sim, dc), left - int(left * 0.5))
	assert_eq(InfraSystem.committed(sim), 300000 + 150000, "metade do preço, com o prazo inteiro pela frente")
	assert_ne(sim.rush_work(dc.id), "", "uma vez por obra")


func test_acelerar_no_meio_custa_menos() -> void:
	_days(30)
	assert_true(WorksSystem.rush_cost(sim, dc) < 80000)


# --- Alugar -----------------------------------------------------------------------

func test_comeca_com_meia_garagem_e_o_resto_apagado() -> void:
	assert_eq(SpaceSystem.blocks(sim).size(), 1)
	assert_eq(CampusSystem.monthly_cost(sim), 8000)
	assert_ne(sim.buy_item("mesa_simples", 5, 0), "", "espaço apagado")
	assert_false(RoomSystem._inside(sim, Vector3i(4, 0, 0)), "a divisa conta como parede de fora")
	assert_eq(sim.add_office_block(1), "")
	assert_ne(sim.buy_item("mesa_simples", 5, 0), "", "contrato ainda não começou")
	assert_eq(CampusSystem.monthly_cost(sim), 8000)
	_days(3)
	assert_eq(sim.buy_item("mesa_simples", 5, 0), "")
	assert_eq(CampusSystem.monthly_cost(sim), 12000)
	assert_eq(SpaceSystem.next_block(sim), -1, "a garagem acabou")


func test_espaco_precisa_encostar_no_que_ja_e_do_lab() -> void:
	assert_eq(sim.move_office("predio"), "")  # 4 x 2 blocos; o fundo é 0 a 3
	sim.state.campus.items.clear()
	sim.state.campus.blocks = []
	SpaceSystem.open_first(sim)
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
	sim.cfg.works.room_days = 0
	sim.cfg.works.room_days_per_cell = 0
	assert_eq(sim.move_office("andar"), "")
	SpaceSystem.open_all(sim)
	assert_eq(sim.build_room("copa", 0, 0, largura, 5), "")
	sim.state.campus.rooms[0].door = [largura, 2, 0]


func test_nao_devolve_espaco_que_da_na_porta_de_uma_sala() -> void:
	_sala_com_porta_para_o_lado(7)
	assert_ne(sim.return_office_block(1), "", "a porta abriria para o apagado")
	sim.state.campus.rooms[0].door = [3, 5, 1]
	assert_eq(sim.return_office_block(1), "")


func test_mudanca_leva_a_passagem_da_porta() -> void:
	_sala_com_porta_para_o_lado(5)
	var q := SpaceSystem.move_quote(sim, "predio")
	assert_eq(q.erro, "")
	assert_true(1 in q.blocos, "o espaço em frente da porta vai junto")
	assert_eq(sim.state.campus.office, "andar", "olhar o preço não muda nada")
	assert_eq(sim.move_office("predio"), "")
	assert_true(RoomSystem.all_reachable(sim, RoomSystem.walls(sim)))


func test_mudanca_aluga_os_espacos_da_planta() -> void:
	SpaceSystem.open_all(sim)
	sim.buy_item("mesa_simples", 5, 4)
	var q := SpaceSystem.move_quote(sim, "andar")
	assert_eq(q.blocos, [0, 2], "os dois da esquerda: a planta tem 7 de largura")
	assert_eq(sim.move_office("andar"), "")
	assert_eq(CampusSystem.monthly_cost(sim), 8000 + 2 * 6000)
	assert_ne(sim.move_office("garagem"), "", "não tem volta")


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
	assert_eq(sim.build_missing_blocks(), "")
	assert_eq(SpaceSystem.plot(sim).blocks.size(), 2, "o canto do fundo e o caminho até a recepção")
	assert_ne(sim.move_office("terreno_bairro"), "", "em obra")
	assert_eq(CampusSystem.monthly_cost(sim), aluguel, "obra não paga conta de prédio")
	_days(93)
	var moveis: Array = sim.state.campus.items.map(func(i): return [i.id, i.x, i.z])
	var investido := SpaceSystem.invested(sim)
	assert_eq(sim.move_office("terreno_bairro"), "")
	assert_eq(sim.state.campus.items.map(func(i): return [i.id, i.x, i.z]), moveis)
	assert_eq(SpaceSystem.invested(sim), investido, "terreno e obra continuam sendo patrimônio")
	assert_eq(CampusSystem.monthly_cost(sim), 6000 + 2 * 3000)
	assert_true(SpaceSystem.plot(sim).is_empty())
	# Construir mais, já morando lá.
	assert_eq(sim.add_office_block(5), "")
	assert_true(RoomSystem.noise_sources(sim).any(func(f): return f.value == 1.5), "a obra incomoda")
	assert_ne(sim.return_office_block(4), "", "é próprio")


func test_sair_do_terreno_devolve_parte() -> void:
	_terreno()
	sim.build_missing_blocks()
	_pronto(SpaceSystem.plot(sim).blocks)
	assert_eq(sim.move_office("terreno_bairro"), "")
	var q := SpaceSystem.move_quote(sim, "andar")
	assert_eq(int(q.volta), 720000 + 260000, "80% do terreno e metade da obra")
	assert_eq(sim.move_office("andar"), "")
	assert_eq(int(sim.state.campus.land), 0)


func test_planta_grande_nao_cabe_em_lugar_menor() -> void:
	_terreno("terreno_avenida")
	sim.state.campus.plot.blocks = []
	for b in range(SpaceSystem.total(SpaceSystem.plot_office(sim)) - 1, -1, -1):
		assert_eq(sim.add_office_block(b, true), "")
	_pronto(SpaceSystem.plot(sim).blocks)
	assert_eq(sim.move_office("terreno_avenida"), "")
	assert_eq(sim.buy_item("mesa_simples", 30, 0), "")
	assert_ne(sim.move_office("andar"), "")


## A planta anda junto na mudança: cada prédio precisa conter o anterior.
func test_cada_predio_contem_o_anterior() -> void:
	var todos := CampusSystem.offices(sim)
	for i in todos.size() - 1:
		assert_true(int(todos[i].width) <= int(todos[i + 1].width) and int(todos[i].depth) <= int(todos[i + 1].depth), todos[i].id)


func test_campus_mostra_o_apagado_e_o_terreno() -> void:
	var p := PlantaCampus.montar(sim)
	assert_true(p.pecas.has("piso_apagado") and p.pecas.has("divisa_apagada") and p.pecas.has("placa_aluga"))
	assert_true(p.grade.is_point_solid(Vector2i(5, 1)), "ninguém anda no escuro")
	_terreno()
	sim.build_missing_blocks()
	for etapa in 4:
		p = PlantaCampus.montar(sim)
		for id in ["espaco", "lote"]:
			assert_eq(p.zonas.filter(func(z): return z.id == id and z.painel == "Construir").size(), 1, id)
			assert_true(Etiquetas.conteudo(sim, id).valor != "", id)
		assert_eq(p.pecas.has("obra_laje"), etapa == 0)
		assert_eq(p.pecas.has("obra_portico"), etapa == 1)
		assert_eq(p.pecas.has("obra_andaime"), etapa == 2)
		_days(32)


# --- Salas em obra ----------------------------------------------------------------

func test_sala_em_obra_nao_isola_e_faz_barulho() -> void:
	SpaceSystem.open_all(sim)
	assert_eq(sim.build_room("reuniao", 5, 0, 3, 4), "")
	var r: Dictionary = RoomSystem.rooms(sim)[0]
	assert_false(WorksSystem.is_done(sim, r))
	assert_eq(RoomSystem.closed_room_at(sim, Vector2i(6, 1)), "")
	assert_true(RoomSystem.noise_sources(sim).any(func(f): return f.value == 1.5))
	assert_ne(sim.set_room_kind(r.id, "simples"), "", "ainda em obra")
	_days(16)
	assert_eq(RoomSystem.closed_room_at(sim, Vector2i(6, 1)), r.id)
	assert_false(RoomSystem.noise_sources(sim).any(func(f): return f.value == 1.5))
	assert_eq(sim.set_room_kind(r.id, "simples"), "")
	assert_eq(WorksSystem.days_left(sim, r), 8, "a reforma leva metade")
	assert_eq(sim.rush_work(r.id), "")
	assert_eq(WorksSystem.days_left(sim, r), 4)


func test_refrigeracao_leva_dias_para_funcionar() -> void:
	_quiet()
	_open()
	var rack := _put("k1", 0, 0)
	assert_eq(sim.place_rack_item(dc.id, "ar", 1, 0), "")
	assert_almost_eq(rack.cool, 0.0, 0.001, "em instalação")
	assert_true(PlantaCampus.montar(sim).pecas.has("dc_caixote"))
	assert_eq(str(data.get_item("dc_item", "ar").piece), "dc_ar", "desenhar não muda o catálogo")
	assert_eq(FaultSystem.broken(dc).size(), 0, "não está quebrada")
	_days(10)
	assert_almost_eq(rack.cool, 1.0, 0.001)


# --- Quebras ----------------------------------------------------------------------

func test_peca_quebrada_para_e_volta_no_prazo() -> void:
	_quiet()
	_open()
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
	_open()
	var rack := _put("k1", 0, 0)
	FaultSystem._break(sim, rack)
	assert_eq(sim.repair_now(dc.id, rack.id), "")
	assert_true(rack.on)
	assert_ne(sim.repair_now(dc.id), "", "nada quebrado")


func test_refrigerador_e_switch_quebrados_afetam_os_vizinhos() -> void:
	_open()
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
	_open()
	var perto := _put("k1", 1, 0)
	var longe := _put("k1", 5, 0)
	_put("liquida", 0, 0)
	sim.cfg.infra.rack_failure = 0.0
	sim.data.get_item("dc_item", "liquida").failure = 1.0
	FaultSystem._wear(sim, dc, sim.rng.stream("faults"))
	assert_true(FaultSystem.is_down(perto) and not FaultSystem.is_down(longe))


func test_calor_idade_e_plano_mudam_a_chance() -> void:
	_open()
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
	_open()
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
	_open()
	_put("k1", 0, 0)
	_dark(2)
	assert_almost_eq(float(dc.out.pflops), 0.0, 0.0001)
	assert_almost_eq(RackSystem.running_kw(sim, dc), 0.0, 0.0001)
	_days(2)
	assert_true(float(dc.out.pflops) > 0.0, "voltou")
	assert_true(dc.blackout.is_empty())


func test_bateria_segura_um_dia_e_gerador_ate_o_fim() -> void:
	_quiet()
	_open()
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
	_open()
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

func test_save_guarda_obra_falha_e_plano() -> void:
	_open()
	var rack := _put("k1", 0, 0)
	FaultSystem._break(sim, rack)
	_dark(2)
	sim.set_maintenance_plan("enxuta")
	_terreno()
	sim.build_missing_blocks()
	SpaceSystem.open_all(sim)
	sim.build_room("reuniao", 5, 0, 3, 4)
	var lido: Simulation = SaveSystem.load_from_text(SaveSystem.to_text(sim), data).sim
	assert_eq(JSON.stringify(lido.state.datacenters), JSON.stringify(sim.state.datacenters))
	assert_eq(lido.state.upkeep, sim.state.upkeep)
	assert_eq(JSON.stringify([lido.state.campus.blocks, lido.state.campus.plot]), JSON.stringify([sim.state.campus.blocks, sim.state.campus.plot]))
	assert_eq(JSON.stringify(lido.state.campus.rooms), JSON.stringify(sim.state.campus.rooms))


func test_save_28_ganha_os_campos_novos() -> void:
	_open()
	_put("k1", 0, 0)
	var d: Dictionary = JSON.parse_string(SaveSystem.to_text(sim))
	d.save_version = 28
	d.sim.state.erase("upkeep")
	for k in ["blocks", "land", "plot"]:
		d.sim.state.campus.erase(k)
	d.sim.state.datacenters[0].erase("blackout")
	d.sim.state.datacenters[0].items[0].erase("down")
	d.sim.state.datacenters[0].items[0].erase("setup")
	var lido: Simulation = SaveSystem.load_from_text(JSON.stringify(d), data).sim
	assert_eq(lido.state.upkeep.plan, "padrao")
	assert_eq(SpaceSystem.open_blocks(lido).size(), 2, "o prédio inteiro, para nenhum móvel ficar fora")
	assert_eq(lido.state.campus.plot, {})
	assert_eq(lido.state.datacenters[0].items[0].down, "")
	assert_true(float(lido.state.datacenters[0].out.pflops) > 0.0)
