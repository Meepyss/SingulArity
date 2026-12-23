extends TestCase
## A aba Compute mostra a conta antes de o jogador agir: ela tem de bater com a
## que a simulação faz depois.

var data: DataRegistry
var sim: Simulation
var gpu: String


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	sim.state.cash = 500000000
	gpu = ComputeSystem.available_offers(sim)[0].id


func _treinar(dias: int = 0) -> void:
	sim.state.training = {"name": "Teste", "compute_needed": 1000.0, "compute_done": 0.0, "days": dias, "min_days": 100}


func test_divisao_bate_com_o_que_a_simulacao_usa() -> void:
	assert_eq(ComputeSystem.rent(sim, gpu, 4), "")
	sim.state.automation["compute_share"] = 0.1
	sim.set_training_share(0.6)
	var p := ComputeSystem.split(sim, 0.6)
	assert_almost_eq(p.training, ComputeSystem.training_pflops(sim), 0.001)
	assert_almost_eq(p.inference, ComputeSystem.inference_pflops(sim), 0.001)
	assert_almost_eq(p.internal, ComputeSystem.internal_pflops(sim), 0.001)
	assert_almost_eq(p.training + p.inference + p.internal - p.network, p.total, 0.001)


func test_previa_e_o_que_o_aluguel_entrega() -> void:
	ComputeSystem.rent(sim, gpu, 2)
	var sid := SupplierSystem.reference_id(sim)
	var previa := ComputeSystem.split(sim, sim.state.training_share, 3 * SupplierSystem.pflops_each(sim, sid, gpu))
	assert_eq(ComputeSystem.rent(sim, gpu, 3), "")
	assert_almost_eq(previa.total, ComputeSystem.total_pflops(sim), 0.001)
	assert_almost_eq(previa.training, ComputeSystem.training_pflops(sim), 0.001)


func test_o_que_o_treino_precisa_termina_no_prazo_minimo() -> void:
	_treinar()
	assert_eq(ModelSystem.pflops_for_deadline(sim), INF, "sem equipe, compute nenhum resolve")
	sim.open_jobs()
	sim.hire(sim.state.candidates[0].id, "training")
	var pf := ModelSystem.pflops_for_deadline(sim)
	assert_true(is_finite(pf) and pf > 0.0)
	assert_eq(ModelSystem.eta_days(sim, pf * 1.001), 100)
	assert_eq(ModelSystem.eta_days(sim, pf * 3.0), 100, "o que sobra não adianta o modelo")
	assert_true(ModelSystem.eta_days(sim, pf * 0.5) > 190)
	_treinar(100)
	assert_eq(ModelSystem.pflops_for_deadline(sim), INF, "vencido o prazo, todo compute adianta")
	sim.state.training.compute_done = 1000.0
	assert_eq(ModelSystem.pflops_for_deadline(sim), 0.0)


func test_origens_somam_por_fornecedora() -> void:
	var fluxo: GDScript = load("res://ui/widgets/fluxo_compute.gd")
	assert_eq(fluxo.origens(sim), [])
	var sid := SupplierSystem.reference_id(sim)
	SupplierSystem.sign(sim, sid, SupplierSystem.COMPUTE, gpu, 2)
	SupplierSystem.sign(sim, sid, SupplierSystem.COMPUTE, gpu, 3, SupplierSystem.plans(sim)[1].id)
	var lista: Array = fluxo.origens(sim)
	assert_eq(lista.size(), 1)
	assert_eq(lista[0].unidades, 5)
	assert_almost_eq(lista[0].pflops, ComputeSystem.total_pflops(sim), 0.001)


func test_orcamento_da_compra_e_o_que_ela_cobra() -> void:
	assert_eq(sim.build_datacenter("sala_servidores", SiteSystem.HOME), "")
	var dc: Dictionary = sim.state.datacenters.back()
	var foto := func() -> String: return JSON.stringify([dc.items, sim.state.owned_gpus, sim.state.month_acc, sim.state.next_id])
	var antes: String = foto.call()
	var gasto := InfraSystem.committed(sim)
	var orca := RackSystem.mounted_quote(sim, "k1", 5, SiteSystem.HOME)
	assert_eq(orca.erro, "")
	assert_eq(foto.call(), antes, "orçar não muda nada")
	assert_true(orca.custo > InfraSystem.unit_price(sim, data.get_item("gpu", "k1")) * 5, "a refrigeração entra na conta")
	assert_ne(RackSystem.mounted_quote(sim, "k1", 90, SiteSystem.HOME).erro, "", "não cabe")
	assert_eq(foto.call(), antes)
	sim.state.cash = gasto + orca.custo - 1
	assert_ne(sim.buy_gpus("k1", 5, SiteSystem.HOME), "", "falta 1")
	sim.state.cash += 1
	assert_eq(sim.buy_gpus("k1", 5, SiteSystem.HOME), "")
	assert_eq(InfraSystem.committed(sim) - gasto, orca.custo)
	assert_almost_eq(RackSystem.used_kw(sim, dc), orca.kw, 0.001)
