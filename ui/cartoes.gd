class_name Cartoes
extends RefCounted
## Conteúdo dos cards que ficam sobre o campus: a pessoa clicada e o placar dos
## labs. Cada função preenche uma caixa vazia; quem abre e fecha é a tela.

const PLACAR_MAX := 5


## Card de quem foi clicado: dá para contratar ou cuidar da pessoa sem sair do
## mundo. Devolve false se ela não está mais no campus.
static func pessoa(caixa: VBoxContainer, sim: Simulation, id: String, abrir: Callable) -> bool:
	UIKit.clear(caixa)
	if id == PlantaCampus.FUNDADOR:
		return _fundador(caixa, sim, abrir)
	var e := sim.state.find_by_id(sim.state.employees, id)
	var candidato := e.is_empty()
	if candidato:
		e = sim.state.find_by_id(sim.state.candidates, id)
	if e.is_empty():
		return false
	caixa.add_child(UIKit.wrap(("★ " if e.star else "") + str(e.name), 16, UIKit.TEXT))
	var papel := "Candidato do mês" if candidato else ("%s: %s" % ["Lidera" if TeamSystem.is_leader(sim, e) else "Equipe", TeamSystem.team_name(sim, e.team)])
	var projeto := sim.state.find_by_id(sim.state.projects, str(e.get("project", "")))
	if not projeto.is_empty():
		papel += " · no projeto %s" % projeto.name
	caixa.add_child(UIKit.wrap("%s · %s" % [papel, PeopleSystem.SKILL_NAMES[e.specialty]], 13))
	var talento := TalentSystem.perk_of(sim, e)
	if not talento.is_empty():
		caixa.add_child(UIKit.wrap("%s: %s" % [talento.name, talento.description], 13))
	var notas := GridContainer.new()
	notas.columns = 4
	notas.add_theme_constant_override("h_separation", 12)
	for k in PeopleSystem.SKILLS:
		notas.add_child(UIKit.muted(PeopleSystem.SKILL_NAMES[k], 12))
		notas.add_child(UIKit.label(str(int(e.skills[k])), 14, UIKit.ACCENT if k == e.specialty else UIKit.TEXT))
	caixa.add_child(notas)
	var jeito := PeopleSystem.get_trait(sim, e)
	if not jeito.is_empty():
		caixa.add_child(UIKit.wrap("%s: %s" % [jeito.name, jeito.get("description", "")], 13))
	Equipes.perfil(caixa, sim, e, candidato)
	var mercado := PeopleSystem.market_salary(sim, e)
	caixa.add_child(UIKit.wrap("%s %s/mês · mercado %s" % ["Pede" if candidato else "Recebe", UIKit.money(e.salary), UIKit.money(mercado)], 13,
		UIKit.WARN if not candidato and e.salary < mercado * 0.95 else UIKit.TEXT))
	if candidato:
		_contratar(caixa, id)
	else:
		_cuidar(caixa, sim, e)
	caixa.add_child(UIKit.button("Ver todos em Pessoas", abrir.bind("Pessoas")))
	return true


static func _fundador(caixa: VBoxContainer, sim: Simulation, abrir: Callable) -> bool:
	if not FounderSystem.exists(sim):
		return false
	var f := sim.state.founder
	caixa.add_child(UIKit.wrap(str(f.name), 16, UIKit.TEXT))
	caixa.add_child(UIKit.muted("Você · %s" % sim.data.get_item("founder_origin", f.origin).get("name", ""), 13))
	var foco := sim.data.get_item("founder_skill", f.focus)
	caixa.add_child(UIKit.wrap("%s: %s" % [foco.agenda, foco.description], 13))
	var notas := GridContainer.new()
	notas.columns = 4
	notas.add_theme_constant_override("h_separation", 12)
	for s in sim.data.get_all("founder_skill"):
		notas.add_child(UIKit.muted(s.name, 12))
		notas.add_child(UIKit.label(str(int(f.skills[s.id])), 14, UIKit.ACCENT if s.id == f.focus else UIKit.TEXT))
	caixa.add_child(notas)
	caixa.add_child(UIKit.button("Abrir Fundador", abrir.bind("Fundador")))
	return true


