extends GamePanel
## Mundo: era atual com metas, decisões do calendário, clima do mercado (hype
## e inverno), próximos eventos e histórico.


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	if not sim.state.pending_incidents.is_empty():
		content.add_child(_incidents_card())
	content.add_child(_pending_card())
	content.add_child(Historia.cartao(sim))
	if LoopSystem.pact_active(sim):
		content.add_child(Laco.pacto(sim))
	var row := UIKit.hbox(12)
	row.add_child(_era_card())
	row.add_child(_climate_card())
	content.add_child(row)
	var row2 := UIKit.hbox(12)
	row2.add_child(_calendar_card())
	row2.add_child(_history_card())
	content.add_child(row2)
	content.add_child(_press_card())


func _expand(card: VBoxContainer) -> Control:
	var panel := card.get_parent()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.x = 360
	return panel


func _pending_card() -> Control:
	var card := Glossary.title(UIKit.card("Decisões do calendário"), "evento_mundo")
	var pending := sim.state.pending_events
	if pending.is_empty():
		card.add_child(UIKit.muted("Nenhuma decisão em aberto.", 13))
		return card.get_parent()
	for p in pending:
		var ev := sim.data.get_item("world_event", p.event_id)
		card.add_child(UIKit.nome(ev.name, 16))
		card.add_child(UIKit.wrap(ev.description, 13))
		var choices := UIKit.hbox(10)
		for c in ev.choices:
			var box := UIKit.card(c.name)
			box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(UIKit.wrap(c.get("description", ""), 13))
			box.add_child(UIKit.wrap(_choice_text(c, ev.id), 13, UIKit.TEXT))
			if c.id == ev.default_choice:
				box.add_child(UIKit.muted("Escolha padrão se você não decidir.", 12))
			var blocked := WorldSystem.choice_blocked(sim, c)
			var key: String = p.key
			var cid: String = c.id
			var b := UIKit.button("Escolher", func(): UIKit.act(sim.resolve_world_event(key, cid)), blocked)
			b.disabled = blocked != ""
			box.add_child(UIKit.no_pe(b))
			choices.add_child(box.get_parent())
		card.add_child(choices)
	return card.get_parent()


func _choice_text(c: Dictionary, event_id: String) -> String:
	var parts := []
	if int(c.get("cost", 0)) > 0:
		parts.append("Custo %s" % UIKit.money(int(c.cost)))
	if c.has("chance"):
		parts.append("chance de dar certo %d%%" % int(roundf(100 * WorldSystem.choice_chance(sim, c, event_id))))
		parts.append("se der certo: %s" % _effects_text(c.get("effects", {})))
		var falha: Dictionary = c.get("fail_effects", {})
		if bool(c.get("fail_end", false)):
			parts.append("se falhar: a partida acaba")
		elif c.has("fail_next"):
			parts.append("se falhar: a crise piora" + (", " + _effects_text(falha) if not falha.is_empty() else ""))
		else:
			parts.append("se não der: %s" % _effects_text(falha))
	else:
		parts.append(_effects_text(c.get("effects", {})))
	return " · ".join(parts)


static func _effects_text(fx: Dictionary) -> String:
	var names := {"cash": "caixa", "spotlight": "holofote", "public": "público", "scientific": "comunidade científica",
		"government": "governo", "board_pressure": "pressão do board"}
	var parts := []
	for k in fx:
		var v := float(fx[k])
		var shown := UIKit.money(int(v)) if k == "cash" else UIKit.num(v, 0)
		parts.append("%s%s %s" % ["+" if v > 0 else "", shown, names.get(k, k)])
	return ", ".join(parts) if not parts.is_empty() else "nada muda"


func _era_card() -> Control:
	var era := WorldSystem.current_era(sim)
	var card := Glossary.title(UIKit.card(era.get("name", "Era")), "era")
	card.add_child(UIKit.wrap(era.get("description", "")))
	var next := WorldSystem.next_era(sim)
	card.add_child(UIKit.muted("Vai até %s, quando começa a %s." % [UIKit.month_br(str(next.start)), next.name] if not next.is_empty() else "Última era da partida.", 13))
	var rows := []
	for g in era.get("goals", []):
		var done := WorldSystem.goal_done(sim, g)
		var value := WorldSystem.metric(sim, g.metric)
		var target := float(g.target)
		var bar := UIKit.progress(minf(value, target), maxf(target, 0.0001))
		bar.custom_minimum_size.x = 90
		var reward := UIKit.wrap(_effects_text(g.get("reward", {})), 12)
		reward.custom_minimum_size.x = 170
		rows.append([UIKit.label(("✓ " if done else "") + g.name, 0, UIKit.GOOD if done else UIKit.TEXT), bar,
			UIKit.muted(_metric_text(g.metric, value, target)), reward])
	card.add_child(UIKit.table(["Meta", "Progresso", "", "Recompensa"], rows, 0))
	return _expand(card)


static func _metric_text(name: String, value: float, target: float) -> String:
	match name:
		"market_share":
			return "%s / %s" % [UIKit.pct(value), UIKit.pct(target, 0)]
		"annual_revenue":
			return "%s / %s" % [UIKit.money_short(value), UIKit.money_short(target)]
	return "%s / %s" % [UIKit.num(value, 0), UIKit.num(target, 0)]


