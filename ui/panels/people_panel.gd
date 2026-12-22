extends GamePanel
## Pessoas: candidatos, equipe, equipes de trabalho, salário e ritmo.


const NAME_WIDTH := 210

var _fichas: Control


func refresh_live() -> void:
	if sim != null and is_instance_valid(_fichas):
		Equipes.atualizar_prazos(sim, _fichas)


func rebuild() -> void:
	# Fechar o mês não pode apagar o nome de equipe que está sendo digitado.
	var foco := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foco is LineEdit and is_ancestor_of(foco):
		return
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state

	# Sem equipe, quem contratar vem antes de tudo.
	if s.employees.is_empty():
		content.add_child(_candidates_card().get_parent())

	var top := Glossary.title(UIKit.card("Ritmo de trabalho"), "ritmo")
	top.add_child(UIKit.wrap("Crunch rende mais agora e derruba a moral. Tranquilo protege a moral e rende menos. A moral baixa reduz a produtividade e faz gente pedir demissão."))
	var paces: Dictionary = sim.cfg.people.work_paces
	var items := []
	var sel := 0
	for id in paces:
		if id == s.work_pace:
			sel = items.size()
		items.append(["%s (das %s às %s, produtividade %s, moral %+d)" % [paces[id].name, UIKit.hour(paces[id].start_hour), UIKit.hour(paces[id].end_hour),
			UIKit.pct(paces[id].productivity, 0), int(paces[id].morale)], id])
	top.add_child(UIKit.option(items, sel, func(id): UIKit.act(sim.set_work_pace(id))))
	content.add_child(top.get_parent())

	if not s.poach_offers.is_empty():
		content.add_child(_poach_card().get_parent())
	if AutomationSystem.is_visible(sim):
		content.add_child(Equipes.modelo_da_casa(sim).get_parent())
	_fichas = Equipes.fichas(sim)
	content.add_child(_fichas)
	content.add_child(Equipes.relacoes(sim).get_parent())
	content.add_child(_culture_card().get_parent())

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

	if not s.employees.is_empty():
		content.add_child(_candidates_card().get_parent())
	content.add_child(_hunt_card().get_parent())


func _candidates_card() -> VBoxContainer:
	var s := sim.state
	if not PeopleSystem.jobs_open(sim):
		var closed := Glossary.title(UIKit.card("Abra as vagas do lab"), "vagas")
		closed.add_child(UIKit.wrap(Vagas.explicacao(sim)))
		closed.add_child(Vagas.escolher(sim))
		return closed
	var cand := Glossary.title(UIKit.card("Candidatos do mês"), "vagas")
	cand.add_child(Vagas.trocar(sim))
	cand.add_child(UIKit.wrap("A lista muda todo mês. Estrelas (★) são raras. O salário pedido varia com a personalidade."))
	cand.add_child(Glossary.label("De onde vêm as estrelas", "talento_estrela", 13))
	var crows := []
	for c in s.candidates:
		crows.append(_person_row(c, false))
	cand.add_child(UIKit.table(["Nome", Glossary.label("Área", "area_pesquisa", 13), "Pesq.", "Eng.", "Dados", "Seg.", "Personalidade", "Mercado", "Pede", "Contratar para", "", ""], crows))
	return cand


## Propostas de rivais para gente da equipe.
func _poach_card() -> VBoxContainer:
	var box := UIKit.card("Rivais querendo levar sua gente")
	box.add_child(UIKit.wrap("Cobrir iguala o salário à proposta e sobe a moral. Liberar perde a pessoa na hora. Sem resposta até o prazo, ela decide sozinha: quanto maior a proposta e menor a moral, mais chance de ir."))
	var rows := []
	for o in sim.state.poach_offers:
		var e := sim.state.find_by_id(sim.state.employees, str(o.employee_id))
		var cur := int(e.get("salary", 0))
		rows.append([("★ " if e.get("star", false) else "") + str(o.name), o.rival_name, UIKit.money(cur), UIKit.money(o.salary),
			UIKit.date_br(o.deadline),
			UIKit.button("Cobrir", func(): UIKit.act(sim.counter_poach(o.id)), "Folha sobe %s por mês" % UIKit.money(int(o.salary) - cur)),
			UIKit.button("Liberar", func(): UIKit.act(sim.release_to_rival(o.id)))])
	box.add_child(UIKit.table(["Pessoa", "Rival", "Ganha hoje", "Proposta", "Prazo", "", ""], rows))
	return box


