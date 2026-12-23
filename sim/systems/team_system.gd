class_name TeamSystem
extends RefCounted
## Equipes com identidade: nome, líder, foco, relações entre as pessoas,
## aprendizado e o que cada um quer do lab. Números no bloco `teams` de
## `balance.json`; focos, desejos e histórias em `data/people/`.
##
## `state.teams`: equipe -> {name, leader, focus, focus_since}
## `state.bonds`: "id|id" -> {value (-100 a 100), chemistry, mediated}
## Em cada pessoa: leadership, wish, wish_done, story, xp, launched e teamwork.
##
## Regras:
## - Líder: melhora a produção e a moral dos outros, conforme a liderança dele,
##   e ele mesmo produz menos. Em equipe pequena não compensa; acima de `span`
##   pessoas, a falta de líder custa produção por gente a mais.
## - Foco: troca uma coisa por outra. Só muda de novo depois de
##   `focus_lock_days`, senão daria para escolher o foco bom a cada dia.
## - Relação: quem divide equipe se aproxima ou se afasta, conforme
##   personalidade, afinidade sorteada, área, líder, crunch e conforto. A média
##   das relações muda a produção e a moral de cada um.
## - Desejo: realizado, dá moral para sempre. Ignorado por muito tempo, tira.
## - Aprendizado: habilidades sobem com o tempo, e o salário de mercado também.
##
## Por quê: a equipe era a soma de pessoas intercambiáveis. Agora importa quem
## trabalha com quem, e perder alguém custa mais do que a habilidade dele.

const IDS := ["research", "training", "product", "safety"]
## Habilidades que cada equipe treina no dia a dia.
const TEAM_SKILLS := {"research": ["research", "data"], "training": ["engineering", "data", "safety"], "product": ["engineering", "data"], "safety": ["safety", "data"]}
const DEFAULT_FOCUS := "padrao"


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.teams


## Partida nova e save antigo passam pelo mesmo caminho.
static func ensure_state(sim: Simulation) -> void:
	var s := sim.state
	for id in IDS:
		if not s.teams.has(id):
			s.teams[id] = {"name": PeopleSystem.TEAM_NAMES[id], "leader": "", "focus": DEFAULT_FOCUS, "focus_since": ""}
	for p in s.employees + s.candidates:
		assign_profile(sim, p)
	refresh(sim)


## Liderança, desejo e história. Stream próprio: não muda os outros sorteios.
static func assign_profile(sim: Simulation, p: Dictionary) -> void:
	if p.has("leadership"):
		return
	var rng := sim.rng.stream("teams")
	p["leadership"] = int((rng.randi_range(10, 95) + rng.randi_range(10, 95)) / 2.0)
	var wishes := sim.data.get_all("wish")
	p["wish"] = wishes[rng.randi_range(0, wishes.size() - 1)].id if not wishes.is_empty() else ""
	p["wish_done"] = ""
	var stories: Array = sim.data.get_config("stories").get("lines", [])
	p["story"] = stories[rng.randi_range(0, stories.size() - 1)] if not stories.is_empty() else ""
	p["xp"] = 0.0


# --- Leitura ----------------------------------------------------------------------

static func team_name(sim: Simulation, id: String) -> String:
	return str(sim.state.teams[id].name) if sim.state.teams.has(id) else PeopleSystem.TEAM_NAMES[id]


## {} quando a equipe não tem líder.
static func leader_of(sim: Simulation, id: String) -> Dictionary:
	var uid := str(sim.state.teams.get(id, {}).get("leader", ""))
	return sim.state.find_by_id(sim.state.employees, uid) if uid != "" else {}


static func is_leader(sim: Simulation, p: Dictionary) -> bool:
	return sim.state.teams.get(p.team, {}).get("leader", "") == p.id


static func focus_of(sim: Simulation, id: String) -> Dictionary:
	return sim.data.get_item("team_focus", str(sim.state.teams.get(id, {}).get("focus", DEFAULT_FOCUS)))


