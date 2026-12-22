class_name ProjectSystem
extends RefCounted
## Projetos em paralelo e os produtos que saem deles. Números no bloco
## `projects` de `balance.json`; conteúdo em `data/products/` (`linhas.json`,
## `recursos.json` e `projetos_internos.json`).
##
## `state.projects`: [{id, kind, target, name, features, pace, work, done, fit_sum, started}]
##   kind "novo": target é o tipo de produto; "versao": o id do produto;
##   "interno": o projeto interno.
## `state.products`: [{id, type, name, features, quality, version, price, users,
##   served, launched, updated}] (launched vazio = pronto, esperando lançamento)
## `state.internal`: projeto interno -> nível
## Em cada pessoa: project (id do projeto, vazio = trabalha na equipe dela).
##
## Regras:
## - Quem entra num projeto para de produzir na equipe até sair ou a entrega.
##   É assim que o lab toca várias coisas ao mesmo tempo: dividindo gente.
## - Cada pessoa rende aptidão × produtividade por dia. Gente a mais ajuda cada
##   vez menos (soma × n^(expoente − 1)).
## - A qualidade vem da aptidão média de quem fez o trabalho e do ritmo.
## - Produto pronto espera o jogador lançar. Depois, os usuários seguem uma
##   logística da atratividade, como no chat, e consomem compute antes da API.
## - Produto parado envelhece: sem versão nova, perde atração todo mês.
##
## Por quê: a equipe de produto só somava um bônus. Agora o lab escolhe o que
## fazer com as pessoas, e cada produto tem nome, recursos e história.

const KINDS := ["novo", "versao", "interno"]


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.projects


# --- Pessoas ----------------------------------------------------------------------

static func squad(sim: Simulation, project_id: String) -> Array:
	return sim.state.employees.filter(func(e): return e.get("project", "") == project_id)


## Quanto a pessoa serve para projeto, de 0 a 100.
static func fit(sim: Simulation, p: Dictionary) -> float:
	var c := cfg(sim)
	return float(c.fit_engineering) * p.skills.engineering + float(c.fit_data) * p.skills.data + float(c.fit_research) * p.skills.research


static func output_per_day(sim: Simulation, project_id: String) -> float:
	return output_of(sim, squad(sim, project_id))


static func output_of(sim: Simulation, people: Array) -> float:
	if people.is_empty():
		return 0.0
	var total := 0.0
	for e in people:
		total += fit(sim, e) / 100.0 * PeopleSystem.productivity(sim, e) * AutomationSystem.output_mult(sim, e.team)
	return total * pow(people.size(), float(cfg(sim).crowd_exponent) - 1.0)


static func assign_block_reason(sim: Simulation, e: Dictionary) -> String:
	if e.team == "":
		return "Dê uma equipe à pessoa antes."
	if TeamSystem.is_leader(sim, e):
		return "Quem lidera uma equipe não entra em projeto. Escolha outro líder antes."
	return ""


## project_id vazio devolve a pessoa à equipe dela.
static func assign(sim: Simulation, person_id: String, project_id: String) -> String:
	var e := sim.state.find_by_id(sim.state.employees, person_id)
	if e.is_empty():
		return "Funcionário não encontrado."
	if project_id != "":
		if sim.state.find_by_id(sim.state.projects, project_id).is_empty():
			return "Projeto não encontrado."
		var why := assign_block_reason(sim, e)
		if why != "":
			return why
	e["project"] = project_id
	return ""


# --- Projetos ---------------------------------------------------------------------

static func available_types(sim: Simulation) -> Array:
	return sim.data.get_all("product_type").filter(func(t): return int(t.unlock_year) <= sim.clock.date.year)


static func available_features(sim: Simulation) -> Array:
	return sim.data.get_all("product_feature").filter(func(f): return int(f.unlock_year) <= sim.clock.date.year)


static func level(sim: Simulation, internal_id: String) -> int:
	return int(sim.state.internal.get(internal_id, 0))


static func feature_effect(sim: Simulation, features: Array, key: String) -> float:
	return features.reduce(func(acc, id): return acc + float(sim.data.get_item("product_feature", id).get("effects", {}).get(key, 0.0)), 0.0)