func _climate_card() -> Control:
	var card := Glossary.title(UIKit.card("Clima do mercado"), "ciclo_hype")
	var c := WorldSystem.cycle_at(sim, sim.clock.date)
	if c.is_empty():
		card.add_child(UIKit.nome("Normal", 16))
		card.add_child(UIKit.muted("Sem hype nem inverno agora.", 13))
	else:
		var hype: bool = c.kind == "hype"
		card.add_child(UIKit.nome("%s: %s" % ["Hype" if hype else "Inverno", c.name], 16, UIKit.GOOD if hype else UIKit.WARN))
		card.add_child(UIKit.wrap(c.get("description", "")))
		var start := SimDate.from_iso(str(c.start) + "-01")
		var left := int(c.months) - sim.clock.date.months_since(start)
		card.add_child(UIKit.wrap("Demanda de API ×%s · valuations ×%s · faltam %d meses" % [UIKit.num(float(c.demand_mult), 2), UIKit.num(float(c.valuation_mult), 2), left], 14, UIKit.TEXT))
	return _expand(card)


func _calendar_card() -> Control:
	var card := UIKit.card("Próximos 12 meses")
	var items := WorldSystem.upcoming(sim, 12)
	if items.is_empty():
		card.add_child(UIKit.muted("Nada marcado."))
	for it in items:
		card.add_child(UIKit.wrap("%s · %s" % [UIKit.date_br(it.date), it.text], 14, UIKit.TEXT))
	return _expand(card)


func _history_card() -> Control:
	var card := UIKit.card("Histórico")
	for e in sim.state.era_history:
		var era := sim.data.get_item("era", e.era_id)
		card.add_child(UIKit.label("%s: %d de %d metas" % [era.get("name", e.era_id), int(e.done), int(e.total)], 14))
	var log: Array = sim.state.event_log
	if log.is_empty() and sim.state.era_history.is_empty():
		card.add_child(UIKit.muted("Nenhuma era encerrada nem evento decidido ainda."))
	for i in range(log.size() - 1, maxi(log.size() - 9, -1), -1):
		var l: Dictionary = log[i]
		var ev := sim.data.get_item("world_event", l.event_id)
		var choice := WorldSystem.choice_of(sim, l.event_id, l.choice_id)
		var tail := "" if not choice.has("chance") else (" (deu certo)" if l.success else " (não deu certo)")
		card.add_child(UIKit.wrap("%s · %s: %s%s%s" % [UIKit.date_br(l.date), ev.get("name", l.event_id), choice.get("name", l.choice_id), tail,
			" · padrão" if l.get("default", false) else ""], 13))
	return _expand(card)


## Manchetes recentes. Painel provisório: a interface 3D deve ler o mesmo
## `state.press` (data, tipo, tom, texto).
func _press_card() -> Control:
	var card := Glossary.title(UIKit.card("Imprensa"), "imprensa")
	var feed: Array = sim.state.press
	if feed.is_empty():
		card.add_child(UIKit.muted("Nada na imprensa ainda.", 13))
	var colors := {"good": UIKit.GOOD, "bad": UIKit.BAD, "neutral": UIKit.TEXT}
	for i in range(feed.size() - 1, maxi(feed.size() - 11, -1), -1):
		var p: Dictionary = feed[i]
		card.add_child(UIKit.wrap("%s · %s" % [UIKit.date_br(p.date), p.text], 13, colors.get(p.tone, UIKit.TEXT)))
	return card.get_parent()


## Incidentes que pedem resposta. Painel provisório: a interface 3D deve ler
## `state.pending_incidents` e chamar `Simulation.respond_incident`.
func _incidents_card() -> Control:
	var card := Glossary.title(UIKit.card("Incidentes"), "incidente")
	for p in sim.state.pending_incidents:
		var inc := sim.data.get_item("incident", p.incident_id)
		var model := sim.state.get_model(str(p.model_id))
		card.add_child(UIKit.nome(inc.name, 16, UIKit.BAD))
		card.add_child(UIKit.wrap(str(inc.description).replace("{model}", str(model.get("name", "o modelo"))), 13))
		var row := UIKit.hbox(10)
		for r in inc.responses:
			var box := UIKit.card(r.name)
			box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(UIKit.wrap(r.get("description", ""), 13))
			var extra := []
			if int(r.get("offline_months", 0)) > 0:
				extra.append("API fora do ar por %d mês(es)" % int(r.offline_months))
			if float(r.get("safety_patch", 0.0)) > 0.0:
				extra.append("+%s de segurança no modelo" % UIKit.num(float(r.safety_patch), 0))
			if r.has("max_autonomy"):
				extra.append("autonomia das equipes volta a %s" % AutomationSystem.phase(sim, int(r.max_autonomy)).name)
			if r.has("gap_cut"):
				extra.append("lacuna do lab %s menor" % UIKit.pct(float(r.gap_cut), 0))
			if bool(r.get("stop_loop", false)):
				extra.append("laço desligado")
			var text := _choice_text(r, "")
			if not extra.is_empty():
				text += " · " + " · ".join(extra)
			box.add_child(UIKit.wrap(text, 13, UIKit.TEXT))
			if r.id == inc.default_response:
				box.add_child(UIKit.muted("Resposta padrão se você não decidir.", 12))
			var blocked := WorldSystem.choice_blocked(sim, r)
			var key: String = p.key
			var rid: String = r.id
			var b := UIKit.button("Responder", func(): UIKit.act(sim.respond_incident(key, rid)), blocked)
			b.disabled = blocked != ""
			box.add_child(UIKit.no_pe(b))
			row.add_child(box.get_parent())
		card.add_child(row)
	return card.get_parent()
