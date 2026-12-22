extends GamePanel
## Estratégia (Fase 2): identidade do lab, reputação, ramos exclusivos,
## aberto ou fechado e dados de treino.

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


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	content.add_child(_identity_card())
	var row := UIKit.hbox(12)
	row.add_child(_reputation_card())
	row.add_child(_branches_card())
	content.add_child(row)
	content.add_child(_openness_card())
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


func _reputation_card() -> Control:
	var box := Glossary.title(UIKit.card("Reputação"), "reputacao")
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var effects := {
		"public": "Mercado: %s%s de utilidade" % ["+" if ReputationSystem.market_utility(sim) >= 0 else "", UIKit.num(ReputationSystem.market_utility(sim), 2)],
		"scientific": "Talento estrela: x%s" % UIKit.num(ReputationSystem.talent_mult(sim), 2),
		"government": "Risco jurídico: x%s · IPO exige %d" % [UIKit.num(ReputationSystem.legal_risk_mult(sim), 2), int(sim.cfg.strategy.investors.ipo.min_government)],
	}
	for axis in ReputationSystem.AXES:
		var v := ReputationSystem.value(sim, axis)
		var h := UIKit.hbox(10)
		var name := UIKit.label(ReputationSystem.NAMES[axis], 14)
		name.custom_minimum_size.x = 190
		h.add_child(name)
		var bar := UIKit.progress(v, 100.0)
		bar.custom_minimum_size.x = 160
		h.add_child(bar)
		h.add_child(UIKit.label(UIKit.num(v, 0), 14, UIKit.GOOD if v >= 60 else (UIKit.BAD if v < 35 else UIKit.TEXT)))
		box.add_child(h)
		box.add_child(UIKit.muted(effects[axis], 12))
		var top := ReputationSystem.ceiling(sim, axis)
		if top < 100.0:
			box.add_child(UIKit.muted("Teto atual: %s (cicatrizes de perdas grandes, curam devagar)" % UIKit.num(top, 0), 12))
		var causes := ReputationSystem.recent_causes(sim, axis, 3)
		if not causes.is_empty():
			var parts := []
			for c in causes:
				parts.append("%s%s %s" % ["+" if float(c.delta) > 0 else "", UIKit.num(float(c.delta), 1), c.source])
			box.add_child(UIKit.wrap("Recentes: " + " · ".join(parts), 12))
	box.add_child(UIKit.wrap("Todo mês cada eixo anda um pouco em direção a 50. Ganhar fica mais difícil perto do topo, e perdas grandes deixam cicatriz.", 12))
	var head := UIKit.hbox(4)
	head.add_child(UIKit.label("Limiares", 14, UIKit.ACCENT))
	head.add_child(Glossary.help_button("limiar_reputacao"))
	box.add_child(head)
	for t in sim.data.get_all("reputation_threshold"):
		var on := ThresholdSystem.is_active(sim, t.id)
		box.add_child(UIKit.wrap("%s %s · %s ≥ %d · %s" % ["✓" if on else "○", t.name, ReputationSystem.NAMES[t.axis].to_lower(), int(t.min), t.description], 12))
	return box.get_parent()


func _branches_card() -> Control:
	var box := Glossary.title(UIKit.card("Ramos exclusivos da pesquisa"), "ramo_exclusivo")
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(UIKit.wrap("O primeiro ponto de pesquisa numa técnica de um ramo escolhe o ramo. O rival fica mais caro ou fechado de vez.", 12))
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
	return box.get_parent()


func _openness_card() -> Control:
	var s := sim.state
	var c: Dictionary = sim.cfg.strategy.openness
	var box := Glossary.title(UIKit.card("Aberto ou fechado"), "pesos_abertos")
	box.add_child(UIKit.wrap("Publicar dá reputação científica e atrai talento, mas os rivais passam a usar a técnica em %d meses. Liberar pesos cria ecossistema e reputação, mas a receita da API daquele modelo cai para %d%%. As duas coisas não têm volta." % [int(c.paper_rival_lag_months), int(100 * float(c.weights_revenue_mult))], 13))
	box.add_child(Glossary.label("Ecossistema aberto: %s de 100 · bônus de mercado +%s · talento +%s" % [UIKit.num(s.ecosystem, 0), UIKit.num(OpennessSystem.market_utility(sim), 2), UIKit.pct(OpennessSystem.talent_bonus(sim), 0)], "ecossistema", 14, UIKit.TEXT))
	var cols := HFlowContainer.new()  # as colunas empilham quando não cabem
	cols.add_theme_constant_override("h_separation", 16)
	var papers := UIKit.vbox(6)
	papers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	papers.add_child(Glossary.label("Papers", "paper", 15, UIKit.ACCENT))
	var rows := []
	for id in s.researched:
		var t := sim.data.get_item("tech", id)
		if OpennessSystem.is_published(sim, id):
			rows.append([t.name, UIKit.muted("publicado"), Control.new()])
		else:
			rows.append([t.name, UIKit.muted("+%s científica" % UIKit.num(OpennessSystem.paper_reputation(sim, id), 1)),
				vetoable_button("Publicar", "publish_paper", func(o): return sim.publish_paper(id, o))])
	if rows.is_empty():
		papers.add_child(UIKit.muted("Nada pesquisado ainda."))
	else:
		papers.add_child(UIKit.table(["Técnica", "Ganho", ""], rows))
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
		rows.append([m.name, UIKit.muted("cap. %s · seg. %s%s" % [UIKit.num(m.capability, 0), Equipes.texto_seguranca(sim, m, 0), warn]), action])
	if rows.is_empty():
		weights.add_child(UIKit.muted("Nenhum modelo lançado."))
	else:
		weights.add_child(UIKit.table(["Modelo", "", ""], rows))
	cols.add_child(weights)
	box.add_child(cols)
	return box.get_parent()


func _data_card() -> Control:
	var box := Glossary.title(UIKit.card("Dados de treino"), "dados_treino")
	var biggest := {}
	for z in sim.data.get_all("model_size"):
		if int(z.unlock_year) <= sim.clock.date.year and (biggest.is_empty() or z.params_b > biggest.params_b):
			biggest = z
	var total := DataSystem.total_btokens(sim)
	var need := DataSystem.needed_btokens(sim, float(biggest.params_b))
	box.add_child(UIKit.wrap("Estoque: %s bi de tokens · qualidade média %s · segurança %s%s" % [UIKit.num(total, 0), UIKit.pct(DataSystem.avg_quality(sim), 0),
		"+" if DataSystem.safety_delta(sim) >= 0 else "", UIKit.num(DataSystem.safety_delta(sim))], 15, UIKit.TEXT))
	box.add_child(UIKit.muted("O maior modelo viável hoje (%s) pede %s bi de tokens. Fator de capacidade com o estoque atual: x%s (vai de x%s a x%s)." % [biggest.name, UIKit.num(need, 0),
		UIKit.num(DataSystem.capability_factor(sim, float(biggest.params_b)), 2), UIKit.num(float(sim.cfg.strategy.data.factor_min), 2),
		UIKit.num(float(sim.cfg.strategy.data.factor_min) + float(sim.cfg.strategy.data.factor_range), 2)]))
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
