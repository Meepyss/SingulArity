extends GamePanel
## Estratégia, em cinco sub-abas: Reputação (eixos, causas e limiares),
## Identidade (filosofia e ramos exclusivos), Papers e pesos, Dados de treino, e Finais (cenário e como a
## partida pode acabar).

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

const CAUSAS := 8
## Acima disto o teto aparece só na barra, sem texto.
const TETO_FOLGADO := 95.0
## Modificadores em que subir é ruim para o lab.
const MENOS_E_MELHOR := ["board_pressure", "lawsuit_risk"]

var _papers_inteiro := false


func subabas() -> Array:
	return [["reputacao", "Reputação"], ["identidade", "Identidade"], ["abertura", "Papers e pesos"], ["dados", "Dados"], ["finais", "Finais"]]


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	_add_subabas()
	match sub:
		"reputacao":
			content.add_child(_reputation_kpis())
			var row := UIKit.hbox(12)
			row.add_child(_causes_card())
			row.add_child(_thresholds_card())
			content.add_child(row)
		"identidade":
			content.add_child(_identity_card())
			content.add_child(_branches_card())
		"abertura":
			content.add_child(_openness_kpis())
			content.add_child(_openness_card())
		"dados":
			content.add_child(_data_kpis())
			content.add_child(_data_card())
		"finais":
			if not ScenarioSystem.is_free(sim):
				content.add_child(_scenario_card())
			for def in EndingSystem.list(sim):
				content.add_child(_ending_card(def))


## Botão que respeita vetos: se alguém veta, o botão vira "contra o veto".
## Com `warning`, pede confirmação antes (ações sem volta).
## `curto` tira o "(contra o veto)" do botão, para listas que já avisam em cima.
func vetoable_button(text: String, action: String, call: Callable, warning: String = "", curto: bool = false) -> Control:
	var names := InvestorSystem.vetoed_by(sim, action)
	var run := func(override: bool):
		if warning == "":
			UIKit.act(call.call(override))
		else:
			UIKit.confirm("%s?" % text, warning, text, func(): UIKit.act(call.call(override)))
	if names.is_empty():
		return UIKit.button(text, run.bind(false))
	var cost := int(roundf(float(sim.cfg.strategy.investors.disobey_pressure) * IdentitySystem.modifier(sim, "board_pressure")))
	var b := UIKit.button(text if curto else "%s (contra o veto)" % text, run.bind(true),
		"%s veta esta ação. Fazer mesmo assim aumenta a pressão do board em %d." % [" e ".join(names), cost])
	b.add_theme_color_override("font_color", UIKit.WARN)
	return b


func _identity_card() -> Control:
	var box := Glossary.title(UIKit.card("Identidade do lab"), "filosofia")
	var cur := IdentitySystem.current(sim)
	if cur.is_empty():
		box.add_child(UIKit.wrap("Sem filosofia ainda. Escolher agora é de graça; trocar depois custa reputação e moral.", 14, UIKit.TEXT))
	else:
		box.add_child(UIKit.label("Filosofia atual: %s (desde %s)" % [cur.name, UIKit.date_br(sim.state.philosophy_since)], 16))
		var left := IdentitySystem.cooldown_left(sim)
		box.add_child(UIKit.muted("Pode trocar de novo agora." if left == 0 else "Próxima troca possível em %d meses." % left))
	var grid := UIKit.hbox(12)
	for p in sim.data.get_all("philosophy"):
		var c := UIKit.card(p.name)
		c.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.get_parent().custom_minimum_size.x = 300
		c.get_parent().tooltip_text = Glossary.wrap_text(p.description)
		_efeitos(c, p)
		if p.id == sim.state.philosophy:
			c.add_child(UIKit.label("Filosofia atual", 14, UIKit.GOOD))
		elif cur.is_empty():
			c.add_child(UIKit.no_pe(UIKit.button("Adotar", func(): UIKit.act(sim.choose_philosophy(p.id)))))
		elif IdentitySystem.cooldown_left(sim) == 0:
			c.add_child(UIKit.no_pe(vetoable_button("Trocar para esta", "change_philosophy", func(o): return sim.choose_philosophy(p.id, o))))
		grid.add_child(c.get_parent())
	box.add_child(grid)
	return box.get_parent()


