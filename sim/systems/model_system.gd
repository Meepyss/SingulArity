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
##
## Ciclo de vida (ritmo base): pré-treino -> avaliação -> pronto, com red
## teaming e anúncio opcionais antes do lançamento.
## - Pré-treino: além do compute, tem prazo mínimo (preparar dados, rodadas de
##   teste, ajustes), que cresce com o tamanho. Compute a mais não encurta.
## - Avaliação: `eval_days` dias; revela a capacidade real, que pode sair até
##   `eval_noise` acima ou abaixo da prevista.
## - Red teaming (opcional, até `red_team_max` rodadas): `red_team_days` dias
##   cada, segurança sobe com retorno decrescente. Custo: tempo (o holofote cai
##   e os rivais andam).
## - Anúncio (opcional, uma vez): holofote agora; lançar dentro da janela rende
##   mais holofote, passar da janela custa reputação pública.


## spec = {name, size_id, budget_mult, alignment_share, techs: [ids de técnicas "model"], focus}
## Devolve os números previstos e "errors" (lista vazia = dá para treinar).
static func estimate(sim: Simulation, spec: Dictionary) -> Dictionary:
	var errors := []
	var size := sim.data.get_item("model_size", str(spec.get("size_id", "")))
	if size.is_empty():
		return {"errors": ["Escolha um tamanho de modelo."]}
	if int(size.unlock_year) > sim.clock.date.year:
		errors.append("O tamanho %s só fica viável em %d." % [size.name, int(size.unlock_year)])
	# Fundamentos: sem eles não há modelo de linguagem que preste.
	var missing: Array = Array(sim.cfg.training.get("required_techs", [])).filter(func(id): return not id in sim.state.researched)
	if not missing.is_empty():
		errors.append("Antes do primeiro treino, a pesquisa precisa dominar: %s." % ", ".join(missing.map(func(id): return sim.data.get_item("tech", id).get("name", id))))
	var chosen: Array = spec.get("techs", [])
	for id in chosen:
		if not id in sim.state.researched:
			errors.append("Técnica não pesquisada: %s." % sim.data.get_item("tech", id).get("name", id))
	var all_techs: Array = ResearchSystem.global_techs(sim, sim.state.researched) + chosen
	var quality := team_quality(sim)
	var scores := scores_for(sim, size, float(spec.get("budget_mult", 1.0)), float(spec.get("alignment_share", 0.0)), all_techs, quality.capability, quality.safety_skill)
	# Fase 2, só para o jogador: dados de treino e filosofia.
	var data_factor := DataSystem.capability_factor(sim, float(size.params_b))
	scores.capability = snappedf(scores.capability * data_factor * (1.0 + BetSystem.effect(sim, "capability_mult")), 0.1)
	scores.safety = snappedf(clampf(scores.safety + DataSystem.safety_delta(sim) + IdentitySystem.modifier(sim, "safety") + TalentSystem.modifier(sim, "safety") + FounderSystem.bonus(sim, "safety") - AutomationSystem.error_points(sim, "training"), 0.0, 100.0), 0.1)
	scores["data_factor"] = data_factor
	# Foco (especialização): troca capacidade geral por vantagem em produtos.
	var focus := sim.data.get_item("model_focus", str(spec.get("focus", ProductSystem.FOCUS_DEFAULT)))
	if focus.is_empty():
		errors.append("Foco de modelo desconhecido.")
	else:
		if int(focus.unlock_year) > sim.clock.date.year:
			errors.append("O foco %s só fica disponível em %d." % [focus.name, int(focus.unlock_year)])
		scores.capability = snappedf(scores.capability * float(focus.capability_mult), 0.1)
	scores["focus"] = str(spec.get("focus", ProductSystem.FOCUS_DEFAULT))

	var tpf := ComputeSystem.training_pflops(sim)
	var speed := training_speed(sim)
	var eta := -1
	var compute_days := -1
	var floor_days := min_days(sim, size)
	if tpf * speed > 0.0:
		compute_days = int(ceilf(scores.compute_pflop_days / (tpf * speed)))
		eta = maxi(compute_days, floor_days)
	if not AutomationSystem.staffed(sim, "training"):
		errors.append("Coloque pelo menos uma pessoa na equipe de treino, ou deixe-a autônoma com estações de agentes e compute interno.")
	if tpf <= 0.0:
		errors.append("Sem compute de treino: alugue GPUs e ajuste a divisão treino/inferência.")
	if LoopSystem.is_on(sim):
		errors.append("O laço de autoaperfeiçoamento ocupa a vaga de treino.")
	elif not sim.state.training.is_empty():
		errors.append("Já existe um treino em andamento.")
	scores["eta_days"] = eta
	scores["compute_days"] = compute_days
	scores["min_days"] = floor_days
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
## habilidade média) e habilidade média de segurança. Posto de agente conta
## como alguém de `automation.agent_skill` e `agent_safety`.
static func team_quality(sim: Simulation) -> Dictionary:
	var c: Dictionary = sim.cfg.training
	var members := PeopleSystem.available(sim, "training")
	var agents := AutomationSystem.units(sim, "training")
	if members.is_empty() and agents <= 0.0:
		return {"capability": float(c.team_quality_min), "safety_skill": 0.0}
	var skill := agents * float(AutomationSystem.cfg(sim).agent_skill) / 100.0
	var safety := agents * float(AutomationSystem.cfg(sim).agent_safety)
	var bonus := 0.0
	for e in members:
		skill += (0.5 * e.skills.engineering + 0.3 * e.skills.data + 0.2 * e.skills.research) / 100.0
		safety += e.skills.safety
		bonus += float(PeopleSystem.get_trait(sim, e).get("quality_bonus", 0.0))
	var n := members.size() + agents
	return {
		"capability": float(c.team_quality_min) + float(c.team_quality_range) * skill / n + bonus / n
			+ TeamSystem.focus_effect(sim, "training", "capability"),
		"safety_skill": clampf(safety / n + TeamSystem.focus_effect(sim, "training", "safety"), 0.0, 100.0),
	}


