extends GamePanel
## Mercado: preço da API com previsão de demanda, leaderboard com benchmarks e
## participação de cada lab. Os outros produtos ficam na aba Produtos.

var _price_edit: SpinBox
var _preview: VBoxContainer
## Preço digitado e ainda não aplicado. A aba se refaz a cada fechamento de mês,
## e sem isto o número voltaria ao antigo no meio da conta. NAN = nada digitado.
var _price_draft := NAN
var _price_sim: Simulation  # rascunho de uma partida não vale na outra


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state
	if _price_sim != sim:
		_price_sim = sim
		_price_draft = NAN

	var api := UIKit.card("Produto: API")
	api.add_child(UIKit.wrap("Clientes escolhem entre os modelos no ar pesando capacidade, segurança e preço. Preço baixo traz volume, mas só vende o que o compute de inferência consegue servir. A previsão abaixo usa o mercado de hoje."))
	var row := UIKit.hbox(12)
	row.add_child(UIKit.label("Preço por milhão de tokens: $"))
	_price_edit = SpinBox.new()
	_price_edit.min_value = 0.01
	_price_edit.max_value = 100
	_price_edit.step = 0.01
	_price_edit.value = s.api_price if is_nan(_price_draft) else _price_draft
	_price_edit.custom_minimum_size.x = 120
	_price_edit.value_changed.connect(func(v): _price_draft = v; _update_preview())
	row.add_child(_price_edit)
	row.add_child(UIKit.button("Aplicar preço", _apply_price))
	row.add_child(UIKit.muted("Preço de referência do mercado: $%s" % UIKit.num(MarketSystem.reference_price(sim, sim.clock.date), 2), 14))
	api.add_child(row)
	_preview = UIKit.vbox(4)
	api.add_child(_preview)
	content.add_child(api.get_parent())
	_update_preview()

	content.add_child(_spotlight_card().get_parent())
	content.add_child(_rivals_card().get_parent())
	content.add_child(_intel_card().get_parent())

	var board := UIKit.card("Leaderboard")
	var benches := MarketSystem.visible_benchmarks(sim)
	var headers := ["#", "Lab", "Modelo", "Tamanho", "Lançado", "Capacidade", "Segurança"]
	for b in benches:
		headers.append(b.name)
	headers.append("Preço")
	var rows := []
	var rank := 0
	for m in MarketSystem.ranking(sim):
		rank += 1
		var lab := UIKit.lab_tag(m.lab_name, m.lab_id)
		var price: float = s.api_price if (m.lab_id == "player" and m.id == s.active_model_id) else m.price
		var r: Array = [str(rank), lab, m.name, m.size_name, UIKit.date_br(m.date), UIKit.num(m.capability), UIKit.num(m.safety)]
		for b in benches:
			r.append(UIKit.num(MarketSystem.benchmark_score(b, m)))
		r.append("$" + UIKit.num(price, 2) if price > 0 else "—")
		rows.append(r)
	if rows.is_empty():
		board.add_child(UIKit.muted("Ninguém lançou um modelo ainda."))
	else:
		board.add_child(UIKit.table(headers, rows, 2))
	board.add_child(UIKit.muted("Benchmarks saturam: os fáceis chegam perto de 100 e testes novos aparecem com o tempo.", 13))
	content.add_child(board.get_parent())

	var m := s.last_market
	if not m.is_empty():
		var mk := UIKit.card("Mercado no último mês")
		mk.add_child(UIKit.label("Potencial %s · adoção %s · preço de referência $%s" % [UIKit.tokens(m.potential), UIKit.pct(m.adoption, 0), UIKit.num(m.reference_price, 2)], 14))
		var srows := []
		for lab_id in m.served:
			var name: String = s.company_name if lab_id == "player" else sim.data.get_item("rival", lab_id).get("name", lab_id)
			srows.append([UIKit.lab_tag(name, lab_id), UIKit.tokens(m.demand[lab_id]), UIKit.tokens(m.served[lab_id]),
				UIKit.pct(m.shares.get(lab_id, 0.0)), UIKit.money_short(m.revenue[lab_id])])
		mk.add_child(UIKit.table(["Lab", "Demanda", "Atendido", "Share", "Receita"], srows))
		content.add_child(mk.get_parent())


func _apply_price() -> void:
	# Aplicar refaz a aba: o rascunho precisa sair antes.
	var price := _price_edit.value
	_price_draft = NAN
	UIKit.act(sim.set_api_price(price))


