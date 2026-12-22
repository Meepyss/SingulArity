extends GamePanel
## Investidores (Fase 2): valuation, rodadas, board com metas e pressão, IPO.


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state
	var c: Dictionary = sim.cfg.strategy.investors

	var kpis := UIKit.hbox(12)
	var control := InvestorSystem.has_control(sim)
	kpis.add_child(Glossary.kpi(UIKit.kpi("Valor de mercado" if InvestorSystem.is_public(sim) else "Valuation estimado",
		UIKit.money_short(s.valuation if InvestorSystem.is_public(sim) else InvestorSystem.valuation(sim)),
		"capital aberto" if InvestorSystem.is_public(sim) else "receita anualizada x%s + capacidade" % UIKit.num(float(c.revenue_multiple), 0)), "valuation"))
	kpis.add_child(Glossary.kpi(UIKit.kpi("Participação do fundador", UIKit.pct(s.founder_equity),
		"com maioria: o board não pode te afastar" if control else "sem maioria: o board pode te afastar",
		UIKit.GOOD if control else UIKit.WARN), "controle"))
	var p := s.board_pressure
	kpis.add_child(Glossary.kpi(UIKit.kpi("Pressão do board", "%d / %d" % [int(p), int(c.pressure_max)],
		"crise: ações vetáveis travadas" if InvestorSystem.is_locked_down(sim) else ("impaciente" if p >= float(c.pressure_warning) else "tranquilo"),
		UIKit.BAD if InvestorSystem.is_locked_down(sim) else (UIKit.WARN if p >= float(c.pressure_warning) else UIKit.GOOD)), "pressao_board"))
	content.add_child(kpis)

	content.add_child(_round_card())
	content.add_child(_board_card())
	content.add_child(_ipo_card())


func _round_card() -> Control:
	var s := sim.state
	var box := Glossary.title(UIKit.card("Rodadas de investimento"), "rodada")
	box.add_child(UIKit.wrap("Dinheiro agora em troca de parte da empresa, metas e, às vezes, vetos. Recusar é sempre uma opção: crescer só com receita mantém o controle.", 13))
	if not s.round_offers.is_empty():
		var rows := []
		for i in s.round_offers.size():
			var o: Dictionary = s.round_offers[i]
			var inv := sim.data.get_item("investor", o.investor_id)
			var terms := []
			if bool(inv.board_seat):
				terms.append("assento no board")
			for g in inv.goals:
				terms.append("meta: " + sim.data.get_item("board_goal", g).get("name", g))
			for v in inv.vetoes:
				terms.append("veta " + InvestorSystem.ACTION_NAMES.get(v, v))
			var name := UIKit.label(inv.name, 14)
			name.tooltip_text = inv.get("description", "")
			name.mouse_filter = Control.MOUSE_FILTER_STOP
			var idx := i
			rows.append([name, UIKit.money_short(o.amount), UIKit.pct(o.dilution), UIKit.money_short(o.pre_money),
				UIKit.wrap("; ".join(terms) if not terms.is_empty() else "sem exigências", 13, UIKit.TEXT),
				UIKit.button("Aceitar", func(): UIKit.act(sim.accept_round_offer(idx)))])
		box.add_child(UIKit.label("%s: propostas válidas até %s" % [s.round_offers[0].round_name, UIKit.date_br(s.round_offers[0].expires)], 15))
		box.add_child(UIKit.table(["Investidor", "Aporte", Glossary.label("Diluição", "diluicao", 13), Glossary.label("Valuation pré", "valuation", 13), "Condições", ""], rows, 4))
		box.add_child(UIKit.button("Recusar todas", func(): UIKit.act(sim.decline_round_offers())))
	else:
		var st := InvestorSystem.round_status(sim)
		if not st.round.is_empty():
			box.add_child(UIKit.label("Próxima: %s (diluição alvo de %s)" % [st.round.name, UIKit.pct(float(st.round.dilution), 0)], 15))
		for e in st.errors:
			box.add_child(UIKit.muted("• " + e))
		var b := UIKit.button("Abrir rodada", func(): UIKit.act(sim.open_funding_round()))
		b.disabled = not st.errors.is_empty()
		box.add_child(b)
	if not s.funding_rounds.is_empty():
		var rows := []
		for r in s.funding_rounds:
			rows.append([r.round_name, sim.data.get_item("investor", r.investor_id).get("name", r.investor_id), UIKit.money_short(r.amount), UIKit.pct(r.dilution), UIKit.date_br(r.date)])
		box.add_child(UIKit.label("Histórico", 15, UIKit.ACCENT))
		box.add_child(UIKit.table(["Rodada", "Investidor", "Aporte", "Diluição", "Data"], rows))
	return box.get_parent()


