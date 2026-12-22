class_name FounderSystem
extends RefCounted
## O fundador que o jogador cria: aparência, origem, cinco habilidades, foco e
## especializações. Números no bloco `founder` de `balance.json`; conteúdo em
## `data/founder/`.
##
## Habilidades vão de 0 a `level_max` e cada nível soma um efeito fixo. O
## fundador só está num lugar por vez: a habilidade em foco vale inteira, as
## outras valem `off_focus_share`. Só o foco rende experiência todo mês; o resto
## vem de fazer a coisa (publicar, lançar, contratar, fechar rodada).
##
## Nos níveis de `perk_levels` cada habilidade abre duas especializações, e
## escolher uma fecha a outra para sempre. Elas valem com qualquer foco.
##
## Por quê: o fundador é a identidade do jogador dentro da partida. Sem foco e
## sem exclusão, ele viraria uma lista de bônus que todo mundo pega igual.
##
## Partida sem fundador (saves antigos, testes) tem todos os efeitos neutros.

const LOG_SIZE := 20
const LOOK_KEYS := ["rosto", "pele", "cabelo", "cor_cabelo", "roupa", "cor_roupa", "barba", "acessorio"]


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.founder


static func exists(sim: Simulation) -> bool:
	return not sim.state.founder.is_empty()


# --- Efeitos ----------------------------------------------------------------

## Soma de um efeito: habilidades (com o peso do foco) mais especializações.
static func bonus(sim: Simulation, key: String) -> float:
	if not exists(sim):
		return 0.0
	var f := sim.state.founder
	var total := 0.0
	for id in f.skills:
		var fx: Dictionary = sim.data.get_item("founder_skill", id).get("effects", {})
		if fx.has(key):
			total += float(fx[key]) * int(f.skills[id]) * weight(sim, id)
	for id in f.perks:
		total += float(sim.data.get_item("founder_perk", id).get("effects", {}).get(key, 0.0))
	return total


## O mesmo efeito como multiplicador (1 = neutro).
static func mult(sim: Simulation, key: String) -> float:
	return maxf(0.1, 1.0 + bonus(sim, key))


static func weight(sim: Simulation, skill_id: String) -> float:
	return 1.0 if sim.state.founder.focus == skill_id else float(cfg(sim).off_focus_share)


# --- Criação e aparência ----------------------------------------------------

static func points_for(sim: Simulation, origin_id: String) -> int:
	return int(cfg(sim).start_points) + int(sim.data.get_item("founder_origin", origin_id).get("extra_points", 0))


static func default_look(sim: Simulation) -> Dictionary:
	var options := sim.data.get_config("founder_look")
	var look := {}
	for key in LOOK_KEYS:
		look[key] = _look_value(options[key][0].id)
	look.cabelo = "cabelo_curto"
	return look


## JSON traz número como float; cor é índice inteiro.
static func _look_value(v):
	return int(v) if v is float else v


static func look_error(sim: Simulation, look: Dictionary) -> String:
	var options := sim.data.get_config("founder_look")
	for key in LOOK_KEYS:
		if not look.has(key) or not options[key].any(func(o): return _look_value(o.id) == _look_value(look[key])):
			return "Opção de aparência inválida: %s." % key
	return ""