## Maturidade do mercado, holofote de cada lab e marcos históricos.
func _spotlight_card() -> VBoxContainer:
	var s := sim.state
	var card := Glossary.title(UIKit.card("Holofote e maturidade do mercado"), "holofote")
	var mat := SpotlightSystem.maturity(sim)
	card.add_child(UIKit.wrap("No começo quase ninguém paga por IA: quem sobrevive é quem chama atenção, porque atenção vira bolsa de pesquisa, rodada e talento. A cada marco histórico o mercado amadurece e a receita de clientes passa a mandar. O holofote cai %d%% por mês; papers, lançamentos, recordes, pesos abertos e marcos fazem ele subir." % int(100 * float(SpotlightSystem.cfg(sim).decay))))
	card.add_child(Glossary.label("Maturidade do mercado", "maturidade_mercado", 13))
	card.add_child(UIKit.wrap("Mercado: %s · maturidade %d de 100 · tamanho %s do de referência" % [SpotlightSystem.stage_name(mat), int(mat), UIKit.pct(SpotlightSystem.market_mult(sim, sim.clock.date), 0)], 15, UIKit.TEXT))
	var grants := int(s.statements.back().get("grants", 0)) if not s.statements.is_empty() else 0
	card.add_child(UIKit.wrap("Seu holofote: %s (cai %s no próximo mês) · %s da atenção · bolsas no último mês: %s · bolo de bolsas hoje: %s/mês" % [
		UIKit.num(SpotlightSystem.value(sim), 0), UIKit.num(SpotlightSystem.next_decay(sim), 1), UIKit.pct(SpotlightSystem.attention_share(sim), 0),
		UIKit.money_short(grants), UIKit.money_short(SpotlightSystem.grant_pool(sim, sim.clock.date))], 14, UIKit.TEXT))
	var rows := []
	var ids := SpotlightSystem.contenders(sim)
	ids.sort_custom(func(a, b): return SpotlightSystem.value(sim, a) > SpotlightSystem.value(sim, b))
	for id in ids:
		rows.append([UIKit.lab_tag(SpotlightSystem.lab_name(sim, id), id), UIKit.num(SpotlightSystem.value(sim, id), 0), UIKit.pct(SpotlightSystem.attention_share(sim, id), 0)])
	card.add_child(UIKit.table(["Lab", "Holofote", "Atenção"], rows, 0))
	var mine := s.spotlight_log.filter(func(e): return e.lab_id == SpotlightSystem.PLAYER)
	if not mine.is_empty():
		card.add_child(UIKit.label("De onde veio o seu holofote", 14))
		for i in range(mine.size() - 1, maxi(mine.size() - 5, 0) - 1, -1):
			var e: Dictionary = mine[i]
			card.add_child(UIKit.muted("%s · +%s · %s" % [UIKit.date_br(e.date), UIKit.num(e.amount, 1), e.source], 13))
	card.add_child(UIKit.label("Marcos históricos", 14))
	var mrows := []
	var all_ms := sim.data.get_all("milestone")
	all_ms.sort_custom(func(a, b): return str(a.earliest) < str(b.earliest))
	for m in all_ms:
		var hit: Dictionary = s.milestones.get(m.id, {})
		var status := "%s em %s" % [SpotlightSystem.lab_name(sim, hit.lab_id), UIKit.date_br(hit.date)] if not hit.is_empty() else "capacidade %d a partir de %s" % [int(m.capability), UIKit.month_br(m.earliest)]
		mrows.append([m.name, UIKit.lab_tag(status, hit.lab_id) if not hit.is_empty() else UIKit.label(status, 0, UIKit.MUTED), "+%d maturidade" % int(m.maturity_boost)])
	card.add_child(UIKit.table(["Marco", "Situação", "Efeito"], mrows, 1))
	return card


## Quem são os rivais e como agem. Caixa aparece só como faixa: o número exato
## fica para a inteligência sobre rivais.
func _rivals_card() -> VBoxContainer:
	var card := UIKit.card("Labs rivais")
	card.add_child(UIKit.wrap("Cada lab tem um perfil. Startups vivem de rodadas, cortam preço quando você ganha mercado e podem quebrar. Big techs têm a matriz por trás. Labs abertos publicam papers, que barateiam a sua pesquisa."))
	var rows := []
	for r in RivalSystem.in_game(sim):
		var arch := RivalSystem.archetype(sim, r)
		var st: Dictionary = sim.state.rivals.get(r.id, {})
		var status := ""
		var color := UIKit.TEXT
		if st.is_empty():
			status = "Entra em %s" % UIKit.month_br(str(r.get("entry", "")))
			color = UIKit.MUTED
		elif not bool(st.get("alive", true)):
			status = "Quebrou"
			color = UIKit.WARN
		else:
			status = _cash_band(r, st)
		var branches := []
		for b in st.get("branches", []):
			branches.append(sim.data.get_item("research_branch", b).get("name", b))
		var known := st.is_empty() or not bool(st.get("alive", true)) or IntelSystem.knows(sim, r.id, "research")
		rows.append([UIKit.lab_tag(r.name, r.id), arch.get("name", r.archetype), UIKit.label(status, 0, color),
			str(int(st.get("releases", 0))), (", ".join(branches) if not branches.is_empty() else "—") if known else "?"])
	card.add_child(UIKit.table(["Lab", "Perfil", "Situação", "Modelos", "Ramos"], rows, 4))
	return card


func _cash_band(rival: Dictionary, st: Dictionary) -> String:
	if bool(RivalSystem.archetype(sim, rival).parent_backing):
		return "Bancado pela matriz"
	var months := float(st.cash) / maxf(1.0, float(RivalSystem.monthly_burn(sim, rival, sim.clock.date)))
	if months > 24:
		return "Caixa folgado"
	if months > 6:
		return "Caixa ok"
	return "Caixa apertado"


