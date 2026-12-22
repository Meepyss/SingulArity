extends GamePanel
## Pesquisa: fila, progresso e a árvore de tecnologia.

var _progress: ProgressBar
var _progress_label: Label
var _tree: TechTreeView
var _tree_scroll: ScrollContainer
var _tree_pos := Vector2i(-1, 0)  # -1 = ainda não rolou: abre no ano passado, com o atual ao lado


func rebuild() -> void:
	# Cada ação refaz a aba; sem guardar a posição, a árvore voltaria a 2017.
	if is_instance_valid(_tree_scroll):
		_tree_pos = Vector2i(_tree_scroll.scroll_horizontal, _tree_scroll.scroll_vertical)
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state

	var head := Glossary.title(UIKit.card("Pesquisa"), "pontos_pesquisa")
	head.add_child(UIKit.wrap("Clique numa técnica para colocá-la na fila (os pré-requisitos entram junto). Clicar de novo leva ao topo. Técnicas \"global\" valem para todo modelo; técnicas \"modelo\" são escolhidas na spec de cada treino e quase sempre têm um custo."))
	var hints := UIKit.hbox(2)
	for term_id in ["area_pesquisa", "projeto_pesquisa", "tecnica_global_modelo", "ramo_exclusivo", "pontos_pesquisa"]:
		hints.add_child(UIKit.muted(Glossary.get_term(term_id).get("term", term_id), 12))
		hints.add_child(Glossary.help_button(term_id))
	head.add_child(hints)
	var row := UIKit.hbox(12)
	_progress_label = UIKit.label("")
	_progress_label.custom_minimum_size.x = 640
	_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_progress_label)
	_progress = UIKit.progress(0)
	_progress.custom_minimum_size.x = 300
	row.add_child(_progress)
	head.add_child(row)

	head.add_child(UIKit.muted("Fila", 14))
	if s.research_queue.is_empty():
		head.add_child(UIKit.label("Vazia", 14, UIKit.WARN))
	else:
		var q := UIKit.hbox(6)
		for i in s.research_queue.size():
			var id: String = s.research_queue[i]
			var t := sim.data.get_item("tech", id)
			var chip := UIKit.hbox(2)
			chip.add_child(UIKit.label("%d. %s" % [i + 1, t.name], 14))
			if i > 0:
				chip.add_child(UIKit.button("↑", func(): UIKit.act(sim.prioritize_research(id)), "Levar ao topo"))
			chip.add_child(UIKit.button("✕", func(): UIKit.act(sim.dequeue_research(id)), "Tirar da fila"))
			q.add_child(chip)
		var flow := HFlowContainer.new()
		for c in q.get_children():
			q.remove_child(c)
			flow.add_child(c)
		flow.add_theme_constant_override("h_separation", 18)
		head.add_child(flow)
	content.add_child(head.get_parent())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 560
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tree = TechTreeView.new()
	_tree.tech_clicked.connect(_on_tech_clicked)
	scroll.add_child(_tree)
	content.add_child(scroll)
	_tree.build(sim)
	_tree_scroll = scroll
	if _tree_pos.x < 0:
		_tree_pos.x = int(_tree.year_x(sim.clock.date.year - 1))
	_restore_tree_scroll.call_deferred()

	var legend := UIKit.hbox(16)
	for st in [ResearchSystem.Status.DONE, ResearchSystem.Status.RESEARCHING, ResearchSystem.Status.AVAILABLE, ResearchSystem.Status.LOCKED_PREREQ, ResearchSystem.Status.LOCKED_YEAR, ResearchSystem.Status.LOCKED_BRANCH, ResearchSystem.Status.LOCKED_AREA]:
		var sw := ColorRect.new()
		sw.color = UIKit.TECH_COLORS[TechTreeView.STATUS_TOKENS[st]]
		sw.custom_minimum_size = Vector2(14, 14)
		legend.add_child(sw)
		legend.add_child(UIKit.muted(["Concluída", "Pesquisando", "Disponível", "Falta pré-requisito", "Ainda não inventada", "Ramo fechado", "Falta nível na área"][st], 13))
	content.add_child(legend)
	content.add_child(_areas_card())
	refresh_live()


