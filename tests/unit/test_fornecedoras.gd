extends TestCase
## Fornecedoras: ofertas, contratos com prazo, multa, crises, dados e relação.

const FORNECEDORAS := ["tapajos", "viridia", "rubra", "prisma", "vitral"]

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 4)
	sim.state.cash = 100000000


func _ate(ano: int, mes: int = 1) -> void:
	sim.advance_months((ano - sim.clock.date.year) * 12 + mes - sim.clock.date.month)


func _dados(btokens: float, qualidade: float) -> void:
	sim.state.data_stock["coleta_web"] = {"btokens": btokens, "quality": qualidade}


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	for id in FORNECEDORAS:
		assert_true(SupplierSystem.relation(sim, id) > 0.0, id)
		assert_true(FileAccess.file_exists("res://assets/fornecedoras/%s.svg" % id), "marca de %s" % id)
		assert_eq(Icones.fornecedora(id, 20).texture.get_width(), 40, "marca de %s" % id)
		assert_true(int(data.get_item("supplier", id).lore.founded) < 2017, "%s é anterior à partida" % id)
	for kind in SupplierSystem.SERVICES:
		assert_true(data.get_all("supplier").filter(func(d): return d.services.has(kind)).size() >= 3, "%s tem escolha" % kind)


func test_registro_recusa_fornecedora_mal_escrita() -> void:
	var reg := DataRegistry.new()
	var item: Dictionary = data.get_item("supplier", "rubra").duplicate(true)
	item.services["frete"] = {}
	item.services.compute.erase("quota")
	item.lore.erase("motto")
	reg.load_text(JSON.stringify({"type": "supplier", "items": [item]}))
	assert_true(reg.errors.size() >= 3, "serviço desconhecido, campo ausente e história incompleta")


func test_referencia_mantem_preco_e_desempenho_de_lista() -> void:
	sim.rent_compute("k1", 2)
	var c: Dictionary = sim.state.clusters[0]
	assert_eq(c.supplier_id, "tapajos")
	assert_eq(c.monthly_cost, 2 * int(data.get_item("gpu", "k1").monthly_cost))
	assert_almost_eq(c.pflops_each, 0.5, 0.0001)


func test_lancamentos_mudam_com_a_seed_e_nao_com_a_repeticao() -> void:
	var igual := Simulation.create_new(data, 4)
	assert_eq(igual.state.suppliers, Simulation.create_new(data, 4).state.suppliers)
	assert_ne(igual.state.suppliers, Simulation.create_new(data, 5).state.suppliers)


func test_viridia_chega_antes_e_rubra_depois() -> void:
	for g in ComputeSystem.all_offers(sim):
		var ref: String = SupplierSystem.launch(sim, "tapajos", g.id).date
		assert_true(SupplierSystem.launch(sim, "viridia", g.id).date < ref, g.id)
		assert_true(SupplierSystem.launch(sim, "rubra", g.id).date > ref, g.id)
	assert_ne(sim.rent_compute("k1", 1, "rubra"), "", "ainda não lançou")
	_ate(2018, 4)
	assert_eq(sim.rent_compute("k1", 1, "rubra"), "")


func test_cota_cresce_com_a_relacao() -> void:
	assert_ne(sim.rent_compute("k1", 9, "viridia"), "")
	assert_eq(sim.rent_compute("k1", 8, "viridia"), "")
	assert_eq(SupplierSystem.quota_left(sim, "viridia"), 0)
	SupplierSystem.change_relation(sim, "viridia", 20.0)
	assert_eq(SupplierSystem.quota_left(sim, "viridia"), 16)
	assert_eq(SupplierSystem.quota_left(sim, "tapajos"), -1)


func test_contrato_com_prazo_baixa_o_preco_e_tem_multa() -> void:
	sim.rent_compute("k1", 4)
	var avulso: int = sim.state.clusters[0].monthly_cost
	assert_eq(sim.commit_supply(sim.state.clusters[0].id, "anual"), "")
	var c: Dictionary = sim.state.clusters[0]
	assert_almost_eq(float(c.monthly_cost), avulso * 0.85, 4.0)
	assert_eq(c.until, "2018-01-01")
	assert_ne(sim.release_compute(c.id), "", "sem aceitar a multa, não sai")
	assert_eq(sim.state.clusters.size(), 1)
	var fee := SupplierSystem.break_fee(sim, c)
	assert_eq(fee, int(c.monthly_cost * 12 * 0.5))
	var relacao := SupplierSystem.relation(sim, "tapajos")
	assert_eq(sim.release_compute(c.id, 0, true), "")
	assert_true(sim.state.clusters.is_empty())
	assert_eq(int(sim.state.month_acc.suppliers), fee)
	assert_true(SupplierSystem.relation(sim, "tapajos") < relacao)


