class_name ScenarioSystem
extends RefCounted
## Cenários (`data/scenarios/`): começos diferentes, cada um com objetivo e prazo.
##
## O cenário mexe na partida de três jeitos:
## - `overrides` e `multiply` mudam regras do balance. WorldSetup junta isso com a
##   dificuldade escolhida, e o save já guarda os overrides.
## - `setup.from` começa anos depois de 2017. O mundo até lá não é inventado: a
##   própria simulação roda do começo, com um bot no lab (`setup.bot`) ou com a
##   garagem parada. Rivais, marcos, preços e fornecedoras saem coerentes, e cada
##   seed conta uma história diferente.
## - o resto de `setup` arruma o lab para o dia em que o jogador assume.
##
## O objetivo é conferido em cada fechamento de mês. Cumprir ou perder o prazo não
## encerra a partida: ela segue livre, com todos os finais em aberto.
##
## Estado em `state.scenario`: {id, start, inherited, result, result_date}
## - start: dia em que o jogador assumiu; inherited: conquistas que o lab já cumpria
## - result: "" em andamento, "cumprido" ou "perdido"
##
## Custo do começo tardio: criar a partida leva alguns segundos.

const FREE := "livre"
const DONE := "cumprido"
const LOST := "perdido"


static func def_of(sim: Simulation) -> Dictionary:
	return sim.data.get_item("scenario", id_of(sim))


static func id_of(sim: Simulation) -> String:
	return str(sim.state.scenario.get("id", FREE))


static func is_free(sim: Simulation) -> bool:
	return id_of(sim) == FREE


static func start_date(sim: Simulation) -> String:
	return str(sim.state.scenario.get("start", sim.clock.start_date.to_iso()))


static func result(sim: Simulation) -> String:
	return str(sim.state.scenario.get("result", ""))


## Meses de jogo desde que o jogador assumiu o lab.
static func months_played(sim: Simulation) -> int:
	return sim.clock.date.months_since(SimDate.from_iso(start_date(sim)))


## Meses inteiros que ainda cabem no prazo (o mês do prazo conta).
static func months_left(sim: Simulation) -> int:
	return maxi(0, SimDate.from_iso(str(def_of(sim).until) + "-01").months_since(sim.clock.date) + 1)


static func in_progress(sim: Simulation) -> bool:
	return not is_free(sim) and result(sim) == ""


## A partida acabou de ser criada e ninguém assumiu o lab ainda.
static func awaits_founder(sim: Simulation) -> bool:
	return not is_free(sim) and not FounderSystem.exists(sim) and sim.clock.date.to_iso() == start_date(sim)


# --- Começo -------------------------------------------------------------------

## Monta o começo do cenário escolhido em `cfg.scenario`. Última etapa da criação.
static func begin(sim: Simulation) -> void:
	var id := str(sim.cfg.get("scenario", FREE))
	var def := sim.data.get_item("scenario", id)
	var setup: Dictionary = def.get("setup", {})
	if setup.has("from"):
		_live_until(sim, SimDate.from_iso(str(setup.from) + "-01"), str(setup.get("bot", "")))
	sim.state.scenario = {"id": id if not def.is_empty() else FREE, "start": sim.clock.date.to_iso(), "inherited": [], "result": "", "result_date": ""}
	_arrange(sim, setup)
	if setup.has("from"):
		_inherit(sim)


## Joga do começo da linha do tempo até `date`, sem ninguém olhando.
static func _live_until(sim: Simulation, date: SimDate, bot_style: String) -> void:
	var bot: AutoPlayer = null
	if bot_style != "":
		bot = AutoPlayer.new(bot_style)
		bot.act(sim)
	while sim.clock.date.months_since(date) < 0:
		sim.advance_months(1)
		sim.state.game_over = {}
		# O último dia já é do jogador: o bot não decide nele.
		if bot != null and sim.clock.date.months_since(date) < 0:
			bot.act(sim)
	var s := sim.state
	s.notifications.clear()
	s.founder = {}
	s.months_negative = 0
	s.tutorial = ""
	s.stories = {}
	StorySystem.ensure_state(sim)
	# Aposta e atendimento são escolhas de quem manda: o jogador começa sem herdar.
	s.bets = {}
	s.customers = {}
	BetSystem.ensure_state(sim)
	CustomerSystem.ensure_state(sim)
	for list in [s.pending_events, s.pending_incidents, s.poach_offers, s.round_offers]:
		list.clear()
	if bot != null:
		return
	# Garagem parada: do lab não sobra nada, só o mundo em volta.
	s.reset_month_acc()
	for list in [s.history, s.statements, s.event_log, s.era_history]:
		list.clear()
	s.era_goals = {}
	s.board_pressure = 0.0
	s.cash = int(sim.cfg.start_cash)
	ReputationSystem.init(sim)
	s.reputation_log.clear()
	s.reputation_scars.clear()


static func _arrange(sim: Simulation, setup: Dictionary) -> void:
	var s := sim.state
	for axis in setup.get("reputation", {}):
		s.reputation[axis] = float(setup.reputation[axis])
	for t in sim.data.get_all("tech"):
		if t.id in setup.get("techs", []) or (int(t.unlock_year) <= int(setup.get("techs_until", 0)) and not _in_branch(sim, t.id)):
			_know(sim, t)
	if setup.has("philosophy"):
		IdentitySystem.choose(sim, str(setup.philosophy))
	for e in s.employees:
		e.morale = clampf(float(e.morale) + float(setup.get("morale", 0.0)), 0.0, 100.0)
	if setup.has("board_pressure"):
		s.board_pressure = float(setup.board_pressure)
	if setup.has("offline_months"):
		var until := sim.clock.date.copy()
		for i in int(setup.offline_months):
			until = RivalSystem._add_month(until)
		s.model_offline_until = until.to_iso()
		# Sem API não há contrato: as empresas já saíram, com a multa paga pelo fundador anterior.
		s.enterprise_contracts.clear()
	if setup.has("cash"):
		s.cash = int(setup.cash)
	s.notifications.clear()


static func _in_branch(sim: Simulation, tech_id: String) -> bool:
	return sim.data.get_all("research_branch").any(func(b): return tech_id in b.techs)


static func _know(sim: Simulation, t: Dictionary) -> void:
	var s := sim.state
	if t.id in s.researched:
		return
	s.researched.append(t.id)
	s.area_xp[t.category] = float(s.area_xp.get(t.category, 0.0)) + float(t.research_cost)


## O que o lab já cumpria quando mudou de mãos não é conquista do jogador.
static func _inherit(sim: Simulation) -> void:
	var s := sim.state
	sim._update_summary()
	AchievementSystem.check(sim, true)
	s.scenario.inherited = s.achievements.keys()
	s.achievements = {}


# --- Objetivo -----------------------------------------------------------------

static func tick_month(sim: Simulation) -> void:
	if not in_progress(sim) or sim.state.is_game_over():
		return
	var def := def_of(sim)
	var end := ""
	if GoalSystem.met(sim, def.conditions):
		end = DONE
	elif months_left(sim) == 0:
		end = LOST
	if end == "":
		return
	sim.state.scenario.result = end
	sim.state.scenario.result_date = sim.clock.date.to_iso()
	sim._update_summary()
	if end == DONE:
		sim.notify("Objetivo cumprido: %s. A partida segue, com os finais em aberto." % def.name, "success", true)
	else:
		sim.notify("O prazo de %s acabou. A partida segue livre." % def.name, "warning", true)
	sim.scenario_ended.emit(end)