## Multiplicador de velocidade do treino: tamanho e habilidade da equipe de
## treino (cresce linear até um teto) × técnicas de infraestrutura.
## Prazo mínimo do pré-treino: cresce com o tamanho (por década de parâmetros
## acima de 100M).
static func min_days(sim: Simulation, size: Dictionary) -> int:
	var c: Dictionary = sim.cfg.training
	var decades := maxf(0.0, log(float(size.params_b) / 0.1) / log(10.0))
	return int(roundf(float(c.min_days_base) + float(c.min_days_per_decade) * decades))


static func stage(m: Dictionary) -> String:
	return str(m.get("stage", "pronto"))


static func stage_name(m: Dictionary) -> String:
	if m.launched:
		return "lançado"
	match stage(m):
		"avaliacao":
			return "em avaliação (%d dias)" % int(m.get("stage_days_left", 0))
		"red_teaming":
			return "red teaming (%d dias)" % int(m.get("stage_days_left", 0))
	return "pronto para lançar"


static func training_speed(sim: Simulation) -> float:
	var c: Dictionary = sim.cfg.training
	var members := PeopleSystem.available(sim, "training")
	var agents := AutomationSystem.units(sim, "training")
	if members.is_empty() and agents <= 0.0:
		return 0.0
	# Sem gente, a base também depende de quanto os agentes trabalham hoje.
	var base := float(c.team_efficiency_base) * (AutomationSystem.delegated(sim, "training") if members.is_empty() else 1.0)
	var eff := base + agents * float(c.team_efficiency_per_person) * float(AutomationSystem.cfg(sim).agent_skill) / 100.0
	for e in members:
		eff += float(c.team_efficiency_per_person) * (0.6 * e.skills.engineering + 0.4 * e.skills.data) / 100.0 * PeopleSystem.productivity(sim, e)
	eff = minf(eff, float(c.team_efficiency_max))
	var fx := ResearchSystem.sum_effects(sim, ResearchSystem.global_techs(sim, sim.state.researched))
	return eff * (1.0 + fx.training_speed) * TalentSystem.modifier(sim, "training_speed") * FounderSystem.mult(sim, "training_speed") * AutomationSystem.output_mult(sim, "training") \
		* (1.0 + SupplierSystem.perk(sim, "training_speed"))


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
		"focus": est.focus,
		"capability": est.capability,
		"safety": est.safety,
		"gap": AuditSystem.gap_for_new_model(sim),
		"inference_cost": est.inference_cost,
		"compute_needed": est.compute_pflop_days,
		"compute_done": 0.0,
		"started": sim.clock.date.to_iso(),
		"min_days": est.min_days,
		"days": 0,
	}
	return ""


## Cancelar perde todo o compute já gasto. É um custo afundado de propósito.
static func cancel_training(sim: Simulation) -> String:
	if sim.state.training.is_empty():
		return "Nenhum treino em andamento."
	sim.notify("Treino de %s cancelado." % sim.state.training.name, "warning")
	if LoopSystem.is_on(sim):
		LoopSystem.stop(sim)
	sim.state.training = {}
	return ""