## `spec`: {name, origin, look, points: {habilidade: pontos a mais}, focus}.
static func create(sim: Simulation, spec: Dictionary) -> String:
	if exists(sim):
		return "O fundador desta partida já foi criado."
	var c := cfg(sim)
	var name := str(spec.get("name", "")).strip_edges()
	if name == "":
		return "Dê um nome ao fundador."
	if name.length() > int(c.name_max):
		return "O nome pode ter até %d letras." % int(c.name_max)
	var origin := sim.data.get_item("founder_origin", str(spec.get("origin", "")))
	if origin.is_empty():
		return "Escolha uma origem."
	var err := look_error(sim, spec.get("look", {}))
	if err != "":
		return err
	var points: Dictionary = spec.get("points", {})
	var skills := {}
	var xp := {}
	var used := 0
	for s in sim.data.get_all("founder_skill"):
		var extra := int(points.get(s.id, 0))
		skills[s.id] = int(origin.skills.get(s.id, 0)) + extra
		xp[s.id] = 0
		used += extra
		if extra < 0 or skills[s.id] > int(c.start_max):
			return "%s precisa ficar entre %d e %d." % [s.name, int(origin.skills.get(s.id, 0)), int(c.start_max)]
	var left := points_for(sim, origin.id) - used
	if left != 0:
		return "Faltam %d pontos para distribuir." % left if left > 0 else "Pontos demais: tire %d." % -left
	var focus := str(spec.get("focus", ""))
	if not skills.has(focus):
		return "Escolha onde o fundador começa."
	var look := {}
	for key in LOOK_KEYS:
		look[key] = _look_value(spec.look[key])
	sim.state.founder = {"name": name, "origin": origin.id, "look": look, "skills": skills, "xp": xp,
		"focus": focus, "focus_since": "", "perks": [], "log": []}
	# Dinheiro e reputação de origem só no começo: um save antigo que cria o
	# fundador no meio da partida não ganha caixa de graça.
	if not sim.state.is_funded():
		sim.state.cash += int(origin.cash)
		# Soma direta, sem o retorno decrescente de ReputationSystem.apply: é o
		# ponto de partida, e a tela promete exatamente este número.
		for axis in origin.reputation:
			sim.state.reputation[axis] = clampf(ReputationSystem.value(sim, axis) + float(origin.reputation[axis]), 0.0, 100.0)
			ReputationSystem._log(sim, axis, float(origin.reputation[axis]), "Origem: %s" % origin.name)
	_log(sim, "Começou o lab. Origem: %s." % origin.name)
	return ""


## Trocar o visual é livre: não muda regra nenhuma.
static func set_look(sim: Simulation, look: Dictionary) -> String:
	if not exists(sim):
		return "Crie o fundador primeiro."
	var err := look_error(sim, look)
	if err != "":
		return err
	for key in LOOK_KEYS:
		sim.state.founder.look[key] = _look_value(look[key])
	return ""


# --- Foco -------------------------------------------------------------------

## Meses que faltam para poder mudar o foco (0 = pode).
static func focus_wait(sim: Simulation) -> int:
	var since := str(sim.state.founder.get("focus_since", ""))
	if since == "":
		return 0
	return maxi(0, int(cfg(sim).focus_cooldown_months) - sim.clock.date.months_since(SimDate.from_iso(since)))


static func set_focus(sim: Simulation, skill_id: String) -> String:
	if not exists(sim):
		return "Crie o fundador primeiro."
	var s := sim.data.get_item("founder_skill", skill_id)
	if s.is_empty():
		return "Habilidade não encontrada."
	var f := sim.state.founder
	if f.focus == skill_id:
		return "O fundador já está com esse foco."
	var wait := focus_wait(sim)
	if wait > 0:
		return "A agenda só muda de novo em %d %s." % [wait, "mês" if wait == 1 else "meses"]
	f.focus = skill_id
	f.focus_since = sim.clock.date.to_iso()
	_log(sim, "Novo foco: %s." % s.name)
	return ""


# --- Experiência ------------------------------------------------------------

## Experiência para sair deste nível.
static func xp_needed(sim: Simulation, level: int) -> int:
	return int(cfg(sim).xp_per_level) * (level + 1)


static func at_max(sim: Simulation, skill_id: String) -> bool:
	return int(sim.state.founder.skills[skill_id]) >= int(cfg(sim).level_max)


## `source` é a chave xp_<source> do balance.
static func gain_xp(sim: Simulation, skill_id: String, source: String) -> void:
	if not exists(sim) or at_max(sim, skill_id):
		return
	var f := sim.state.founder
	f.xp[skill_id] = int(f.xp[skill_id]) + int(cfg(sim)["xp_" + source])
	while not at_max(sim, skill_id) and int(f.xp[skill_id]) >= xp_needed(sim, int(f.skills[skill_id])):
		f.xp[skill_id] -= xp_needed(sim, int(f.skills[skill_id]))
		f.skills[skill_id] = int(f.skills[skill_id]) + 1
		_level_up(sim, skill_id)
	if at_max(sim, skill_id):
		f.xp[skill_id] = 0