func _board_card() -> Control:
	var s := sim.state
	var box := Glossary.title(UIKit.card("Board"), "board")
	if s.board.is_empty():
		box.add_child(UIKit.muted("Nenhum investidor com assento no board. Por enquanto, só você decide."))
		return box.get_parent()
	box.add_child(UIKit.wrap("Membros: %s" % ", ".join(s.board.map(func(id): return sim.data.get_item("investor", id).get("name", id))), 14, UIKit.TEXT))
	var vetoes := []
	for action in InvestorSystem.ACTION_NAMES:
		var names := InvestorSystem.vetoed_by(sim, action)
		if not names.is_empty():
			vetoes.append("%s (%s)" % [InvestorSystem.ACTION_NAMES[action], ", ".join(names)])
	var veto_row := UIKit.hbox(2)
	var veto_text := UIKit.wrap("Vetos: %s" % ("; ".join(vetoes) if not vetoes.is_empty() else "nenhum"), 13)
	veto_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	veto_row.add_child(Glossary.attach(veto_text, "veto"))
	veto_row.add_child(Glossary.help_button("veto"))
	box.add_child(veto_row)
	if s.board_goals.is_empty():
		box.add_child(UIKit.muted("Sem metas ativas."))
	else:
		var rows := []
		for g in s.board_goals:
			var cur := InvestorSystem.metric(sim, g.metric)
			var fmt := func(v: float) -> String:
				match str(g.metric):
					"annual_revenue":
						return UIKit.money_short(v)
					"market_share":
						return UIKit.pct(v)
				return UIKit.num(v, 0)
			var bar := UIKit.progress(clampf(cur, 0.0, float(g.target)), maxf(float(g.target), 0.0001))
			rows.append([g.name, sim.data.get_item("investor", g.investor_id).get("name", ""), "%s / %s" % [fmt.call(cur), fmt.call(float(g.target))], bar, UIKit.date_br(g.deadline)])
		box.add_child(UIKit.table([Glossary.label("Meta", "metas_board", 13), "Quem cobra", "Atual / alvo", "", "Prazo"], rows))
	box.add_child(UIKit.wrap("Meta cumprida alivia a pressão; prazo perdido aumenta. Ignorar um veto também. Em %d o board entra em crise; em %d, sem maioria, você é afastado." % [int(sim.cfg.strategy.investors.pressure_lockdown), int(sim.cfg.strategy.investors.pressure_max)], 12))
	return box.get_parent()


func _ipo_card() -> Control:
	var box := Glossary.title(UIKit.card("IPO"), "ipo")
	if InvestorSystem.is_public(sim):
		box.add_child(UIKit.label("Capital aberto desde %s. Levantou %s." % [UIKit.date_br(sim.state.ipo.date), UIKit.money_short(sim.state.ipo.amount)], 15))
		box.add_child(UIKit.muted("Todo trimestre o mercado espera receita +%s sobre o trimestre anterior." % UIKit.pct(float(sim.cfg.strategy.investors.ipo.quarterly_growth_expected) * MarketSystem.growth_pace(sim, sim.clock.date), 1)))
		return box.get_parent()
	box.add_child(UIKit.wrap("Opcional. Vende %s da empresa na bolsa e levanta caixa grande, mas o mercado passa a cobrar crescimento todo trimestre." % UIKit.pct(float(sim.cfg.strategy.investors.ipo.float), 0), 13))
	var errors := InvestorSystem.ipo_errors(sim)
	for e in errors:
		box.add_child(UIKit.muted("• " + e))
	var b := UIKit.button("Abrir capital", func(): UIKit.confirm("Abrir o capital?",
		"Não tem volta. Você vende %s da empresa e o mercado passa a cobrar crescimento todo trimestre." % UIKit.pct(float(sim.cfg.strategy.investors.ipo.float), 0),
		"Abrir capital", func(): UIKit.act(sim.go_public())))
	b.disabled = not errors.is_empty()
	box.add_child(b)
	return box.get_parent()