static func tick_day(sim: Simulation) -> void:
	_tick_stages(sim)
	var job: Dictionary = sim.state.training
	if job.is_empty():
		return
	job.days = int(job.get("days", 0)) + 1
	job.compute_done = minf(job.compute_done + ComputeSystem.training_pflops(sim) * training_speed(sim), job.compute_needed)
	if job.compute_done < job.compute_needed or int(job.days) < int(job.get("min_days", 0)):
		return
	var c: Dictionary = sim.cfg.training
	var model := {
		"id": sim.state.new_id("m"),
		"lab_id": "player",
		"name": job.name,
		"size_name": job.size_name,
		"capability": job.capability,
		"safety": job.safety,
		"gap": float(job.get("gap", 0.0)),
		"inference_cost": job.inference_cost,
		"techs": job.techs,
		"focus": str(job.get("focus", ProductSystem.FOCUS_DEFAULT)),
		"trained": sim.clock.date.to_iso(),
		"launched": false,
		"launch_date": "",
		"stage": "avaliacao",
		"stage_days_left": int(c.eval_days),
		"expected_capability": job.capability,
		"red_team_rounds": 0,
		"announced": "",
		"announce_days": 0,
		"generation": int(job.get("generation", 0)),
	}
	sim.state.models.append(model)
	sim.state.training = {}
	# A cultura só anda com treino concluído: começar e cancelar não conta.
	TalentSystem.on_training_done(sim, float(job.get("alignment_share", 0.0)))
	sim.notify("Pré-treino concluído: %s. Avaliação em andamento por %d dias; a capacidade real pode sair até %d%% acima ou abaixo da prevista (%s)." % [
		model.name, int(c.eval_days), int(100 * float(c.eval_noise if LoopSystem.generation_of(model) == 0 else LoopSystem.cfg(sim).eval_noise)), Simulation.fmt(model.capability)], "success", true)


## Avança as etapas dos modelos ainda não lançados e cobra anúncios vencidos.
static func _tick_stages(sim: Simulation) -> void:
	var c: Dictionary = sim.cfg.training
	for m in sim.state.models:
		if m.launched:
			continue
		if str(m.get("announced", "")) != "":
			m.announce_days = int(m.get("announce_days", 0)) + 1
			if int(m.announce_days) == int(c.announce_window_days):
				var applied := ReputationSystem.apply(sim, {"public": -float(c.announce_penalty_public)}, "Anúncio de %s não cumprido" % m.name)
				sim.notify("%s foi anunciado há %d dias e ainda não saiu. A imprensa cobra (%s)." % [m.name, int(c.announce_window_days), ReputationSystem.describe(applied)], "warning", true)
		var left := int(m.get("stage_days_left", 0))
		if left <= 0:
			continue
		m.stage_days_left = left - 1
		if left - 1 > 0:
			continue
		match stage(m):
			"avaliacao":
				var noise := float(c.eval_noise if LoopSystem.generation_of(m) == 0 else LoopSystem.cfg(sim).eval_noise)
				var factor := 1.0 + sim.rng.stream("training").randf_range(-noise, noise)
				m.capability = snappedf(float(m.capability) * factor, 0.1)
				m.stage = "pronto"
				var verdict := "acima" if factor >= 1.0 else "abaixo"
				sim.notify("Avaliação de %s concluída: capacidade %s, %s da prevista (%s). Pronto para red teaming, anúncio ou lançamento." % [
					m.name, Simulation.fmt(m.capability), verdict, Simulation.fmt(float(m.get("expected_capability", m.capability)))], "success", true)
				AuditSystem.on_evaluated(sim, m)
				LoopSystem.on_evaluated(sim, m)
			"red_teaming":
				var gain := float(c.red_team_safety) * pow(float(c.red_team_decay), int(m.red_team_rounds) - 1) * AuditSystem.red_team_mult(sim)
				m.safety = snappedf(minf(100.0, float(m.safety) + gain), 0.1)
				m.stage = "pronto"
				sim.notify("Red teaming de %s concluído: segurança %s (+%s)." % [m.name, Simulation.fmt(m.safety), Simulation.fmt(gain)], "success", true)


## Ganho de segurança da próxima rodada de red teaming (0 = acabou).
static func next_red_team_gain(sim: Simulation, m: Dictionary) -> float:
	var c: Dictionary = sim.cfg.training
	if int(m.get("red_team_rounds", 0)) >= int(c.red_team_max):
		return 0.0
	return float(c.red_team_safety) * pow(float(c.red_team_decay), int(m.get("red_team_rounds", 0))) * AuditSystem.red_team_mult(sim)


static func red_team(sim: Simulation, model_id: String) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty():
		return "Modelo não encontrado."
	if m.launched:
		return "Red teaming é antes do lançamento."
	if stage(m) != "pronto":
		return "%s ainda está %s." % [m.name, stage_name(m)]
	if next_red_team_gain(sim, m) <= 0.0:
		return "%s já passou por %d rodadas de red teaming." % [m.name, int(sim.cfg.training.red_team_max)]
	m.red_team_rounds = int(m.get("red_team_rounds", 0)) + 1
	m.stage = "red_teaming"
	m.stage_days_left = int(sim.cfg.training.red_team_days)
	sim.notify("Red teaming de %s começou: %d dias, segurança prevista +%s." % [m.name, int(m.stage_days_left), Simulation.fmt(next_red_team_gain(sim, m) / float(sim.cfg.training.red_team_decay))], "info")
	return ""


