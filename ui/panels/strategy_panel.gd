extends GamePanel
## Estratégia, em quatro sub-abas: Reputação (eixos, causas e limiares),
## Identidade (filosofia e ramos exclusivos), Papers e pesos, e Dados de treino.

const MOD_NAMES := {
	"research_speed": "velocidade de pesquisa",
	"talent": "chance de talento estrela",
	"safety": "segurança dos modelos",
	"revenue": "receita da API",
	"board_pressure": "pressão do board",
	"paper_reputation": "reputação por paper",
	"ecosystem_growth": "crescimento do ecossistema",
	"lawsuit_risk": "risco de processo",
}
const BUY_AMOUNTS := [10, 50, 200]

## Papers à vista sem abrir a lista: os que mais rendem.
const PAPERS_CURTO := 8

var _papers_inteiro := false


func subabas() -> Array:
	return [["reputacao", "Reputação"], ["identidade", "Identidade"], ["abertura", "Papers e pesos"], ["dados", "Dados"]]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	_add_subabas()
	match sub:
		"reputacao":
			content.add_child(_reputation_kpis())
			content.add_child(_causes_card())
			content.add_child(_thresholds_card())
		"identidade":
			content.add_child(_identity_card())
			content.add_child(_branches_card())
		"abertura":
			content.add_child(_openness_kpis())
			content.add_child(_openness_card())
		"dados":
			content.add_child(_data_kpis())
			content.add_child(_data_card())


## Botão que respeita vetos: se alguém veta, o botão vira "contra o veto".
## Com `warning`, pede confirmação antes (ações sem volta).
func vetoable_button(text: String, action: String, call: Callable, warning: String = "") -> Control:
	var names := InvestorSystem.vetoed_by(sim, action)
	var run := func(override: bool):
		if warning == "":
			UIKit.act(call.call(override))
		else:
			UIKit.confirm("%s?" % text, warning, text, func(): UIKit.act(call.call(override)))
	if names.is_empty():
		return UIKit.button(text, run.bind(false))
	var cost := int(roundf(float(sim.cfg.strategy.investors.disobey_pressure) * IdentitySystem.modifier(sim, "board_pressure")))
	var b := UIKit.button("%s (contra o veto)" % text, run.bind(true),
		"%s veta esta ação. Fazer mesmo assim aumenta a pressão do board em %d." % [" e ".join(names), cost])
	b.add_theme_color_override("font_color", UIKit.WARN)
	return b


func _identity_card() -> Control:
	var box := Glossary.title(UIKit.card("Identidade do lab"), "filosofia")
	var cur := IdentitySystem.current(sim)
	if cur.is_empty():
		box.add_child(UIKit.wrap("O lab ainda não tem filosofia: nenhum bônus e nenhuma restrição. Escolher agora é de graça; trocar depois custa reputação nos três eixos e moral da equipe.", 14, UIKit.TEXT))
	else:
		box.add_child(UIKit.label("Filosofia atual: %s (desde %s)" % [cur.name, UIKit.date_br(sim.state.philosophy_since)], 16))
		var left := IdentitySystem.cooldown_left(sim)
		box.add_child(UIKit.muted("Pode trocar de novo agora." if left == 0 else "Próxima troca possível em %d meses." % left))
	var grid := UIKit.hbox(12)
	for p in sim.data.get_all("philosophy"):
		var c := UIKit.card(p.name)
		c.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.get_parent().custom_minimum_size.x = 300
		c.add_child(UIKit.wrap(p.description, 13))
		c.add_child(UIKit.wrap(_philosophy_effects(p), 13, UIKit.TEXT))
		if p.id == sim.state.philosophy:
			c.add_child(UIKit.label("Filosofia atual", 14, UIKit.GOOD))
		elif cur.is_empty():
			c.add_child(UIKit.no_pe(UIKit.button("Adotar", func(): UIKit.act(sim.choose_philosophy(p.id)))))
		elif IdentitySystem.cooldown_left(sim) == 0:
			c.add_child(UIKit.no_pe(vetoable_button("Trocar para esta", "change_philosophy", func(o): return sim.choose_philosophy(p.id, o))))
		grid.add_child(c.get_parent())
	box.add_child(grid)
	return box.get_parent()


