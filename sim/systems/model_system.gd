class_name ModelSystem
extends RefCounted
## Spec, treino e lançamento de modelos.
##
## A mesma fórmula de scores vale para o jogador e para os rivais: o
## leaderboard só é justo se todo mundo joga pelas mesmas regras.
##
## Escolhas da spec e o custo de cada uma:
## - Tamanho: mais capacidade, mas treino e inferência mais caros.
## - Orçamento (0,5x a 4x do compute de referência do tamanho): treinar mais
##   rende capacidade com retorno decrescente (log2).
## - Fração de alinhamento (0 a 30%): desvia compute do pré-treino para
##   segurança. Mais seguro, menos capaz.
## - Técnicas de modelo: cada uma com bônus e custo próprios (dados em JSON).


## spec = {name, size_id, budget_mult, alignment_share, techs: [ids de técnicas "model"]}
## Devolve os números previstos e "errors" (lista vazia = dá para treinar).
static func estimate(sim: Simulation, spec: Dictionary) -> Dictionary:
	var errors := []
	var size := sim.data.get_item("model_size", str(spec.get("size_id", "")))
	if size.is_empty():
		return {"errors": ["Escolha um tamanho de modelo."]}
	if int(size.unlock_year) > sim.clock.date.year:
		errors.append("O tamanho %s só fica viável em %d." % [size.name, int(size.unlock_year)])
	var chosen: Array = spec.get("techs", [])
	for id in chosen:
		if not id in sim.state.researched:
			errors.append("Técnica não pesquisada: %s." % sim.data.get_item("tech", id).get("name", id))
	var all_techs: Array = ResearchSystem.global_techs(sim, sim.state.researched) + chosen
	var quality := team_quality(sim)
	var scores := scores_for(sim, size, float(spec.get("budget_mult", 1.0)), float(spec.get("alignment_share", 0.0)), all_techs, quality.capability, quality.safety_skill)
	# Fase 2, só para o jogador: dados de treino e filosofia.
	var data_factor := DataSystem.capability_factor(sim, float(size.params_b))
	scores.capability = snappedf(scores.capability * data_factor, 0.1)
	scores.safety = snappedf(clampf(scores.safety + DataSystem.safety_delta(sim) + IdentitySystem.modifier(sim, "safety"), 0.0, 100.0), 0.1)
	scores["data_factor"] = data_factor

	var tpf := ComputeSystem.training_pflops(sim)
	var speed := training_speed(sim)
	var eta := -1
	if tpf * speed > 0.0:
		eta = int(ceilf(scores.compute_pflop_days / (tpf * speed)))
	if PeopleSystem.team(sim, "training").is_empty():
		errors.append("Coloque pelo menos uma pessoa na equipe de treino.")
	if tpf <= 0.0:
		errors.append("Sem compute de treino: alugue GPUs e ajuste a divisão treino/inferência.")
	if not sim.state.training.is_empty():
		errors.append("Já existe um treino em andamento.")
	scores["eta_days"] = eta
	scores["errors"] = errors
	return scores


## Fórmula central. `team_mult` multiplica a capacidade; `team_safety` é a
## habilidade média de segurança (0 a 100) de quem treina.
static func scores_for(sim: Simulation, size: Dictionary, budget_mult: float, alignment_share: float,
		techs: Array, team_mult: float, team_safety: float) -> Dictionary:
	var c: Dictionary = sim.cfg.training
	alignment_share = clampf(alignment_share, 0.0, float(c.max_alignment_share))
	var fx := ResearchSystem.sum_effects(sim, techs)
	var effective_budget := maxf(budget_mult * (1.0 - alignment_share), 0.05)
	var size_term := float(c.size_weight) * log(float(size.params_b) / 0.1 + 1.0) / log(10.0)
	var budget_term := float(c.budget_weight) * log(effective_budget) / log(2.0)
	var capability := maxf(1.0, (float(c.base_capability) + size_term + budget_term + fx.capability) * team_mult)
	var safety := clampf(float(c.safety_base) + fx.safety + float(c.team_safety_weight) * team_safety
		+ float(c.alignment_safety_weight) * alignment_share, 0.0, 100.0)
	var inference := float(size.inference_cost) * maxf(0.1, 1.0 + fx.inference)
	var compute := float(size.base_pflop_days) * budget_mult * maxf(0.5, 1.0 + fx.train_cost)
	return {
		"capability": snappedf(capability, 0.1),
		"safety": snappedf(safety, 0.1),
		"inference_cost": snappedf(inference, 0.001),
		"compute_pflop_days": compute,
	}


## Qualidade da equipe de treino: capacidade (multiplicador 0,8 a 1,2 pela
## habilidade média) e habilidade média de segurança.
static func team_quality(sim: Simulation) -> Dictionary:
	var c: Dictionary = sim.cfg.training
	var members := PeopleSystem.team(sim, "training")
	if members.is_empty():
		return {"capability": float(c.team_quality_min), "safety_skill": 0.0}
	var skill := 0.0
	var safety := 0.0
	var bonus := 0.0
	for e in members:
		skill += (0.5 * e.skills.engineering + 0.3 * e.skills.data + 0.2 * e.skills.research) / 100.0
		safety += e.skills.safety
		bonus += float(PeopleSystem.get_trait(sim, e).get("quality_bonus", 0.0))
	var n := float(members.size())
	return {
		"capability": float(c.team_quality_min) + float(c.team_quality_range) * skill / n + bonus / n,
		"safety_skill": safety / n,
	}