func _update_preview() -> void:
	if _preview == null or not is_instance_valid(_preview):
		return
	UIKit.clear(_preview)
	if sim.state.active_model().is_empty():
		_preview.add_child(UIKit.label("Nenhum modelo na API. Lance um modelo na aba Modelos.", 14, UIKit.WARN))
		return
	var p := MarketSystem.preview(sim, _price_edit.value)
	var price := float(_price_edit.value)
	var target_rev := minf(p.player_demand_target, p.player_capacity) * price
	_preview.add_child(UIKit.wrap("Previsão a $%s: no próximo mês, demanda de %s e receita ~%s. Quando os clientes terminarem de migrar: demanda de %s e receita ~%s/mês." % [
		UIKit.num(price, 2), UIKit.tokens(p.player_demand), UIKit.money_short(p.player_revenue),
		UIKit.tokens(p.player_demand_target), UIKit.money_short(target_rev)], 15, UIKit.TEXT))
	_preview.add_child(UIKit.muted("Capacidade de inferência: %s por mês. Clientes migram aos poucos: metade da mudança acontece a cada mês." % UIKit.tokens(p.player_capacity), 14))
	if p.player_demand_target > p.player_capacity:
		_preview.add_child(UIKit.wrap("A demanda passa da capacidade: suba o preço ou mande mais compute para inferência.", 14, UIKit.WARN))


## Inteligência, relação, parceria e histórico de cada rival ativo. Painel
## provisório: a interface 3D deve ler `IntelSystem.view` e `IntelSystem.history`.
func _intel_card() -> VBoxContainer:
	var card := Glossary.title(UIKit.card("Inteligência e relações"), "inteligencia_rivais")
	var c: Dictionary = sim.cfg.strategy.intel
	var rc: Dictionary = sim.cfg.strategy.relations
	card.add_child(UIKit.wrap("Quanto você sabe de cada rival vem da reputação científica, de quem veio de lá para a sua equipe, de analistas (%s/mês por lab) e de parcerias. Com %d você vê o caixa estimado, com %d a pesquisa, com %d o próximo lançamento e recebe um aviso antes." % [
		UIKit.money(int(c.analysts_cost)), int(c.levels.cash), int(c.levels.research), int(c.levels.launch)]))
	var colors := {"hostil": UIKit.BAD, "cordial": UIKit.GOOD, "neutra": UIKit.TEXT}
	for r in RivalSystem.active_rivals(sim):
		var v := IntelSystem.view(sim, r.id)
		var h := UIKit.hbox(10)
		var name := UIKit.lab_tag(r.name, r.id, 15)
		name.custom_minimum_size.x = 170
		h.add_child(name)
		var bar := UIKit.progress(float(v.intel), 100.0)
		bar.custom_minimum_size.x = 120
		h.add_child(bar)
		h.add_child(UIKit.label("intel %s" % UIKit.num(float(v.intel), 0), 13))
		h.add_child(UIKit.label("relação %s (%s)" % [v.relation_label, UIKit.num(float(v.relation), 0)], 13, colors.get(v.relation_label, UIKit.TEXT)))
		var id: String = r.id
		h.add_child(UIKit.button("Dispensar analistas" if v.analysts else "Contratar analistas", func(): UIKit.act(sim.set_rival_analysts(id, not v.analysts))))
		if v.partner:
			h.add_child(UIKit.label("Parceria até %s" % UIKit.month_br(str(sim.state.rivals[id].partner_until).substr(0, 7)), 13, UIKit.GOOD))
		else:
			var b := UIKit.button("Propor parceria (%s)" % UIKit.money_short(int(rc.partnership_cost)), func(): UIKit.act(sim.propose_partnership(id)),
				"Por %d meses: sua pesquisa rende %d%% a mais e você sabe mais deles. Em troca, eles usam as técnicas que você pesquisou." % [int(rc.partnership_months), int(100 * float(rc.partnership_research_bonus))])
			b.disabled = IntelSystem.partnership_blocked(sim, id) != ""
			h.add_child(b)
		card.add_child(h)
		var facts := []
		if v.has("cash_low"):
			facts.append("caixa entre %s e %s" % [UIKit.money_short(int(v.cash_low)), UIKit.money_short(int(v.cash_high))])
		if v.has("techs"):
			facts.append("%d técnicas em uso" % int(v.techs))
		if v.has("next_release"):
			facts.append("próximo modelo em %s, capacidade %s a %s" % [UIKit.month_br(v.next_release), UIKit.num(float(v.next_capability_low), 0), UIKit.num(float(v.next_capability_high), 0)])
		card.add_child(UIKit.muted(" · ".join(facts) if not facts.is_empty() else "Você ainda não sabe nada além do público.", 12))
		var hist := IntelSystem.history(sim, id, 3)
		if not hist.is_empty():
			var parts := []
			for e in hist:
				parts.append("%s %s" % [UIKit.month_br(str(e.date).substr(0, 7)), e.text])
			card.add_child(UIKit.muted("Recentes: " + " · ".join(parts), 12))
	return card
