class_name ComputeContratos
extends RefCounted
## Tudo o que o lab assinou, dos três serviços, num lugar só: quanto custa, até
## quando prende e o que dá para fazer com cada um.

const GRUPOS := [[SupplierSystem.COMPUTE, "GPUs"], [SupplierSystem.STORAGE, "Armazenamento"], [SupplierSystem.PROCESSING, "Processamento"]]

var painel: GamePanel
var _aberto := ""


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar(onde: Control) -> void:
	var sim := painel.sim
	var todos: Array = sim.state.clusters + sim.state.supply_contracts
	if todos.is_empty():
		var vazio := UIKit.card()
		vazio.add_child(UIKit.label("Nenhum contrato", 16))
		vazio.add_child(UIKit.muted("O que você alugar em GPUs ou Dados aparece aqui.", 14))
		onde.add_child(vazio.get_parent())
		return
	if not todos.any(func(c): return c.id == _aberto):
		var primeiros: Array = GRUPOS.map(func(g): return _ordenados(g[0])).filter(func(l): return not l.is_empty())
		_aberto = primeiros[0][0].id
	onde.add_child(_kpis(todos))
	onde.add_child(ListaEscolha.com_detalhe(_lista(), _detalhe(SupplierSystem.find_row(sim, _aberto)), 380.0))


func _kpis(todos: Array) -> Control:
	var sim := painel.sim
	var total := 0.0
	var preso := 0.0
	var proximo := ""
	for c in todos:
		var custo := SupplierSystem.row_cost(sim, c)
		total += custo
		if SupplierSystem.is_term(c):
			preso += custo
			if proximo == "" or c.until < proximo:
				proximo = c.until
	var row := UIKit.hbox(12)
	row.add_child(UIKit.kpi("Custo dos contratos", "%s/mês" % UIKit.money_short(int(total)), "%d contratos ativos" % todos.size() if todos.size() != 1 else "1 contrato ativo"))
	var parte := preso / total if total > 0.0 else 0.0
	row.add_child(painel._com_grafico(UIKit.kpi("Com preço travado", UIKit.pct(parte, 0), "o resto é avulso e muda com o mercado"), BarraMetas.new(parte, 1.0)))
	row.add_child(UIKit.kpi("Próximo vencimento", UIKit.date_br(proximo) if proximo != "" else "nenhum", "vencido, vira avulso e nada desliga" if proximo != "" else "tudo no avulso"))
	if sim.state.compute_credit > 0:
		row.add_child(Glossary.kpi(UIKit.kpi("Créditos de nuvem", UIKit.money_short(sim.state.compute_credit), "pagam as GPUs antes do caixa", UIKit.GOOD), "creditos_nuvem"))
	return row


func _lista() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Contratos ativos")
	var lista := ListaEscolha.new([["Fornecedora", 0], ["O que entrega", 200], ["Por mês", 90, true], [Glossary.label("Modalidade", "contratos_fornecedoras", 13), 128]], func(id):
		_aberto = id
		painel.rebuild())
	for g in GRUPOS:
		var linhas := _ordenados(g[0])
		if linhas.is_empty():
			continue
		lista.grupo(g[1])
		for c in linhas:
			var quem := UIKit.hbox(8)
			quem.add_child(Icones.fornecedora(c.supplier_id, 22))
			quem.add_child(UIKit.label(SupplierSystem.get_def(sim, c.supplier_id).name, 14))
			lista.linha(c.id, [quem, entrega(sim, c), UIKit.money(roundf(SupplierSystem.row_cost(sim, c))),
				UIKit.label("Até %s" % UIKit.date_br(c.until), 14) if SupplierSystem.is_term(c) else UIKit.muted("Avulso", 14)], c.id == _aberto)
	card.add_child(lista)
	return card.get_parent()


## Do mais caro para o mais barato.
func _ordenados(kind: String) -> Array:
	var linhas: Array = SupplierSystem.rows(painel.sim, kind).duplicate()
	linhas.sort_custom(func(a, b): return int(a.monthly_cost) > int(b.monthly_cost))
	return linhas


