class_name ComputeLoja
extends RefCounted
## Contratar um serviço de fornecedora: ofertas em cima, pedido embaixo com a
## conta fechada antes do botão. GPUs, armazenamento e processamento usam a mesma
## gaveta, então aprender uma vale para as três. Com GPUs, o fluxo ao lado já
## mostra o que o pedido acrescenta.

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


func montar(pilha: Control) -> void:
	var partes: Array = painel.gaveta(pilha, "Mais GPUs" if _gpu() else "Dados")
	partes[1].add_child(painel.aluguel_ou_compra() if _gpu() else painel.servico_de_dados())
	var ofertas := _ofertas()
	if ofertas.is_empty():
		partes[1].add_child(UIKit.muted("Nenhuma fornecedora oferece esse serviço ainda."))
		return
	if not ofertas.any(func(o): return o.id == _oferta):
		_oferta = ofertas[0].id
	_lista(partes[1], ofertas)
	_pedido(partes[2], ofertas.filter(func(o): return o.id == _oferta)[0])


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


func _lista(onde: Control, ofertas: Array) -> void:
	var sim := painel.sim
	var crise := SupplierSystem.crisis(sim)
	if _gpu() and not crise.is_empty():
		onde.add_child(UIKit.wrap("● %s: avulso +%d%% e cotas menores" % [crise.name, int(roundf((float(crise.price_mult) - 1.0) * 100))], 14, UIKit.WARN))
	var colunas := [["Fornecedora", 0]]
	match kind:
		SupplierSystem.COMPUTE:
			colunas += [[Glossary.label("PFLOPS", "pflops", 13), 66, true], ["Por PFLOPS", 84, true]]
		SupplierSystem.STORAGE:
			colunas += [["Por bi, por mês", 110, true]]
		_:
			colunas += [["Qualidade até", 92, true], ["Por bi", 70, true]]
	var lista := ListaEscolha.new(colunas, func(id):
		_oferta = id
		painel.rebuild())
	var melhor: float = ofertas[0].por
	var rapida: float = ofertas.map(func(o): return o.rende).max()
	for o in ofertas:
		var marca := ""
		if _gpu() and is_equal_approx(o.rende, rapida):
			marca = "Mais rápida"
		if is_equal_approx(o.por, melhor):
			marca = "Menor custo"
		var celulas := [_quem(o, marca)]
		match kind:
			SupplierSystem.COMPUTE:
				celulas += [UIKit.num(o.rende, 2 if o.rende < 1.0 else 1), UIKit.money(roundf(o.por))]
			SupplierSystem.STORAGE:
				celulas.append(UIKit.preco(o.preco))
			_:
				celulas += [UIKit.pct(SupplierSystem.processing_quality(sim, o.def.id), 0), UIKit.preco(o.preco)]
		lista.linha(o.id, celulas, o.id == _oferta)
	onde.add_child(lista)


func _quem(o: Dictionary, marca: String) -> Control:
	var h := UIKit.hbox(8)
	h.add_child(Icones.fornecedora(o.def.id, 22))
	h.add_child(UIKit.label("%s %s" % [o.def.name, SupplierSystem.short_gpu(o.gpu)] if _gpu() else str(o.def.name), 14))
	if marca != "":
		h.add_child(UIKit.label(marca, 12, UIKit.ACCENT))
	return h


# --- Pedido --------------------------------------------------------------------------------

