class_name ComputeContratos
extends RefCounted
## Tudo o que o lab assinou, dos três serviços, num lugar só: quanto custa, até
## quando prende e o que dá para fazer com cada um. Aberto por uma origem do fluxo,
## mostra só os dela; com um só, vai direto a ele.

const GRUPOS := [[SupplierSystem.COMPUTE, "GPUs"], [SupplierSystem.STORAGE, "Armazenamento"], [SupplierSystem.PROCESSING, "Processamento"]]

var painel: GamePanel
var _aberto := ""
var _empresa := ""  # só as GPUs desta fornecedora; "" = tudo


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func ver_todos() -> void:
	_aberto = ""
	_empresa = ""


func ver_da(fornecedora: String) -> void:
	_aberto = ""
	_empresa = fornecedora


## Nada mais a mostrar aqui: a origem de que o jogador veio foi toda devolvida.
func acabou() -> bool:
	return _empresa != "" and _ordenados(SupplierSystem.COMPUTE).is_empty()


func montar(pilha: Control) -> void:
	var sim := painel.sim
	var so_dela: Array = _ordenados(SupplierSystem.COMPUTE) if _empresa != "" else []
	var um_so := so_dela.size() == 1
	if um_so:
		_aberto = so_dela[0].id
	var c := SupplierSystem.find_row(sim, _aberto) if _aberto != "" else {}
	if not c.is_empty():
		var voltar: Callable = painel.trocar_sub.bind("geral") if um_so else func():
			_aberto = ""
			painel.rebuild()
		_detalhe(painel.gaveta(pilha, SupplierSystem.get_def(sim, c.supplier_id).name, Icones.fornecedora(c.supplier_id, 30), voltar), c)
		return
	_aberto = ""
	var titulo: String = "Contratos" if _empresa == "" else SupplierSystem.get_def(sim, _empresa).name
	var partes: Array = painel.gaveta(pilha, titulo, null if _empresa == "" else Icones.fornecedora(_empresa, 30))
	var todos: Array = so_dela if _empresa != "" else sim.state.clusters + sim.state.supply_contracts
	if todos.is_empty():
		partes[1].add_child(UIKit.wrap("Nenhum contrato. O que você alugar ou contratar aparece aqui.", 14))
		return
	_lista(partes[1])
	_resumo(partes[2], todos)


func _resumo(onde: Control, todos: Array) -> void:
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
	onde.add_child(HSeparator.new())
	onde.add_child(ListaEscolha.par("Gasto com preço travado", UIKit.pct(preso / total if total > 0.0 else 0.0, 0)))
	if proximo != "":
		onde.add_child(ListaEscolha.par("Próximo vencimento", UIKit.date_br(proximo)))
	if sim.state.compute_credit > 0:
		var h := UIKit.hbox(8)
		h.add_child(Glossary.label("Créditos de nuvem", "creditos_nuvem"))
		h.add_child(UIKit.spacer())
		h.add_child(UIKit.label(UIKit.money_short(sim.state.compute_credit), 14, UIKit.GOOD))
		onde.add_child(h)
	onde.add_child(ListaEscolha.par("Por mês", UIKit.money(roundf(total)), UIKit.TEXT, true))


func _lista(onde: Control) -> void:
	var sim := painel.sim
	var lista := ListaEscolha.new([["Contrato", 0], ["Por mês", 74, true], [Glossary.label("Prazo", "contratos_fornecedoras", 13), 74]], func(id):
		_aberto = id
		painel.rebuild())
	for g in GRUPOS if _empresa == "" else GRUPOS.slice(0, 1):
		var linhas := _ordenados(g[0])
		if linhas.is_empty():
			continue
		if _empresa == "":
			lista.grupo(g[1])
		for c in linhas:
			var quem := UIKit.hbox(8)
			quem.add_child(Icones.fornecedora(c.supplier_id, 24))
			var nome := UIKit.vbox(0)
			nome.add_child(UIKit.label(SupplierSystem.get_def(sim, c.supplier_id).name, 14))
			nome.add_child(UIKit.muted(entrega(sim, c), 12))
			quem.add_child(nome)
			lista.linha(c.id, [quem, UIKit.money_short(SupplierSystem.row_cost(sim, c)),
				UIKit.label(UIKit.month_br(str(c.until).left(7)), 14) if SupplierSystem.is_term(c) else UIKit.muted("Avulso", 14)], false)
	onde.add_child(lista)


## Do mais caro para o mais barato.
func _ordenados(kind: String) -> Array:
	var linhas: Array = SupplierSystem.rows(painel.sim, kind).filter(func(c): return _empresa == "" or c.supplier_id == _empresa)
	linhas.sort_custom(func(a, b): return int(a.monthly_cost) > int(b.monthly_cost))
	return linhas


static func entrega(sim: Simulation, c: Dictionary) -> String:
	match SupplierSystem.service_of(c):
		SupplierSystem.COMPUTE:
			return "%d x %s, %s PFLOPS" % [int(c.qty), SupplierSystem.short_gpu(sim.data.get_item("gpu", c.gpu_id)), UIKit.num(c.qty * c.pflops_each)]
		SupplierSystem.STORAGE:
			return "%s bi de tokens guardados" % UIKit.num(c.qty, 0)
	return "%s bi de tokens tratados por mês" % UIKit.num(c.qty, 0)


func _detalhe(partes: Array, c: Dictionary) -> void:
	var sim := painel.sim
	var id: String = c.id
	var sid: String = c.supplier_id
	var card: VBoxContainer = partes[1]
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
			var b := UIKit.button("Travar por %d meses: %s/mês" % [int(p.months), UIKit.money(q.month)], func(): UIKit.act(sim.commit_supply(id, p.id)), p.description)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			card.add_child(b)

	card = partes[2]
	card.add_child(HSeparator.new())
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
		multa.text = "Sem multa." if fee <= 0 else "Multa de %s, e a relação piora." % UIKit.money(fee)
		multa.add_theme_color_override("font_color", UIKit.MUTED if fee <= 0 else UIKit.BAD)
	if qtd != null:
		qtd.value_changed.connect(mostrar)
	mostrar.call()
	linha.add_child(UIKit.button("Devolver" if c.has("gpu_id") else "Encerrar", func(): _devolver(c, quanto.call())))
	linha.add_child(UIKit.spacer())
	linha.add_child(UIKit.button("Ver a %s" % SupplierSystem.get_def(sim, sid).name, painel.ver_fornecedora.bind(sid)))
	card.add_child(multa)
	card.add_child(linha)


## Com multa, pergunta antes e diz quanto custa.
func _devolver(c: Dictionary, qty: int) -> void:
	var sim := painel.sim
	var fee := SupplierSystem.break_fee(sim, c, qty)
	var id: String = c.id
	if fee <= 0:
		UIKit.act(sim.release_compute(id, qty))
		return
	UIKit.confirm("Quebrar o contrato?", "O contrato vale até %s. Sair antes também piora a relação com a %s." % [
		UIKit.date_br(c.until), SupplierSystem.get_def(sim, c.supplier_id).name], "Pagar a multa e sair",
		func(): UIKit.act(sim.release_compute(id, qty, true)), "Multa de %s" % UIKit.money(fee))
