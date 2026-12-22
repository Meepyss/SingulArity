extends GamePanel
## Mercado, em quatro sub-abas: API (preço, previsão e último mês), Rivais,
## Ranking (leaderboard) e Holofote. Os outros produtos ficam na aba Produtos.
## É a primeira aba no formato "essencial primeiro": números, ações, explicação.

const RANKING_CURTO := 15

var _ranking_inteiro := false
var _price_edit: SpinBox
var _preview: VBoxContainer
## Preço digitado e ainda não aplicado. A aba se refaz a cada fechamento de mês,
## e sem isto o número voltaria ao antigo no meio da conta. NAN = nada digitado.
var _price_draft := NAN
var _price_sim: Simulation  # rascunho de uma partida não vale na outra


func subabas() -> Array:
	return [["api", "API"], ["rivais", "Rivais"], ["ranking", "Ranking"], ["holofote", "Holofote"]]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	if _price_sim != sim:
		_price_sim = sim
		_price_draft = NAN
		_ranking_inteiro = false
	_add_subabas()
	match sub:
		"api":
			content.add_child(_api_kpis())
			content.add_child(_price_card().get_parent())
			if not sim.state.last_market.get("served", {}).is_empty():
				content.add_child(_last_month_card().get_parent())
		"rivais":
			content.add_child(_rivals_card().get_parent())
			content.add_child(_intel_card().get_parent())
		"ranking":
			content.add_child(_ranking_card().get_parent())
		"holofote":
			content.add_child(_spotlight_kpis())
			content.add_child(_spotlight_card().get_parent())
			content.add_child(_milestones_card().get_parent())


## Como a API foi no último mês fechado.
func _api_kpis() -> Control:
	var s := sim.state
	var row := UIKit.hbox(12)
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Preço da API", UIKit.preco(s.api_price),
		"referência do mercado: %s" % UIKit.preco(MarketSystem.reference_price(sim, sim.clock.date))), "preco_api"), MiniLinha.new(_serie("api_price"))))
	var labs := Cartoes.ordem_placar(sim)
	var lugar := labs.find_custom(func(l): return l.id == "player") + 1
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Market share", UIKit.pct(s.market_share), "%dº de %d labs" % [lugar, labs.size()] if s.market_share > 0.0 else "ainda sem clientes"), "market_share"), MiniLinha.new(_serie("market_share"), 0.05)))
	var m := s.last_market
	var receita := float(m.get("revenue", {}).get("player", 0.0))
	row.add_child(_com_grafico(UIKit.kpi("Receita da API", UIKit.money_short(receita), "no último mês"),
		MiniLinha.new(s.statements.map(func(l): return float(l.get("api_revenue", l.revenue))))))
	var pedida := float(m.get("player_demand", 0.0))
	var parte := float(m.get("player_served", 0.0)) / pedida if pedida > 0.0 else 0.0
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Demanda atendida", UIKit.pct(parte, 0) if pedida > 0.0 else "—",
		"de %s no último mês" % UIKit.tokens(pedida) if pedida > 0.0 else "ninguém pediu ainda",
		UIKit.WARN if pedida > 0.0 and parte < 0.99 else UIKit.TEXT), "capacidade_atendimento"), BarraMetas.new(parte, 1.0)))
	return row


func _price_card() -> VBoxContainer:
	var api := UIKit.card("Preço da API")
	var row := UIKit.hbox(12)
	row.add_child(UIKit.label("Preço por milhão de tokens: $"))
	_price_edit = SpinBox.new()
	_price_edit.min_value = 0.01
	_price_edit.max_value = 100
	_price_edit.step = 0.01
	_price_edit.value = sim.state.api_price if is_nan(_price_draft) else _price_draft
	_price_edit.custom_minimum_size.x = 120
	_price_edit.value_changed.connect(func(v): _price_draft = v; _update_preview())
	row.add_child(_price_edit)
	row.add_child(UIKit.button("Aplicar preço", _apply_price))
	api.add_child(row)
	_preview = UIKit.vbox(8)
	api.add_child(_preview)
	_update_preview()
	_explicar(api, "preco", "Clientes escolhem entre os modelos no ar pesando capacidade, segurança e preço. Preço baixo traz volume, mas só vende o que o compute de inferência consegue servir. Eles migram aos poucos: metade da mudança acontece a cada mês. A previsão usa o mercado de hoje.")
	return api