## Cultura da empresa: eixo segurança x velocidade e o que mexeu nela.
func _culture_card() -> VBoxContainer:
	var s := sim.state
	var c: Dictionary = TalentSystem.cfg(sim)
	var box := Glossary.title(UIKit.card("Cultura da empresa: %s" % TalentSystem.culture_name(sim)), "cultura")
	box.add_child(UIKit.wrap("Vai de velocidade (0) a segurança (100) e anda com as decisões: red teaming e alinhamento puxam para segurança; crunch, lançar inseguro e minimizar incidentes puxam para velocidade. A filosofia puxa devagar para o lado dela."))
	var row := UIKit.hbox(12)
	row.add_child(UIKit.label("Velocidade", 0, UIKit.MUTED))
	var bar := UIKit.progress(float(s.culture), 100.0)
	bar.custom_minimum_size.x = 260
	row.add_child(bar)
	row.add_child(UIKit.label("Segurança  (%d)" % int(s.culture), 0, UIKit.MUTED))
	box.add_child(row)
	var axis := TalentSystem.culture_axis(sim)
	box.add_child(UIKit.wrap("Agora: segurança dos modelos %+.1f · pesquisa e treino %+d%% · moral de quem é de segurança %+.0f, de engenharia %+.0f" % [
		axis * float(c.culture_safety_points), int(roundf(-axis * float(c.culture_speed_swing) * 100.0)),
		axis * float(c.culture_morale_points), -axis * float(c.culture_morale_points)], 14, UIKit.TEXT))
	for entry in s.culture_log.slice(-3):
		box.add_child(UIKit.muted("%s: %s (%+.1f)" % [UIKit.date_br(entry.date), entry.why, float(entry.delta)], 13))
	return box


## Headhunter: buscar gente nos rivais.
func _hunt_card() -> VBoxContainer:
	var box := Glossary.title(UIKit.card("Headhunter"), "headhunter")
	box.add_child(UIKit.wrap("Traz um candidato de um rival, com boa chance de ser estrela, pedindo mais que o mercado. A taxa sai na hora. O rival atrasa o próximo lançamento e a relação piora."))
	box.add_child(UIKit.label("Taxa: %s · uma busca a cada %d meses" % [UIKit.money(TalentSystem.hunt_fee(sim)), int(TalentSystem.cfg(sim).hunt_cooldown_months)], 14))
	var row := UIKit.hbox(8)
	for r in RivalSystem.active_rivals(sim):
		var why := TalentSystem.hunt_block_reason(sim, r.id)
		var b := UIKit.button(r.name, func(): UIKit.act(sim.hunt_talent(r.id)), why if why != "" else "Buscar alguém de %s" % r.name)
		b.disabled = why != ""
		row.add_child(b)
	box.add_child(row)
	return box


func _person_row(p: Dictionary, employed: bool) -> Array:
	var t := PeopleSystem.get_trait(sim, p)
	var name := UIKit.label(("★ " if p.star else "") + p.name)
	name.tooltip_text = "Especialidade: %s" % PeopleSystem.SKILL_NAMES[p.specialty]
	var perk := TalentSystem.perk_of(sim, p)
	if not perk.is_empty():
		var where := "" if str(perk.team) == "" else " (vale na equipe de %s)" % PeopleSystem.TEAM_NAMES[perk.team]
		name.tooltip_text += "\n★ %s: %s%s" % [perk.name, perk.description, where]
		name.text += "  · " + str(perk.name)
	name.tooltip_text += "\nLiderança: %d" % int(p.get("leadership", 0))
	if Equipes.desejo(sim, p) != "":
		name.tooltip_text += "\nQuer: %s" % Equipes.desejo(sim, p).to_lower()
	if str(p.get("story", "")) != "":
		name.tooltip_text += "\n%s" % p.story
	if employed and TeamSystem.is_leader(sim, p):
		name.text += "  · líder"
	# Nome com vantagem de estrela é longo demais para a tabela: corta aqui e
	# mostra inteiro na dica.
	if name.get_combined_minimum_size().x > NAME_WIDTH:
		name.tooltip_text = "%s\n%s" % [name.text, name.tooltip_text]
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.custom_minimum_size.x = NAME_WIDTH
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
		row.append(UIKit.button("Demitir", func(): UIKit.confirm("Demitir %s?" % p.name,
			"A rescisão custa %s, a moral da equipe cai e a pessoa não volta.%s" % [UIKit.money(p.salary),
				" Como os modelos assumiram o trabalho dela, a moral cai mais, e o público e o governo reagem mal. Passar a pessoa para a Segurança evita isso." if AuditSystem.replaced(sim, p.team) else ""],
			"Demitir", func(): UIKit.act(sim.fire(p.id))), "Rescisão de %s e queda de moral da equipe" % UIKit.money(p.salary)))
	else:
		row.append(UIKit.muted(UIKit.money(market), 15))
		row.append(UIKit.label(UIKit.money(p.salary)))
		var teams := []
		for id in TeamSystem.IDS + [""]:
			teams.append([PeopleSystem.TEAM_NAMES[id], id])
		var pick := UIKit.option(teams, 0, func(_id): pass)
		row.append(pick)
		row.append(UIKit.button("Contratar", func(): UIKit.act(sim.hire(p.id, pick.get_item_metadata(pick.selected)))))
		row.append(Control.new())
	return row
