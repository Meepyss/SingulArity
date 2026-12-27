extends GamePanel
## Finanças, em duas sub-abas: Resultado (DRE dos últimos meses) e Apostas.

var _apostas := FinancasApostas.new(self)

const LINES := [
	["revenue", "Receita (API e produtos)", false],
	["chat_revenue", "      Assinaturas do chat", false],
	["enterprise_revenue", "      Contratos enterprise", false],
	["software_revenue", "      Outros produtos", false],
	["grants", "Bolsas e contratos de pesquisa", false],
	["awards", "Prêmios de metas da era", false],
	["contracts", "Contratos com o governo", false],
	["bet_income", "Retorno de apostas", false],
	["salaries", "Salários", true],
	["compute", "Compute (nuvem)", true],
	["office", "Escritório e administrativo", true],
	["service", "Atendimento e vendas", true],
	["severance", "Rescisões", true],
	["data", "Dados de treino", true],
	["suppliers", "Fornecedoras (dados, reuniões e multas)", true],
	["legal", "Processos e acordos", true],
	["events", "Eventos e histórias", true],
	["intel", "Inteligência e parcerias", true],
	["incidents", "Respostas a incidentes", true],
	["talent", "Headhunter", true],
	["products", "Produtos (chat, multas de contrato)", true],
	["bets", "Apostas", true],
	["infra", "Datacenter próprio (energia, manutenção)", true],
	["depreciation", "Depreciação do hardware", true],
	["total_costs", "Custos totais", true],
	["net_income", "Resultado do mês", false],
	["funding", "Aportes de investidores", false],
	["capex", "Investimento (obras e hardware)", true],
	["cash_end", "Caixa no fim do mês", false],
]


## Somam as de cima: em negrito, com traço forte, e aparecem mesmo zeradas.
const TOTAIS := ["total_costs", "net_income", "cash_end"]


func subabas() -> Array:
	return [["resultado", "Resultado"], ["apostas", "Apostas"]]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	_add_subabas()
	if sub == "apostas":
		_apostas.montar()
		return
	var s := sim.state
	var head := Glossary.title(UIKit.card("Demonstrativo de resultado (DRE)"), "dre")
	var months: Array = s.statements.slice(maxi(0, s.statements.size() - 6))
	if months.is_empty():
		head.add_child(UIKit.muted("A primeira DRE sai no fechamento do primeiro mês."))
		content.add_child(head.get_parent())
		return
	var headers := ["Conta"]
	for row in months:
		headers.append(UIKit.month_br(row.month))
	var rows := []
	var totais: Array[int] = []
	for line in LINES:
		var total: bool = line[0] in TOTAIS
		# Conta parada nos seis meses só faz volume; o CSV da partida tem todas.
		if not total and not months.any(func(m): return int(m.get(line[0], 0)) != 0):
			continue
		var parte: bool = str(line[1]).begins_with(" ")
		var nome := UIKit.label(line[1], 13 if parte else 14, UIKit.MUTED if parte else UIKit.TEXT)
		if total:
			nome.add_theme_font_override("font", UIKit.number_font)
			totais.append(rows.size() + 1)
		var r: Array = [nome]
		for m in months:
			var v := int(m.get(line[0], 0))
			var color := UIKit.MUTED if parte or v == 0 else UIKit.TEXT
			if line[0] == "net_income":
				color = UIKit.GOOD if v >= 0 else UIKit.BAD
			elif line[0] == "cash_end" and v < 0:
				color = UIKit.BAD
			var shown := -v if line[2] and v != 0 else v
			# Bilhões por extenso não cabem em seis colunas: o valor exato vai na dica.
			var big := absi(v) >= 1000000000
			var texto := "—" if v == 0 else UIKit.money_short(shown) if big else UIKit.money(shown)
			var l := UIKit.label(texto, 13 if parte else 14, color)
			if total:
				l.add_theme_font_override("font", UIKit.number_font)
			if big:
				l.tooltip_text = UIKit.money(shown)
				l.mouse_filter = Control.MOUSE_FILTER_PASS
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			r.append(l)
		rows.append(r)
	var tabela := UIKit.table(headers, rows)
	tabela.totais = totais
	head.add_child(tabela)
	content.add_child(head.get_parent())

	var cap := UIKit.card("Estrutura de capital")
	var offer := sim.data.get_item("funding_offer", s.funding_offer_id)
	cap.add_child(UIKit.label("Rodada seed: %s" % (offer.get("name", "não captada")), 14))
	cap.add_child(UIKit.label("Participação do fundador: %s" % UIKit.pct(s.founder_equity, 1), 14))
	for r in s.funding_rounds:
		cap.add_child(UIKit.label("%s: %s (%s da empresa)" % [r.round_name, sim.data.get_item("investor", r.investor_id).get("name", ""), UIKit.pct(float(r.dilution))], 14))
	if not s.ipo.is_empty():
		cap.add_child(UIKit.label("IPO em %s" % UIKit.date_br(s.ipo.date), 14))
	content.add_child(cap.get_parent())