func _pedido(onde: Control, o: Dictionary) -> void:
	var sim := painel.sim
	var sid: String = o.def.id
	var gid: String = o.gpu.id
	onde.add_child(HSeparator.new())
	var linha := UIKit.hbox(10)
	linha.add_child(UIKit.muted("Quantidade" if _gpu() else ("Espaço" if kind == SupplierSystem.STORAGE else "Volume por mês"), 14))
	linha.add_child(UIKit.spacer())
	var qtd := SpinBox.new()
	var cota := SupplierSystem.quota_left(sim, sid) if _gpu() else -1
	if cota >= 0:
		linha.add_child(UIKit.label("cota: restam %d" % cota, 13, UIKit.WARN if cota == 0 else UIKit.MUTED))
	qtd.step = PASSO.get(kind, 1)
	qtd.min_value = qtd.step
	qtd.max_value = (maxi(cota, 1) if cota >= 0 else 500) if _gpu() else 100000
	qtd.suffix = "un." if _gpu() else "bi"
	qtd.value = _qtd if _qtd > 0 else _sugestao(sid)
	qtd.custom_minimum_size.x = 130
	linha.add_child(qtd)
	onde.add_child(linha)

	var planos := UIKit.hbox(6)
	for p in SupplierSystem.plans(sim):
		var b := UIKit.button("", _escolher_plano.bind(p.id), p.description)
		b.focus_mode = Control.FOCUS_NONE
		UIKit.opcao(b, p.id == _plano)
		b.set_meta("plano", p)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		planos.add_child(b)
	onde.add_child(planos)
	if _plano != SupplierSystem.SPOT:
		var ex := CheckBox.new()
		ex.text = "Exclusivo (-%d%%)" % int(roundf(float(SupplierSystem.cfg(sim).exclusive_discount) * 100))
		ex.tooltip_text = "Fecha este serviço para as outras fornecedoras até o fim do contrato, e a relação com elas piora."
		ex.button_pressed = _exclusivo
		ex.toggled.connect(func(on: bool):
			_exclusivo = on
			painel.rebuild())
		onde.add_child(ex)

	var conta := UIKit.vbox(4)
	onde.add_child(conta)
	var b := UIKit.principal(UIKit.button("Alugar" if _gpu() else "Contratar", func():
		if UIKit.act(sim.sign_supply(sid, kind, gid, int(qtd.value), _plano, _exclusivo)):
			_qtd = 0
			painel.rebuild()))
	onde.add_child(b)
	var fechar := func():
		for botao in planos.get_children():
			var p: Dictionary = botao.get_meta("plano")
			var q := SupplierSystem.quote(sim, sid, kind, gid, int(qtd.value), p.id, _exclusivo and p.id != SupplierSystem.SPOT)
			botao.text = "%s\n%s" % [p.name.trim_prefix("Contrato de "), UIKit.money_short(q.month) if q.month >= 10000 else UIKit.money(q.month)]
		_conta(conta, o, int(qtd.value))
		var motivo := SupplierSystem.sign_block_reason(sim, sid, kind, gid, int(qtd.value), _plano, _exclusivo)
		if motivo != "":
			conta.add_child(UIKit.wrap(motivo, 14, UIKit.WARN))
		b.disabled = motivo != ""
		painel.fluxo.previa = qtd.value * float(o.rende) if _gpu() and motivo == "" else 0.0
	qtd.value_changed.connect(func(v):
		_qtd = int(v)
		fechar.call())
	fechar.call()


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


## O que muda no lab e no caixa com este pedido. A capacidade nova de GPUs já
## aparece no fluxo, ao lado.
func _conta(onde: Control, o: Dictionary, n: int) -> void:
	var sim := painel.sim
	UIKit.clear(onde)
	var q := SupplierSystem.quote(sim, o.def.id, kind, o.gpu.id, n, _plano, _exclusivo)
	match kind:
		SupplierSystem.STORAGE:
			var fora := SupplierSystem.storage_overflow(sim)
			onde.add_child(ListaEscolha.par("Dados sem contrato", "de %s para %s bi" % [UIKit.num(fora, 0), UIKit.num(maxf(0.0, fora - n), 0)] if fora >= 1.0 else "nenhum"))
		SupplierSystem.PROCESSING:
			var resta := SupplierSystem.processable(sim, o.def.id)
			onde.add_child(ListaEscolha.par("Pode melhorar", "%s bi" % UIKit.num(resta, 0)))
			onde.add_child(ListaEscolha.par("Tratar tudo leva", "%d meses" % ceili(resta / n) if resta > n else ("1 mês" if resta > 0.0 else "nada a tratar"),
				UIKit.TEXT if resta > 0.0 else UIKit.WARN))
	if _plano != SupplierSystem.SPOT:
		onde.add_child(ListaEscolha.par("Total até %s" % UIKit.date_br(q.until), UIKit.money_short(q.total)))
		onde.add_child(ListaEscolha.par("Multa para sair antes", "até %s" % UIKit.money_short(q.fee), UIKit.BAD))
		if int(q.credit) > 0:
			onde.add_child(ListaEscolha.par("Créditos na assinatura", UIKit.money_short(q.credit), UIKit.GOOD))
	onde.add_child(ListaEscolha.par("Por mês", UIKit.money(q.month), UIKit.TEXT, true))