## Trabalho total de um projeto. Versão nova só paga pelos recursos que entram.
static func work_for(sim: Simulation, kind: String, target: String, features: Array, pace: String) -> float:
	var c := cfg(sim)
	var mult := float(c.paces[pace].work)
	if kind == "interno":
		return float(sim.data.get_item("internal_project", target).work) * (1.0 + float(c.internal_level_work) * _levels_paid(sim, target)) * mult
	var share := 1.0
	var added := features
	var type_id := target
	if kind == "versao":
		var product := sim.state.find_by_id(sim.state.products, target)
		type_id = product.type
		share = float(c.update_work_share)
		added = features.filter(func(f): return not f in product.features)
	for f in added:
		share += float(sim.data.get_item("product_feature", f).work)
	return float(sim.data.get_item("product_type", type_id).work) * share * mult


## O que repete sem limite não encarece a cada vez.
static func _levels_paid(sim: Simulation, internal_id: String) -> int:
	return level(sim, internal_id) if int(sim.data.get_item("internal_project", internal_id).max_level) > 0 else 0


static func start_block_reason(sim: Simulation, kind: String, target: String) -> String:
	var s := sim.state
	if not kind in KINDS:
		return "Tipo de projeto inválido."
	if s.projects.size() >= int(cfg(sim).max_active):
		return "O lab já toca %d projetos. Entregue ou cancele um antes." % s.projects.size()
	if s.projects.any(func(p): return p.kind == kind and p.target == target):
		return "Esse projeto já está em andamento."
	match kind:
		"novo":
			var t := sim.data.get_item("product_type", target)
			if t.is_empty():
				return "Produto não encontrado."
			if int(t.unlock_year) > sim.clock.date.year:
				return "Só faz sentido a partir de %d." % int(t.unlock_year)
			if s.products.any(func(p): return p.type == target):
				return "O lab já tem esse produto. Faça uma versão nova dele."
		"versao":
			var p := s.find_by_id(s.products, target)
			if p.is_empty() or p.launched == "":
				return "Só produto lançado ganha versão nova."
		"interno":
			var i := sim.data.get_item("internal_project", target)
			if i.is_empty():
				return "Projeto não encontrado."
			if int(i.max_level) > 0 and level(sim, target) >= int(i.max_level):
				return "%s já está no nível máximo." % i.name
	return ""


## spec: {kind, target, name (só "novo"), features, pace, people (ids)}.
static func start(sim: Simulation, spec: Dictionary) -> String:
	var s := sim.state
	var c := cfg(sim)
	var kind := str(spec.get("kind", ""))
	var target := str(spec.get("target", ""))
	var why := start_block_reason(sim, kind, target)
	if why != "":
		return why
	var pace := str(spec.get("pace", "normal"))
	if not c.paces.has(pace):
		return "Ritmo inválido."
	var features: Array = [] if kind == "interno" else Array(spec.get("features", [])).duplicate()
	if features.size() > int(c.max_features):
		return "Escolha até %d recursos." % int(c.max_features)
	var known := available_features(sim).map(func(f): return f.id)
	for i in features.size():
		if not features[i] in known or features.find(features[i]) != i:
			return "Recurso inválido."
	var name := ""
	match kind:
		"novo":
			name = str(spec.get("name", "")).strip_edges()
			if name == "":
				name = suggested_name(sim, target)
			if name.length() > int(c.name_max_length):
				return "Use até %d letras no nome." % int(c.name_max_length)
		"versao":
			var product := s.find_by_id(s.products, target)
			name = "%s %d" % [product.name, int(product.version) + 1]
		"interno":
			name = str(sim.data.get_item("internal_project", target).name)
	var people: Array = spec.get("people", [])
	for uid in people:
		var e := s.find_by_id(s.employees, uid)
		var blocked := assign_block_reason(sim, e) if not e.is_empty() else "Funcionário não encontrado."
		if blocked != "":
			return blocked
	var project := {"id": s.new_id("pj"), "kind": kind, "target": target, "name": name, "features": features, "pace": pace,
		"work": work_for(sim, kind, target, features, pace), "done": 0.0, "fit_sum": 0.0, "started": sim.clock.date.to_iso()}
	s.projects.append(project)
	for uid in people:
		assign(sim, uid, project.id)
	return ""


