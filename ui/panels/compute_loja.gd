class_name ComputeLoja
extends RefCounted
## Contratar um serviço de fornecedora: ofertas à esquerda, pedido à direita com
## a conta fechada antes do botão. GPUs, armazenamento e processamento usam a
## mesma tela, então aprender uma vale para as três.

const PASSO := {SupplierSystem.STORAGE: 50, SupplierSystem.PROCESSING: 10}
## Gerações por fornecedora na lista; as mais velhas perdem em tudo.
const GERACOES := 2

var kind: String
var painel: GamePanel
var _oferta := ""       # "fornecedora/geração"
var _plano := SupplierSystem.SPOT
var _exclusivo := false
var _qtd := 0           # 0 = o jogador ainda não mexeu


func _init(p_painel: GamePanel, p_kind: String) -> void:
	painel = p_painel
	kind = p_kind


func _gpu() -> bool:
	return kind == SupplierSystem.COMPUTE


## `topo` fica sobre a lista, para o pedido começar no alto da tela.
func montar(topo: Control = null) -> Control:
	var ofertas := _ofertas()
	if ofertas.is_empty():
		var vazio := UIKit.card()
		vazio.add_child(UIKit.muted("Nenhuma fornecedora oferece esse serviço ainda."))
		return vazio.get_parent()
	if not ofertas.any(func(o): return o.id == _oferta):
		_oferta = ofertas[0].id
	var atual: Dictionary = ofertas.filter(func(o): return o.id == _oferta)[0]
	var esquerda := UIKit.vbox(12)
	if topo != null:
		esquerda.add_child(topo)
	esquerda.add_child(_lista(ofertas))
	return ListaEscolha.com_detalhe(esquerda, _pedido(atual))


## Da melhor compra para a pior: menor custo por PFLOPS ou por bi de tokens.
func _ofertas() -> Array:
	var sim := painel.sim
	var out := []
	for def in sim.data.get_all("supplier"):
		if not def.services.has(kind):
			continue
		var gens: Array = [{"id": ""}]
		if _gpu():
			gens = ComputeSystem.all_offers(sim).filter(func(g): return SupplierSystem.has_launched(sim, def.id, g.id)).slice(-GERACOES)
		for g in gens:
			var preco := float(SupplierSystem.quote(sim, def.id, kind, g.id, 1, _plano, _exclusivo).unit)
			var rende := SupplierSystem.pflops_each(sim, def.id, g.id) if _gpu() else 1.0
			out.append({"id": "%s/%s" % [def.id, g.id], "def": def, "gpu": g, "preco": preco, "rende": rende, "por": preco / rende})
	out.sort_custom(func(a, b): return a.por < b.por)
	return out


