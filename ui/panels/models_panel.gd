extends GamePanel
## Modelos: spec do próximo treino (com previsão ao vivo), treino em andamento
## e os modelos já treinados.

var _spec := {"name": "", "size_id": "", "budget_mult": 1.0, "alignment_share": 0.0, "techs": [], "focus": "generalista"}
var _estimate_box: VBoxContainer
var _train_bar: ProgressBar
var _train_label: Label


func rebuild() -> void:
	UIKit.clear(content)
	_train_bar = null
	if sim == null:
		return
	var s := sim.state

	if not s.training.is_empty():
		var tr := UIKit.card("Treino em andamento: %s" % s.training.name)
		_train_label = UIKit.label("")
		tr.add_child(_train_label)
		_train_bar = UIKit.progress(0, 1.0)
		_train_bar.custom_minimum_size.x = 600
		tr.add_child(_train_bar)
		var hints := UIKit.hbox(2)
		for term_id in ["capacidade", "seguranca", "custo_inferencia", "pf_dias"]:
			hints.add_child(UIKit.muted(Glossary.get_term(term_id).get("term", term_id), 12))
			hints.add_child(Glossary.help_button(term_id))
		tr.add_child(UIKit.wrap("Previsto: capacidade %s · segurança %s · custo de inferência %s. Mais compute de treino ou uma equipe maior encurtam o prazo, até o mínimo de %d dias do pré-treino (preparar dados, rodadas de teste e ajustes). Depois vêm %d dias de avaliação, que revelam a capacidade real." % [
			UIKit.num(s.training.capability), UIKit.num(s.training.safety), UIKit.num(s.training.inference_cost, 2), int(s.training.get("min_days", 0)), int(sim.cfg.training.eval_days)]))
		tr.add_child(hints)
		tr.add_child(UIKit.button("Cancelar treino (perde o compute gasto)", func(): UIKit.act(sim.cancel_training())))
		content.add_child(tr.get_parent())
	else:
		content.add_child(_build_spec())

	var list := UIKit.card("Modelos do lab")
	if s.models.is_empty():
		list.add_child(UIKit.muted("Nenhum modelo treinado ainda."))
	else:
		var rows := []
		for i in range(s.models.size() - 1, -1, -1):
			var m: Dictionary = s.models[i]
			var status := "na API" if m.id == s.active_model_id else ModelSystem.stage_name(m)
			if not m.launched and str(m.get("announced", "")) != "":
				status += " · anunciado"
			var action: Control = Control.new()
			if not m.launched and ModelSystem.stage(m) != "pronto":
				action = UIKit.muted("aguarde a etapa", 13)
			elif not m.launched:
				action = UIKit.hbox(6)
				action.add_child(Glossary.attach(UIKit.button("Lançar", func(): UIKit.act(sim.launch_model(m.id)), "Publica no leaderboard e passa a servir na API"), "leaderboard"))
				var vetoed := not InvestorSystem.vetoed_by(sim, "release_weights").is_empty()
				action.add_child(Glossary.attach(UIKit.button("Lançar aberto" + (" (contra o veto)" if vetoed else ""), func(): UIKit.act(sim.launch_model(m.id, true, vetoed))), "pesos_abertos"))
				var rt := ModelSystem.next_red_team_gain(sim, m)
				if rt > 0.0:
					action.add_child(UIKit.button("Red teaming (+%s seg.)" % UIKit.num(rt), func(): UIKit.act(sim.red_team_model(m.id)),
						"%d dias de testes adversariais. Mais seguro, mas o holofote cai e os rivais andam enquanto isso." % int(sim.cfg.training.red_team_days)))
				if str(m.get("announced", "")) == "":
					action.add_child(UIKit.button("Anunciar", func(): UIKit.act(sim.announce_model(m.id)),
						"Holofote agora. Lance em até %d dias para ganhar mais; atrasar custa reputação pública." % int(sim.cfg.training.announce_window_days)))
			elif m.id != s.active_model_id:
				action = UIKit.button("Pôr na API", func(): UIKit.act(sim.set_active_model(m.id)))
			rows.append([m.name, m.size_name, UIKit.num(m.capability), UIKit.num(m.safety), UIKit.num(m.inference_cost, 2),
				UIKit.date_br(m.trained), UIKit.label(status, 0, UIKit.GOOD if m.id == s.active_model_id else UIKit.TEXT), action])
		list.add_child(UIKit.table(["Nome", Glossary.label("Tamanho", "parametros", 13), Glossary.label("Capacidade", "capacidade", 13),
			Glossary.label("Segurança", "seguranca", 13), Glossary.label("Custo infer.", "custo_inferencia", 13), "Treinado em", "Status", ""], rows))
	content.add_child(list.get_parent())
	refresh_live()