func test_multa_parcial_e_beneficio_da_rubra() -> void:
	_ate(2018, 4)
	sim.sign_supply("rubra", "compute", "k1", 4, "trienal")
	var c: Dictionary = sim.state.clusters[0]
	var cheia := SupplierSystem.break_fee(sim, c)
	assert_almost_eq(float(SupplierSystem.break_fee(sim, c, 1)), cheia / 4.0, 1.0)
	SupplierSystem.change_relation(sim, "rubra", 60.0)
	assert_almost_eq(float(SupplierSystem.break_fee(sim, c)), cheia / 2.0, 1.0)
	sim.release_compute(c.id, 1, true)
	assert_eq(int(sim.state.clusters[0].qty), 3)


func test_contrato_vencido_vira_avulso_sem_desligar() -> void:
	sim.sign_supply("tapajos", "compute", "k1", 2, "anual")
	var antes: int = sim.state.clusters[0].monthly_cost
	sim.advance_months(12)
	var c: Dictionary = sim.state.clusters[0]
	assert_false(SupplierSystem.is_term(c))
	assert_eq(int(c.qty), 2)
	assert_true(c.monthly_cost > antes)
	assert_eq(sim.release_compute(c.id), "", "avulso sai sem multa")


func test_avulsos_se_somam_e_contratos_nao() -> void:
	sim.rent_compute("k1", 1)
	sim.rent_compute("k1", 1)
	assert_eq(sim.state.clusters.size(), 1)
	sim.sign_supply("tapajos", "compute", "k1", 1, "anual")
	sim.rent_compute("k1", 1)
	assert_eq(sim.state.clusters.size(), 2)
	assert_eq(int(sim.state.clusters[0].qty), 3)


func test_contrato_vencido_se_junta_ao_avulso_igual() -> void:
	sim.rent_compute("k1", 1)
	sim.sign_supply("tapajos", "compute", "k1", 2, "anual")
	sim.sign_supply("tapajos", "compute", "k1", 3, "anual")
	sim.advance_months(12)
	assert_eq(sim.state.clusters.size(), 1)
	assert_eq(int(sim.state.clusters[0].qty), 6)
	assert_eq(int(sim.state.clusters[0].monthly_cost), int(6 * sim.state.clusters[0].unit_price))


func test_exclusividade_fecha_o_servico_para_as_outras() -> void:
	sim.rent_compute("k1", 1)
	assert_ne(sim.sign_supply("viridia", "compute", "k1", 1, "anual", true), "", "há avulso com outra")
	sim.release_compute(sim.state.clusters[0].id)
	assert_ne(sim.sign_supply("viridia", "compute", "k1", 1, "avulso", true), "", "avulso não é exclusivo")
	var tapajos := SupplierSystem.relation(sim, "tapajos")
	assert_eq(sim.sign_supply("viridia", "compute", "k1", 1, "anual", true), "")
	assert_true(SupplierSystem.relation(sim, "tapajos") < tapajos)
	assert_true(sim.rent_compute("k1", 1).contains("exclusividade"))
	assert_eq(sim.sign_supply("tapajos", "storage", "", 100, "avulso"), "", "só vale no mesmo serviço")


func test_crise_encarece_o_avulso_e_poupa_o_contrato() -> void:
	_ate(2020, 9)
	sim.rent_compute("t3", 1)
	sim.sign_supply("tapajos", "compute", "t3", 1, "anual")
	var antes := sim.state.clusters.map(func(c): return int(c.monthly_cost))
	sim.advance_months(1)
	assert_eq(SupplierSystem.crisis(sim).id, "falta_de_chips")
	assert_almost_eq(sim.state.clusters[0].monthly_cost, antes[0] * 1.2, 2.0)
	assert_eq(int(sim.state.clusters[1].monthly_cost), antes[1])


func test_vitral_devolve_creditos_na_assinatura() -> void:
	_ate(2017, 6)
	sim.sign_supply("vitral", "compute", "k1", 10, "anual")
	var c: Dictionary = sim.state.clusters[0]
	assert_almost_eq(float(sim.state.compute_credit), c.monthly_cost * 12 * 0.08, 1.0)


func test_armazenamento_cobra_so_o_que_passa_e_o_contrato_barateia() -> void:
	_dados(100, 0.4)
	assert_eq(SupplierSystem.monthly_cost(sim), 0, "cabe nos discos do lab")
	_dados(1100, 0.4)
	var avulso := SupplierSystem.monthly_cost(sim)
	assert_eq(avulso, 1000 * 50)
	assert_eq(sim.sign_supply("tapajos", "storage", "", 1000, "trienal"), "")
	assert_almost_eq(float(SupplierSystem.monthly_cost(sim)), avulso * 0.7, 1.0)
	sim.advance_months(1)
	assert_almost_eq(float(sim.state.statements[0].suppliers), avulso * 0.7, 2.0)