static func suggested_name(sim: Simulation, type_id: String) -> String:
	return ("%s %s" % [sim.state.company_name.split(" ")[0], sim.data.get_item("product_type", type_id).short_name]).left(int(cfg(sim).name_max_length)).strip_edges()


static func cancel(sim: Simulation, project_id: String) -> String:
	var p := sim.state.find_by_id(sim.state.projects, project_id)
	if p.is_empty():
		return "Projeto não encontrado."
	_close(sim, p)
	return ""


static func _close(sim: Simulation, p: Dictionary) -> void:
	for e in squad(sim, p.id):
		e["project"] = ""
	sim.state.projects.erase(p)


## Dias até a entrega no ritmo de hoje (-1 = ninguém trabalhando).
static func eta_days(sim: Simulation, p: Dictionary) -> int:
	var rate := output_per_day(sim, p.id)
	return ceili((float(p.work) - float(p.done)) / rate) if rate > 0.0 else -1


## Qualidade se o trabalho terminasse com a aptidão média até aqui (ou a da
## equipe de agora, antes do primeiro dia).
static func expected_quality(sim: Simulation, p: Dictionary) -> float:
	return _quality(sim, p, float(p.fit_sum) / float(p.done) if float(p.done) > 0.0 else average_fit(sim, squad(sim, p.id)))


## Aptidão média do que foi feito: a das pessoas, menos os erros do modelo da
## casa que passaram pela revisão da equipe de cada uma.
static func average_fit(sim: Simulation, people: Array) -> float:
	return people.reduce(func(acc, e): return acc + maxf(0.0, fit(sim, e) - AutomationSystem.error_points(sim, e.team)), 0.0) / maxf(1.0, people.size())


## Prazo e qualidade de um projeto que ainda não começou: {days, quality}.
static func forecast(sim: Simulation, p: Dictionary, work: float, people: Array) -> Dictionary:
	return {"days": ceili(work / maxf(output_of(sim, people), 0.001)), "quality": _quality(sim, p, average_fit(sim, people))}


static func _quality(sim: Simulation, p: Dictionary, average: float) -> float:
	var c := cfg(sim)
	var quality := clampf(float(c.quality_base) + float(c.quality_fit) * average + float(c.paces[p.pace].quality), 0.0, 100.0)
	if p.kind == "versao":
		var old := float(sim.state.find_by_id(sim.state.products, p.target).get("quality", quality))
		quality = clampf(lerpf(old, quality, float(c.update_new_share)) + float(c.update_bonus), 0.0, 100.0)
	return quality


static func tick_day(sim: Simulation) -> void:
	for p in sim.state.projects.duplicate():
		var people := squad(sim, p.id)
		if people.is_empty():
			continue
		var units := output_per_day(sim, p.id)
		p.done = float(p.done) + units
		p.fit_sum = float(p.fit_sum) + units * average_fit(sim, people)
		if p.done >= float(p.work):
			_deliver(sim, p)


static func _deliver(sim: Simulation, p: Dictionary) -> void:
	var s := sim.state
	var quality := snappedf(expected_quality(sim, p), 0.1)
	var today := sim.clock.date.to_iso()
	match p.kind:
		"novo":
			var t := sim.data.get_item("product_type", p.target)
			s.products.append({"id": s.new_id("pr"), "type": p.target, "name": p.name, "features": p.features, "quality": quality,
				"version": 1, "price": float(t.reference_price), "users": 0.0, "served": 1.0, "launched": "", "updated": today})
			sim.notify("%s ficou pronto, com qualidade %d. Escolha o preço e lance na aba Produtos." % [p.name, int(quality)], "success", true)
		"versao":
			var product := s.find_by_id(s.products, p.target)
			product.features = p.features
			product.quality = quality
			product.version = int(product.version) + 1
			product.updated = today
			sim.notify("%s chegou aos usuários, com qualidade %d." % [p.name, int(quality)], "success")
		"interno":
			var i := sim.data.get_item("internal_project", p.target)
			s.internal[p.target] = level(sim, p.target) + 1
			if float(i.spotlight) > 0.0:
				SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, float(i.spotlight) * quality / float(cfg(sim).quality_reference), i.name)
			sim.notify("Projeto entregue: %s." % i.name, "success")
	s.projects_done += 1
	_close(sim, p)