func _lista(ofertas: Array) -> Control:
	var sim := painel.sim
	var card := UIKit.card("Ofertas")
	Glossary.title(card, {SupplierSystem.COMPUTE: "compute", SupplierSystem.STORAGE: "armazenamento"}.get(kind, "processamento_dados"))
	var crise := SupplierSystem.crisis(sim)
	if _gpu() and not crise.is_empty():
		card.add_child(UIKit.label("● %s: avulso +%d%% e cotas menores" % [crise.name, int(roundf((float(crise.price_mult) - 1.0) * 100))], 14, UIKit.WARN))
	var colunas := [["Fornecedora", 0]]
	match kind:
		SupplierSystem.COMPUTE:
			colunas += [["Geração", 60], [Glossary.label("PFLOPS", "pflops", 13), 72, true], ["Por mês", 82, true], ["Por PFLOPS", 78, true], ["Cota", 72]]
		SupplierSystem.STORAGE:
			colunas += [["Por bi, por mês", 120, true]]
		_:
			colunas += [["Por bi", 80, true], ["Leva a qualidade até", 160], ["Pode melhorar", 104, true]]
	var lista := ListaEscolha.new(colunas, func(id):
		_oferta = id
		painel.rebuild())
	var melhor: float = ofertas[0].por
	var rapida: float = ofertas.map(func(o): return o.rende).max()
	for o in ofertas:
		var sid: String = o.def.id
		var marca := ""
		if _gpu() and is_equal_approx(o.rende, rapida):
			marca = "Mais rápida"
		if is_equal_approx(o.por, melhor):
			marca = "Menor custo"
		var celulas := [_quem(sid, o.def.name, marca)]
		match kind:
			SupplierSystem.COMPUTE:
				var cota := SupplierSystem.quota_left(sim, sid)
				celulas += [SupplierSystem.short_gpu(o.gpu), UIKit.num(o.rende, 2 if o.rende < 1.0 else 1), UIKit.money(roundf(o.preco)), UIKit.money(roundf(o.por)),
					UIKit.muted("sem limite") if cota < 0 else UIKit.label("mais %d" % cota, 14, UIKit.WARN if cota == 0 else UIKit.TEXT)]
			SupplierSystem.STORAGE:
				celulas.append(UIKit.preco(o.preco))
			_:
				var q := SupplierSystem.processing_quality(sim, sid)
				celulas += [UIKit.preco(o.preco), painel._barra_com_texto(q, 1.0, UIKit.pct(q, 0)), "%s bi" % UIKit.num(SupplierSystem.processable(sim, sid), 0)]
		lista.linha(o.id, celulas, o.id == _oferta)
	card.add_child(lista)
	return card.get_parent()


func _quem(sid: String, nome: String, marca: String) -> Control:
	var h := UIKit.hbox(8)
	h.add_child(Icones.fornecedora(sid, 22))
	h.add_child(UIKit.label(nome, 14))
	if marca != "":
		h.add_child(UIKit.label(marca, 12, UIKit.ACCENT))
	return h


# --- Pedido --------------------------------------------------------------------------------

func _pedido(o: Dictionary) -> Control:
	var sim := painel.sim
	var sid: String = o.def.id
	var gid: String = o.gpu.id
	var card := UIKit.card()
	var topo := UIKit.hbox(10)
	topo.add_child(Icones.fornecedora(sid, 30))
	topo.add_child(UIKit.nome("%s %s" % [o.def.name, SupplierSystem.short_gpu(o.gpu)] if _gpu() else str(o.def.name), 20))
	card.add_child(topo)

	var linha := UIKit.hbox(10)
	linha.add_child(UIKit.muted("Quantidade" if _gpu() else ("Espaço" if kind == SupplierSystem.STORAGE else "Volume por mês"), 14))
	linha.add_child(UIKit.spacer())
	var qtd := SpinBox.new()
	var cota := SupplierSystem.quota_left(sim, sid) if _gpu() else -1
	qtd.step = PASSO.get(kind, 1)
	qtd.min_value = qtd.step
	qtd.max_value = (maxi(cota, 1) if cota >= 0 else 500) if _gpu() else 100000
	qtd.suffix = "un." if _gpu() else "bi"
	qtd.value = _qtd if _qtd > 0 else _sugestao(sid)
	qtd.custom_minimum_size.x = 130
	linha.add_child(qtd)
	card.add_child(linha)

	card.add_child(Glossary.label("Modalidade", "contratos_fornecedoras", 14))
	var planos := []
	for p in SupplierSystem.plans(sim):
		var b := UIKit.button("", _escolher_plano.bind(p.id), p.description)
		b.toggle_mode = true
		b.set_pressed_no_signal(p.id == _plano)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		planos.append([p, b])
		card.add_child(b)
	if _plano != SupplierSystem.SPOT:
		var ex := CheckBox.new()
		ex.text = "Exclusivo (-%d%%)" % int(roundf(float(SupplierSystem.cfg(sim).exclusive_discount) * 100))
		ex.tooltip_text = "Fecha este serviço para as outras fornecedoras até o fim do contrato, e elas esfriam com o lab."
		ex.button_pressed = _exclusivo
		ex.toggled.connect(func(on: bool):
			_exclusivo = on
			painel.rebuild())
		card.add_child(ex)

	card.add_child(HSeparator.new())
	var conta := UIKit.vbox(6)
	card.add_child(conta)
	var b := UIKit.button("Alugar" if _gpu() else "Contratar", func():
		if UIKit.act(sim.sign_supply(sid, kind, gid, int(qtd.value), _plano, _exclusivo)):
			_qtd = 0
			painel.rebuild())
	card.add_child(b)
	var fechar := func():
		for par in planos:
			var q := SupplierSystem.quote(sim, sid, kind, gid, int(qtd.value), par[0].id, _exclusivo and par[0].id != SupplierSystem.SPOT)
			par[1].text = "%s: %s/mês" % [par[0].name, UIKit.money(q.month)]
		_conta(conta, o, int(qtd.value))
		var motivo := SupplierSystem.sign_block_reason(sim, sid, kind, gid, int(qtd.value), _plano, _exclusivo)
		if motivo != "":
			conta.add_child(UIKit.wrap(motivo, 14, UIKit.WARN))
		b.disabled = motivo != ""
	qtd.value_changed.connect(func(v):
		_qtd = int(v)
		fechar.call())
	fechar.call()
	return card.get_parent()


