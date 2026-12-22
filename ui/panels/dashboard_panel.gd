extends GamePanel
## Painel principal: KPIs, calendário de marcos e gráficos das séries mensais.

## As cinco frentes do lab: [nome, ícone, aba que abre no clique].
const FRENTES := [["Era", "mundo", "Mundo"], ["Equipe", "pessoas", "Pessoas"], ["Pesquisa", "pesquisa", "Pesquisa"],
	["Treino", "modelos", "Modelos"], ["API", "mercado", "Mercado"]]

var _kpi_row: HBoxContainer
var _calendar: Tabela
var _frentes := {}
var _cash_chart: LineChart
var _pnl_chart: LineChart
var _share_chart: LineChart
var _cap_chart: LineChart


func _ready() -> void:
	_kpi_row = UIKit.hbox(12)
	content.add_child(_kpi_row)

	var situacao := UIKit.card("Situação do lab")
	var linha := UIKit.hbox(4)
	situacao.add_child(linha)
	for f in FRENTES:
		if linha.get_child_count() > 0:
			linha.add_child(VSeparator.new())
		_frentes[f[0]] = Frente.new(f[0], f[1], f[2])
		linha.add_child(_frentes[f[0]])
	content.add_child(situacao.get_parent())

	var meio := UIKit.hbox(12)
	content.add_child(meio)
	var calendar_card := UIKit.card("Próximos marcos")
	_calendar = _lista(2)
	calendar_card.add_child(_calendar)
	calendar_card.get_parent().custom_minimum_size.x = 460
	meio.add_child(calendar_card.get_parent())
	_pnl_chart = _chart(meio, "Receita, bolsas e custos por mês", UIKit.money_short)
	_cash_chart = _chart(content, "Caixa", UIKit.money_short)
	_cash_chart.include_zero = true
	var pe := UIKit.hbox(12)
	content.add_child(pe)
	_share_chart = _chart(pe, "Market share", func(v): return UIKit.pct(v, 0))
	_cap_chart = _chart(pe, "Melhor capacidade no ar, por lab", func(v): return UIKit.num(v, 0))


## Tabela de nome e valor, com uma linha fina entre os itens.
static func _lista(colunas: int) -> Tabela:
	var t := Tabela.new()
	t.columns = colunas
	t.cabecalho = false
	t.add_theme_constant_override("h_separation", 20)
	t.add_theme_constant_override("v_separation", 11)
	return t


func _chart(parent: Node, title: String, fmt: Callable) -> LineChart:
	var c := LineChart.new()
	c.title = title
	c.value_format = fmt
	parent.add_child(c)
	return c


func rebuild() -> void:
	if sim == null:
		return
	refresh_live()
	var s := sim.state
	var months := s.history.map(func(r): return r.month)
	_cash_chart.set_data(months, [{"name": "Caixa", "values": s.history.map(func(r): return float(r.cash)), "color": UIKit.ACCENT}])
	_pnl_chart.set_data(months, [
		{"name": "Receita", "values": s.history.map(func(r): return float(r.revenue)), "color": UIKit.GOOD},
		{"name": "Bolsas", "values": s.history.map(func(r): return float(r.get("grants", 0))), "color": UIKit.WARN},
		{"name": "Custos", "values": s.history.map(func(r): return float(r.costs)), "color": UIKit.BAD},
	])
	_share_chart.y_max_fixed = 1.0
	_share_chart.set_data(months, _share_series())
	_cap_chart.set_data(months, _capability_series(months))


func _share_series() -> Array:
	var out := []
	var s := sim.state
	for lab_id in s.share_history:
		out.append({"name": _lab_name(lab_id), "values": s.share_history[lab_id], "color": UIKit.lab_color(lab_id)})
	return out


## Para cada mês, a maior capacidade que cada lab tinha lançado até então.
func _capability_series(months: Array) -> Array:
	var out := []
	var labs := ["player"] + RivalSystem.in_game(sim).map(func(r): return r.id)
	for lab_id in labs:
		var values := []
		var best := 0.0
		var entries := sim.state.leaderboard.filter(func(m): return m.lab_id == lab_id)
		var k := 0
		for ym in months:
			while k < entries.size() and str(entries[k].date).left(7) <= ym:
				best = maxf(best, entries[k].capability)
				k += 1
			values.append(best)
		out.append({"name": _lab_name(lab_id), "values": values, "color": UIKit.lab_color(lab_id)})
	return out


func _lab_name(lab_id: String) -> String:
	if lab_id == "player":
		return sim.state.company_name
	return sim.data.get_item("rival", lab_id).get("name", lab_id).split(" ")[0]


## " · antes: $98 mil": resultado do mês anterior, para comparar.
func _versus_before() -> String:
	var st := sim.state.statements
	return " · antes: %s" % UIKit.money_short(int(st[-2].get("net_income", 0))) if st.size() >= 2 else ""


## Exato até o bilhão; dali em diante o número inteiro alarga a aba (e segue na barra do topo).
static func _dinheiro(valor: int) -> String:
	return UIKit.money_short(valor) if absi(valor) >= 1000000000 else UIKit.money(valor)