## Soma dos efeitos dos projetos internos: research_speed, training_speed, safety.
static func bonus(sim: Simulation, key: String) -> float:
	var total := 0.0
	for id in sim.state.internal:
		total += level(sim, id) * float(sim.data.get_item("internal_project", id).get("effects", {}).get(key, 0.0))
	return total


# --- Produtos ---------------------------------------------------------------------

static func live(sim: Simulation) -> Array:
	return sim.state.products.filter(func(p): return p.launched != "")


static func type_of(sim: Simulation, p: Dictionary) -> Dictionary:
	return sim.data.get_item("product_type", p.type)


static func tokens_per_user(sim: Simulation, p: Dictionary) -> float:
	return float(type_of(sim, p).tokens_m_per_user) * maxf(0.1, 1.0 + feature_effect(sim, p.features, "tokens"))


static func reserved_tokens(sim: Simulation) -> float:
	return live(sim).reduce(func(acc, p): return acc + float(p.users) * tokens_per_user(sim, p), 0.0)


static func monthly_fixed(sim: Simulation) -> int:
	return live(sim).reduce(func(acc, p): return acc + int(type_of(sim, p).monthly_fixed), 0)


static func revenue_per_user(sim: Simulation, p: Dictionary, price: float) -> float:
	return price * maxf(0.0, 1.0 + feature_effect(sim, p.features, "revenue"))


static func months_since_update(sim: Simulation, p: Dictionary) -> int:
	return sim.clock.date.months_since(SimDate.from_iso(str(p.updated)))


## Atração perdida por falta de versão nova.
static func staleness(sim: Simulation, p: Dictionary) -> float:
	var c := cfg(sim)
	return clampf((months_since_update(sim, p) - int(c.stale_from_months)) * float(c.stale_per_month), 0.0, float(c.stale_max))


static func potential_users(sim: Simulation, p: Dictionary, date: SimDate) -> float:
	var t := type_of(sim, p)
	var years := maxf(0.0, (date.year - int(t.unlock_year)) + (date.month - 1) / 12.0)
	return float(t.base_users) * pow(float(t.growth_per_year), years) * SpotlightSystem.market_mult(sim, date) * WorldSystem.demand_mult(sim, date)


## Por que o modelo na API não sustenta o produto ("" = sustenta).
static func model_gap(sim: Simulation, p: Dictionary) -> String:
	var m := sim.state.active_model()
	if m.is_empty():
		return "nenhum modelo na API"
	if float(m.capability) < float(type_of(sim, p).min_capability):
		return "precisa de modelo com capacidade %d ou mais" % int(type_of(sim, p).min_capability)
	return ""


## O que atrai e afasta gente, por motivo: [{text, value}]. A tela mostra a
## mesma conta que a simulação usa.
static func appeal_parts(sim: Simulation, p: Dictionary, price: float) -> Array:
	var c := cfg(sim)
	var t := type_of(sim, p)
	var m := sim.state.active_model()
	var elasticity := maxf(0.2, float(c.price_elasticity) + feature_effect(sim, p.features, "elasticity"))
	return [
		{"text": "Qualidade", "value": float(c.quality_weight) * (float(p.quality) - float(c.quality_reference))},
		{"text": "Modelo contra o melhor rival", "value": float(c.capability_weight) * (float(m.get("capability", 0.0)) - ProductSystem.best_rival_capability(sim))},
		{"text": "Foco do modelo", "value": float(c.focus_bonus) if str(t.focus) != "" and str(m.get("focus", "")) == str(t.focus) else 0.0},
		{"text": "Recursos", "value": feature_effect(sim, p.features, "appeal")},
		{"text": "Reputação", "value": float(c.reputation_weight) * (ReputationSystem.value(sim, "public") - 50.0)},
		{"text": "Holofote", "value": float(c.spotlight_weight) * SpotlightSystem.value(sim)},
		{"text": "Preço", "value": -elasticity * log(maxf(price, 0.01) / float(t.reference_price))},
		{"text": "Sem novidade", "value": -staleness(sim, p)},
	]