func test_processamento_melhora_ate_o_nivel_da_fornecedora() -> void:
	_dados(100, 0.4)
	sim.sign_supply("prisma", "processing", "", 50, "avulso")
	var alvo := SupplierSystem.processing_quality(sim, "prisma")
	sim.advance_months(1)
	assert_almost_eq(float(sim.state.data_stock.coleta_web.quality), (0.4 + alvo) / 2.0, 0.0001)
	sim.advance_months(10)
	assert_true(sim.state.data_stock.coleta_web.quality <= alvo + 0.0001)
	assert_eq(SupplierSystem.processable(sim, "prisma"), 0.0)
	_dados(100, 0.9)
	sim.advance_months(1)
	assert_almost_eq(float(sim.state.data_stock.coleta_web.quality), 0.9, 0.0001, "não piora dado bom")


func test_processamento_entrega_so_os_dias_pagos() -> void:
	_dados(100, 0.4)
	for i in 30:
		sim.clock.advance_day()
	sim.sign_supply("prisma", "processing", "", 100, "avulso")
	sim.release_compute(sim.state.supply_contracts[0].id)
	assert_eq(float(sim.state.data_stock.coleta_web.quality), 0.4, "nenhum dia, nenhum tratamento")
	sim.sign_supply("prisma", "processing", "", 100, "avulso")
	var alvo := SupplierSystem.processing_quality(sim, "prisma")
	sim.clock.advance_day()
	assert_almost_eq(float(sim.state.data_stock.coleta_web.quality), 0.4 + (alvo - 0.4) / 31.0, 0.0001, "um dia de janeiro")
	for i in 14:
		sim.clock.advance_day()
	var antes := float(sim.state.data_stock.coleta_web.quality)
	sim.release_compute(sim.state.supply_contracts[0].id)
	assert_almost_eq(float(sim.state.data_stock.coleta_web.quality), antes + 14.0 / 28.0 * (alvo - antes), 0.0001, "encerrar entrega o que foi pago")


func test_bot_so_troca_por_hardware_o_que_pode_devolver() -> void:
	sim.sign_supply("tapajos", "compute", "k1", 4, "anual")
	sim.state.datacenters.append({"id": "dc", "tier": "sala_servidores", "site": "campus", "name": "Sala", "started": "2017-01-01", "ready": "2017-01-01", "announced": true})
	RackSystem.ensure_state(sim)
	var bot := AutoPlayer.new("equilibrado")
	var compradas := func() -> int: return sim.state.owned_gpus.reduce(func(acc, l): return acc + int(l.qty), 0)
	bot._manage_infra(sim, data.get_item("gpu", "k1"))
	assert_eq(compradas.call(), 0, "contrato com prazo não é substituível")
	sim.rent_compute("k1", 2)
	bot._manage_infra(sim, data.get_item("gpu", "k1"))
	assert_eq(compradas.call(), 2)


func test_tecnologia_melhora_com_os_anos() -> void:
	var antes: Dictionary = sim.state.suppliers.duplicate(true)
	_ate(2022)
	for id in ["tapajos", "prisma", "vitral"]:
		var st := SupplierSystem.state_of(sim, id)
		assert_true(st.storage.price < antes[id].storage.price, id)
		assert_true(st.processing.price < antes[id].processing.price, id)
		assert_true(st.processing.quality > antes[id].processing.quality, id)


func test_reuniao_custa_e_tem_intervalo() -> void:
	var r := SupplierSystem.relation(sim, "vitral")
	assert_eq(sim.meet_supplier("vitral"), "")
	assert_true(SupplierSystem.relation(sim, "vitral") > r)
	assert_true(sim.state.month_acc.suppliers > 0.0)
	assert_ne(sim.meet_supplier("vitral"), "")
	assert_ne(sim.meet_supplier("ninguem"), "")
	sim.advance_months(4)
	assert_eq(sim.meet_supplier("vitral"), "")


func test_negociacao_vale_um_contrato() -> void:
	var ganhou := false
	for seed_value in 20:
		sim = Simulation.create_new(data, seed_value)
		var r := SupplierSystem.relation(sim, "tapajos")
		assert_eq(sim.negotiate_supplier("tapajos"), "")
		if SupplierSystem.deal(sim, "tapajos") <= 0.0:
			assert_true(SupplierSystem.relation(sim, "tapajos") < r, "recusa desgasta")
			continue
		ganhou = true
		var preco := SupplierSystem.unit_price(sim, "tapajos", "compute", "k1", "anual")
		assert_almost_eq(preco, 15000 * 0.85 * 0.92, 1.0)
		sim.sign_supply("tapajos", "compute", "k1", 1, "anual")
		assert_eq(SupplierSystem.deal(sim, "tapajos"), 0.0)
	assert_true(ganhou)