## A rolagem só aceita valor depois que o conteúdo novo ganha tamanho.
func _restore_tree_scroll() -> void:
	await get_tree().process_frame
	if is_instance_valid(_tree_scroll):
		_tree_scroll.scroll_horizontal = _tree_pos.x
		_tree_scroll.scroll_vertical = _tree_pos.y


## Áreas de pesquisa: nível, experiência até o próximo e quem pesquisa nelas.
func _areas_card() -> Control:
	var card := Glossary.title(UIKit.card("Áreas de pesquisa"), "area_pesquisa")
	card.add_child(UIKit.wrap("Cada técnica concluída dá experiência à área dela. Técnicas de nível N pedem a área no nível N-1, então especializar abre técnicas profundas e deixa as outras áreas para trás. Pesquisadores da área rendem mais e aumentam a chance de sucesso; uma estrela da área conta como um nível a mais."))
	var rows := []
	for a in sim.data.get_all("research_area"):
		var level := ResearchSystem.area_level(sim, a.id)
		var eff := ResearchSystem.effective_area_level(sim, a.id)
		var xp := float(sim.state.area_xp.get(a.id, 0.0))
		var next := ResearchSystem.next_level_xp(sim, a.id)
		var bar := UIKit.progress(xp, maxf(next, 1.0))
		bar.custom_minimum_size.x = 160
		if next <= 0.0:
			bar.max_value = 1.0
			bar.value = 1.0
		var people := PeopleSystem.team(sim, "research").filter(func(e): return e.get("research_area", "") == a.id)
		var stars := people.filter(func(e): return e.get("star", false)).size()
		var name := UIKit.label(a.name)
		name.tooltip_text = a.get("description", "")
		name.mouse_filter = Control.MOUSE_FILTER_PASS
		rows.append([name, UIKit.label("%d/5%s" % [level, " (+1 estrela)" if eff > level else ""], 0, UIKit.ACCENT if level > 0 else UIKit.MUTED), bar,
			UIKit.muted("máximo" if next <= 0.0 else "%s / %s" % [UIKit.num(xp, 0), UIKit.num(next, 0)]),
			UIKit.label("%d%s" % [people.size(), " ★%d" % stars if stars > 0 else ""])])
	card.add_child(UIKit.table(["Área", "Nível", "Experiência", "", "Pesquisadores"], rows, 3))
	return card.get_parent()


func _on_tech_clicked(id: String) -> void:
	if id in sim.state.research_queue:
		UIKit.act(sim.prioritize_research(id))
		return
	var branch := IdentitySystem.branch_of(sim, id)
	if not branch.is_empty() and branch.exclusion == "lock" and IdentitySystem.branch_state(sim, branch.id) == "open":
		var closed := ", ".join(Array(branch.excludes).map(func(x): return sim.data.get_item("research_branch", x).get("name", x)))
		UIKit.confirm("Seguir pelo ramo %s?" % branch.name,
			"O primeiro dia desta pesquisa fecha de vez: %s." % closed,
			"Seguir por %s" % branch.name, func(): UIKit.act(sim.enqueue_research(id)))
		return
	UIKit.act(sim.enqueue_research(id))


func refresh_live() -> void:
	if sim == null or _progress == null:
		return
	var target := ResearchSystem.current_target(sim)
	var ppd := ResearchSystem.points_per_day(sim)
	if target == "":
		_progress_label.text = "Nada sendo pesquisado · equipe gera %s pontos/dia" % UIKit.num(ppd)
		_progress.value = 0
		return
	var t := sim.data.get_item("tech", target)
	var done: float = sim.state.research_progress.get(target, 0.0)
	var cost := ResearchSystem.cost_of(sim, target)
	_progress.max_value = cost
	_progress.value = done
	var eta := ResearchSystem.eta_days(sim)
	var tries := int(sim.state.research_attempts.get(target, 0))
	_progress_label.text = "%s: %s/%s · %s pontos/dia · %s · chance de dar certo %d%%%s" % [t.name, UIKit.num(done, 0), UIKit.num(cost, 0), UIKit.num(ppd),
		"sem equipe de pesquisa" if eta < 0 else "faltam " + UIKit.days(eta), int(roundf(100 * ResearchSystem.success_chance(sim, target))),
		" (tentativa %d)" % (tries + 1) if tries > 0 else ""]
