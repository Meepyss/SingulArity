class_name ComputeCompra
extends RefCounted
## Comprar GPUs para o datacenter próprio: gerações em cima, pedido embaixo, no
## mesmo desenho do aluguel para os dois se compararem.

var painel: GamePanel
var _geracao := ""
var _lugar := ""  # o prédio que recebe
var _qtd := 1
var _orcado := []  # [chave, orçamento] do último pedido


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar(pilha: Control) -> void:
	var sim := painel.sim
	var partes: Array = painel.gaveta(pilha, "Mais compute")
	partes[1].add_child(painel.aluguel_ou_compra())
	var ofertas := ComputeSystem.available_offers(sim)
	ofertas.reverse()  # a geração nova primeiro
	if not ofertas.any(func(g): return g.id == _geracao):
		_geracao = ofertas[0].id
	var lista := ListaEscolha.new([["Geração", 0], [Glossary.label("PFLOPS", "pflops", 13), 66, true], ["Preço", 76, true], ["Por PFLOPS", 84, true]], func(id):
		_geracao = id
		painel.rebuild())
	for g in ofertas:
		lista.linha(g.id, [SupplierSystem.short_gpu(g), UIKit.num(float(g.pflops), 2 if float(g.pflops) < 1.0 else 1), UIKit.money_short(InfraSystem.unit_price(sim, g)),
			UIKit.money_short(InfraSystem.unit_price(sim, g) / float(g.pflops))], g.id == _geracao)
	partes[1].add_child(lista)
	var predios := SiteSystem.all(sim).filter(func(s): return not SiteSystem.buildings(sim, s.id).is_empty())
	if predios.is_empty():
		partes[2].add_child(HSeparator.new())
		partes[2].add_child(UIKit.wrap("GPU comprada fica num prédio seu, e o lab ainda não tem nenhum.", 14, UIKit.TEXT))
		partes[2].add_child(UIKit.principal(UIKit.button("Ver lugares e prédios", painel.trocar_sub.bind("lugares"))))
		return
	if not predios.any(func(s): return s.id == _lugar):
		_lugar = predios[0].id
	_pedido(partes[2], sim.data.get_item("gpu", _geracao), predios)


func _pedido(onde: Control, g: Dictionary, predios: Array) -> void:
	var sim := painel.sim
	onde.add_child(HSeparator.new())
	if predios.size() > 1:
		var h := UIKit.hbox(10)
		h.add_child(UIKit.muted("Entregar em", 14))
		h.add_child(UIKit.spacer())
		h.add_child(UIKit.option(predios.map(func(s): return [s.name, s.id]), predios.find_custom(func(s): return s.id == _lugar), func(id):
			_lugar = id
			painel.rebuild()))
		onde.add_child(h)
	var linha := UIKit.hbox(10)
	linha.add_child(UIKit.muted("Quantidade", 14))
	linha.add_child(UIKit.spacer())
	var qtd := SpinBox.new()
	qtd.min_value = 1
	qtd.max_value = 500
	qtd.value = _qtd
	qtd.suffix = "un."
	qtd.custom_minimum_size.x = 130
	linha.add_child(qtd)
	onde.add_child(linha)
	var conta := UIKit.vbox(4)
	onde.add_child(conta)
	var b := UIKit.principal(UIKit.button("Comprar", func():
		if UIKit.act(sim.buy_gpus(g.id, int(qtd.value), _lugar)):
			_qtd = 1
			painel.rebuild(), "Já montado, com a refrigeração que faltar"))
	onde.add_child(b)
	var fechar := func(): b.disabled = not _conta(conta, g, int(qtd.value))
	qtd.value_changed.connect(func(v):
		_qtd = int(v)
		fechar.call())
	fechar.call()


## Mostra a conta e devolve se dá para pagar.
func _conta(onde: Control, g: Dictionary, n: int) -> bool:
	var sim := painel.sim
	UIKit.clear(onde)
	var racks := InfraSystem.unit_price(sim, g) * n
	onde.add_child(ListaEscolha.par("Capacidade nova", "+%s PFLOPS" % UIKit.num(float(g.pflops) * n)))
	onde.add_child(ListaEscolha.par("Chega em", UIKit.date_br(InfraSystem.arrival_date(sim, g.id))))
	var livre := sim.state.cash - InfraSystem.committed(sim)
	if racks > livre:
		onde.add_child(ListaEscolha.par("Só os racks", UIKit.money(racks), UIKit.TEXT, true))
		onde.add_child(UIKit.wrap("O caixa não paga esta compra.", 14, UIKit.WARN))
		return false
	var orca := _orcamento(g.id, n)
	if orca.erro != "":
		onde.add_child(UIKit.wrap(orca.erro, 14, UIKit.WARN))
		return false
	var usa := float(orca.kw)
	var cabe := 0.0
	for dc in SiteSystem.buildings(sim, _lugar):
		usa += RackSystem.used_kw(sim, dc)
		cabe += RackSystem.capacity_kw(sim, dc)
	onde.add_child(ListaEscolha.par("Energia", "%s de %s kW" % [UIKit.num(usa, 0), UIKit.num(cabe, 0)]))
	var aluguel := _aluguel_por_pflops(g.id)
	if aluguel > 0.0:
		onde.add_child(ListaEscolha.par("Empata com o aluguel em", "%s meses, fora a energia" % UIKit.num(orca.custo / (aluguel * float(g.pflops) * n), 0)))
	if orca.custo > racks:
		onde.add_child(ListaEscolha.par("Racks", UIKit.money(racks)))
		onde.add_child(ListaEscolha.par("Refrigeração que falta", UIKit.money(orca.custo - racks)))
	onde.add_child(ListaEscolha.par("Paga agora", UIKit.money(orca.custo), UIKit.TEXT, true))
	if orca.custo > livre:
		onde.add_child(UIKit.wrap("O caixa não paga esta compra.", 14, UIKit.WARN))
		return false
	return true


## Orçar é montar a compra de mentira, e perto do limite do maior prédio isso
## passa de 1 s: só refaz se o pedido ou a planta mudou.
func _orcamento(gpu_id: String, n: int) -> Dictionary:
	var sim := painel.sim
	var planta := sim.state.datacenters.map(func(dc): return dc.items.map(func(it): return [it.item_id, it.x, it.z, it.rot]))
	var chave := [gpu_id, n, _lugar, sim.clock.date.year, planta]
	if _orcado.is_empty() or _orcado[0] != chave:
		_orcado = [chave, RackSystem.mounted_quote(sim, gpu_id, n, _lugar)]
	return _orcado[1]


## O avulso mais barato desta geração, por PFLOPS. 0 = ninguém aluga.
func _aluguel_por_pflops(gpu_id: String) -> float:
	var sim := painel.sim
	var precos := []
	for def in sim.data.get_all("supplier"):
		if def.services.has(SupplierSystem.COMPUTE) and SupplierSystem.has_launched(sim, def.id, gpu_id):
			precos.append(float(SupplierSystem.quote(sim, def.id, SupplierSystem.COMPUTE, gpu_id, 1, SupplierSystem.SPOT).unit) / SupplierSystem.pflops_each(sim, def.id, gpu_id))
	return precos.min() if not precos.is_empty() else 0.0
