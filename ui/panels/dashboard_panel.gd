extends GamePanel
## Painel principal: KPIs, calendário de marcos e gráficos das séries mensais.

var _kpi_row: HBoxContainer
var _calendar: VBoxContainer
var _status: VBoxContainer
var _cash_chart: LineChart
var _pnl_chart: LineChart
var _share_chart: LineChart
var _cap_chart: LineChart


func _ready() -> void:
	_kpi_row = UIKit.hbox(12)
	content.add_child(_kpi_row)

	var mid := UIKit.hbox(12)
	content.add_child(mid)
	var status_card := UIKit.card("Situação do lab")
	_status = UIKit.vbox()
	status_card.add_child(_status)
	status_card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(status_card.get_parent())
	var calendar_card := UIKit.card("Calendário: próximos marcos")
	_calendar = UIKit.vbox()
	calendar_card.add_child(_calendar)
	calendar_card.get_parent().custom_minimum_size.x = 420
	mid.add_child(calendar_card.get_parent())

	var charts1 := UIKit.hbox(12)
	content.add_child(charts1)
	_cash_chart = _chart(charts1, "Caixa", UIKit.money_short)
	_cash_chart.include_zero = true
	_pnl_chart = _chart(charts1, "Receita, bolsas e custos por mês", UIKit.money_short)
	var charts2 := UIKit.hbox(12)
	content.add_child(charts2)
	_share_chart = _chart(charts2, "Market share", func(v): return UIKit.pct(v, 0))
	_cap_chart = _chart(charts2, "Melhor capacidade no ar, por lab", func(v): return UIKit.num(v, 0))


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

	UIKit.clear(_status)
	var lines := []
	if not s.is_funded():
		lines.append(["Escolha a rodada seed para começar.", UIKit.WARN])
	if IncidentSystem.is_offline(sim):
		lines.append(["API fora do ar até %s, por causa de um incidente." % UIKit.month_br(s.model_offline_until.substr(0, 7)), UIKit.WARN])
	var era := WorldSystem.current_era(sim)
	if not era.is_empty():
		lines.append(["%s · %d de %d metas" % [era.name, s.era_goals.size(), era.goals.size()], UIKit.TEXT])
	lines.append(["%d pessoas · moral média %s · ritmo %s" % [s.employees.size(), UIKit.num(s.metrics().avg_morale, 0),
		sim.cfg.people.work_paces[s.work_pace].name], UIKit.TEXT])
	var target := ResearchSystem.current_target(sim)
	if target != "":
		lines.append(["Pesquisando %s (%s pontos/dia)" % [sim.data.get_item("tech", target).name, UIKit.num(ResearchSystem.points_per_day(sim))], UIKit.TEXT])
	if not s.training.is_empty():
		lines.append(["Treinando %s: %s" % [s.training.name, UIKit.pct(ModelSystem.progress(s.training), 0)], UIKit.TEXT])
	var market := s.last_market
	if not m.is_empty() and not market.is_empty() and market.player_demand > 0:
		var util := float(market.player_served) / maxf(market.player_capacity, 1.0)
		lines.append(["API: %s atendidos de %s pedidos no mês (uso da capacidade %s)" % [UIKit.tokens(market.player_served), UIKit.tokens(market.player_demand), UIKit.pct(minf(util, 1.0), 0)], UIKit.TEXT])
	lines.append(["Fundador detém %s da empresa" % UIKit.pct(s.founder_equity, 0), UIKit.MUTED])
	if s.compute_credit > 0:
		lines.append(["Créditos de nuvem: %s" % UIKit.money(s.compute_credit), UIKit.MUTED])
	for l in lines:
		_status.add_child(UIKit.wrap(l[0], 14, l[1]))

	UIKit.clear(_calendar)
	_calendar.add_child(UIKit.label("Hoje: %s" % UIKit.date_br(sim.clock.date.to_iso()), 15))
	for ms in sim.upcoming_milestones():
		var row := UIKit.hbox()
		var d := UIKit.muted(UIKit.date_br(ms.date), 14)
		d.custom_minimum_size.x = 96
		row.add_child(d)
		row.add_child(UIKit.label(ms.text, 14))
		_calendar.add_child(row)


## Como o compute está dividido; o interno só aparece quando existe.
func _divisao() -> String:
	var interno := ComputeSystem.internal_share(sim)
	var resto := 1.0 - interno
	var texto := "%s treino · %s inferência" % [UIKit.pct(resto * sim.state.training_share, 0), UIKit.pct(resto * (1.0 - sim.state.training_share), 0)]
	return texto + (" · %s interno" % UIKit.pct(interno, 0) if interno > 0.0 else "")
