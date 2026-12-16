class_name ReputationSystem
extends RefCounted
## Reputação em três eixos, de 0 a 100: público, comunidade científica e governo.
##
## Cada eixo pesa num lugar diferente, para nenhuma escolha agradar a todos:
## - público: utilidade no mercado (clientes preferem um lab confiável);
## - científico: chance de candidatos estrela (talento);
## - governo: risco de processos e requisito para o IPO.
## Todo mês cada eixo anda um pouco em direção a 50 (`drift_per_month`). Por
## quê: reputação precisa ser mantida, senão uma decisão de 2018 valeria para
## sempre. Custo: o jogador precisa repetir boas ações para ficar no topo.

const AXES := ["public", "scientific", "government"]
const NAMES := {"public": "Público", "scientific": "Comunidade científica", "government": "Governo"}


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.reputation


static func init(sim: Simulation) -> void:
	sim.state.reputation = {}
	for axis in AXES:
		sim.state.reputation[axis] = float(cfg(sim).start.get(axis, cfg(sim).baseline))


static func value(sim: Simulation, axis: String) -> float:
	return float(sim.state.reputation.get(axis, cfg(sim).baseline))


## Aplica variações. Ganhos (deltas positivos) passam pelo multiplicador da
## filosofia; perdas não, para a filosofia não virar escudo. Devolve o que
## realmente mudou, já com o limite de 0 a 100.
##
## Memória e assimetria (etapa 6 do plano de ritmo):
## - toda variação entra no histórico com a causa (`source`);
## - ganhar é lento perto do topo: o ganho encolhe conforme o eixo sobe;
## - perder é rápido, e uma perda grande deixa uma cicatriz: um teto abaixo de
##   100 que só some com o tempo.
## Reputação guardada com 4 casas: o valor sobrevive igual ao JSON do save, e
## um jogo carregado segue idêntico ao que continuou rodando.
const PRECISION := 0.0001


static func apply(sim: Simulation, deltas: Dictionary, source: String = "Outros") -> Dictionary:
	var c := cfg(sim)
	var gains: Dictionary = IdentitySystem.current(sim).get("reputation_gain", {})
	var applied := {}
	for axis in deltas:
		if not axis in AXES:
			continue
		var d := float(deltas[axis])
		var before := value(sim, axis)
		if d > 0.0:
			d *= float(gains.get(axis, 1.0)) * (1.0 - before / 100.0 * float(c.gain_diminishing))
		elif -d >= float(c.scar_threshold):
			_add_scar(sim, axis, -d * float(c.scar_share), source)
		var after := clampf(before + d, 0.0, ceiling(sim, axis))
		if d > 0.0 and after < before:
			after = before
		after = snappedf(after, PRECISION)
		sim.state.reputation[axis] = after
		applied[axis] = after - before
		if absf(after - before) >= 0.05:
			_log(sim, axis, after - before, source)
	ThresholdSystem.check(sim)
	return applied


static func _log(sim: Simulation, axis: String, delta: float, source: String) -> void:
	var log: Array = sim.state.reputation_log
	log.append({"date": sim.clock.date.to_iso(), "axis": axis, "delta": snappedf(delta, 0.1), "source": source})
	while log.size() > int(cfg(sim).log_size):
		log.pop_front()


static func _add_scar(sim: Simulation, axis: String, amount: float, source: String) -> void:
	sim.state.reputation_scars.append({"axis": axis, "amount": snappedf(amount, 0.1), "source": source,
		"date": sim.clock.date.to_iso()})


## Teto atual do eixo: 100 menos as cicatrizes abertas.
static func ceiling(sim: Simulation, axis: String) -> float:
	var total := 0.0
	for sc in sim.state.reputation_scars:
		if sc.axis == axis:
			total += float(sc.amount)
	return clampf(100.0 - total, 0.0, 100.0)


## Causas recentes de um eixo, da mais nova para a mais velha.
static func recent_causes(sim: Simulation, axis: String, n: int) -> Array:
	var out := []
	var log: Array = sim.state.reputation_log
	for i in range(log.size() - 1, -1, -1):
		if log[i].axis == axis:
			out.append(log[i])
			if out.size() >= n:
				break
	return out


static func tick_month(sim: Simulation) -> void:
	var base := float(cfg(sim).baseline)
	var rate := float(cfg(sim).drift_per_month)
	# Cicatrizes encolhem devagar; quando somem, o teto volta a 100.
	var heal := float(cfg(sim).scar_heal_per_month)
	for sc in sim.state.reputation_scars:
		sc.amount = snappedf(float(sc.amount) - heal, 0.01)
	sim.state.reputation_scars = sim.state.reputation_scars.filter(func(sc): return float(sc.amount) > 0.0)
	for axis in AXES:
		var v := value(sim, axis)
		sim.state.reputation[axis] = snappedf(minf(v + (base - v) * rate, ceiling(sim, axis)), PRECISION)
	ThresholdSystem.check(sim)


## Bônus de utilidade no logit do mercado: de -x a +x conforme o público.
static func market_utility(sim: Simulation) -> float:
	return (value(sim, "public") - 50.0) / 50.0 * float(cfg(sim).public_market_utility)


## Multiplicador da chance de candidato estrela: 1 ± range.
static func talent_mult(sim: Simulation) -> float:
	return 1.0 + (value(sim, "scientific") - 50.0) / 50.0 * float(cfg(sim).scientific_talent_range)


## Multiplicador do risco jurídico: governo alto protege, governo baixo expõe.
static func legal_risk_mult(sim: Simulation) -> float:
	return 1.0 - (value(sim, "government") - 50.0) / 50.0 * float(cfg(sim).government_legal_range)


## "+3 científica, -2 governo" para notificações.
static func describe(applied: Dictionary) -> String:
	var parts := []
	for axis in AXES:
		if applied.has(axis) and absf(applied[axis]) >= 0.05:
			parts.append("%s%s %s" % ["+" if applied[axis] > 0 else "", Simulation.fmt(applied[axis]), NAMES[axis].to_lower()])
	return ", ".join(parts)