func _last_month_card() -> VBoxContainer:
	var s := sim.state
	var m := s.last_market
	var mk := UIKit.card("Mercado no último mês")
	var srows := []
	var ids: Array = m.served.keys()
	ids.sort_custom(func(a, b): return float(m.shares.get(a, 0.0)) > float(m.shares.get(b, 0.0)))
	for lab_id in ids:
		var name: String = s.company_name if lab_id == "player" else sim.data.get_item("rival", lab_id).get("name", lab_id)
		srows.append([UIKit.lab_tag(name, lab_id), UIKit.tokens(m.demand[lab_id]), UIKit.tokens(m.served[lab_id]),
			_barra_com_texto(m.shares.get(lab_id, 0.0), 1.0, UIKit.pct(m.shares.get(lab_id, 0.0))), UIKit.money_short(m.revenue[lab_id])])
	mk.add_child(UIKit.table(["Lab", "Demanda", "Atendido", "Share", "Receita"], srows))
	mk.add_child(UIKit.muted("Potencial %s · adoção %s · preço de referência %s" % [UIKit.tokens(m.potential), UIKit.pct(m.adoption, 0), UIKit.preco(m.reference_price)], 13))
	return mk


## Os melhores modelos do mercado. O que está na sua API aparece sempre.
func _ranking_card() -> VBoxContainer:
	var s := sim.state
	var board := Glossary.title(UIKit.card("Leaderboard"), "leaderboard")
	var benches := MarketSystem.visible_benchmarks(sim)
	var headers := ["#", "Lab", "Modelo", "Tamanho", "Lançado", "Capacidade", "Segurança"]
	for b in benches:
		headers.append(b.name)
	headers.append("Preço")
	var rows := []
	var todos := MarketSystem.ranking(sim)
	for i in todos.size():
		var m: Dictionary = todos[i]
		var na_api: bool = m.lab_id == "player" and m.id == s.active_model_id
		if i >= RANKING_CURTO and not _ranking_inteiro and not na_api:
			continue
		var price: float = s.api_price if na_api else m.price
		var r: Array = [str(i + 1), UIKit.lab_tag(m.lab_name, m.lab_id), m.name, m.size_name, UIKit.date_br(m.date), UIKit.num(m.capability), UIKit.num(m.safety)]
		for b in benches:
			r.append(UIKit.num(MarketSystem.benchmark_score(b, m)))
		r.append(UIKit.preco(price) if price > 0 else "—")
		rows.append(r)
	if rows.is_empty():
		board.add_child(UIKit.muted("Ninguém lançou um modelo ainda."))
		return board
	board.add_child(UIKit.table(headers, rows, 2))
	if todos.size() > RANKING_CURTO:
		var b := UIKit.button("Mostrar só os %d melhores" % RANKING_CURTO if _ranking_inteiro else "Ver todos os %d modelos" % todos.size(), func():
			_ranking_inteiro = not _ranking_inteiro
			rebuild())
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		board.add_child(b)
	_explicar(board, "ranking", "Benchmarks saturam: os fáceis chegam perto de 100 e testes novos aparecem com o tempo.")
	return board


func _apply_price() -> void:
	# Aplicar refaz a aba: o rascunho precisa sair antes.
	var price := _price_edit.value
	_price_draft = NAN
	UIKit.act(sim.set_api_price(price))


func _spotlight_kpis() -> Control:
	var s := sim.state
	var mat := SpotlightSystem.maturity(sim)
	var grants := int(s.statements.back().get("grants", 0)) if not s.statements.is_empty() else 0
	var row := UIKit.hbox(12)
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Seu holofote", UIKit.num(SpotlightSystem.value(sim), 0),
		"cai %s no próximo mês" % UIKit.num(SpotlightSystem.next_decay(sim), 1)), "holofote"), MiniLinha.new(_serie("spotlight"), 10.0)))
	var atencao := SpotlightSystem.attention_share(sim)
	row.add_child(_com_grafico(UIKit.kpi("Sua parte da atenção", UIKit.pct(atencao, 0), "entre todos os labs"), BarraMetas.new(atencao, 1.0)))
	row.add_child(_com_grafico(UIKit.kpi("Bolsas", UIKit.money_short(grants), "no último mês, de um bolo de %s/mês hoje" % UIKit.money_short(SpotlightSystem.grant_pool(sim, sim.clock.date))), MiniLinha.new(_serie("grants"))))
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Maturidade do mercado", "%d / 100" % int(mat),
		"%s · tamanho %s do de referência" % [SpotlightSystem.stage_name(mat), UIKit.pct(SpotlightSystem.market_mult(sim, sim.clock.date), 0)]), "maturidade_mercado"), BarraMetas.new(mat, 100.0)))
	return row


