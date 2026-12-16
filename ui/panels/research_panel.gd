extends GamePanel
## Pesquisa: fila, progresso e a árvore de tecnologia.

var _progress: ProgressBar
var _progress_label: Label
var _tree: TechTreeView


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var s := sim.state

	var head := Glossary.title(UIKit.card("Pesquisa"), "pontos_pesquisa")
	head.add_child(UIKit.wrap("Clique numa técnica para colocá-la na fila (os pré-requisitos entram junto). Clicar de novo leva ao topo. Técnicas \"global\" valem para todo modelo; técnicas \"modelo\" são escolhidas na spec de cada treino e quase sempre têm um custo."))
	var hints := UIKit.hbox(2)
	for term_id in ["tecnica_global_modelo", "ramo_exclusivo", "pontos_pesquisa"]:
		hints.add_child(UIKit.muted(Glossary.get_term(term_id).get("term", term_id), 12))
		hints.add_child(Glossary.help_button(term_id))
	head.add_child(hints)
	var row := UIKit.hbox(12)
	_progress_label = UIKit.label("")
	_progress_label.custom_minimum_size.x = 520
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

	var legend := UIKit.hbox(16)
	for st in [ResearchSystem.Status.DONE, ResearchSystem.Status.RESEARCHING, ResearchSystem.Status.AVAILABLE, ResearchSystem.Status.LOCKED_PREREQ, ResearchSystem.Status.LOCKED_YEAR, ResearchSystem.Status.LOCKED_BRANCH]:
		var sw := ColorRect.new()
		sw.color = TechTreeView.STATUS_COLORS[st]
		sw.custom_minimum_size = Vector2(14, 14)
		legend.add_child(sw)
		legend.add_child(UIKit.muted(["Concluída", "Pesquisando", "Disponível", "Falta pré-requisito", "Ainda não inventada", "Ramo fechado"][st], 13))
	content.add_child(legend)
	refresh_live()


func _on_tech_clicked(id: String) -> void:
	if id in sim.state.research_queue:
		UIKit.act(sim.prioritize_research(id))
	else:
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
	_progress_label.text = "%s: %s/%d · %s pontos/dia · %s" % [t.name, UIKit.num(done, 0), int(cost), UIKit.num(ppd),
		"sem equipe de pesquisa" if eta < 0 else "faltam " + UIKit.days(eta)]