static func entrega(sim: Simulation, c: Dictionary) -> String:
	match SupplierSystem.service_of(c):
		SupplierSystem.COMPUTE:
			return "%d x %s, %s PFLOPS" % [int(c.qty), SupplierSystem.short_gpu(sim.data.get_item("gpu", c.gpu_id)), UIKit.num(c.qty * c.pflops_each)]
		SupplierSystem.STORAGE:
			return "%s bi guardados" % UIKit.num(c.qty, 0)
	return "%s bi tratados por mês" % UIKit.num(c.qty, 0)


func _detalhe(c: Dictionary) -> Control:
	var sim := painel.sim
	var id: String = c.id
	var card := UIKit.card()
	var topo := UIKit.hbox(10)
	topo.add_child(Icones.fornecedora(c.supplier_id, 30))
	topo.add_child(UIKit.nome(SupplierSystem.get_def(sim, c.supplier_id).name, 20))
	card.add_child(topo)
	card.add_child(UIKit.wrap(entrega(sim, c), 14, UIKit.TEXT))
	card.add_child(ListaEscolha.par("Desde", UIKit.date_br(c.since)))
	card.add_child(ListaEscolha.par("Preço travado até" if SupplierSystem.is_term(c) else "Preço", UIKit.date_br(c.until) if SupplierSystem.is_term(c) else "muda com o mercado"))
	if bool(c.get("exclusive", false)):
		card.add_child(ListaEscolha.par("Exclusividade", "sim"))
	card.add_child(ListaEscolha.par("Por mês", UIKit.money(roundf(SupplierSystem.row_cost(sim, c))), UIKit.TEXT, true))

	if not SupplierSystem.is_term(c):
		card.add_child(ListaEscolha.trecho("Travar o preço"))
		for p in SupplierSystem.plans(sim):
			if int(p.months) == 0:
				continue
			var q := SupplierSystem.quote(sim, c.supplier_id, SupplierSystem.service_of(c), str(c.get("gpu_id", "")), int(c.qty), p.id)
			var b := UIKit.button("Fixar %d meses: %s/mês" % [int(p.months), UIKit.money(q.month)], func(): UIKit.act(sim.commit_supply(id, p.id)), p.description)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			card.add_child(b)

	card.add_child(ListaEscolha.trecho("Devolver" if c.has("gpu_id") else "Encerrar"))
	var multa := UIKit.wrap("", 14)
	var linha := UIKit.hbox(10)
	var qtd: SpinBox = null
	if c.has("gpu_id") and int(c.qty) > 1:
		qtd = SpinBox.new()
		qtd.min_value = 1
		qtd.max_value = int(c.qty)
		qtd.value = int(c.qty)
		qtd.suffix = "un."
		linha.add_child(qtd)
	var quanto := func() -> int: return int(qtd.value) if qtd != null and qtd.value < qtd.max_value else 0
	var mostrar := func(_v = 0.0):
		var fee := SupplierSystem.break_fee(sim, c, quanto.call())
		multa.text = "Sem multa." if fee <= 0 else "Multa de %s, e a relação esfria." % UIKit.money(fee)
		multa.add_theme_color_override("font_color", UIKit.MUTED if fee <= 0 else UIKit.WARN)
	if qtd != null:
		qtd.value_changed.connect(mostrar)
	mostrar.call()
	linha.add_child(UIKit.button("Devolver GPUs" if c.has("gpu_id") else "Encerrar contrato", func(): _devolver(c, quanto.call())))
	card.add_child(linha)
	card.add_child(multa)
	return card.get_parent()


## Com multa, pergunta antes e diz quanto custa.
func _devolver(c: Dictionary, qty: int) -> void:
	var sim := painel.sim
	var fee := SupplierSystem.break_fee(sim, c, qty)
	var id: String = c.id
	if fee <= 0:
		UIKit.act(sim.release_compute(id, qty))
		return
	UIKit.confirm("Quebrar o contrato?", "O contrato vale até %s. Sair agora custa %s de multa e esfria a relação com a %s." % [
		UIKit.date_br(c.until), UIKit.money(fee), SupplierSystem.get_def(sim, c.supplier_id).name], "Pagar a multa",
		func(): UIKit.act(sim.release_compute(id, qty, true)))
