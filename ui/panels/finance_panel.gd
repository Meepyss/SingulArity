extends GamePanel
## Finanças: DRE dos últimos meses, no formato de demonstrativo de resultado.

const LINES := [
	["revenue", "Receita (API e produtos)", false],
	["chat_revenue", "   dela, assinaturas do chat", false],
	["enterprise_revenue", "   dela, contratos enterprise", false],
	["software_revenue", "   dela, outros produtos", false],
	["grants", "Bolsas e contratos de pesquisa", false],
	["awards", "Prêmios de metas da era", false],
	["contracts", "Contratos com o governo", false],
	["salaries", "(-) Salários", true],
	["compute", "(-) Compute (nuvem)", true],
	["office", "(-) Escritório e administrativo", true],
	["severance", "(-) Rescisões", true],
	["data", "(-) Dados de treino", true],
	["legal", "(-) Processos e acordos", true],
	["events", "(-) Eventos (conferências, feiras)", true],
	["intel", "(-) Inteligência e parcerias", true],
	["incidents", "(-) Respostas a incidentes", true],
	["talent", "(-) Headhunter", true],
	["products", "(-) Produtos (chat, multas de contrato)", true],
	["infra", "(-) Datacenter próprio (energia, manutenção)", true],
	["depreciation", "(-) Depreciação do hardware", true],
	["total_costs", "= Custos totais", true],
	["net_income", "= Resultado do mês", false],
	["funding", "Aportes de investidores", false],
	["capex", "Investimento (obras e hardware)", true],
	["cash_end", "Caixa no fim do mês", false],
]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state
	var head := UIKit.card("Demonstrativo de resultado (DRE)")
	head.add_child(UIKit.wrap("Regime de competência simplificado: salários e compute são cobrados por dia de uso; o escritório é fixo. Aportes não são receita: aparecem abaixo do resultado, porque mexem no caixa e não no lucro. Créditos de nuvem reduzem a linha de compute."))
	var months: Array = s.statements.slice(maxi(0, s.statements.size() - 6))
	if months.is_empty():
		head.add_child(UIKit.muted("A primeira DRE sai no fechamento do primeiro mês."))
		content.add_child(head.get_parent())
		return
	var headers := ["Conta"]
	for row in months:
		headers.append(UIKit.month_br(row.month))
	var rows := []
	for line in LINES:
		var r: Array = [UIKit.label(line[1], 0, UIKit.ACCENT if str(line[1]).begins_with("=") else UIKit.TEXT)]
		for m in months:
			var v := int(m.get(line[0], 0))
			var color := UIKit.TEXT
			if line[0] == "net_income" or line[0] == "cash_end":
				color = UIKit.GOOD if v >= 0 else UIKit.BAD
			var shown := -v if line[2] and v != 0 else v
			# Bilhões por extenso não cabem em seis colunas: o valor exato vai na dica.
			var big := absi(v) >= 1000000000
			var l := UIKit.label(UIKit.money_short(shown) if big else UIKit.money(shown), 0, color)
			if big:
				l.tooltip_text = UIKit.money(shown)
				l.mouse_filter = Control.MOUSE_FILTER_PASS
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			r.append(l)
		rows.append(r)
	head.add_child(UIKit.table(headers, rows))
	content.add_child(head.get_parent())

	var cap := UIKit.card("Estrutura de capital")
	var offer := sim.data.get_item("funding_offer", s.funding_offer_id)
	cap.add_child(UIKit.label("Rodada seed: %s" % (offer.get("name", "não captada")), 15))
	cap.add_child(UIKit.label("Participação do fundador: %s" % UIKit.pct(s.founder_equity, 1), 15))
	for r in s.funding_rounds:
		cap.add_child(UIKit.label("%s: %s (%s da empresa)" % [r.round_name, sim.data.get_item("investor", r.investor_id).get("name", ""), UIKit.pct(float(r.dilution))], 15))
	if not s.ipo.is_empty():
		cap.add_child(UIKit.label("IPO em %s" % UIKit.date_br(s.ipo.date), 15))
	cap.add_child(UIKit.muted("Rodadas, board e IPO ficam na aba Investidores.", 13))
	content.add_child(cap.get_parent())