static func focus_effect(sim: Simulation, id: String, key: String) -> float:
	return float(focus_of(sim, id).get("effects", {}).get(key, 0.0))


static func focuses_for(sim: Simulation, id: String) -> Array:
	return sim.data.get_all("team_focus").filter(func(f): return f.team == "" or f.team == id)


## Dias até poder trocar de foco (0 = já pode).
static func focus_wait(sim: Simulation, id: String) -> int:
	var since := SimDate.from_iso(str(sim.state.teams[id].focus_since))
	if since == null:
		return 0
	return maxi(0, int(cfg(sim).focus_lock_days) - (sim.clock.date.to_days() - since.to_days()))


## O que falta de produção por gente a mais sem líder (negativo ou zero).
static func span_term(sim: Simulation, id: String, size: int) -> float:
	if not leader_of(sim, id).is_empty():
		return 0.0
	return -minf(float(cfg(sim).span_penalty_max), maxi(0, size - int(cfg(sim).span)) * float(cfg(sim).span_penalty))


# --- Ações do jogador -------------------------------------------------------------

## person_id vazio deixa a equipe sem líder.
static func set_leader(sim: Simulation, id: String, person_id: String) -> String:
	if not id in IDS:
		return "Equipe inválida."
	if person_id != "":
		var e := sim.state.find_by_id(sim.state.employees, person_id)
		if e.is_empty() or e.team != id:
			return "O líder precisa ser da equipe."
		if e.get("project", "") != "":
			return "%s está num projeto. Traga de volta antes." % e.name
	sim.state.teams[id].leader = person_id
	return ""


static func set_focus(sim: Simulation, id: String, focus_id: String) -> String:
	if not id in IDS:
		return "Equipe inválida."
	if not focuses_for(sim, id).any(func(f): return f.id == focus_id):
		return "Essa equipe não tem esse foco."
	if sim.state.teams[id].focus == focus_id:
		return ""
	var wait := focus_wait(sim, id)
	if wait > 0:
		return "A equipe acabou de mudar de foco. Dá para trocar de novo em %d dias." % wait
	sim.state.teams[id].focus = focus_id
	sim.state.teams[id].focus_since = sim.clock.date.to_iso()
	return ""


static func rename(sim: Simulation, id: String, text: String) -> String:
	if not id in IDS:
		return "Equipe inválida."
	var name := text.strip_edges()
	if name == "":
		return "A equipe precisa de um nome."
	if name.length() > int(cfg(sim).name_max_length):
		return "Use até %d letras." % int(cfg(sim).name_max_length)
	sim.state.teams[id].name = name
	return ""


# --- Relações ---------------------------------------------------------------------

static func bond_key(a: String, b: String) -> String:
	return "%s|%s" % ([a, b] if a < b else [b, a])


static func bond(sim: Simulation, a: String, b: String) -> float:
	return float(sim.state.bonds.get(bond_key(a, b), {}).get("value", 0.0))


## Para onde a relação de dois colegas de equipe caminha.
static func bond_target(sim: Simulation, a: Dictionary, b: Dictionary, chemistry: float) -> float:
	var c := cfg(sim)
	var target := chemistry
	var trait_a := PeopleSystem.get_trait(sim, a)
	if b.trait in trait_a.get("gets_along", []):
		target += float(c.bond_gets_along)
	elif b.trait in trait_a.get("clashes", []):
		target += float(c.bond_clashes)
	if a.get("research_area", "") == b.get("research_area", ""):
		target += float(c.bond_same_area)
	target += float(c.bond_leader_max) * float(leader_of(sim, a.team).get("leadership", 0)) / 100.0
	if sim.state.work_pace == "crunch":
		target += float(c.bond_crunch)
	target += float(c.bond_comfort) * (CampusSystem.comfort(sim) - CampusSystem.comfort_expected(sim))
	return clampf(target, -100.0, 100.0)