func test_desenvolvimento_conjunto_adianta_a_geracao() -> void:
	assert_ne(sim.codevelop_gpu("rubra"), "", "só parceiros")
	SupplierSystem.change_relation(sim, "rubra", 50.0)
	var n := SupplierSystem.next_launch(sim, "rubra")
	assert_eq(sim.codevelop_gpu("rubra"), "")
	var l := SupplierSystem.launch(sim, "rubra", n.gpu.id)
	assert_true(l.date < n.date)
	assert_true(l.perf > n.perf)
	assert_ne(sim.codevelop_gpu("rubra"), "", "uma vez por geração")


func test_beneficio_pede_nivel_e_contrato() -> void:
	var antes := SupplierSystem.perk(sim, "training_speed")
	SupplierSystem.change_relation(sim, "viridia", 50.0)
	assert_eq(SupplierSystem.perk(sim, "training_speed"), antes, "sem contrato não vale")
	sim.rent_compute("k1", 1, "viridia")
	assert_true(SupplierSystem.perk(sim, "training_speed") > antes)


func test_relacao_esfria_sem_contrato_ate_o_ponto_de_partida() -> void:
	SupplierSystem.change_relation(sim, "vitral", 5.0)
	sim.advance_months(24)
	assert_almost_eq(SupplierSystem.relation(sim, "vitral"), float(sim.cfg.suppliers.relation_start), 0.001)


func test_save_guarda_contratos_e_relacoes() -> void:
	_dados(500, 0.4)
	sim.sign_supply("viridia", "compute", "k1", 2, "trienal")
	sim.sign_supply("prisma", "storage", "", 300, "anual", true)
	sim.meet_supplier("prisma")
	var r := SaveSystem.load_from_text(SaveSystem.to_text(sim), data)
	assert_true(r.ok, r.error)
	sim.advance_months(14)
	r.sim.advance_months(14)
	assert_eq(r.sim.state.cash, sim.state.cash, "mesma partida depois de carregar")
	assert_almost_eq(SupplierSystem.relation(r.sim, "prisma"), SupplierSystem.relation(sim, "prisma"), 0.0001)


func test_save_antigo_vira_avulso_no_mesmo_preco() -> void:
	sim.rent_compute("k1", 3)
	var custo := ComputeSystem.monthly_cost(sim)
	var save := SaveSystem.serialize(sim)
	save.save_version = 26
	var st: Dictionary = save.sim.state
	st.erase("suppliers")
	st.erase("supply_contracts")
	for key in ["supplier_id", "plan", "until", "exclusive", "unit_price"]:
		st.clusters[0].erase(key)
	var r := SaveSystem.load_from_text(JSON.stringify(save), data)
	assert_true(r.ok, r.error)
	assert_eq(ComputeSystem.monthly_cost(r.sim), custo)
	assert_eq(r.sim.state.clusters[0].supplier_id, "tapajos")
	assert_eq(r.sim.rent_compute("k1", 1), "")
	r.sim.advance_months(2)
	assert_eq(r.sim.state.clusters.size(), 1)


func test_cotacao_bate_com_o_que_se_assina() -> void:
	_ate(2020)
	for plano in ["avulso", "anual", "trienal"]:
		var q := SupplierSystem.quote(sim, "vitral", "compute", "k1", 3, plano)
		var credito: int = sim.state.compute_credit
		assert_eq(sim.sign_supply("vitral", "compute", "k1", 3, plano), "", plano)
		var c: Dictionary = sim.state.clusters.filter(func(r): return r.plan == plano)[0]
		assert_eq(q.month, int(roundf(SupplierSystem.row_cost(sim, c))), plano)
		assert_eq(q.until, c.until, plano)
		assert_eq(q.fee, SupplierSystem.break_fee(sim, c), plano)
		assert_eq(q.credit, sim.state.compute_credit - credito, plano)


func test_clicar_na_linha_escolhe() -> void:
	var escolhido := []
	var lista := ListaEscolha.new([["Nome", 0]], func(id): escolhido.append(id))
	lista.linha("a", ["A"], true)
	var barra := BarraMetas.new(1.0, 2.0)
	lista.linha("b", [barra], false)
	var clique := InputEventMouseButton.new()
	clique.button_index = MOUSE_BUTTON_LEFT
	clique.pressed = true
	lista.get_child(2).gui_input.emit(clique)
	assert_eq(escolhido, ["b"])
	assert_ne(barra.mouse_filter, Control.MOUSE_FILTER_STOP, "a barra deixa o clique passar para a linha")
	lista.free()