## Holofote de cada lab e de onde veio o do jogador.
func _spotlight_card() -> VBoxContainer:
	var card := Glossary.title(UIKit.card("Quem chama atenção"), "holofote")
	var rows := []
	var ids := SpotlightSystem.contenders(sim)
	ids.sort_custom(func(a, b): return SpotlightSystem.value(sim, a) > SpotlightSystem.value(sim, b))
	for id in ids:
		rows.append([UIKit.lab_tag(SpotlightSystem.lab_name(sim, id), id), UIKit.num(SpotlightSystem.value(sim, id), 0), _barra_com_texto(SpotlightSystem.attention_share(sim, id), 1.0, UIKit.pct(SpotlightSystem.attention_share(sim, id), 0))])
	card.add_child(UIKit.table(["Lab", "Holofote", "Atenção"], rows, 0))
	var mine := sim.state.spotlight_log.filter(func(e): return e.lab_id == SpotlightSystem.PLAYER)
	if not mine.is_empty():
		card.add_child(UIKit.label("De onde veio o seu holofote", 14))
		for i in range(mine.size() - 1, maxi(mine.size() - 5, 0) - 1, -1):
			var e: Dictionary = mine[i]
			card.add_child(UIKit.muted("%s · +%s · %s" % [UIKit.date_br(e.date), UIKit.num(e.amount, 1), e.source], 13))
	_explicar(card, "holofote", "No começo quase ninguém paga por IA: quem sobrevive é quem chama atenção, porque atenção vira bolsa de pesquisa, rodada e talento. A cada marco histórico o mercado amadurece e a receita de clientes passa a mandar. O holofote cai %d%% por mês; papers, lançamentos, recordes, pesos abertos e marcos fazem ele subir." % int(100 * float(SpotlightSystem.cfg(sim).decay)))
	return card


func _milestones_card() -> VBoxContainer:
	var s := sim.state
	var card := UIKit.card("Marcos históricos")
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
	_explicar(card, "rivais", "Cada lab tem um perfil. Startups vivem de rodadas, cortam preço quando você ganha mercado e podem quebrar. Big techs têm a matriz por trás. Labs abertos publicam papers, que barateiam a sua pesquisa.")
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
	_preview.add_child(UIKit.table(["Previsão a %s" % UIKit.preco(price), "Próximo mês", "Depois da migração"], [
		["Demanda", UIKit.tokens(p.player_demand), UIKit.tokens(p.player_demand_target)],
		["Capacidade de inferência", UIKit.tokens(p.player_capacity), UIKit.tokens(p.player_capacity)],
		["Receita", UIKit.money_short(p.player_revenue), UIKit.money_short(target_rev)]]))
	# Quanto da capacidade a demanda ocupa; a marca é o limite.
	var maior := maxf(p.player_demand_target, p.player_capacity)
	var uso := UIKit.hbox(8)
	uso.add_child(UIKit.label("Uso da capacidade", 14))
	uso.add_child(BarraMetas.new(p.player_demand_target, maior * 1.05, [p.player_capacity]))
	uso.add_child(UIKit.label(UIKit.pct(p.player_demand_target / p.player_capacity, 0) if p.player_capacity > 0.0 else "sem capacidade", 14))
	_preview.add_child(uso)
	if p.player_demand_target > p.player_capacity:
		_preview.add_child(UIKit.wrap("A demanda passa da capacidade: suba o preço ou mande mais compute para inferência.", 14, UIKit.WARN))


## Inteligência, relação, parceria e histórico de cada rival ativo. Painel
## provisório: a interface 3D deve ler `IntelSystem.view` e `IntelSystem.history`.
func _intel_card() -> VBoxContainer:
	var card := Glossary.title(UIKit.card("Inteligência e relações"), "inteligencia_rivais")
	var c: Dictionary = sim.cfg.strategy.intel
	var rc: Dictionary = sim.cfg.strategy.relations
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
	_explicar(card, "intel", "Quanto você sabe de cada rival vem da reputação científica, de quem veio de lá para a sua equipe, de analistas (%s/mês por lab) e de parcerias. Com %d você vê o caixa estimado, com %d a pesquisa, com %d o próximo lançamento e recebe um aviso antes." % [
		UIKit.money(int(c.analysts_cost)), int(c.levels.cash), int(c.levels.research), int(c.levels.launch)])
	return card