## Relações de uma pessoa com colegas da equipe atual: [{person, value}], da
## melhor para a pior.
static func bonds_of(sim: Simulation, p: Dictionary) -> Array:
	var out := []
	for o in PeopleSystem.team(sim, p.team) if p.team != "" else []:
		if o.id != p.id and sim.state.bonds.has(bond_key(p.id, o.id)):
			out.append({"person": o, "value": bond(sim, p.id, o.id)})
	out.sort_custom(func(x, y): return x.value > y.value)
	return out


static func bond_average(sim: Simulation, p: Dictionary) -> float:
	var list := bonds_of(sim, p)
	return list.reduce(func(acc, x): return acc + x.value, 0.0) / list.size() if not list.is_empty() else 0.0


## Pares da mesma equipe em conflito: [{a, b, value}], do pior para o melhor.
static func conflicts(sim: Simulation) -> Array:
	return _pairs(sim).filter(func(p): return p.value <= float(cfg(sim).bond_conflict))


static func partners(sim: Simulation) -> Array:
	return _pairs(sim).filter(func(p): return p.value >= float(cfg(sim).bond_partner))


static func _pairs(sim: Simulation) -> Array:
	var out := []
	for id in IDS:
		var members := PeopleSystem.team(sim, id)
		for i in members.size():
			for j in range(i + 1, members.size()):
				out.append({"a": members[i], "b": members[j], "value": bond(sim, members[i].id, members[j].id)})
	out.sort_custom(func(x, y): return x.value < y.value)
	return out


static func mediate_cost(sim: Simulation, a: Dictionary, b: Dictionary) -> int:
	return int(roundf((int(a.salary) + int(b.salary)) * float(cfg(sim).mediate_salary_share) / 100.0) * 100)


static func mediate_block_reason(sim: Simulation, a_id: String, b_id: String) -> String:
	var a := sim.state.find_by_id(sim.state.employees, a_id)
	var b := sim.state.find_by_id(sim.state.employees, b_id)
	if a.is_empty() or b.is_empty() or a_id == b_id or a.team == "" or a.team != b.team:
		return "A mediação é entre duas pessoas da mesma equipe."
	var last := SimDate.from_iso(str(sim.state.bonds.get(bond_key(a_id, b_id), {}).get("mediated", "")))
	if last != null:
		var wait := int(cfg(sim).mediate_cooldown_months) - sim.clock.date.months_since(last)
		if wait > 0:
			return "Eles já passaram por mediação. Dá para tentar de novo em %d meses." % wait
	if mediate_cost(sim, a, b) > sim.state.cash - InfraSystem.committed(sim):
		return "Caixa insuficiente: a mediação custa %s." % FinanceSystem.format_money(mediate_cost(sim, a, b))
	return ""


## Melhora a relação agora e a afinidade para sempre. Quem não combina pela
## personalidade ainda pode voltar a brigar.
static func mediate(sim: Simulation, a_id: String, b_id: String) -> String:
	var why := mediate_block_reason(sim, a_id, b_id)
	if why != "":
		return why
	var a := sim.state.find_by_id(sim.state.employees, a_id)
	var b := sim.state.find_by_id(sim.state.employees, b_id)
	sim.state.month_acc.talent = int(sim.state.month_acc.get("talent", 0)) + mediate_cost(sim, a, b)
	var link := _link(sim, a, b)
	link.chemistry = minf(100.0, link.chemistry + float(cfg(sim).mediate_chemistry))
	link.value = minf(100.0, link.value + float(cfg(sim).mediate_bond))
	link.mediated = sim.clock.date.to_iso()
	return ""


static func _link(sim: Simulation, a: Dictionary, b: Dictionary) -> Dictionary:
	var key := bond_key(a.id, b.id)
	if not sim.state.bonds.has(key):
		var spread := float(cfg(sim).bond_chemistry)
		sim.state.bonds[key] = {"value": 0.0, "chemistry": sim.rng.stream("teams").randf_range(-spread, spread), "mediated": ""}
	return sim.state.bonds[key]