func _share_delta() -> String:
	var h: Array = sim.state.share_history.get("player", [])
	if h.size() < 2:
		return "mês passado"
	var change := float(h[-1]) - float(h[-2])
	return "%s no mês" % UIKit.delta(snappedf(change * 100.0, 0.1), UIKit.num(absf(change) * 100.0) + " pp")


func refresh_live() -> void:
	if sim == null:
		return
	var s := sim.state
	UIKit.clear(_kpi_row)
	var runway := FinanceSystem.runway_months(sim)
	var runway_text := UIKit.runway(runway) + (" de runway" if runway >= 0 else "")
	_kpi_row.add_child(UIKit.kpi("Caixa", _dinheiro(s.cash), runway_text, UIKit.BAD if s.cash < 0 else UIKit.TEXT))
	var last: Dictionary = s.statements.back() if not s.statements.is_empty() else {}
	var net := int(last.get("net_income", 0))
	_kpi_row.add_child(UIKit.kpi("Resultado do último mês", _dinheiro(net), "receita %s%s" % [UIKit.money_short(last.get("revenue", 0)), _versus_before()], UIKit.GOOD if net >= 0 else UIKit.BAD))
	_kpi_row.add_child(UIKit.kpi("Compute", "%s PFLOPS" % UIKit.num(ComputeSystem.total_pflops(sim)),
		_divisao()))
	var m := s.active_model()
	_kpi_row.add_child(UIKit.kpi("Modelo na API", m.get("name", "nenhum"),
		"capacidade %s · segurança %s" % [UIKit.num(m.capability), Equipes.texto_seguranca(sim, m)] if not m.is_empty() else "treine e lance um modelo"))
	_kpi_row.add_child(UIKit.kpi("Market share", UIKit.pct(s.market_share), _share_delta()))
	var mat := SpotlightSystem.maturity(sim)
	_kpi_row.add_child(Glossary.kpi(UIKit.kpi("Holofote", UIKit.num(SpotlightSystem.value(sim), 0),
		"%s da atenção · mercado: %s (%d)" % [UIKit.pct(SpotlightSystem.attention_share(sim), 0), SpotlightSystem.stage_name(mat), int(mat)]), "holofote"))

	_atualizar_frentes()
	UIKit.clear(_calendar)
	for ms in sim.upcoming_milestones():
		_calendar.add_child(UIKit.muted(UIKit.date_br(ms.date), 14))
		var texto := UIKit.wrap(ms.text, 14, UIKit.TEXT)
		texto.size_flags_horizontal = SIZE_EXPAND_FILL
		_calendar.add_child(texto)


func _atualizar_frentes() -> void:
	var s := sim.state
	var era := WorldSystem.current_era(sim)
	if era.is_empty():
		_frentes["Era"].mostrar("Nenhuma", "", -1.0)
	else:
		var feitas := "%d de %d metas" % [s.era_goals.size(), era.goals.size()]
		_frentes["Era"].mostrar(era.name, feitas, float(s.era_goals.size()) / maxf(era.goals.size(), 1.0))

	var gente := s.employees.size()
	if gente == 0:
		_frentes["Equipe"].mostrar("Só você", "ritmo %s" % sim.cfg.people.work_paces[s.work_pace].name, -1.0)
	else:
		var moral: float = s.metrics().avg_morale
		_frentes["Equipe"].mostrar("1 pessoa" if gente == 1 else "%d pessoas" % gente,
			"ritmo %s" % sim.cfg.people.work_paces[s.work_pace].name, moral / 100.0, "moral %s" % UIKit.num(moral, 0))

	# As mesmas contas das plaquinhas do campus: os dois lugares nunca discordam.
	for par in [["Pesquisa", "pesquisa"], ["Treino", "treino"]]:
		var c := Etiquetas.conteudo(sim, par[1])
		_frentes[par[0]].mostrar(c.valor, c.detalhe, c.parte)

	var m := s.active_model()
	var market := s.last_market
	if IncidentSystem.is_offline(sim):
		_frentes["API"].mostrar("◆ Fora do ar", "até %s" % UIKit.date_br(s.model_offline_until), -1.0, "", true)
	elif m.is_empty():
		_frentes["API"].mostrar("Nada no ar", "", -1.0)
	elif market.is_empty() or market.player_demand <= 0:
		_frentes["API"].mostrar("Sem pedidos ainda", "", -1.0)
	else:
		var uso := minf(float(market.player_served) / maxf(market.player_capacity, 1.0), 1.0)
		_frentes["API"].mostrar("Atende %s" % UIKit.pct(float(market.player_served) / float(market.player_demand), 0),
			"%s no mês" % UIKit.tokens(market.player_served), uso, "uso %s" % UIKit.pct(uso, 0))


## Como o compute está dividido; o interno só aparece quando existe.
func _divisao() -> String:
	var interno := ComputeSystem.internal_share(sim)
	var resto := 1.0 - interno
	var texto := "%s treino · %s inferência" % [UIKit.pct(resto * sim.state.training_share, 0), UIKit.pct(resto * (1.0 - sim.state.training_share), 0)]
	return texto + (" · %s interno" % UIKit.pct(interno, 0) if interno > 0.0 else "")
