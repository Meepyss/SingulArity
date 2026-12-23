class_name DataSystem
extends RefCounted
## Dados de treino como recurso: quantidade (bilhões de tokens) e qualidade (0 a 1).
##
## Fontes em data/strategy/fontes_de_dados.json, cada uma com um trade-off:
## - pública: grátis e segura, mas pequena (cresce devagar com o tempo);
## - web: barata e farta, qualidade baixa e risco de processo a partir de 2020;
## - licenciada: cara e limitada por mês, qualidade alta, sem risco;
## - sintética: barata, mas exige um modelo lançado bom e a qualidade acompanha
##   a capacidade dele.
## Dados não são consumidos pelo treino: o estoque vale para todos os modelos.
## Por quê: é como funciona na prática (o mesmo corpus serve várias rodadas) e
## deixa a decisão em "quanto e de onde", não em microgestão por modelo.
##
## Efeito no modelo (só do jogador; os rivais equivalem a fator 1):
##   cobertura = min(1, tokens / (tokens_per_param × parâmetros))   (Chinchilla)
##   nota      = √cobertura × (0,4 + 0,6 × qualidade)
##   fator     = factor_min + factor_range × nota   (0,85 a 1,15 no padrão)
## A capacidade prevista é multiplicada pelo fator, e a segurança ganha ou perde
## um pouco conforme a qualidade (dado sujo ensina coisa ruim).


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.data


static func public_btokens(sim: Simulation, date: SimDate = null) -> float:
	var d := date if date != null else sim.clock.date
	var years := (d.year - sim.clock.start_date.year) + (d.month - 1) / 12.0
	return float(cfg(sim).public_btokens_start) * pow(float(cfg(sim).public_growth_per_year), years)


## Estoque por fonte, incluindo a pública: [{source, btokens, quality}].
static func stock(sim: Simulation) -> Array:
	var out := []
	for src in sim.data.get_all("data_source"):
		if src.kind == "public":
			out.append({"source": src, "btokens": public_btokens(sim), "quality": float(src.quality)})
		elif sim.state.data_stock.has(src.id):
			var st: Dictionary = sim.state.data_stock[src.id]
			if float(st.btokens) > 0.0:
				out.append({"source": src, "btokens": float(st.btokens), "quality": float(st.quality)})
	return out


static func total_btokens(sim: Simulation) -> float:
	var total := 0.0
	for row in stock(sim):
		total += row.btokens
	return total


## Qualidade média ponderada pelo volume.
static func avg_quality(sim: Simulation) -> float:
	var total := 0.0
	var weighted := 0.0
	for row in stock(sim):
		total += row.btokens
		weighted += row.btokens * row.quality
	return weighted / total if total > 0.0 else 0.0


static func needed_btokens(sim: Simulation, params_b: float) -> float:
	return params_b * float(cfg(sim).tokens_per_param)


static func capability_factor(sim: Simulation, params_b: float) -> float:
	var c := cfg(sim)
	var coverage := clampf(total_btokens(sim) / maxf(needed_btokens(sim, params_b), 0.001), 0.0, 1.0)
	var score := sqrt(coverage) * (0.4 + 0.6 * avg_quality(sim))
	return float(c.factor_min) + float(c.factor_range) * score


static func safety_delta(sim: Simulation) -> float:
	var c := cfg(sim)
	return (avg_quality(sim) - float(c.quality_safety_pivot)) * float(c.quality_safety_weight)


static func best_launched_capability(sim: Simulation) -> float:
	var best := 0.0
	for m in sim.state.models:
		if m.launched:
			best = maxf(best, float(m.capability))
	return best


## Qualidade do que a fonte entrega hoje (a sintética depende do seu modelo).
static func source_quality(sim: Simulation, src: Dictionary) -> float:
	if src.kind == "synthetic":
		return minf(float(src.quality), best_launched_capability(sim) * float(cfg(sim).synthetic_quality_per_capability))
	return float(src.quality)


static func bought_this_month(sim: Simulation, source_id: String) -> float:
	return float(sim.state.data_bought_month.get(source_id, 0.0))


static func available_this_month(sim: Simulation, src: Dictionary) -> float:
	return maxf(0.0, float(src.max_btokens_per_month) - bought_this_month(sim, src.id))