## Efeitos da filosofia separados em "Ganha" e "Paga".
func _efeitos(c: VBoxContainer, p: Dictionary) -> void:
	var efeitos := []  # [bom, texto]
	for k in p.modifiers:
		var v := float(p.modifiers[k])
		if k == "safety":
			efeitos.append([v >= 0.0, "%s %s%s" % [MOD_NAMES[k], "+" if v >= 0 else "", UIKit.num(v, 0)]])
		else:
			efeitos.append([(v >= 1.0) != (k in MENOS_E_MELHOR), "%s %s" % [MOD_NAMES.get(k, k), _porcento(v)]])
	for axis in p.get("reputation_gain", {}):
		var v := float(p.reputation_gain[axis])
		efeitos.append([v >= 1.0, "ganho de reputação, %s x%s" % [ReputationSystem.NAMES[axis].to_lower(), UIKit.num(v)]])
	var r: Dictionary = p.get("restrictions", {})
	if r.has("min_launch_safety"):
		efeitos.append([false, "só lança modelos com segurança %d+" % int(r.min_launch_safety)])
	if r.has("closed_launch_reputation"):
		efeitos.append([false, "lançar modelo fechado custa reputação"])
	for b in p.get("branch_cost_mult", {}):
		var v := float(p.branch_cost_mult[b])
		efeitos.append([v < 1.0, "custo do ramo %s %s" % [sim.data.get_item("research_branch", b).get("name", b), _porcento(v)]])
	for bom in [true, false]:
		c.add_child(UIKit.label("+ Ganha" if bom else "- Paga", 14, UIKit.GOOD if bom else UIKit.BAD))
		for e in efeitos.filter(func(x): return x[0] == bom):
			c.add_child(UIKit.wrap(e[1], 13, UIKit.TEXT))


func _porcento(v: float) -> String:
	return "%s%d%%" % ["+" if v >= 1.0 else "", roundi((v - 1.0) * 100)]


func _reputation_kpis() -> Control:
	var utilidade := ReputationSystem.market_utility(sim)
	var effects := {
		"public": "mercado: %s%s de utilidade" % ["+" if utilidade >= 0 else "", UIKit.num(utilidade, 2)],
		"scientific": "talento estrela: x%s" % UIKit.num(ReputationSystem.talent_mult(sim), 2),
		"government": "risco jurídico: x%s" % UIKit.num(ReputationSystem.legal_risk_mult(sim), 2),
	}
	var row := UIKit.hbox(12)
	for axis in ReputationSystem.AXES:
		var v := ReputationSystem.value(sim, axis)
		var serie := _serie("rep_" + axis)
		var kpi := Glossary.kpi(UIKit.kpi(ReputationSystem.NAMES[axis], "%s / 100" % UIKit.num(v, 0), "%s · %s" % [_no_mes(serie), effects[axis]],
			UIKit.GOOD if v >= 60 else (UIKit.BAD if v < 35 else UIKit.TEXT)), "reputacao")
		var box := kpi.get_child(0)
		var metas := _metas(axis)
		var teto := ReputationSystem.ceiling(sim, axis)
		box.add_child(BarraMetas.new(v, 100.0, metas.map(func(m): return m[0]), teto))
		var falta := metas.filter(func(m): return m[0] > v)
		var meta := "Todas as metas alcançadas" if falta.is_empty() else "Faltam %d para %s (%d)" % [ceili(falta[0][0] - v), falta[0][1], int(falta[0][0])]
		box.add_child(UIKit.wrap(meta + ("" if teto > TETO_FOLGADO else " · teto %s" % UIKit.num(teto, 0)), 12, UIKit.TEXT))
		row.add_child(_com_grafico(kpi, MiniLinha.new(serie, 20.0)))
	return row


## O que cada eixo destrava, em ordem: [[mínimo, nome], ...].
func _metas(axis: String) -> Array:
	var out := []
	for t in sim.data.get_all("reputation_threshold"):
		if t.axis == axis:
			out.append([float(t.min), t.name])
	if axis == "government":
		out.append([float(sim.cfg.strategy.investors.ipo.min_government), "IPO"])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## As últimas mudanças de reputação, da mais nova para a mais velha.