func _philosophy_effects(p: Dictionary) -> String:
	var parts := []
	for k in p.modifiers:
		var v := float(p.modifiers[k])
		if k == "safety":
			parts.append("%s %s%s" % [MOD_NAMES[k], "+" if v >= 0 else "", UIKit.num(v, 0)])
		else:
			parts.append("%s %s%d%%" % [MOD_NAMES.get(k, k), "+" if v >= 1.0 else "", int(roundf((v - 1.0) * 100))])
	for axis in p.get("reputation_gain", {}):
		parts.append("ganhos de reputação (%s) x%s" % [ReputationSystem.NAMES[axis].to_lower(), UIKit.num(float(p.reputation_gain[axis]))])
	var r: Dictionary = p.get("restrictions", {})
	if r.has("min_launch_safety"):
		parts.append("só lança modelos com segurança %d+" % int(r.min_launch_safety))
	if r.has("closed_launch_reputation"):
		parts.append("lançar modelo fechado custa reputação")
	for b in p.get("branch_cost_mult", {}):
		var v := float(p.branch_cost_mult[b])
		parts.append("ramo %s %s%d%% de custo" % [sim.data.get_item("research_branch", b).get("name", b), "+" if v >= 1.0 else "", int(roundf((v - 1.0) * 100))])
	return "• " + "\n• ".join(parts)


func _reputation_kpis() -> Control:
	var utilidade := ReputationSystem.market_utility(sim)
	var effects := {
		"public": "mercado: %s%s de utilidade" % ["+" if utilidade >= 0 else "", UIKit.num(utilidade, 2)],
		"scientific": "talento estrela: x%s" % UIKit.num(ReputationSystem.talent_mult(sim), 2),
		"government": "risco jurídico: x%s · IPO exige %d" % [UIKit.num(ReputationSystem.legal_risk_mult(sim), 2), int(sim.cfg.strategy.investors.ipo.min_government)],
	}
	var row := UIKit.hbox(12)
	for axis in ReputationSystem.AXES:
		var v := ReputationSystem.value(sim, axis)
		row.add_child(Glossary.kpi(UIKit.kpi(ReputationSystem.NAMES[axis], "%s / 100" % UIKit.num(v, 0), effects[axis],
			UIKit.GOOD if v >= 60 else (UIKit.BAD if v < 35 else UIKit.TEXT)), "reputacao"))
	return row


## O que mexeu em cada eixo há pouco, e o teto quando há cicatriz.
func _causes_card() -> Control:
	var box := Glossary.title(UIKit.card("O que mexeu na reputação"), "memoria_reputacao")
	for axis in ReputationSystem.AXES:
		box.add_child(UIKit.label(ReputationSystem.NAMES[axis], 14))
		var parts := []
		for c in ReputationSystem.recent_causes(sim, axis, 3):
			parts.append("%s%s %s" % ["+" if float(c.delta) > 0 else "", UIKit.num(float(c.delta), 1), c.source])
		box.add_child(UIKit.wrap(" · ".join(parts) if not parts.is_empty() else "Nada recente.", 13))
		var top := ReputationSystem.ceiling(sim, axis)
		if top < 100.0:
			box.add_child(UIKit.label("Teto atual: %s, por cicatrizes de perdas grandes" % UIKit.num(top, 0), 13, UIKit.WARN))
	_explicar(box, "reputacao", "Todo mês cada eixo anda um pouco em direção a 50. Ganhar fica mais difícil perto do topo, e perdas grandes deixam cicatriz, que baixa o teto e cura devagar.")
	return box.get_parent()


func _thresholds_card() -> Control:
	var box := Glossary.title(UIKit.card("Limiares"), "limiar_reputacao")
	var rows := []
	for t in sim.data.get_all("reputation_threshold"):
		var on := ThresholdSystem.is_active(sim, t.id)
		var efeito := UIKit.wrap(t.description, 13)
		efeito.custom_minimum_size.x = 520
		rows.append([UIKit.label("✓ ativo" if on else "○ falta", 14, UIKit.GOOD if on else UIKit.MUTED), t.name,
			"%s ≥ %d" % [ReputationSystem.NAMES[t.axis], int(t.min)], efeito])
	box.add_child(UIKit.table(["Situação", "Limiar", "Exige", "Efeito"], rows, 3))
	return box.get_parent()