func _build_spec() -> Control:
	var box := UIKit.card("Spec do próximo modelo")
	box.add_child(UIKit.wrap("Cada escolha troca uma coisa por outra: tamanho dá capacidade mas encarece treino e inferência; orçamento maior treina melhor com retorno decrescente; alinhamento desvia compute do pré-treino para segurança."))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)

	grid.add_child(UIKit.muted("Nome", 14))
	var name_edit := LineEdit.new()
	name_edit.text = _spec.name
	name_edit.placeholder_text = "%s-%d" % [sim.state.company_name.left(6), sim.state.models.size() + 1]
	name_edit.custom_minimum_size.x = 260
	name_edit.text_changed.connect(func(t): _spec.name = t)
	grid.add_child(name_edit)

	grid.add_child(Glossary.label("Tamanho", "parametros"))
	var sizes := []
	var sel := 0
	var year := sim.clock.date.year
	var available := sim.data.get_all("model_size").filter(func(z): return int(z.unlock_year) <= year)
	available.sort_custom(func(a, b): return a.params_b < b.params_b)
	if _spec.size_id == "" or available.filter(func(z): return z.id == _spec.size_id).is_empty():
		_spec.size_id = available[0].id
	for z in available:
		if z.id == _spec.size_id:
			sel = sizes.size()
		sizes.append(["%s parâmetros (%s PF-dias de referência)" % [z.name, UIKit.big(float(z.base_pflop_days))], z.id])
	grid.add_child(UIKit.option(sizes, sel, func(id): _spec.size_id = id; _update_estimate()))

	grid.add_child(Glossary.label("Orçamento de compute", "orcamento_compute"))
	var budgets := []
	var bsel := 0
	for b in sim.cfg.training.budget_options:
		if is_equal_approx(float(b), _spec.budget_mult):
			bsel = budgets.size()
		budgets.append(["%sx da referência" % UIKit.num(float(b), 1), float(b)])
	grid.add_child(UIKit.option(budgets, bsel, func(v): _spec.budget_mult = v; _update_estimate()))

	grid.add_child(Glossary.label("Alinhamento", "alinhamento"))
	var arow := UIKit.hbox()
	var slider := HSlider.new()
	slider.max_value = float(sim.cfg.training.max_alignment_share) * 100
	slider.step = 5
	slider.value = _spec.alignment_share * 100
	slider.custom_minimum_size.x = 220
	var alabel := UIKit.label(UIKit.pct(_spec.alignment_share, 0) + " do compute")
	slider.value_changed.connect(func(v): _spec.alignment_share = v / 100.0; alabel.text = UIKit.pct(v / 100.0, 0) + " do compute"; _update_estimate())
	arow.add_child(slider)
	arow.add_child(alabel)
	grid.add_child(arow)

	grid.add_child(Glossary.label("Foco", "foco_modelo"))
	var focuses := []
	var fsel := 0
	var fopen := ProductSystem.available_focuses(sim)
	if fopen.filter(func(f): return f.id == str(_spec.get("focus", ""))).is_empty():
		_spec.focus = ProductSystem.FOCUS_DEFAULT
	for f in fopen:
		if f.id == _spec.focus:
			fsel = focuses.size()
		focuses.append(["%s (%s da capacidade): %s" % [f.name, UIKit.pct(float(f.capability_mult), 0), f.description], f.id])
	grid.add_child(UIKit.option(focuses, fsel, func(id): _spec.focus = id; _update_estimate()))

	grid.add_child(Glossary.label("Técnicas de modelo", "tecnica_global_modelo"))
	var techs := ResearchSystem.model_techs(sim, sim.state.researched)
	_spec.techs = _spec.techs.filter(func(id): return id in techs)
	if techs.is_empty():
		grid.add_child(UIKit.muted("Nenhuma pesquisada ainda (ex.: RLHF, mistura de especialistas).", 14))
	else:
		var tbox := UIKit.vbox(2)
		for id in techs:
			var t := sim.data.get_item("tech", id)
			var cb := CheckBox.new()
			cb.text = "%s  (%s)" % [t.name, TechTreeView.effects_text(t)]
			cb.button_pressed = id in _spec.techs
			if Glossary.for_tech(id) != "":
				Glossary.attach(cb, Glossary.for_tech(id))
			else:
				cb.tooltip_text = Glossary.wrap_text(t.get("description", ""))
			cb.toggled.connect(func(on):
				if on and not id in _spec.techs:
					_spec.techs.append(id)
				elif not on:
					_spec.techs.erase(id)
				_update_estimate())
			tbox.add_child(cb)
		grid.add_child(tbox)
	box.add_child(grid)

	_estimate_box = UIKit.vbox(4)
	box.add_child(_estimate_box)
	box.add_child(UIKit.button("Começar treino", _on_start))
	_update_estimate()
	return box.get_parent()


