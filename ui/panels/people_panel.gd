extends GamePanel
## Pessoas: candidatos, equipe, equipes de trabalho, salário e ritmo.


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state

	var top := Glossary.title(UIKit.card("Ritmo de trabalho"), "ritmo")
	top.add_child(UIKit.wrap("Crunch rende mais agora e derruba a moral. Tranquilo protege a moral e rende menos. A moral baixa reduz a produtividade e faz gente pedir demissão."))
	var paces: Dictionary = sim.cfg.people.work_paces
	var items := []
	var sel := 0
	for id in paces:
		if id == s.work_pace:
			sel = items.size()
		items.append(["%s (produtividade %s, moral %+d)" % [paces[id].name, UIKit.pct(paces[id].productivity, 0), int(paces[id].morale)], id])
	top.add_child(UIKit.option(items, sel, func(id): UIKit.act(sim.set_work_pace(id))))
	content.add_child(top.get_parent())

	var team := UIKit.card("Equipe (%d pessoas · folha %s/mês)" % [s.employees.size(), UIKit.money(PeopleSystem.total_salaries(sim))])
	team.add_child(UIKit.wrap("Pesquisa gera pontos para a árvore. Treino acelera e melhora os modelos. Produto melhora a API (atrai clientes e serve mais tokens por GPU)."))
	var hints := UIKit.hbox(2)
	for term_id in ["equipes", "moral", "pontos_pesquisa"]:
		hints.add_child(UIKit.muted(Glossary.get_term(term_id).get("term", term_id), 12))
		hints.add_child(Glossary.help_button(term_id))
	team.add_child(hints)
	if s.employees.is_empty():
		team.add_child(UIKit.muted("Ninguém contratado ainda."))
	else:
		var rows := []
		for e in s.employees:
			rows.append(_person_row(e, true))
		team.add_child(UIKit.table(["Nome", Glossary.label("Área", "area_pesquisa", 13), "Pesq.", "Eng.", "Dados", "Seg.", "Personalidade", Glossary.label("Moral", "moral", 13), "Salário", Glossary.label("Equipe", "equipes", 13), "", ""], rows))
	content.add_child(team.get_parent())

	var cand := UIKit.card("Candidatos do mês")
	cand.add_child(UIKit.wrap("A lista muda todo mês. Estrelas (★) são raras. O salário pedido varia com a personalidade."))
	cand.add_child(Glossary.label("De onde vêm as estrelas", "talento_estrela", 13))
	var crows := []
	for c in s.candidates:
		crows.append(_person_row(c, false))
	cand.add_child(UIKit.table(["Nome", Glossary.label("Área", "area_pesquisa", 13), "Pesq.", "Eng.", "Dados", "Seg.", "Personalidade", "Mercado", "Pede", "Contratar para", "", ""], crows))
	content.add_child(cand.get_parent())


func _person_row(p: Dictionary, employed: bool) -> Array:
	var t := PeopleSystem.get_trait(sim, p)
	var name := UIKit.label(("★ " if p.star else "") + p.name)
	name.tooltip_text = "Especialidade: %s" % PeopleSystem.SKILL_NAMES[p.specialty]
	name.mouse_filter = Control.MOUSE_FILTER_PASS
	var row: Array = [name]
	var area := UIKit.label(ResearchSystem.area_name(sim, p.get("research_area", "")), 0, UIKit.MUTED)
	area.tooltip_text = "Área de pesquisa de interesse: rende %d%% a mais pesquisando técnicas dessa área (na equipe de Pesquisa)." % int(100 * float(sim.cfg.research.area_match_bonus))
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	row.append(area)
	for k in PeopleSystem.SKILLS:
		var v: int = int(p.skills[k])
		row.append(UIKit.label(str(v), 0, UIKit.ACCENT if k == p.specialty else UIKit.TEXT))
	var trait_label := UIKit.label(t.get("name", "-"))
	trait_label.tooltip_text = t.get("description", "")
	trait_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.append(trait_label)
	var market := PeopleSystem.market_salary(sim, p)
	if employed:
		var mcolor := UIKit.GOOD if p.morale >= 60 else (UIKit.WARN if p.morale >= 35 else UIKit.BAD)
		row.append(UIKit.label(str(int(p.morale)), 0, mcolor))
		var sal := UIKit.label(UIKit.money(p.salary), 0, UIKit.WARN if p.salary < market * 0.95 else UIKit.TEXT)
		sal.tooltip_text = "Mercado: %s" % UIKit.money(market)
		sal.mouse_filter = Control.MOUSE_FILTER_PASS
		row.append(sal)
		var teams := []
		for id in PeopleSystem.TEAMS:
			teams.append([PeopleSystem.TEAM_NAMES[id], id])
		row.append(UIKit.option(teams, PeopleSystem.TEAMS.find(p.team), func(id): UIKit.act(sim.assign_team(p.id, id))))
		row.append(UIKit.button("+10%", func(): UIKit.act(sim.set_salary(p.id, int(roundf(p.salary * 1.1 / 100.0) * 100))), "Aumento de 10%"))
		row.append(UIKit.button("Demitir", func(): UIKit.act(sim.fire(p.id)), "Rescisão de %s e queda de moral da equipe" % UIKit.money(p.salary)))
	else:
		row.append(UIKit.muted(UIKit.money(market), 15))
		row.append(UIKit.label(UIKit.money(p.salary)))
		var teams := []
		for id in ["research", "training", "product", ""]:
			teams.append([PeopleSystem.TEAM_NAMES[id], id])
		var pick := UIKit.option(teams, 0, func(_id): pass)
		row.append(pick)
		row.append(UIKit.button("Contratar", func(): UIKit.act(sim.hire(p.id, pick.get_item_metadata(pick.selected)))))
		row.append(Control.new())
	return row