func _causes_card() -> Control:
	var box := Glossary.title(UIKit.card("O que mexeu na reputação"), "memoria_reputacao")
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var curto := {"public": "Público", "scientific": "Ciência", "government": "Governo"}
	var rows := []
	var log: Array = sim.state.reputation_log.slice(-CAUSAS)
	log.reverse()
	for c in log:
		var causa := UIKit.wrap(c.source, 13, UIKit.TEXT)
		causa.custom_minimum_size.x = 230
		rows.append([UIKit.muted(UIKit.month_br(str(c.date).left(7)), 13), curto[c.axis], _variacao(float(c.delta)), causa])
	if rows.is_empty():
		box.add_child(UIKit.muted("Nada mexeu ainda."))
	else:
		box.add_child(UIKit.table(["Mês", "Eixo", "Mudança", "Causa"], rows, 3))
	return box.get_parent()


func _thresholds_card() -> Control:
	var box := Glossary.title(UIKit.card("O que cada meta libera"), "limiar_reputacao")
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in sim.data.get_all("reputation_threshold"):
		var on := ThresholdSystem.is_active(sim, t.id)
		var h := UIKit.hbox(8)
		h.add_child(UIKit.label("✓" if on else "○", 14, UIKit.GOOD if on else UIKit.MUTED))
		var nome := UIKit.label(t.name, 14)
		nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nome)
		h.add_child(UIKit.label("%s / %d" % [UIKit.num(ReputationSystem.value(sim, t.axis), 0), int(t.min)], 13))
		var barra := BarraMetas.new(minf(ReputationSystem.value(sim, t.axis), t.min), float(t.min))
		barra.custom_minimum_size.x = 110
		barra.size_flags_horizontal = Control.SIZE_SHRINK_END
		h.add_child(barra)
		box.add_child(h)
		box.add_child(UIKit.wrap(t.description, 12))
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
	return box.get_parent()


func _openness_kpis() -> Control:
	var s := sim.state
	var row := UIKit.hbox(12)
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Ecossistema aberto", "%s / 100" % UIKit.num(s.ecosystem, 0),
		"mercado +%s · talento +%s" % [UIKit.num(OpennessSystem.market_utility(sim), 2), UIKit.pct(OpennessSystem.talent_bonus(sim), 0)]), "ecossistema"),
		BarraMetas.new(s.ecosystem, 100.0)))
	var publicados := s.researched.filter(func(id): return OpennessSystem.is_published(sim, id)).size()
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Papers publicados", str(publicados), "de %d técnicas pesquisadas" % s.researched.size()), "paper"),
		BarraMetas.new(publicados, s.researched.size())))
	var no_ar := s.models.filter(func(m): return m.launched)
	var abertos := no_ar.filter(func(m): return OpennessSystem.is_open(m)).size()
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Pesos abertos", str(abertos), "de %d modelos lançados" % no_ar.size()), "pesos_abertos"),
		BarraMetas.new(abertos, no_ar.size())))
	return row