static func _tick_bonds(sim: Simulation) -> void:
	var c := cfg(sim)
	for id in IDS:
		var members := PeopleSystem.team(sim, id)
		for i in members.size():
			for j in range(i + 1, members.size()):
				var a: Dictionary = members[i]
				var b: Dictionary = members[j]
				var link := _link(sim, a, b)
				var before: float = link.value
				link.value = before + (bond_target(sim, a, b, link.chemistry) - before) * float(c.bond_rate) * RoomSystem.bond_rate(sim, a, b)
				if before < float(c.bond_partner) and link.value >= float(c.bond_partner):
					sim.notify("%s e %s viraram grandes parceiros na equipe %s." % [a.name, b.name, team_name(sim, id)], "success")
				elif before > float(c.bond_conflict) and link.value <= float(c.bond_conflict):
					sim.notify("%s e %s não estão se entendendo na equipe %s." % [a.name, b.name, team_name(sim, id)], "warning")


## Chame sempre que alguém sai do lab, depois de tirar a pessoa da lista.
static func on_leave(sim: Simulation, gone: Dictionary) -> void:
	var c := cfg(sim)
	for o in sim.state.employees:
		if bond(sim, o.id, gone.id) >= float(c.bond_partner):
			o.morale = maxf(0.0, float(o.morale) - float(c.partner_leaves_morale))
			sim.notify("%s sentiu a saída de %s." % [o.name, gone.name], "warning")
	for key in sim.state.bonds.keys():
		if gone.id in key.split("|"):
			sim.state.bonds.erase(key)
	refresh(sim)


# --- Desejos ----------------------------------------------------------------------

static func wish_met(sim: Simulation, p: Dictionary) -> bool:
	var w := sim.data.get_item("wish", str(p.get("wish", "")))
	match str(w.get("check", "")):
		"leader":
			return is_leader(sim, p)
		"desk":
			return float(CampusSystem.def_of(sim, CampusSystem.desk_of(sim, p.id)).get("productivity", 0.0)) > 0.0 if not CampusSystem.desk_of(sim, p.id).is_empty() else false
		"launch":
			return bool(p.get("launched", false))
		"paper":
			return sim.state.papers.any(func(x): return str(x.date) >= str(p.hired))
		"friend":
			var list := bonds_of(sim, p)
			return not list.is_empty() and list[0].value >= float(cfg(sim).bond_partner)
		"comfort":
			return CampusSystem.comfort(sim) >= float(w.value)
		"area_level":
			return ResearchSystem.area_level(sim, str(p.get("research_area", ""))) >= int(w.value)
	return false


static func _tick_wishes(sim: Simulation) -> void:
	for e in sim.state.employees:
		if str(e.get("wish", "")) == "" or str(e.wish_done) != "" or not wish_met(sim, e):
			continue
		e.wish_done = sim.clock.date.to_iso()
		sim.notify("%s realizou um desejo: %s." % [e.name, str(sim.data.get_item("wish", e.wish).name).to_lower()], "success")


static func wish_late(sim: Simulation, p: Dictionary) -> bool:
	var hired := SimDate.from_iso(str(p.get("hired", "")))
	return str(p.get("wish", "")) != "" and str(p.get("wish_done", "")) == "" and hired != null \
		and sim.clock.date.months_since(hired) >= int(cfg(sim).wish_patience_months)


## Quem estava no treino quando o modelo saiu.
static func on_launch(sim: Simulation) -> void:
	for e in PeopleSystem.team(sim, "training"):
		e["launched"] = true


# --- Efeitos ----------------------------------------------------------------------