## Previsão de uma compra: {cost, quality, errors}.
static func quote(sim: Simulation, source_id: String, btokens: float) -> Dictionary:
	var src := sim.data.get_item("data_source", source_id)
	if src.is_empty():
		return {"cost": 0, "quality": 0.0, "errors": ["Fonte de dados não encontrada."]}
	var errors := []
	if src.kind == "public":
		errors.append("Os dados públicos já estão no estoque de todo lab.")
	if int(src.unlock_year) > sim.clock.date.year:
		errors.append("%s só fica disponível em %d." % [src.name, int(src.unlock_year)])
	var need_cap := float(src.get("requires_capability", 0.0))
	if best_launched_capability(sim) < need_cap:
		errors.append("%s exige um modelo lançado com capacidade %d ou mais." % [src.name, int(need_cap)])
	if btokens <= 0.0:
		errors.append("Escolha uma quantidade positiva.")
	elif btokens > available_this_month(sim, src) + 0.001:
		errors.append("Este mês só dá para comprar mais %s bi de tokens de %s." % [Simulation.fmt(available_this_month(sim, src), 0), src.name])
	var cost := int(roundf(btokens * float(src.cost_per_btoken) * (1.0 - ThresholdSystem.data_discount(sim, src.kind))))
	# Compras do mês só saem do caixa no fechamento: desconta o que já foi comprometido.
	var committed := int(sim.state.month_acc.get("data", 0))
	if cost > sim.state.cash - committed:
		errors.append("Caixa insuficiente.")
	return {"cost": cost, "quality": source_quality(sim, src), "errors": errors}


## Compra dados. O custo entra na DRE do mês (linha "Dados de treino").
static func buy(sim: Simulation, source_id: String, btokens: float) -> String:
	var q := quote(sim, source_id, btokens)
	if not q.errors.is_empty():
		return q.errors[0]
	var s := sim.state
	var src := sim.data.get_item("data_source", source_id)
	var st: Dictionary = s.data_stock.get_or_add(source_id, {"btokens": 0.0, "quality": 0.0})
	var total := float(st.btokens) + btokens
	st.quality = (float(st.btokens) * float(st.quality) + btokens * float(q.quality)) / total
	st.btokens = total
	s.data_bought_month[source_id] = bought_this_month(sim, source_id) + btokens
	s.month_acc["data"] = int(s.month_acc.get("data", 0)) + int(q.cost)
	var rep: Dictionary = src.get("acquire_reputation_per_100b", {})
	var applied := {}
	if not rep.is_empty():
		var scaled := {}
		for axis in rep:
			scaled[axis] = float(rep[axis]) * btokens / 100.0
		applied = ReputationSystem.apply(sim, scaled, "Compra de dados (%s)" % src.name)
	var extra := ReputationSystem.describe(applied)
	sim.notify("Compra de %s bi de tokens (%s) por %s.%s" % [Simulation.fmt(btokens, 0), src.name, FinanceSystem.format_money(q.cost), (" Reputação: %s." % extra) if extra != "" else ""], "info")
	return ""


## Chance de processo no mês para uma fonte, dado o estoque guardado.
static func lawsuit_chance(sim: Simulation, src: Dictionary, date: SimDate) -> float:
	var risk := float(src.legal_risk_per_100b)
	if risk <= 0.0 or date.year < int(src.get("risk_from_year", 0)):
		return 0.0
	var held := float(sim.state.data_stock.get(src.id, {}).get("btokens", 0.0))
	if held <= 0.0:
		return 0.0
	var p := 1.0 - pow(1.0 - risk, held / 100.0)
	return clampf(p * ReputationSystem.legal_risk_mult(sim) * IdentitySystem.modifier(sim, "lawsuit_risk") * FounderSystem.mult(sim, "lawsuit_risk") * (1.0 + SupplierSystem.perk(sim, "lawsuit_risk")), 0.0, 1.0)


## Fechamento do mês: zera as cotas de compra e sorteia processos. Custos de
## processo entram na DRE do mês que está fechando.
static func tick_month(sim: Simulation, closed: SimDate) -> void:
	var s := sim.state
	s.data_bought_month = {}
	var rng := sim.rng.stream("legal")
	for src in sim.data.get_all("data_source"):
		var p := lawsuit_chance(sim, src, closed)
		if p <= 0.0 or rng.randf() >= p:
			continue
		var cost := rng.randi_range(int(src.get("lawsuit_cost_min", 0)), int(src.get("lawsuit_cost_max", 0)))
		var st: Dictionary = s.data_stock[src.id]
		var purged := float(st.btokens) * float(cfg(sim).lawsuit_purge_fraction)
		st.btokens = float(st.btokens) - purged
		s.month_acc["legal"] = int(s.month_acc.get("legal", 0)) + cost
		var applied := ReputationSystem.apply(sim, src.get("lawsuit_reputation", {}), "Processo sobre %s" % src.name)
		PressSystem.report(sim, "lawsuit", {"lab": sim.state.company_name, "source": src.name})
		s.lawsuits.append({"date": closed.to_year_month(), "source_id": src.id, "cost": cost, "purged_btokens": purged})
		sim.notify("Processo por direitos autorais sobre %s: acordo de %s e ordem para apagar %s bi de tokens (%s)." % [src.name, FinanceSystem.format_money(cost), Simulation.fmt(purged, 0), ReputationSystem.describe(applied)], "error")
