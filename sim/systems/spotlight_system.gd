class_name SpotlightSystem
extends RefCounted
## Mercado que amadurece e holofote (Fase 2, plano de ritmo).
##
## Maturidade do mercado (0 a 100): quanto o mundo paga por IA. Segue uma curva
## por ano (`maturity.curve`) mais o bônus dos marcos históricos já batidos
## (data/world/marcos.json). Ela multiplica o tamanho do mercado de API: em
## 2017 quase ninguém paga; perto de 100 o mercado fica maior que o da Fase 1.
##
## Holofote (0 a 100 por lab): quanto o mundo está olhando para cada lab agora.
## Decai todo mês e sobe com papers, lançamentos, recordes, pesos abertos e
## marcos. Ganhos têm retorno decrescente (quem já está no topo ganha menos).
## A fatia de atenção (holofote do lab / soma de todos) decide:
##   - bolsas e contratos de pesquisa: um bolo mensal grande no começo, que
##     encolhe com a maturidade, dividido pela fatia de atenção (rivais também
##     recebem a parte deles);
##   - rodadas: cada rodada abre com receita OU holofote mínimo;
##   - valuation: holofote vale dinheiro, mais no começo;
##   - talento: candidatos estrela aparecem mais;
##   - board: cobra menos enquanto a maturidade é baixa.
##
## Por quê: o começo da partida passa a ser sobre chamar atenção (pesquisa,
## papers, demos), e a receita de clientes só manda depois que o mercado
## amadurece. Custo: mais um número para ler, e risco de bola de neve, que o
## decaimento e o retorno decrescente seguram.

const PLAYER := "player"
const LOG_SIZE := 40


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.spotlight


static func mcfg(sim: Simulation) -> Dictionary:
	return sim.cfg.strategy.maturity


# --- Maturidade -------------------------------------------------------------