func _escolher_plano(id: String) -> void:
	_plano = id
	if id == SupplierSystem.SPOT:
		_exclusivo = false
	painel.rebuild()


## Armazenamento começa no que está sobrando; processamento, no que dá para tratar em um ano.
func _sugestao(sid: String) -> float:
	var sim := painel.sim
	match kind:
		SupplierSystem.STORAGE:
			return ceilf(SupplierSystem.storage_overflow(sim) / PASSO[kind]) * PASSO[kind]
		SupplierSystem.PROCESSING:
			return ceilf(SupplierSystem.processable(sim, sid) / 12.0 / PASSO[kind]) * PASSO[kind]
	return 1.0


## O que muda no lab e no caixa com este pedido.
func _conta(onde: Control, o: Dictionary, n: int) -> void:
	var sim := painel.sim
	UIKit.clear(onde)
	var q := SupplierSystem.quote(sim, o.def.id, kind, o.gpu.id, n, _plano, _exclusivo)
	match kind:
		SupplierSystem.COMPUTE:
			var antes := ComputeSystem.total_pflops(sim)
			onde.add_child(ListaEscolha.par("Capacidade", "%s para %s PFLOPS" % [UIKit.num(antes), UIKit.num(antes + n * float(o.rende))]))
		SupplierSystem.STORAGE:
			var fora := SupplierSystem.storage_overflow(sim)
			onde.add_child(ListaEscolha.par("Excedente", "%s para %s bi" % [UIKit.num(fora, 0), UIKit.num(maxf(0.0, fora - n), 0)]))
		_:
			var resta := SupplierSystem.processable(sim, o.def.id)
			onde.add_child(ListaEscolha.par("Tratar tudo leva", "%d meses" % ceili(resta / n) if resta > n else ("1 mês" if resta > 0.0 else "nada a tratar"),
				UIKit.TEXT if resta > 0.0 else UIKit.WARN))
	if _plano != SupplierSystem.SPOT:
		onde.add_child(ListaEscolha.par("Preço travado até", UIKit.date_br(q.until)))
		onde.add_child(ListaEscolha.par("Total do contrato", UIKit.money_short(q.total)))
		onde.add_child(ListaEscolha.par("Multa se sair no começo", UIKit.money_short(q.fee), UIKit.WARN))
		if int(q.credit) > 0:
			onde.add_child(ListaEscolha.par("Créditos na assinatura", UIKit.money_short(q.credit), UIKit.GOOD))
	else:
		onde.add_child(ListaEscolha.par("Sair", "quando quiser, sem multa"))
	onde.add_child(ListaEscolha.par("Por mês", UIKit.money(q.month), UIKit.TEXT, true))