func _update_estimate() -> void:
	if _estimate_box == null or not is_instance_valid(_estimate_box):
		return
	UIKit.clear(_estimate_box)
	var est := ModelSystem.estimate(sim, _spec)
	if not est.has("capability"):
		_estimate_box.add_child(UIKit.label(est.errors[0], 14, UIKit.WARN))
		return
	var best := 0.0
	for m in sim.state.leaderboard:
		best = maxf(best, m.capability)
	var eta: String = "—" if est.eta_days < 0 else UIKit.days(est.eta_days)
	_estimate_box.add_child(UIKit.wrap("Previsão: capacidade %s (melhor do mercado hoje: %s) · segurança %s · custo de inferência %s" % [
		UIKit.num(est.capability), UIKit.num(best), UIKit.num(est.safety), UIKit.num(est.inference_cost, 2)], 15, UIKit.TEXT))
	var days := maxf(est.compute_days, 0)
	var cost := ComputeSystem.monthly_cost(sim) * sim.state.training_share * days / 30.0
	var hints := UIKit.hbox(2)
	hints.add_child(UIKit.muted("Entenda:", 12))
	for term_id in ["capacidade", "seguranca", "custo_inferencia", "pf_dias", "dados_treino"]:
		hints.add_child(UIKit.muted(Glossary.get_term(term_id).get("term", term_id), 12))
		hints.add_child(Glossary.help_button(term_id))
	_estimate_box.add_child(UIKit.wrap("Compute: %s PF-dias · prazo do pré-treino: %s (mínimo de %s para esse tamanho) · custo aproximado de compute: %s" % [
		UIKit.big(est.compute_pflop_days), eta, UIKit.days(est.min_days), UIKit.money_short(cost)], 15, UIKit.TEXT))
	_estimate_box.add_child(UIKit.wrap("Depois do pré-treino: %d dias de avaliação. Antes de lançar, dá para fazer red teaming (%d dias por rodada) ou anunciar o modelo." % [
		int(sim.cfg.training.eval_days), int(sim.cfg.training.red_team_days)]))
	_estimate_box.add_child(UIKit.muted("Dados de treino: capacidade x%s · segurança %s%s pela qualidade dos dados. Compre dados na aba Estratégia." % [
		UIKit.num(float(est.get("data_factor", 1.0)), 2), "+" if DataSystem.safety_delta(sim) >= 0 else "", UIKit.num(DataSystem.safety_delta(sim))]))
	_estimate_box.add_child(hints)
	var launch_err := IdentitySystem.check_launch(sim, est)
	if launch_err != "":
		_estimate_box.add_child(UIKit.label(launch_err, 14, UIKit.WARN))
	for e in est.errors:
		_estimate_box.add_child(UIKit.label(e, 14, UIKit.WARN))


func _on_start() -> void:
	if UIKit.act(sim.start_training(_spec)):
		_spec.name = ""


func refresh_live() -> void:
	if sim == null or _train_bar == null or not is_instance_valid(_train_bar) or sim.state.training.is_empty():
		return
	var job := sim.state.training
	_train_bar.max_value = job.compute_needed
	_train_bar.value = job.compute_done
	var eta := ModelSystem.eta_days(sim)
	_train_label.text = "%s parâmetros · %s de %s PF-dias (%s) · %s" % [job.size_name, UIKit.big(job.compute_done), UIKit.big(job.compute_needed),
		UIKit.pct(job.compute_done / job.compute_needed, 0), "parado: sem compute de treino ou equipe" if eta < 0 else "faltam " + UIKit.days(eta)]