static func announce(sim: Simulation, model_id: String) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty():
		return "Modelo não encontrado."
	if m.launched:
		return "%s já foi lançado." % m.name
	if str(m.get("announced", "")) != "":
		return "%s já foi anunciado." % m.name
	m.announced = sim.clock.date.to_iso()
	m.announce_days = 0
	SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, float(SpotlightSystem.gains(sim).announce), "Anúncio de %s" % m.name)
	sim.notify("%s anunciado. Lance em até %d dias para cumprir a promessa." % [m.name, int(sim.cfg.training.announce_window_days)], "info")
	return ""


## Andamento do pré-treino, de 0 a 1. Ele acaba quando o compute E o prazo
## mínimo se completam, então vale o mais atrasado dos dois.
static func progress(job: Dictionary) -> float:
	var by_compute := float(job.compute_done) / maxf(float(job.compute_needed), 0.001)
	var by_time := float(job.get("days", 0)) / maxf(float(job.get("min_days", 0)), 1.0) if int(job.get("min_days", 0)) > 0 else 1.0
	return clampf(minf(by_compute, by_time), 0.0, 1.0)


## O compute já bastou e só falta o prazo mínimo: mais GPUs não aceleram.
static func compute_pronto(job: Dictionary) -> bool:
	return float(job.compute_done) >= float(job.compute_needed)


## PFLOPS de treino que terminam o compute junto com o prazo mínimo. Acima disso,
## compute a mais não adianta o modelo. INF = o prazo já passou ou não há quem treine.
static func pflops_for_deadline(sim: Simulation) -> float:
	var job: Dictionary = sim.state.training
	if job.is_empty() or compute_pronto(job):
		return 0.0
	var pace := training_speed(sim) * (int(job.get("min_days", 0)) - int(job.get("days", 0)))
	return (float(job.compute_needed) - float(job.compute_done)) / pace if pace > 0.0 else INF


## Dias até o fim do treino atual (-1 = parado), no ritmo de hoje ou com `pflops`.
static func eta_days(sim: Simulation, pflops: float = -1.0) -> int:
	var job: Dictionary = sim.state.training
	var rate := (ComputeSystem.training_pflops(sim) if pflops < 0.0 else pflops) * training_speed(sim)
	if job.is_empty() or rate <= 0.0:
		return -1
	var by_compute := int(ceilf((job.compute_needed - job.compute_done) / rate))
	return maxi(by_compute, int(job.get("min_days", 0)) - int(job.get("days", 0)))


## Lançar publica o modelo no leaderboard e passa a servi-lo na API.
static func launch(sim: Simulation, model_id: String, open_weights: bool = false, override: bool = false) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty():
		return "Modelo não encontrado."
	if m.launched:
		return set_active(sim, model_id)
	if stage(m) != "pronto":
		return "%s ainda está %s." % [m.name, stage_name(m)]
	var err := IdentitySystem.check_launch(sim, m)
	if err != "":
		return err
	if open_weights:
		err = InvestorSystem.veto_check(sim, "release_weights", false)
		if err != "" and not override:
			return err
	m.launched = true
	m.launch_date = sim.clock.date.to_iso()
	BetSystem.on_launch(sim, m)
	var previous_best := SpotlightSystem.best_capability(sim)
	MarketSystem.publish(sim, m, sim.state.company_name)
	sim.state.active_model_id = model_id
	sim.notify("%s lançado e servindo na API." % m.name, "success")
	SpotlightSystem.on_launch(sim, SpotlightSystem.PLAYER, m, previous_best)
	SpotlightSystem.check_milestones(sim, SpotlightSystem.PLAYER, m)
	if str(m.get("announced", "")) != "" and int(m.get("announce_days", 0)) < int(sim.cfg.training.announce_window_days):
		SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, float(SpotlightSystem.gains(sim).announce_kept), "Entregou o que anunciou: %s" % m.name)
	IdentitySystem.on_launch(sim, m, open_weights)
	TalentSystem.on_launch(sim, m)
	TeamSystem.on_launch(sim)
	FounderSystem.gain_xp(sim, "engenharia", "launch")
	RivalSystem.on_player_launch(sim, m)
	if open_weights:
		OpennessSystem.release_weights(sim, model_id, override)
	return ""


static func set_active(sim: Simulation, model_id: String) -> String:
	var m := sim.state.get_model(model_id)
	if m.is_empty() or not m.launched:
		return "Só modelos lançados podem ir para a API."
	sim.state.active_model_id = model_id
	return ""