func _branches_card() -> Control:
	var box := Glossary.title(UIKit.card("Ramos exclusivos da pesquisa"), "ramo_exclusivo")
	var labels := {"open": ["em aberto", UIKit.MUTED], "chosen": ["escolhido", UIKit.GOOD], "delayed": ["atrasado", UIKit.WARN], "locked": ["fechado", UIKit.BAD]}
	var rows := []
	for b in sim.data.get_all("research_branch"):
		var st := IdentitySystem.branch_state(sim, b.id)
		var techs := ", ".join(Array(b.techs).map(func(t): return sim.data.get_item("tech", t).get("name", t)))
		var rival := ", ".join(Array(b.excludes).map(func(x): return sim.data.get_item("research_branch", x).get("name", x)))
		var l := UIKit.label(b.name, 14)
		l.tooltip_text = "%s\n\nTécnicas: %s\nExclui: %s (%s)" % [b.get("description", ""), techs, rival, "fecha" if b.exclusion == "lock" else "custo x%s" % UIKit.num(float(b.delay_cost_mult))]
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		rows.append([l, UIKit.label(labels[st][0], 14, labels[st][1]), UIKit.muted(rival, 13)])
	box.add_child(UIKit.table(["Ramo", "Estado", "Rival"], rows))
	_explicar(box, "ramos", "O primeiro ponto de pesquisa numa técnica de um ramo escolhe o ramo. O rival fica mais caro ou fechado de vez.")
	return box.get_parent()


func _openness_kpis() -> Control:
	var s := sim.state
	var row := UIKit.hbox(12)
	row.add_child(Glossary.kpi(UIKit.kpi("Ecossistema aberto", "%s / 100" % UIKit.num(s.ecosystem, 0),
		"mercado +%s · talento +%s" % [UIKit.num(OpennessSystem.market_utility(sim), 2), UIKit.pct(OpennessSystem.talent_bonus(sim), 0)]), "ecossistema"))
	var publicados := s.researched.filter(func(id): return OpennessSystem.is_published(sim, id)).size()
	row.add_child(Glossary.kpi(UIKit.kpi("Papers publicados", str(publicados), "de %d técnicas pesquisadas" % s.researched.size()), "paper"))
	var no_ar := s.models.filter(func(m): return m.launched)
	row.add_child(Glossary.kpi(UIKit.kpi("Pesos abertos", str(no_ar.filter(func(m): return OpennessSystem.is_open(m)).size()),
		"de %d modelos lançados" % no_ar.size()), "pesos_abertos"))
	return row


func _openness_card() -> Control:
	var s := sim.state
	var c: Dictionary = sim.cfg.strategy.openness
	var box := Glossary.title(UIKit.card("Aberto ou fechado"), "pesos_abertos")
	box.add_child(UIKit.label("Publicar um paper e liberar pesos não têm volta.", 14))
	var cols := HFlowContainer.new()  # as colunas empilham quando não cabem
	cols.add_theme_constant_override("h_separation", 16)
	var papers := UIKit.vbox(6)
	papers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	papers.add_child(Glossary.label("Papers", "paper", 15, UIKit.ACCENT))
	var rows := []
	var ids := s.researched.duplicate()
	ids.sort_custom(func(a, b): return OpennessSystem.paper_reputation(sim, a) > OpennessSystem.paper_reputation(sim, b))
	var publicados := ids.filter(func(id): return OpennessSystem.is_published(sim, id))
	var por_publicar := ids.filter(func(id): return not id in publicados)
	for id in por_publicar if _papers_inteiro else por_publicar.slice(0, PAPERS_CURTO):
		rows.append([sim.data.get_item("tech", id).name, UIKit.muted("+%s científica" % UIKit.num(OpennessSystem.paper_reputation(sim, id), 1)),
			vetoable_button("Publicar", "publish_paper", func(o): return sim.publish_paper(id, o))])
	if _papers_inteiro:
		for id in publicados:
			rows.append([sim.data.get_item("tech", id).name, UIKit.muted("publicado"), Control.new()])
	if rows.is_empty():
		papers.add_child(UIKit.muted("Nada pesquisado ainda." if ids.is_empty() else "Tudo o que o lab pesquisou já foi publicado."))
	else:
		papers.add_child(UIKit.table(["Técnica", "Ganho", ""], rows))
	if not publicados.is_empty() or por_publicar.size() > PAPERS_CURTO:
		var b := UIKit.button("Mostrar menos" if _papers_inteiro else "Ver todas as %d técnicas" % ids.size(), func():
			_papers_inteiro = not _papers_inteiro
			rebuild())
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		papers.add_child(b)
	cols.add_child(papers)
	var weights := UIKit.vbox(6)
	weights.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weights.add_child(Glossary.label("Pesos dos modelos", "pesos_abertos", 15, UIKit.ACCENT))
	rows = []
	for m in s.models:
		if not m.launched:
			continue
		var action: Control = UIKit.muted("pesos abertos") if OpennessSystem.is_open(m) else \
			vetoable_button("Liberar pesos", "release_weights", func(o): return sim.release_weights(m.id, o),
				"Não tem volta: qualquer um baixa %s, e a receita da API dele cai para %d%%." % [m.name, int(100 * float(c.weights_revenue_mult))])
		var warn := "" if float(m.safety) >= float(c.weights_safe_threshold) else " (governo reage mal)"
		rows.append([m.name, UIKit.muted("cap. %s · seg. %s%s" % [UIKit.num(m.capability, 0), UIKit.num(m.safety, 0), warn]), action])
	if rows.is_empty():
		weights.add_child(UIKit.muted("Nenhum modelo lançado."))
	else:
		weights.add_child(UIKit.table(["Modelo", "", ""], rows))
	cols.add_child(weights)
	box.add_child(cols)
	_explicar(box, "abertura", "Publicar dá reputação científica e atrai talento, mas os rivais passam a usar a técnica em %d meses. Liberar pesos cria ecossistema e reputação, mas a receita da API daquele modelo cai para %d%%." % [int(c.paper_rival_lag_months), int(100 * float(c.weights_revenue_mult))])
	return box.get_parent()