static func _level_up(sim: Simulation, skill_id: String) -> void:
	var f := sim.state.founder
	var level := int(f.skills[skill_id])
	var text := "%s chegou ao nível %d em %s." % [f.name, level, sim.data.get_item("founder_skill", skill_id).name]
	_log(sim, text)
	var opens: bool = cfg(sim).perk_levels.any(func(l): return int(l) == level)
	if opens:
		text += " Escolha uma especialização."
	sim.notify(text, "success", opens)


static func tick_month(sim: Simulation) -> void:
	if not exists(sim):
		return
	gain_xp(sim, sim.state.founder.focus, "focus_month")
	var spot := bonus(sim, "spotlight_month")
	if spot > 0.0:
		SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, spot, "%s na mídia" % sim.state.founder.name)


# --- Especializações --------------------------------------------------------

## A outra especialização do mesmo nível já foi escolhida?
static func perk_closed(sim: Simulation, perk: Dictionary) -> bool:
	return sim.state.founder.perks.any(func(id):
		var p := sim.data.get_item("founder_perk", id)
		return id != perk.id and p.skill == perk.skill and int(p.level) == int(perk.level))


static func perk_error(sim: Simulation, perk_id: String) -> String:
	if not exists(sim):
		return "Crie o fundador primeiro."
	var p := sim.data.get_item("founder_perk", perk_id)
	if p.is_empty():
		return "Especialização não encontrada."
	if perk_id in sim.state.founder.perks:
		return "Essa especialização já é sua."
	if perk_closed(sim, p):
		return "Você escolheu o outro caminho deste nível."
	if int(sim.state.founder.skills[p.skill]) < int(p.level):
		return "Pede %s no nível %d." % [sim.data.get_item("founder_skill", p.skill).name, int(p.level)]
	return ""


static func choose_perk(sim: Simulation, perk_id: String) -> String:
	var err := perk_error(sim, perk_id)
	if err != "":
		return err
	sim.state.founder.perks.append(perk_id)
	_log(sim, "Especialização: %s." % sim.data.get_item("founder_perk", perk_id).name)
	return ""


## Especializações que dá para escolher agora.
static func open_perks(sim: Simulation) -> Array:
	return sim.data.get_all("founder_perk").filter(func(p): return perk_error(sim, p.id) == "")


# --- Texto ------------------------------------------------------------------

## Efeito -> [texto, tipo]. pct = porcentagem, pts = pontos.
const EFFECT_NAMES := {
	"research_speed": ["velocidade de pesquisa", "pct"],
	"research_success": ["chance de a pesquisa dar certo", "pct"],
	"training_speed": ["velocidade de treino", "pct"],
	"safety": ["segurança dos modelos", "pts"],
	"revenue": ["receita da API e do chat", "pct"],
	"morale": ["moral da equipe", "pts"],
	"spotlight_month": ["holofote por mês", "pts"],
	"talent": ["chance de candidato estrela", "pct"],
	"paper_reputation": ["reputação por paper", "pct"],
	"compute_cost": ["custo da nuvem", "pct"],
	"raise_amount": ["valor das rodadas", "pct"],
	"board_pressure": ["pressão do board", "pct"],
	"lawsuit_risk": ["risco de processo por dados", "pct"],
	"poach_resist": ["resistência a propostas de rivais", "pct"],
}
## Efeitos em que menos é melhor.
const LOWER_IS_BETTER := ["compute_cost", "board_pressure", "lawsuit_risk"]


## Efeito é bom para o jogador?
static func is_gain(key: String, value: float) -> bool:
	return (value < 0.0) == (key in LOWER_IS_BETTER)


static func effect_text(key: String, value: float) -> String:
	var info: Array = EFFECT_NAMES[key]
	var pct: bool = info[1] == "pct"
	var number := Simulation.fmt(absf(value) * (100.0 if pct else 1.0), 2).trim_suffix(",0")
	return "%s%s%s %s" % ["+" if value >= 0.0 else "-", number, "%" if pct else "", info[0]]


static func _log(sim: Simulation, text: String) -> void:
	var log: Array = sim.state.founder.log
	log.append({"date": sim.clock.date.to_iso(), "text": text})
	while log.size() > LOG_SIZE:
		log.pop_front()
