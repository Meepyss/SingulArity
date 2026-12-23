class_name ComputeFornecedoras
extends RefCounted
## Relação com cada empresa: as cinco no pé da tela, uma por vez na gaveta. Aqui
## não se compra nada: só se cuida da parceria.

var painel: GamePanel
var aberta := ""
var _historia := false


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


## As cinco marcas com a barra de relação, no pé do fluxo.
func tira() -> Control:
	var sim := painel.sim
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", FluxoCompute.Destino.caixa())
	pc.custom_minimum_size.x = 520
	var v := UIKit.vbox(2)
	pc.add_child(v)
	v.add_child(Glossary.heading("Fornecedoras", "relacao_fornecedoras"))
	var h := UIKit.hbox(4)
	v.add_child(h)
	for def in sim.data.get_all("supplier"):
		var id: String = def.id
		var b := UIKit.button("", painel.ver_fornecedora.bind(id), "%s: %s, %s de 100" % [def.name, SupplierSystem.level(sim, id).name, UIKit.num(SupplierSystem.relation(sim, id), 0)])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 58
		var marcada: bool = painel.sub == "fornecedoras" and aberta == id
		b.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD_HOVER if marcada else Color.TRANSPARENT, UIKit.PRESSED if marcada else Color.TRANSPARENT, 6))
		var c := UIKit.vbox(2)
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		var marca := Icones.fornecedora(id, 24)
		marca.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(marca)
		var barra := _barra(id)
		barra.metas = []
		barra.custom_minimum_size = Vector2(60, 7)
		barra.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(barra)
		var nome := UIKit.muted(def.name, 12)
		nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(nome)
		for no in [c] + c.get_children():
			no.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(c)
		h.add_child(b)
	return pc


func montar(pilha: Control) -> void:
	if not painel.sim.data.get_all("supplier").any(func(d): return d.id == aberta):
		aberta = SupplierSystem.reference_id(painel.sim)
	var def := SupplierSystem.get_def(painel.sim, aberta)
	var partes: Array = painel.gaveta(pilha, def.name, Icones.fornecedora(aberta, 30))
	partes[0].add_child(UIKit.button("Voltar" if _historia else "História", func():
		_historia = not _historia
		painel.rebuild()))
	if _historia:
		_contar(partes[1], def.lore)
	else:
		_detalhe(partes[1], def)


func _barra(id: String) -> Control:
	var sim := painel.sim
	var metas: Array = SupplierSystem.cfg(sim).levels.slice(1).map(func(l): return float(l.min))
	return BarraMetas.new(SupplierSystem.relation(sim, id), 100.0, metas)


func _detalhe(card: Control, def: Dictionary) -> void:
	var sim := painel.sim
	var id: String = def.id
	card.add_child(UIKit.wrap(def.description, 14))
	for par in [["✓", UIKit.GOOD, def.gains], ["●", UIKit.WARN, def.pays]]:
		var h := UIKit.hbox(8)
		h.add_child(UIKit.label(par[0], 14, par[1]))
		h.add_child(UIKit.wrap(par[2], 14, UIKit.TEXT))
		h.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_child(h)

	card.add_child(ListaEscolha.trecho("Relação"))
	var rel := UIKit.hbox(10)
	rel.add_child(UIKit.label(str(SupplierSystem.level(sim, id).name), 14))
	rel.add_child(_barra(id))
	rel.add_child(UIKit.label("%s de 100" % UIKit.num(SupplierSystem.relation(sim, id), 0), 14))
	card.add_child(rel)
	var niveis: Array = SupplierSystem.cfg(sim).levels
	var n := SupplierSystem.level_index(sim, id)
	if n + 1 < niveis.size():
		card.add_child(ListaEscolha.par("Próximo nível", "%s em %d" % [niveis[n + 1].name, int(niveis[n + 1].min)]))
	var log: Array = SupplierSystem.state_of(sim, id).log
	if not log.is_empty():
		var u: Dictionary = log.back()
		var h := UIKit.hbox(8)
		h.add_child(painel._variacao(float(u.delta)))
		var porque := UIKit.wrap("%s, %s" % [u.why, UIKit.date_br(u.date)], 14, UIKit.TEXT)
		porque.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(porque)
		h.tooltip_text = "\n".join(log.map(func(e): return "%s  %s%s  %s" % [UIKit.date_br(e.date), "+" if float(e.delta) > 0.0 else "", UIKit.num(float(e.delta)), e.why]))
		h.mouse_filter = Control.MOUSE_FILTER_STOP
		card.add_child(h)
	var parceiro := SupplierSystem.has_perk(sim, id)
	card.add_child(UIKit.wrap("%s: %s" % ["Benefício ativo" if parceiro else "Ao virar parceiro", def.perk.text], 14, UIKit.GOOD if parceiro else UIKit.MUTED))
	if SupplierSystem.deal(sim, id) > 0.0:
		card.add_child(UIKit.label("Negociado: -%d%% no próximo contrato com prazo" % int(roundf(SupplierSystem.deal(sim, id) * 100)), 14, UIKit.GOOD))

	card.add_child(ListaEscolha.trecho("O que fazer"))
	_acoes(card, def)
	card.add_child(ListaEscolha.trecho("Tecnologia"))
	_tecnologia(card, def)