## Curva base por data: interpola os pontos [ano, valor] do config.
static func base_maturity(sim: Simulation, date: SimDate) -> float:
	var pts: Array = mcfg(sim).curve
	var t := date.year + (date.month - 1) / 12.0
	if t <= float(pts[0][0]):
		return float(pts[0][1])
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		if t <= float(b[0]):
			var f := (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return lerpf(float(a[1]), float(b[1]), f)
	return float(pts.back()[1])


static func maturity_at(sim: Simulation, date: SimDate) -> float:
	return clampf(base_maturity(sim, date) + sim.state.maturity_bonus, 0.0, 100.0)


static func maturity(sim: Simulation) -> float:
	return maturity_at(sim, sim.clock.date)


## Multiplicador do tamanho do mercado de API.
static func market_mult(sim: Simulation, date: SimDate) -> float:
	var c := mcfg(sim)
	return lerpf(float(c.market_mult_min), float(c.market_mult_max), maturity_at(sim, date) / 100.0)


## Nome da fase do mercado, para a interface.
static func stage_name(m: float) -> String:
	if m < 15.0:
		return "Curiosidade acadêmica"
	if m < 40.0:
		return "Primeiros clientes"
	if m < 70.0:
		return "Corrida comercial"
	return "Mercado maduro"


## Peso da cobrança do board: baixo enquanto o mercado é imaturo.
static func board_mult(sim: Simulation) -> float:
	var c := mcfg(sim)
	return lerpf(float(c.board_mult_min), 1.0, maturity(sim) / 100.0)


# --- Holofote ---------------------------------------------------------------

static func value(sim: Simulation, lab_id: String = PLAYER) -> float:
	return float(sim.state.spotlight.get(lab_id, 0.0))


## Labs que disputam atenção agora: o jogador e os rivais ativos.
static func contenders(sim: Simulation) -> Array:
	var out := [PLAYER]
	for r in RivalSystem.active_rivals(sim):
		out.append(r.id)
	return out


## Fatia de atenção do lab. O "ruído de fundo" (`background`) é a atenção que
## vai para academia, big techs fora da corrida e tudo o mais.
static func attention_share(sim: Simulation, lab_id: String = PLAYER) -> float:
	var total := float(cfg(sim).background)
	for id in contenders(sim):
		total += value(sim, id)
	return value(sim, lab_id) / total if total > 0.0 else 0.0


## Soma holofote com retorno decrescente. `source` vai para o histórico.
static func gain(sim: Simulation, lab_id: String, amount: float, source: String) -> float:
	if amount <= 0.0:
		return 0.0
	var before := value(sim, lab_id)
	var applied := amount * (1.0 - before / 100.0 * float(cfg(sim).diminishing))
	sim.state.spotlight[lab_id] = clampf(before + applied, 0.0, 100.0)
	var log: Array = sim.state.spotlight_log
	log.append({"date": sim.clock.date.to_iso(), "lab_id": lab_id, "source": source, "amount": snappedf(applied, 0.1)})
	while log.size() > LOG_SIZE:
		log.pop_front()
	return applied


static func gains(sim: Simulation) -> Dictionary:
	return cfg(sim).gains


## Melhor capacidade publicada até agora no leaderboard (antes de um lançamento).
static func best_capability(sim: Simulation) -> float:
	var best := 0.0
	for e in sim.state.leaderboard:
		best = maxf(best, float(e.capability))
	return best


## Chamado antes de publicar no leaderboard: recorde vale mais.
static func on_launch(sim: Simulation, lab_id: String, model: Dictionary, previous_best: float) -> void:
	var g := gains(sim)
	var record := float(model.capability) > previous_best
	if record:
		gain(sim, lab_id, float(g.record), "Recorde de capacidade com %s" % model.name)
	else:
		gain(sim, lab_id, float(g.launch), "Lançamento de %s" % model.name)
	PressSystem.report(sim, PressSystem.lab_kind(lab_id, "record" if record else "launch"), {"lab": lab_name(sim, lab_id), "model": model.name})


static func on_paper(sim: Simulation, lab_id: String, tech_name: String) -> void:
	gain(sim, lab_id, float(gains(sim).paper), "Paper sobre %s" % tech_name)
	PressSystem.report(sim, PressSystem.lab_kind(lab_id, "paper"), {"lab": lab_name(sim, lab_id), "tech": tech_name})


static func on_open_weights(sim: Simulation, lab_id: String, model_name: String) -> void:
	gain(sim, lab_id, float(gains(sim).open_weights), "Pesos abertos de %s" % model_name)
	if lab_id == PLAYER:
		PressSystem.report(sim, "open_weights", {"lab": lab_name(sim, lab_id), "model": model_name})


# --- Marcos -----------------------------------------------------------------

static func lab_name(sim: Simulation, lab_id: String) -> String:
	return sim.state.company_name if lab_id == PLAYER else str(sim.data.get_item("rival", lab_id).get("name", lab_id))


## Confere os marcos depois de cada lançamento: quem passar do limiar primeiro
## (a partir da data mínima) leva o marco, o holofote e puxa a maturidade.
static func check_milestones(sim: Simulation, lab_id: String, model: Dictionary) -> void:
	var today := sim.clock.date.to_iso()
	for m in sim.data.get_all("milestone"):
		if sim.state.milestones.has(m.id):
			continue
		if today < str(m.earliest) + "-01" or float(model.capability) < float(m.capability):
			continue
		sim.state.milestones[m.id] = {"lab_id": lab_id, "date": today}
		sim.state.maturity_bonus += float(m.maturity_boost)
		gain(sim, lab_id, float(m.spotlight), "Primeiro a alcançar: %s" % m.name)
		PressSystem.report(sim, "milestone", {"lab": lab_name(sim, lab_id), "name": m.name}, "" if lab_id == PLAYER else "neutral")
		var who := "Você" if lab_id == PLAYER else lab_name(sim, lab_id)
		sim.notify("Marco histórico: %s. %s chegou lá primeiro com %s. %s O mercado vê a IA com outros olhos (maturidade %d)." % [
			m.name, who, model.name, m.description, int(maturity(sim))], "success" if lab_id == PLAYER else "rival", true)


# --- Mês --------------------------------------------------------------------

## Bolo mensal de bolsas e contratos de pesquisa: grande no começo, encolhe com
## a maturidade.
static func grant_pool(sim: Simulation, date: SimDate) -> float:
	var c := cfg(sim)
	return float(c.grant_pool) * pow(1.0 - maturity_at(sim, date) / 100.0, float(c.grant_fade_power))


static func grant_for(sim: Simulation, lab_id: String, date: SimDate) -> int:
	return int(roundf(grant_pool(sim, date) * attention_share(sim, lab_id)))


## Fecha o mês do holofote: paga as bolsas (antes da DRE) e aplica o decaimento.
static func tick_month(sim: Simulation, closed: SimDate) -> void:
	var s := sim.state
	s.maturity = snappedf(maturity_at(sim, closed), 0.1)
	s.month_acc.grants = grant_for(sim, PLAYER, closed)
	for r in RivalSystem.active_rivals(sim):
		var st: Dictionary = s.rivals[r.id]
		st.cash = int(st.cash) + grant_for(sim, r.id, closed)
	var decay := float(cfg(sim).decay)
	for id in s.spotlight.keys():
		s.spotlight[id] = snappedf(float(s.spotlight[id]) * (1.0 - decay), 0.001)


## Quanto o holofote do jogador cai no próximo fechamento, para a interface.
static func next_decay(sim: Simulation) -> float:
	return value(sim) * float(cfg(sim).decay)


## Holofote em dinheiro para o valuation: vale mais com o mercado imaturo,
## quando atenção é tudo o que um lab tem para mostrar.
static func valuation_bonus(sim: Simulation) -> float:
	var c := cfg(sim)
	return value(sim) * float(c.value_per_point) * lerpf(1.0, float(c.value_late_mult), maturity(sim) / 100.0)


static func talent_mult(sim: Simulation) -> float:
	return 1.0 + value(sim) / 100.0 * float(cfg(sim).talent_bonus)