static func _contratar(caixa: VBoxContainer, id: String) -> void:
	caixa.add_child(UIKit.muted("Contratar para", 13))
	var linha := GridContainer.new()
	linha.columns = 2
	linha.add_theme_constant_override("h_separation", 6)
	linha.add_theme_constant_override("v_separation", 6)
	for equipe in TeamSystem.IDS:
		var b := UIKit.button(PeopleSystem.TEAM_NAMES[equipe], func(): UIKit.act(GameState.sim.hire(id, equipe)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		linha.add_child(b)
	caixa.add_child(linha)


static func _cuidar(caixa: VBoxContainer, sim: Simulation, e: Dictionary) -> void:
	var linha := UIKit.hbox(8)
	linha.add_child(UIKit.muted("Moral", 13))
	var barra := UIKit.progress(float(e.morale))
	barra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(barra)
	linha.add_child(UIKit.label(str(int(e.morale)), 14))
	caixa.add_child(linha)
	if float(e.morale) < float(sim.cfg.people.morale_quit_threshold):
		caixa.add_child(UIKit.wrap("◆ Pode pedir demissão.", 13, UIKit.BAD))
	elif e.team == "":
		caixa.add_child(UIKit.wrap("● Sem equipe: não produz.", 13, UIKit.WARN))
	elif CampusSystem.desk_of(sim, e.id).is_empty():
		caixa.add_child(UIKit.wrap("● Sem mesa: rende menos.", 13, UIKit.WARN))
	var acoes := UIKit.hbox(6)
	var equipes := PeopleSystem.TEAMS.map(func(t): return [PeopleSystem.TEAM_NAMES[t], t])
	var id: String = e.id
	var troca := UIKit.option(equipes, PeopleSystem.TEAMS.find(e.team), func(t): UIKit.act(GameState.sim.assign_team(id, t)))
	troca.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	troca.tooltip_text = "Mudar de equipe"
	acoes.add_child(troca)
	var aumento := int(roundf(e.salary * 1.1 / 100.0) * 100)
	acoes.add_child(UIKit.button("Aumento de 10%", func(): UIKit.act(GameState.sim.set_salary(id, aumento)), "Passa a %s por mês" % UIKit.money(aumento)))
	caixa.add_child(acoes)


## Labs do maior para o menor share, com o melhor modelo de cada um.
static func ordem_placar(sim: Simulation) -> Array:
	var melhor := {}
	for m in sim.state.leaderboard:
		melhor[m.lab_id] = maxf(float(melhor.get(m.lab_id, 0.0)), float(m.capability))
	var labs := [{"id": "player", "nome": sim.state.company_name}]
	for r in RivalSystem.active_rivals(sim):
		labs.append({"id": r.id, "nome": r.name})
	for l in labs:
		var serie: Array = sim.state.share_history.get(l.id, [])
		l.share = float(serie.back()) if not serie.is_empty() else 0.0
		l.capacidade = float(melhor.get(l.id, 0.0))
	labs.sort_custom(func(a, b): return a.share > b.share or (a.share == b.share and a.capacidade > b.capacidade))
	return labs


static func placar(caixa: VBoxContainer, sim: Simulation) -> void:
	UIKit.clear(caixa)
	var labs := ordem_placar(sim)
	var linhas := labs.slice(0, PLACAR_MAX)
	# O jogador aparece sempre, mesmo fora dos primeiros.
	if not linhas.any(func(l): return l.id == "player"):
		linhas[-1] = labs.filter(func(l): return l.id == "player")[0]
	var g := Tabela.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 7)
	for t in ["", "Lab", "Capac.", "Share"]:
		g.add_child(UIKit.muted(t, 12))
	for l in linhas:
		g.add_child(LogoLab.do_lab(l.id, 22))
		var nome := UIKit.label("%dº %s" % [labs.find(l) + 1, l.nome], 14, UIKit.ACCENT if l.id == "player" else UIKit.TEXT)
		nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		g.add_child(nome)
		for texto in [UIKit.num(l.capacidade, 0) if l.capacidade > 0.0 else "-", UIKit.pct(l.share)]:
			var n := UIKit.label(texto, 14)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			g.add_child(n)
	caixa.add_child(g)