## Parcela da equipe no alvo de moral, por motivo: [{id, text, value}].
static func morale_parts(sim: Simulation, p: Dictionary) -> Array:
	var c := cfg(sim)
	var out := []
	if p.team != "":
		var leader := leader_of(sim, p.team)
		if not leader.is_empty() and leader.id != p.id:
			out.append({"id": "lider", "text": "Líder", "value": float(c.leader_morale_max) * float(leader.get("leadership", 0)) / 100.0})
		out.append({"id": "foco", "text": "Foco da equipe", "value": focus_effect(sim, p.team, "morale")})
		out.append({"id": "modelo_da_casa", "text": "Trabalho com o modelo da casa", "value": AutomationSystem.side_effect(sim, p.team, "morale")})
		out.append({"id": "relacao", "text": "Relação com os colegas", "value": float(c.bond_morale) * bond_average(sim, p) / 100.0})
	if str(p.get("wish_done", "")) != "":
		out.append({"id": "desejo", "text": "Desejo realizado", "value": float(c.wish_morale)})
	elif wish_late(sim, p):
		out.append({"id": "desejo", "text": "Desejo ignorado", "value": float(c.wish_late_morale)})
	return out.filter(func(x): return absf(x.value) >= 0.05)


static func morale_term(sim: Simulation, p: Dictionary) -> float:
	return morale_parts(sim, p).reduce(func(acc, x): return acc + x.value, 0.0)


## Tira líder que saiu da equipe e grava em cada pessoa o multiplicador do
## trabalho em equipe, pelo mesmo motivo do `workplace` do CampusSystem.
static func refresh(sim: Simulation) -> void:
	if sim.state.teams.is_empty():
		return
	var c := cfg(sim)
	for e in sim.state.employees:
		if e.team == "":
			e["teamwork"] = 1.0
	for id in IDS:
		var members := PeopleSystem.team(sim, id)
		if not members.any(func(e): return e.id == sim.state.teams[id].leader):
			sim.state.teams[id].leader = ""
		var leader := leader_of(sim, id)
		var shared := focus_effect(sim, id, "output") + span_term(sim, id, members.size())
		for e in members:
			var own := 0.0
			if not leader.is_empty():
				own = float(c.leader_own_output) if e.id == leader.id else float(c.leader_boost_max) * float(leader.get("leadership", 0)) / 100.0
			e["teamwork"] = 1.0 + shared + own + float(c.bond_output) * bond_average(sim, e) / 100.0


# --- Mês --------------------------------------------------------------------------

static func growth_per_month(sim: Simulation, p: Dictionary) -> float:
	if p.team == "":
		return 0.0
	var c := cfg(sim)
	var leader := leader_of(sim, p.team)
	var mentor := float(leader.get("leadership", 0)) / 100.0 if leader.get("id", "") != p.id else 0.0
	return float(c.growth_per_month) * (1.0 + focus_effect(sim, p.team, "growth") + float(c.growth_mentor) * mentor + AutomationSystem.side_effect(sim, p.team, "learning"))


## A habilidade que a pessoa exercita: a melhor entre as da equipe dela.
static func growing_skill(p: Dictionary) -> String:
	var best := ""
	for k in TEAM_SKILLS.get(p.team, []):
		if best == "" or int(p.skills[k]) > int(p.skills[best]):
			best = k
	return best


static func _tick_growth(sim: Simulation) -> void:
	for e in sim.state.employees:
		var skill := growing_skill(e)
		if skill == "" or int(e.skills[skill]) >= int(cfg(sim).growth_cap):
			continue
		e["xp"] = float(e.get("xp", 0.0)) + growth_per_month(sim, e)
		while e.xp >= 1.0:
			e.xp -= 1.0
			e.skills[skill] = int(e.skills[skill]) + 1


## Antes de PeopleSystem.tick_month: a moral do mês usa as relações do mês.
static func tick_month(sim: Simulation) -> void:
	_tick_bonds(sim)
	_tick_growth(sim)
	_tick_wishes(sim)
	refresh(sim)