func _contar(card: Control, lore: Dictionary) -> void:
	card.add_child(UIKit.nome("“%s”" % lore.motto, 16))
	card.add_child(UIKit.wrap("Desde %d em %s. Fundação: %s." % [int(lore.founded), lore.base, lore.founder], 13))
	for p in lore.story:
		card.add_child(UIKit.wrap(p, 14, UIKit.TEXT))


func _acoes(card: Control, def: Dictionary) -> void:
	var sim := painel.sim
	var id: String = def.id
	var c := SupplierSystem.cfg(sim)
	_acao(card, "Reunião", "+%d de relação" % int(c.meeting_gain), UIKit.money_short(SupplierSystem.meeting_cost(sim, id)),
		SupplierSystem.meeting_block_reason(sim, id), func(): UIKit.act(sim.meet_supplier(id)))
	_acao(card, "Negociar", "%s de chance de -%d%% no próximo contrato; recusado, -%d de relação" % [UIKit.pct(SupplierSystem.negotiate_chance(sim, id), 0),
		int(roundf(float(c.negotiate_discount) * 100)), int(c.negotiate_loss)], "grátis",
		SupplierSystem.negotiate_block_reason(sim, id), func(): UIKit.act(sim.negotiate_supplier(id)))
	_acao(card, "Caso de sucesso", "+%d com a %s, -%d com as outras" % [int(c.case_gain), def.name, int(c.case_rival_loss)], "grátis",
		SupplierSystem.case_block_reason(sim, id), func(): UIKit.act(sim.publish_supplier_case(id)))
	var custo := SupplierSystem.codev_cost(sim, id)
	_acao(card, "Desenvolver juntos", "Próxima geração até %d meses antes e +%d%% de desempenho" % [int(c.codev_months), int(roundf(float(c.codev_perf) * 100))],
		UIKit.money_short(custo) if custo > 0 else "", SupplierSystem.codev_block_reason(sim, id), func(): UIKit.act(sim.codevelop_gpu(id)))


## Botão e custo numa linha, efeito embaixo. Travada, a linha diz por quê.
func _acao(card: Control, nome: String, efeito: String, custo: String, motivo: String, fazer: Callable) -> void:
	var v := UIKit.vbox(2)
	var h := UIKit.hbox(12)
	var b := UIKit.button(nome, fazer)
	b.custom_minimum_size.x = 160
	b.disabled = motivo != ""
	h.add_child(b)
	h.add_child(UIKit.spacer())
	h.add_child(UIKit.label(custo, 14))
	v.add_child(h)
	v.add_child(UIKit.wrap(efeito, 13, UIKit.TEXT if motivo == "" else UIKit.MUTED))
	if motivo != "":
		v.add_child(UIKit.wrap(motivo, 13, UIKit.WARN))
	card.add_child(v)


## O que ela tem hoje e o que o lab consegue ver do plano dela.
func _tecnologia(card: Control, def: Dictionary) -> void:
	var sim := painel.sim
	var id: String = def.id
	var gens := ComputeSystem.all_offers(sim).filter(func(g): return SupplierSystem.has_launched(sim, id, g.id))
	card.add_child(ListaEscolha.par("GPU mais nova", "nenhuma ainda" if gens.is_empty() else "%s, %s PFLOPS" % [SupplierSystem.short_gpu(gens.back()),
		UIKit.num(SupplierSystem.pflops_each(sim, id, gens.back().id))]))
	var n := SupplierSystem.next_launch(sim, id)
	if not n.is_empty():
		card.add_child(ListaEscolha.par("Próxima geração", "%s em %s, %s PFLOPS" % [SupplierSystem.short_gpu(n.gpu), UIKit.month_br(str(n.date).left(7)),
			UIKit.num(SupplierSystem.pflops_each(sim, id, n.gpu.id))] if SupplierSystem.sees_next(sim, id) else "em segredo"))
	if def.services.has(SupplierSystem.PROCESSING):
		card.add_child(ListaEscolha.par("Trata dados até", "%s de qualidade" % UIKit.pct(SupplierSystem.processing_quality(sim, id), 0)))