## Multiplicador de velocidade do treino: tamanho e habilidade da equipe de
## treino (cresce linear até um teto) × técnicas de infraestrutura.
static func training_speed(sim: Simulation) -> float:
	var c: Dictionary = sim.cfg.training
	var members := PeopleSystem.team(sim, "training")
	if members.is_empty():
		return 0.0
	var eff := float(c.team_efficiency_base)
	for e in members:
		eff += float(c.team_efficiency_per_person) * (0.6 * e.skills.engineering + 0.4 * e.skills.data) / 100.0 * PeopleSystem.productivity(sim, e)
	eff = minf(eff, float(c.team_efficiency_max))
	var fx := ResearchSystem.sum_effects(sim, ResearchSystem.global_techs(sim, sim.state.researched))
	return eff * (1.0 + fx.training_speed)


# --- Ações do jogador -------------------------------------------------------

static func start_training(sim: Simulation, spec: Dictionary) -> String:
	var est := estimate(sim, spec)
	if not est.errors.is_empty():
		return est.errors[0]
	var size := sim.data.get_item("model_size", spec.size_id)
	var name := str(spec.get("name", "")).strip_edges()
	if name == "":
		name = "%s-%d" % [sim.state.company_name.left(6), sim.state.models.size() + 1]
	# Os scores ficam travados no início: mexer na equipe depois muda só a velocidade.
	sim.state.training = {
		"name": name,
		"size_id": spec.size_id,
		"size_name": size.name,
		"budget_mult": float(spec.get("budget_mult", 1.0)),
		"alignment_share": float(spec.get("alignment_share", 0.0)),
		"techs": Array(spec.get("techs", [])).duplicate(),
		"capability": est.capability,
		"safety": est.safety,
		"inference_cost": est.inference_cost,
		"compute_needed": est.compute_pflop_days,
		"compute_done": 0.0,
		"started": sim.clock.date.to_iso(),
	}
	return ""


## Cancelar perde todo o compute já gasto. É um custo afundado de propósito.
static func cancel_training(sim: Simulation) -> String:
	if sim.state.training.is_empty():
		return "Nenhum treino em andamento."
	sim.notify("Treino de %s cancelado." % sim.state.training.name, "warning")
	sim.state.training = {}
	return ""


static func tick_day(sim: Simulation) -> void:
	var job: Dictionary = sim.state.training
	if job.is_empty():
		return
	job.compute_done += ComputeSystem.training_pflops(sim) * training_speed(sim)
	if job.compute_done < job.compute_needed:
		return
	var model := {
		"id": sim.state.new_id("m"),
		"lab_id": "player",
		"name": job.name,
		"size_name": job.size_name,
		"capability": job.capability,
		"safety": job.safety,
		"inference_cost": job.inference_cost,
		"techs": job.techs,
		"trained": sim.clock.date.to_iso(),
		"launched": false,
		"launch_date": "",
	}
	sim.state.models.append(model)
	sim.state.training = {}
	sim.notify("Treino concluído: %s (capacidade %s, segurança %s). Lance na aba Modelos." % [model.name, Simulation.fmt(model.capability), Simulation.fmt(model.safety)], "success")


## Dias até o fim do treino atual no ritmo de hoje (-1 = parado).
static func eta_days(sim: Simulation) -> int:
	var job: Dictionary = sim.state.training
	var rate := ComputeSystem.training_pflops(sim) * training_speed(sim)
	if job.is_empty() or rate <= 0.0:
		return -1
	return int(ceilf((job.compute_needed - job.compute_done) / rate))


## Lançar publica o modelo no leaderboard e passa a servi-lo na API.
static func launch(sim: Simulation, model_id: String, open_weights: bool = false, override: bool = false) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty():
		return "Modelo não encontrado."
	if m.launched:
		return set_active(sim, model_id)
	var err := IdentitySystem.check_launch(sim, m)
	if err != "":
		return err
	if open_weights:
		err = InvestorSystem.veto_check(sim, "release_weights", false)
		if err != "" and not override:
			return err
	m.launched = true
	m.launch_date = sim.clock.date.to_iso()
	var previous_best := SpotlightSystem.best_capability(sim)
	MarketSystem.publish(sim, m, sim.state.company_name)
	sim.state.active_model_id = model_id
	sim.notify("%s lançado e servindo na API." % m.name, "success")
	SpotlightSystem.on_launch(sim, SpotlightSystem.PLAYER, m, previous_best)
	SpotlightSystem.check_milestones(sim, SpotlightSystem.PLAYER, m)
	IdentitySystem.on_launch(sim, m, open_weights)
	RivalSystem.on_player_launch(sim, m)
	if open_weights:
		OpennessSystem.release_weights(sim, model_id, override)
		if m.get("open_weights", false):
			SpotlightSystem.on_open_weights(sim, SpotlightSystem.PLAYER, m.name)
	return ""


static func set_active(sim: Simulation, model_id: String) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty() or not m.launched:
		return "Só modelos lançados podem ir para a API."
	sim.state.active_model_id = model_id
	return ""