## O maior modelo que dá para treinar hoje: é ele que diz se o estoque basta.
func _data_kpis() -> Control:
	var biggest := {}
	for z in sim.data.get_all("model_size"):
		if int(z.unlock_year) <= sim.clock.date.year and (biggest.is_empty() or z.params_b > biggest.params_b):
			biggest = z
	var c: Dictionary = sim.cfg.strategy.data
	var total := DataSystem.total_btokens(sim)
	var need := DataSystem.needed_btokens(sim, float(biggest.params_b))
	var row := UIKit.hbox(12)
	row.add_child(Glossary.kpi(UIKit.kpi("Estoque de dados", "%s bi" % UIKit.num(total, 0),
		"o maior modelo de hoje (%s) pede %s bi" % [biggest.name, UIKit.num(need, 0)], UIKit.WARN if total < need else UIKit.TEXT), "dados_treino"))
	row.add_child(UIKit.kpi("Qualidade média", UIKit.pct(DataSystem.avg_quality(sim), 0), "do que está no estoque"))
	var seg := DataSystem.safety_delta(sim)
	row.add_child(UIKit.kpi("Efeito na segurança", "%s%s" % ["+" if seg >= 0 else "", UIKit.num(seg)], "em cada modelo treinado"))
	row.add_child(UIKit.kpi("Efeito na capacidade", "x%s" % UIKit.num(DataSystem.capability_factor(sim, float(biggest.params_b)), 2),
		"no %s; vai de x%s a x%s" % [biggest.name, UIKit.num(float(c.factor_min), 2), UIKit.num(float(c.factor_min) + float(c.factor_range), 2)]))
	return row


func _data_card() -> Control:
	var box := Glossary.title(UIKit.card("Comprar dados"), "dados_treino")
	var rows := []
	for src in sim.data.get_all("data_source"):
		var held := float(sim.state.data_stock.get(src.id, {}).get("btokens", 0.0))
		if src.kind == "public":
			held = DataSystem.public_btokens(sim)
		var risk := DataSystem.lawsuit_chance(sim, src, sim.clock.date)
		var buys := UIKit.hbox(4)
		if src.kind != "public":
			for amt in BUY_AMOUNTS:
				var q := DataSystem.quote(sim, src.id, float(amt))
				var b := UIKit.button("%d bi" % amt, func(): UIKit.act(sim.buy_data(src.id, float(amt))),
					q.errors[0] if not q.errors.is_empty() else "Custa %s" % UIKit.money(q.cost))
				b.disabled = not q.errors.is_empty()
				buys.add_child(b)
		var name := UIKit.label(src.name, 14)
		name.tooltip_text = src.get("description", "")
		name.mouse_filter = Control.MOUSE_FILTER_STOP
		rows.append([name,
			"grátis" if src.kind == "public" else UIKit.money(src.cost_per_btoken) + "/bi",
			UIKit.pct(DataSystem.source_quality(sim, src), 0),
			"-" if src.kind == "public" else UIKit.num(DataSystem.available_this_month(sim, src), 0),
			UIKit.num(held, 0),
			UIKit.label(UIKit.pct(risk, 1) if risk > 0 else "-", 14, UIKit.BAD if risk > 0.03 else UIKit.TEXT),
			buys])
	box.add_child(UIKit.table([Glossary.label("Fonte", "fontes_dados", 13), "Custo", "Qualidade", "Cota do mês (bi)", "Estoque (bi)", Glossary.label("Risco de processo/mês", "processos", 13), "Comprar"], rows))
	if not sim.state.lawsuits.is_empty():
		var last: Dictionary = sim.state.lawsuits.back()
		box.add_child(UIKit.muted("%d processos até agora. Último: %s, %s." % [sim.state.lawsuits.size(), UIKit.month_br(last.date), UIKit.money(last.cost)]))
	return box.get_parent()