## Usuários para onde o produto caminha, com o preço dado.
static func target_users(sim: Simulation, p: Dictionary, price: float, date: SimDate) -> float:
	if model_gap(sim, p) != "":
		return 0.0
	var u := float(cfg(sim).base_utility)
	for part in appeal_parts(sim, p, price):
		u += part.value
	return potential_users(sim, p, date) * float(cfg(sim).max_share) / (1.0 + exp(-u))


static func launch_block_reason(sim: Simulation, p: Dictionary) -> String:
	if p.is_empty():
		return "Produto não encontrado."
	if p.launched != "":
		return "%s já foi lançado." % p.name
	var gap := model_gap(sim, p)
	if gap != "":
		return "Ainda não dá: %s." % gap
	var cost := int(type_of(sim, p).launch_cost)
	if cost > sim.state.cash - InfraSystem.committed(sim):
		return "Caixa insuficiente: o lançamento custa %s." % FinanceSystem.format_money(cost)
	return ""


static func launch(sim: Simulation, product_id: String, price: float) -> String:
	var p := sim.state.find_by_id(sim.state.products, product_id)
	var why := launch_block_reason(sim, p)
	if why != "":
		return why
	if price <= 0.0:
		return "O preço precisa ser positivo."
	p.price = snappedf(price, 0.5)
	p.launched = sim.clock.date.to_iso()
	p.updated = p.launched
	sim.state.month_acc.products = int(sim.state.month_acc.get("products", 0)) + int(type_of(sim, p).launch_cost)
	sim.notify("%s lançado a %s por mês." % [p.name, FinanceSystem.format_money(int(p.price))], "success")
	return ""


static func set_price(sim: Simulation, product_id: String, price: float) -> String:
	var p := sim.state.find_by_id(sim.state.products, product_id)
	if p.is_empty():
		return "Produto não encontrado."
	if price <= 0.0:
		return "O preço precisa ser positivo."
	p.price = snappedf(price, 0.5)
	return ""


## Tira do ar de vez. Quem usava reclama, na proporção do que era o produto.
static func retire(sim: Simulation, product_id: String) -> String:
	var s := sim.state
	var p := s.find_by_id(s.products, product_id)
	if p.is_empty():
		return "Produto não encontrado."
	for project in s.projects.duplicate():
		if project.kind == "versao" and project.target == product_id:
			_close(sim, project)
	if p.launched != "" and float(p.users) > 0.0:
		ReputationSystem.apply(sim, {"public": -float(cfg(sim).retire_public)}, "Encerrou %s" % p.name)
	s.products.erase(p)
	return ""


# --- Mês --------------------------------------------------------------------------

## `served`: fração do consumo de chat, contratos e produtos que o compute atende.
static func tick_products(sim: Simulation, closed: SimDate, served: float) -> void:
	var c := cfg(sim)
	var acc := sim.state.month_acc
	for p in live(sim):
		var users := float(p.users)
		acc.products = int(acc.get("products", 0)) + int(type_of(sim, p).monthly_fixed)
		if model_gap(sim, p) != "" or IncidentSystem.is_offline(sim, closed):
			users *= 1.0 - float(c.unserved_churn)
		else:
			acc.software_revenue = int(acc.get("software_revenue", 0)) \
				+ int(roundf(users * revenue_per_user(sim, p, float(p.price)) * served * FounderSystem.mult(sim, "revenue")))
			users = lerpf(target_users(sim, p, float(p.price), closed), users, float(c.inertia))
			users *= 1.0 - float(c.unserved_churn) * (1.0 - served)
			var reputation := feature_effect(sim, p.features, "reputation")
			if reputation > 0.0:
				ReputationSystem.apply(sim, {"public": reputation}, "Proteções de %s" % p.name)
		p.users = roundf(users)
		p.served = snappedf(served, 0.001)