func _openness_card() -> Control:
	var s := sim.state
	var c: Dictionary = sim.cfg.strategy.openness
	var box := Glossary.title(UIKit.card("Aberto ou fechado"), "pesos_abertos")
	box.add_child(UIKit.label("Publicar um paper e liberar pesos não têm volta.", 14))
	for a in [["publish_paper", "publicar papers"], ["release_weights", "liberar pesos"]]:
		var veta := InvestorSystem.vetoed_by(sim, a[0])
		if not veta.is_empty():
			box.add_child(UIKit.wrap("● Contra o veto: %s não quer %s. Fazer mesmo assim aumenta a pressão do board." % [" e ".join(veta), a[1]], 13, UIKit.WARN))
	var cols := HFlowContainer.new()  # as colunas empilham quando não cabem
	cols.add_theme_constant_override("h_separation", 16)
	var papers := UIKit.vbox(6)
	papers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	papers.add_child(Glossary.heading("Papers", "paper"))
	var rows := []
	var ids := s.researched.duplicate()
	ids.sort_custom(func(a, b): return OpennessSystem.paper_reputation(sim, a) > OpennessSystem.paper_reputation(sim, b))
	var publicados := ids.filter(func(id): return OpennessSystem.is_published(sim, id))
	var por_publicar := ids.filter(func(id): return not id in publicados)
	for id in por_publicar if _papers_inteiro else por_publicar.slice(0, PAPERS_CURTO):
		rows.append([sim.data.get_item("tech", id).name, _variacao(OpennessSystem.paper_reputation(sim, id)),
			vetoable_button("Publicar", "publish_paper", func(o): return sim.publish_paper(id, o), "", true)])
	if _papers_inteiro:
		for id in publicados:
			rows.append([sim.data.get_item("tech", id).name, UIKit.muted("publicado"), Control.new()])
	if rows.is_empty():
		papers.add_child(UIKit.muted("Nada pesquisado ainda." if ids.is_empty() else "Tudo o que o lab pesquisou já foi publicado."))
	else:
		papers.add_child(UIKit.table(["Técnica", "Reputação científica", ""], rows))
	if not publicados.is_empty() or por_publicar.size() > PAPERS_CURTO:
		var b := UIKit.button("Mostrar menos" if _papers_inteiro else "Ver todas as %d técnicas" % ids.size(), func():
			_papers_inteiro = not _papers_inteiro
			rebuild())
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		papers.add_child(b)
	cols.add_child(papers)
	var weights := UIKit.vbox(6)
	weights.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weights.add_child(Glossary.heading("Pesos dos modelos", "pesos_abertos"))
	rows = []
	for m in s.models:
		if not m.launched:
			continue
		var action: Control = UIKit.muted("pesos abertos") if OpennessSystem.is_open(m) else \
			vetoable_button("Liberar pesos", "release_weights", func(o): return sim.release_weights(m.id, o),
				"Não tem volta: qualquer um baixa %s, e a receita da API dele cai para %d%%." % [m.name, int(100 * float(c.weights_revenue_mult))], true)
		var seguro := float(m.safety) >= float(c.weights_safe_threshold)
		rows.append([m.name, UIKit.num(m.capability, 0), Equipes.texto_seguranca(sim, m, 0),
			UIKit.label("✓ neutro" if seguro else "● reage mal", 13, UIKit.MUTED if seguro else UIKit.WARN), action])
	if rows.is_empty():
		weights.add_child(UIKit.muted("Nenhum modelo lançado."))
	else:
		weights.add_child(UIKit.table(["Modelo", "Cap.", "Seg.", "Governo", ""], rows))
	cols.add_child(weights)
	box.add_child(cols)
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
	row.add_child(_com_grafico(Glossary.kpi(UIKit.kpi("Estoque de dados", "%s bi" % UIKit.num(total, 0),
		"a marca é o que o %s pede: %s bi" % [biggest.name, UIKit.num(need, 0)], UIKit.WARN if total < need else UIKit.TEXT), "dados_treino"),
		BarraMetas.new(total, maxf(total, need) * 1.1, [need])))
	var qualidade := DataSystem.avg_quality(sim)
	row.add_child(_com_grafico(UIKit.kpi("Qualidade média", UIKit.pct(qualidade, 0), "do que está no estoque"), BarraMetas.new(qualidade, 1.0)))
	var fator := DataSystem.capability_factor(sim, float(biggest.params_b))
	row.add_child(_com_grafico(UIKit.kpi("Efeito na capacidade", "x%s" % UIKit.num(fator, 2),
		"no %s; vai de x%s a x%s" % [biggest.name, UIKit.num(float(c.factor_min), 2), UIKit.num(float(c.factor_min) + float(c.factor_range), 2)]),
		BarraMetas.new(fator - float(c.factor_min), float(c.factor_range))))
	var seg := DataSystem.safety_delta(sim)
	row.add_child(UIKit.kpi("Efeito na segurança", "%s%s" % ["+" if seg >= 0 else "", UIKit.num(seg)], "em cada modelo treinado"))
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
			_barra_com_texto(DataSystem.source_quality(sim, src), 1.0, UIKit.pct(DataSystem.source_quality(sim, src), 0)),
			"-" if src.kind == "public" else UIKit.num(DataSystem.available_this_month(sim, src), 0),
			UIKit.num(held, 0),
			UIKit.label(UIKit.pct(risk, 1) if risk > 0 else "-", 14, UIKit.BAD if risk > 0.03 else UIKit.TEXT),
			buys])
	box.add_child(UIKit.table([Glossary.label("Fonte", "fontes_dados", 13), "Custo", "Qualidade", "Cota do mês (bi)", "Estoque (bi)", Glossary.label("Risco de processo/mês", "processos", 13), "Comprar"], rows))
	if not sim.state.lawsuits.is_empty():
		var last: Dictionary = sim.state.lawsuits.back()
		box.add_child(UIKit.muted("%d processos até agora. Último: %s, %s." % [sim.state.lawsuits.size(), UIKit.month_br(last.date), UIKit.money(last.cost)]))
	return box.get_parent()


