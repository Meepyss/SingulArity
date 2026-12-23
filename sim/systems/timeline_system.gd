class_name TimelineSystem
extends RefCounted
## Linha do tempo da partida, para a tela final. Nada é gravado durante o jogo: os
## momentos saem do que o estado já guarda, como uma view sobre as tabelas.
##
## Cada momento é {date, kind, text, weight}. Quando há mais do que cabe, ficam os
## de maior peso, em ordem de data.

const PLAYER := "player"


static func moments(sim: Simulation, limit: int) -> Array:
	var out := []
	_company(sim, out)
	_models(sim, out)
	_market(sim, out)
	_trouble(sim, out)
	_story(sim, out)
	var since := ScenarioSystem.start_date(sim)
	out = out.filter(func(m): return str(m.date) >= since)
	# Ordenação estável: em empate de peso vence o mais antigo.
	for i in out.size():
		out[i].i = i
	out.sort_custom(func(a, b): return [-a.weight, a.date, a.i] < [-b.weight, b.date, b.i])
	out = out.slice(0, limit)
	out.sort_custom(func(a, b): return [a.date, a.i] < [b.date, b.i])
	return out


static func _add(out: Array, date: String, kind: String, text: String, weight: int) -> void:
	if date != "":
		out.append({"date": date, "kind": kind, "text": text, "weight": weight})


static func _company(sim: Simulation, out: Array) -> void:
	var s := sim.state
	var from_scratch := ScenarioSystem.start_date(sim) == sim.clock.start_date.to_iso() or not s.history.any(func(r): return str(r.get("month", "")) < ScenarioSystem.start_date(sim).left(7))
	_add(out, ScenarioSystem.start_date(sim), "comeco", ("%s abre as portas" if from_scratch else "Você assume o %s") % s.company_name, 100)
	# Só a primeira e a última rodada têm peso: senão as captações tomam a tela.
	for i in s.funding_rounds.size():
		var r: Dictionary = s.funding_rounds[i]
		_add(out, str(r.date), "dinheiro", "%s de %s" % [r.round_name, FinanceSystem.format_money_short(float(r.amount))],
			50 if i in [0, s.funding_rounds.size() - 1] else 30)
	if not s.ipo.is_empty():
		_add(out, str(s.ipo.date), "dinheiro", "Abertura de capital", 85)
	for b in s.bets.get("log", []):
		var won: bool = b.result == BetSystem.WON
		_add(out, str(b.date), "dinheiro" if won else "crise", "Aposta %s: %s" % ["ganha" if won else "perdida", BetSystem.def_of(sim, b.bet_id).get("name", b.bet_id)], 44)
	for p in s.philosophy_history:
		_add(out, str(p.date), "rumo", "Filosofia: %s" % sim.data.get_item("philosophy", p.id).get("name", p.id), 40)
	var products := s.products.filter(func(p): return str(p.launched) != "")
	products.sort_custom(func(a, b): return a.launched < b.launched)
	if not products.is_empty():
		_add(out, str(products[0].launched), "modelo", "Primeiro produto: %s" % products[0].name, 45)


static func _models(sim: Simulation, out: Array) -> void:
	var s := sim.state
	for id in s.milestones:
		if s.milestones[id].lab_id == PLAYER:
			_add(out, str(s.milestones[id].date), "marco", "Marco histórico: %s" % sim.data.get_item("milestone", id).get("name", id), 80)
	# O leaderboard está em ordem de lançamento: dá para refazer quem estava na frente.
	var best := 0.0
	var first := true
	var led := false
	for e in s.leaderboard:
		var record := float(e.capability) > best
		best = maxf(best, float(e.capability))
		if e.lab_id != PLAYER:
			continue
		if first:
			_add(out, str(e.date), "modelo", "Primeiro modelo: %s" % e.name, 90)
		elif record:
			_add(out, str(e.date), "modelo", "%s passa todos os rivais" % e.name if not led else "%s bate o recorde mundial" % e.name, 46 if led else 85)
		led = led or record
		first = false
	var opened := s.models.filter(func(m): return str(m.get("open_date", "")) != "")
	opened.sort_custom(func(a, b): return a.open_date < b.open_date)
	if not opened.is_empty():
		_add(out, str(opened[0].open_date), "rumo", "Pesos abertos: %s" % opened[0].name, 55)


## `share_history` tem um valor por mês desde o começo da linha do tempo.
static func _market(sim: Simulation, out: Array) -> void:
	var mine: Array = sim.state.share_history.get(PLAYER, [])
	var was_first := false
	var passed_half := false
	for i in mine.size():
		var share := float(mine[i])
		var ahead := share > 0.0
		for lab in sim.state.share_history:
			if lab != PLAYER and i < sim.state.share_history[lab].size() and float(sim.state.share_history[lab][i]) >= share:
				ahead = false
		if ahead and not was_first:
			was_first = true
			_add(out, month_iso(sim, i), "mercado", "Primeiro lugar no mercado", 75)
		if share >= 0.5 and not passed_half:
			passed_half = true
			_add(out, month_iso(sim, i), "mercado", "Metade do mercado é sua", 78)


## Data do mês de índice `i` das séries mensais.
static func month_iso(sim: Simulation, i: int) -> String:
	var months := sim.clock.start_date.month - 1 + i
	return "%04d-%02d-01" % [sim.clock.start_date.year + months / 12, months % 12 + 1]


static func _trouble(sim: Simulation, out: Array) -> void:
	var s := sim.state
	var red := false
	for r in GoalSystem.played(sim):
		var now := float(r.get("cash", 0)) < 0.0
		if now and not red:
			_add(out, str(r.month) + "-01", "crise", "Caixa no vermelho", 70)
		red = now
	# O primeiro incidente de cada tipo conta; a repetição dele, quase nada.
	var seen := []
	for i in s.incident_log:
		var inc := sim.data.get_item("incident", str(i.incident_id))
		var weight := 28 if i.incident_id in seen else 48
		seen.append(i.incident_id)
		_add(out, str(i.date), "crise", "Incidente: %s" % inc.get("name", i.incident_id), 72 if inc.get("source", "") == LoopSystem.CRISIS else weight)


static func _story(sim: Simulation, out: Array) -> void:
	for l in sim.state.stories.get("log", []):
		if str(l.get("side", "")) in ["good", "bad"]:
			_add(out, str(l.date), "historia", "História: %s" % sim.data.get_item("story", str(l.story_id)).get("name", ""), 35)
	var sc := sim.state.scenario
	if str(sc.get("result", "")) != "":
		var name: String = ScenarioSystem.def_of(sim).get("name", "")
		_add(out, str(sc.result_date), "objetivo", ("Objetivo cumprido: %s" if sc.result == ScenarioSystem.DONE else "Prazo perdido: %s") % name, 95)
	if sim.state.is_game_over():
		_add(out, str(sim.state.game_over.get("date", "")), "fim", str(sim.state.game_over.get("title", "Fim")), 100)