# --- Finais ---------------------------------------------------------------------------

func _scenario_card() -> Control:
	var def := ScenarioSystem.def_of(sim)
	var c := UIKit.card("Cenário: %s" % def.name)
	match ScenarioSystem.result(sim):
		ScenarioSystem.DONE:
			c.add_child(UIKit.label("✓ Objetivo cumprido em %s" % UIKit.date_br(sim.state.scenario.result_date), 14, UIKit.GOOD))
		ScenarioSystem.LOST:
			c.add_child(UIKit.label("O prazo acabou em %s. A partida segue livre." % Metas.prazo(def), 14, UIKit.MUTED))
		_:
			var faltam := ScenarioSystem.months_left(sim)
			c.add_child(UIKit.label("Prazo: %s (%s)" % [Metas.prazo(def), "falta 1 mês" if faltam == 1 else "faltam %d meses" % faltam], 14))
			for st in GoalSystem.all(sim, def.conditions):
				c.add_child(Metas.linha(st))
	return c.get_parent()


func _ending_card(def: Dictionary) -> Control:
	var c := UIKit.card("Final: %s" % def.name)
	var topo := UIKit.hbox(14)
	topo.add_child(Conquistas.emblema(def.icon, true))
	var textos := UIKit.vbox(4)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.add_child(UIKit.wrap(def.description, 14, UIKit.TEXT))
	textos.add_child(Metas.trocas(def))
	topo.add_child(textos)
	c.add_child(topo)
	for st in EndingSystem.goals(sim, def.id):
		c.add_child(Metas.linha(st))
	if def.has("trust"):
		var seguro := float(def.trust.safe)
		var confianca := EndingSystem.trust(sim, def.id)
		c.add_child(Metas.linha({"label": "Confiança: média da reputação com o público e o governo", "format": "", "now": confianca, "goal": seguro,
			"at_most": false, "months": 0, "share": clampf(confianca / seguro, 0.0, 1.0), "done": confianca >= seguro}))
		c.add_child(UIKit.wrap("Chance de passar pelo antitruste hoje: %s" % UIKit.pct(EndingSystem.chance(sim, def.id), 0), 14))
	if def.has("win"):
		var b := UIKit.button(def.action, func(): UIKit.confirm("%s?" % def.action, _aviso_final(def), def.action,
			func(): UIKit.act(sim.claim_ending(def.id))))
		var falta := EndingSystem.block_reason(sim, def.id)
		b.disabled = falta != "" or sim.state.is_game_over()
		b.tooltip_text = falta
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		c.add_child(b)
	else:
		c.add_child(UIKit.wrap("O anúncio fica na aba %s." % def.tab, 13))
	return c.get_parent()


func _aviso_final(def: Dictionary) -> String:
	var chance := EndingSystem.chance(sim, def.id)
	if chance >= 1.0:
		return "A partida termina aqui, com o final bom garantido."
	return "A partida termina aqui. A chance de dar certo é %s; se der errado, o antitruste divide o lab." % UIKit.pct(chance, 0)
