class_name StorySystem
extends RefCounted
## Histórias inesperadas (`data/stories/`): cenas sorteadas, com gente do lab no
## elenco, que pedem uma escolha e voltam meses depois.
##
## Ciclo de uma história:
## 1. **Cena.** A cada `gap_days` sai uma história que ainda não apareceu na partida
##    e cujo elenco e condições existem hoje. Fica aberta por `decide_days`; sem
##    resposta, vale a escolha padrão.
## 2. **Escolha.** Tem efeito na hora e, quase sempre, uma volta (`later`) marcada
##    para dali a alguns meses.
## 3. **Volta.** Sorteia entre o lado bom e o ruim. A chance usa o estado do dia da
##    volta, não o da escolha:
##
##        chance = base + por ponto × valor (moral da pessoa, reputação, relação...)
##
##    Assim o jogador ainda pode cuidar de quem está na história até lá. O lado
##    pode puxar outra cena (`next`), com o mesmo elenco.
##
## Dinheiro está em meses de custo fixo (`cost_months`, `cash_months`), congelado no
## dia da cena: a mesma história pesa igual na garagem e no campus.
##
## Moral dada por uma história vira **lembrança** na pessoa (`memories`): entra no
## alvo de moral por `memory_months` meses e aparece na ficha com o nome da história.
##
## Estado em `state.stories`:
## - next: data da próxima cena; seen: id -> data em que apareceu
## - pending: cenas abertas [{key, story_id, cast, created, deadline, scale}]
## - later: voltas marcadas [{key, story_id, choice_id, cast, decided, date, scale}]
## - news: voltas que a tela ainda não mostrou; log: tudo o que se resolveu
## - decided: quantas escolhas o jogador já fez
##
## Por quê: as decisões do ano vinham sempre dos mesmos eventos, nas mesmas datas.
## Custo: sorte entra na partida. Para não parecer injusta, a chance, do que ela
## depende e o que está em jogo aparecem antes da escolha, e a volta mostra a causa.

const STREAM := "stories"
## Eixos que olham para uma pessoa do elenco.
const PEOPLE_AXES := ["morale", "leadership", "skill"]
## Mudança menor que isto aparece como nada na tela.
const BIG_CHANGE := 0.05


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.stories


static func ensure_state(sim: Simulation) -> void:
	var st := sim.state.stories
	st.merge({"next": "", "seen": {}, "pending": [], "later": [], "news": [], "log": [], "decided": 0})
	if st.next == "":
		st.next = _in_days(sim, _roll(sim, cfg(sim).first_days))


static func _roll(sim: Simulation, span: Array) -> int:
	return sim.rng.stream(STREAM).randi_range(int(span[0]), int(span[1]))


static func _in_days(sim: Simulation, days: int) -> String:
	var d := sim.clock.date.copy()
	for i in days:
		d.advance_day()
	return d.to_iso()


static func def_of(sim: Simulation, story_id: String) -> Dictionary:
	return sim.data.get_item("story", story_id)


static func choice_of(sim: Simulation, story_id: String, choice_id: String) -> Dictionary:
	for c in def_of(sim, story_id).get("choices", []):
		if c.id == choice_id:
			return c
	return {}


static func find_pending(sim: Simulation, key: String) -> Dictionary:
	for p in sim.state.stories.pending:
		if p.key == key:
			return p
	return {}


## Troca {a}, {r} e {m} pelo primeiro nome da pessoa, pelo rival e pelo modelo.
static func fill(text: String, cast: Dictionary) -> String:
	for role in cast:
		var name := str(cast[role].name)
		text = text.replace("{%s}" % role, name.get_slice(" ", 0) if cast[role].kind == "person" else name)
	return text


# --- Dia e mês ----------------------------------------------------------------------

static func tick_day(sim: Simulation) -> void:
	var st := sim.state.stories
	var today := sim.clock.date.to_iso()
	for p in st.pending.duplicate():
		if today >= str(p.deadline):
			_expire(sim, p)
	for l in st.later.duplicate():
		if today >= str(l.date):
			_return(sim, l)
			return  # uma volta por dia, para não empilhar telas
	if today >= str(st.next) and not _busy(sim):
		_draw(sim)


## Lembrança vencida sai da ficha.
static func tick_month(sim: Simulation) -> void:
	var today := sim.clock.date.to_iso()
	for e in sim.state.employees:
		if e.has("memories"):
			e.memories = e.memories.filter(func(x): return str(x.until) > today)


## Já há decisão demais na mesa, ou o jogador ainda está aprendendo a jogar.
static func _busy(sim: Simulation) -> bool:
	var s := sim.state
	return s.tutorial != "" or not (s.stories.pending.is_empty() and s.pending_incidents.is_empty() \
			and s.pending_events.is_empty() and s.poach_offers.is_empty())


static func _draw(sim: Simulation) -> void:
	var st := sim.state.stories
	var rng := sim.rng.stream(STREAM)
	var metrics := sim.state.metrics()
	var options := []
	var total := 0.0
	for def in sim.data.get_all("story"):
		if st.seen.has(def.id) or bool(def.get("chain", false)) or not conditions_met(sim, def, metrics):
			continue
		var cast := find_cast(sim, def)
		if cast.size() == def.cast.size():
			options.append([def, cast])
			total += float(def.get("weight", 1.0))
	if options.is_empty():
		st.next = _in_days(sim, int(cfg(sim).retry_days))
		return
	var roll := rng.randf() * total
	var chosen: Array = options.back()
	for o in options:
		roll -= float(o[0].get("weight", 1.0))
		if roll <= 0.0:
			chosen = o
			break
	start(sim, chosen[0].id, chosen[1])
	st.next = _in_days(sim, _roll(sim, cfg(sim).gap_days))


static func conditions_met(sim: Simulation, def: Dictionary, metrics: Dictionary) -> bool:
	if sim.clock.date.year < int(def.get("from_year", 0)):
		return false
	return def.get("conditions", []).all(func(c):
		var v := float(metrics.get(c.metric, 0.0))
		return v >= float(c.get("min", -INF)) and v <= float(c.get("max", INF)))


# --- Elenco -------------------------------------------------------------------------

## Escolhe quem faz cada papel: {papel: {kind, id, name}}. Falta papel quando
## ninguém do lab serve hoje.
static func find_cast(sim: Simulation, def: Dictionary) -> Dictionary:
	return _fill_roles(sim, def.cast, def.cast.keys(), {})


static func _fill_roles(sim: Simulation, roles: Dictionary, left: Array, cast: Dictionary) -> Dictionary:
	if left.is_empty():
		return cast
	var role: String = left[0]
	for who in _shuffled(sim, _candidates(sim, roles[role], cast)):
		var next := cast.duplicate()
		next[role] = who
		var full := _fill_roles(sim, roles, left.slice(1), next)
		if full.size() == roles.size():
			return full
	return cast


static func _shuffled(sim: Simulation, list: Array) -> Array:
	var rng := sim.rng.stream(STREAM)
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = list[i]
		list[i] = list[j]
		list[j] = swap
	return list


static func _candidates(sim: Simulation, pick: String, cast: Dictionary) -> Array:
	if pick == "rival":
		return RivalSystem.active_rivals(sim).map(func(r): return {"kind": "rival", "id": r.id, "name": r.name})
	if pick == "model":
		var m := sim.state.active_model()
		return [] if m.is_empty() else [{"kind": "model", "id": m.id, "name": m.name}]
	var taken := cast.values().map(func(c): return c.id)
	for l in sim.state.stories.later:  # quem já espera uma volta fica fora de outra história
		taken.append_array(l.cast.values().map(func(c): return c.id))
	return sim.state.employees.filter(func(e): return not e.id in taken and _fits(sim, e, pick, cast)) \
		.map(func(e): return {"kind": "person", "id": e.id, "name": e.name})


static func _fits(sim: Simulation, e: Dictionary, pick: String, cast: Dictionary) -> bool:
	var c := cfg(sim)
	var hired := SimDate.from_iso(str(e.hired))
	var months := sim.clock.date.months_since(hired) if hired != null else 0
	match pick:
		"any":
			return true
		"veteran":
			return months >= int(c.veteran_months)
		"newcomer":
			return months <= int(c.newcomer_months)
		"unhappy":
			return float(e.morale) < float(c.unhappy_below)
		"leader":
			return TeamSystem.is_leader(sim, e)
		"partner":  # do primeiro papel
			return TeamSystem.bond(sim, cast.values()[0].id, e.id) >= float(TeamSystem.cfg(sim).bond_partner)
	return str(e.specialty) == pick


static func person(sim: Simulation, cast: Dictionary, role: String) -> Dictionary:
	return sim.state.find_by_id(sim.state.employees, str(cast.get(role, {}).get("id", "")))


## Papéis de quem já não está: saiu do lab ou faliu.
static func missing(sim: Simulation, cast: Dictionary) -> Array:
	return cast.keys().filter(func(role):
		match str(cast[role].kind):
			"person":
				return person(sim, cast, role).is_empty()
			"rival":
				return not RivalSystem.is_active(sim, cast[role].id)
		return false)


# --- Cena ---------------------------------------------------------------------------

static func start(sim: Simulation, story_id: String, cast: Dictionary) -> void:
	var st := sim.state.stories
	var def := def_of(sim, story_id)
	st.seen[story_id] = sim.clock.date.to_iso()
	st.pending.append({"key": "%s_%s" % [story_id, sim.clock.date.to_iso()], "story_id": story_id, "cast": cast,
		"created": sim.clock.date.to_iso(), "deadline": _in_days(sim, int(cfg(sim).decide_days)),
		"scale": maxi(FinanceSystem.run_rate(sim), int(cfg(sim).min_scale))})
	sim.notify("%s: %s" % [def.name, fill(def.text, cast)], "info")


## Custo da escolha em dinheiro, no tamanho que o lab tinha no dia da cena.
static func cost_of(entry: Dictionary, choice: Dictionary) -> int:
	return money(float(choice.get("cost_months", 0.0)), entry)


static func money(months: float, entry: Dictionary) -> int:
	return int(roundf(months * float(entry.scale) / 1000.0)) * 1000


## Tira da fila a volta que o jogador já viu.
static func read_news(sim: Simulation, story_id: String) -> String:
	var news: Array = sim.state.stories.news
	for n in news:
		if n.story_id == story_id:
			news.erase(n)
			return ""
	return "Essa volta já foi vista."


## Motivo para não poder escolher ("" = pode).
static func choice_blocked(sim: Simulation, entry: Dictionary, choice: Dictionary) -> String:
	return WorldSystem.choice_blocked(sim, {"cost": cost_of(entry, choice)})


static func resolve(sim: Simulation, key: String, choice_id: String, by_default: bool = false) -> String:
	var p := find_pending(sim, key)
	if p.is_empty():
		return "Essa história já foi decidida ou não existe."
	var choice := choice_of(sim, p.story_id, choice_id)
	if choice.is_empty():
		return "Escolha inválida."
	var blocked := choice_blocked(sim, p, choice)
	if blocked != "":
		return blocked
	var st := sim.state.stories
	st.pending.erase(p)
	if not by_default:
		st.decided += 1
	var cost := cost_of(p, choice)
	if cost > 0:
		sim.state.month_acc.events = int(sim.state.month_acc.get("events", 0)) + cost
	var changes := apply(sim, choice.get("effects", {}), p)
	var today := sim.clock.date.to_iso()
	if choice.has("later"):
		var days := _roll(sim, choice.later.months.map(func(m): return m * 30.0))
		st.later.append({"key": p.key, "story_id": p.story_id, "choice_id": choice_id, "cast": p.cast,
			"decided": today, "date": _in_days(sim, days), "scale": p.scale})
	else:
		_log(sim, p, choice_id, "", today)
	var name: String = def_of(sim, p.story_id).name
	sim.notify("%s: %s%s.%s" % [name, fill(choice.name, p.cast), " (sem decisão até o prazo)" if by_default else "", _tail(changes)], "info")
	return ""


## Prazo vencido: vale a padrão. Se ela não cabe no caixa ou o elenco foi embora,
## a cena acaba sem efeito.
static func _expire(sim: Simulation, p: Dictionary) -> void:
	if not missing(sim, p.cast).is_empty() or resolve(sim, p.key, def_of(sim, p.story_id).get("default_choice", ""), true) != "":
		sim.state.stories.pending.erase(p)


static func _tail(changes: Array) -> String:
	return " %s." % ", ".join(changes.map(func(c): return c.text)) if not changes.is_empty() else ""


static func _log(sim: Simulation, entry: Dictionary, choice_id: String, side: String, decided: String) -> void:
	var log: Array = sim.state.stories.log
	log.append({"date": sim.clock.date.to_iso(), "story_id": entry.story_id, "choice_id": choice_id, "cast": entry.cast,
		"side": side, "decided": decided})
	while log.size() > int(cfg(sim).log_size):
		log.pop_front()


# --- Volta --------------------------------------------------------------------------

## Valor do eixo de que a chance depende, no estado de hoje.
static func axis_value(sim: Simulation, chance: Dictionary, cast: Dictionary) -> float:
	var axis := str(chance.get("axis", ""))
	var who := person(sim, cast, str(chance.get("role", "a")))
	match axis:
		"":
			return 0.0
		"morale", "leadership":
			return float(who.get(axis, 0.0))
		"skill":
			return float(who.skills[who.specialty]) if not who.is_empty() else 0.0
		"bond":
			return TeamSystem.bond(sim, cast.a.id, cast.b.id)
		"relation":
			return IntelSystem.relation(sim, cast.r.id)
		"team":
			var n := sim.state.employees.size()
			return sim.state.employees.reduce(func(acc, e): return acc + float(e.morale), 0.0) / n if n > 0 else 0.0
		"culture":
			return float(sim.state.culture)
	return ReputationSystem.value(sim, axis)


static func chance_of(sim: Simulation, later: Dictionary, cast: Dictionary) -> float:
	var c: Dictionary = later.chance
	return clampf(float(c.base) + float(c.get("per_point", 0.0)) * axis_value(sim, c, cast), float(cfg(sim).chance_min), float(cfg(sim).chance_max))


static func _return(sim: Simulation, l: Dictionary) -> void:
	var st := sim.state.stories
	st.later.erase(l)
	var def := def_of(sim, l.story_id)
	var choice := choice_of(sim, l.story_id, l.choice_id)
	if choice.is_empty() or not choice.has("later"):
		return  # história tirada dos dados depois do save
	var gone := missing(sim, l.cast)
	if not gone.is_empty():
		_log(sim, l, l.choice_id, "gone", l.decided)
		sim.notify("%s ficou sem desfecho: %s não está mais em cena." % [def.name, fill("{%s}" % gone[0], l.cast)], "info")
		return
	var chance := chance_of(sim, choice.later, l.cast)
	var value := axis_value(sim, choice.later.chance, l.cast)
	var good := sim.rng.stream(STREAM).randf() < chance
	var side: Dictionary = choice.later["good" if good else "bad"]
	var changes := apply(sim, side.get("effects", {}), l)
	_log(sim, l, l.choice_id, "good" if good else "bad", l.decided)
	if sim.state.auto_pause:
		st.news.append({"story_id": l.story_id, "choice_id": l.choice_id, "cast": l.cast, "decided": l.decided,
			"date": sim.clock.date.to_iso(), "good": good, "chance": chance, "value": value, "changes": changes})
	sim.notify("%s: %s%s" % [def.name, fill(side.text, l.cast), _tail(changes)], "success" if good else "warning")
	if side.has("next") and not st.seen.has(side.next) and missing(sim, l.cast).is_empty():
		start(sim, side.next, l.cast)


# --- Efeitos ------------------------------------------------------------------------

## Aplica e devolve o que mudou de fato: [{text, good}]. Reputação e holofote
## rendem menos perto do teto, então o número pode ser menor que o prometido.
static func apply(sim: Simulation, effects: Dictionary, entry: Dictionary) -> Array:
	var name: String = def_of(sim, entry.story_id).name
	var real := effects.duplicate(true)
	for k in effects:
		var v = effects[k]
		match k:
			"cash_months":
				WorldSystem.apply_effects(sim, {"cash": money(float(v), entry)}, name)
			"spotlight":
				var before := SpotlightSystem.value(sim)
				WorldSystem.apply_effects(sim, {k: v}, name)
				real[k] = SpotlightSystem.value(sim) - before
			"public", "scientific", "government":
				real[k] = float(ReputationSystem.apply(sim, {k: v}, name).get(k, 0.0))
			"board_pressure":
				if sim.state.board.is_empty():
					real.erase(k)
				else:
					WorldSystem.apply_effects(sim, {k: v}, name)
			"culture":
				TalentSystem.shift_culture(sim, float(v), name)
			"team_morale":
				for e in sim.state.employees:
					remember(sim, e, entry.story_id, float(v))
			"research_days":
				if not _push_research(sim, float(v)):
					real.erase(k)
			"safety":
				var m := sim.state.active_model()
				if m.is_empty():
					real.erase(k)
				else:
					m.safety = clampf(float(m.safety) + float(v), 0.0, 100.0)
			"relation":
				IntelSystem.change_relation(sim, entry.cast.r.id, float(v), name)
			"bond":
				_change_bond(sim, entry.cast, float(v))
			"candidate":
				_bring_candidate(sim, str(v) == "star")
			"people":
				for role in v:
					_change_person(sim, person(sim, entry.cast, role), entry.story_id, v[role])
	return describe(real, entry)


## Moral agora e no alvo dos próximos meses.
static func remember(sim: Simulation, e: Dictionary, story_id: String, value: float) -> void:
	e.morale = clampf(float(e.morale) + value, 0.0, 100.0)
	var until := sim.clock.date.copy()
	for i in int(cfg(sim).memory_months):
		until = RivalSystem._add_month(until)
	e.get_or_add("memories", []).append({"story_id": story_id, "value": value, "until": until.to_iso()})


## Uma parcela por história no alvo de moral: a ficha mostra o nome dela.
static func morale_parts(sim: Simulation, e: Dictionary) -> Array:
	var sums := {}
	for x in e.get("memories", []):
		sums[x.story_id] = float(sums.get(x.story_id, 0.0)) + float(x.value)
	return sums.keys().map(func(id): return {"id": "historia", "text": str(def_of(sim, id).get("name", "Uma história")), "value": sums[id]})


## Dias de trabalho da equipe na pesquisa de agora. Ganho para um pouco antes do
## fim, para o projeto terminar pela regra dele, com o sorteio dele.
static func _push_research(sim: Simulation, days: float) -> bool:
	var target := ResearchSystem.current_target(sim)
	var points := days * ResearchSystem.points_per_day(sim)
	if target == "" or points == 0.0:
		return false
	var now := float(sim.state.research_progress.get(target, 0.0))
	sim.state.research_progress[target] = clampf(now + points, 0.0, maxf(now, ResearchSystem.cost_of(sim, target) * 0.99))
	return true


static func _change_bond(sim: Simulation, cast: Dictionary, delta: float) -> void:
	var a := person(sim, cast, "a")
	var b := person(sim, cast, "b")
	if a.is_empty() or b.is_empty():
		return
	var link := TeamSystem._link(sim, a, b)
	link.value = clampf(float(link.value) + delta, -100.0, 100.0)


static func _bring_candidate(sim: Simulation, star: bool) -> void:
	var c := cfg(sim)
	var rng := sim.rng.stream(STREAM)
	var p := PeopleSystem.generate_candidate(sim)
	p.skills[p.specialty] = maxi(int(p.skills[p.specialty]), rng.randi_range(int(c.candidate_skill[0]), int(c.candidate_skill[1])))
	if star:
		p.star = true
		TalentSystem.assign_perk(sim, p)
	p.salary = PeopleSystem.market_salary(sim, p)
	p.stays_until = _in_days(sim, int(c.candidate_days))
	sim.state.candidates.push_front(p)


static func _change_person(sim: Simulation, e: Dictionary, story_id: String, fx: Dictionary) -> void:
	if e.is_empty():
		return
	for k in fx:
		match k:
			"morale":
				remember(sim, e, story_id, float(fx[k]))
			"skill":
				e.skills[e.specialty] = clampi(int(e.skills[e.specialty]) + int(fx[k]), 0, 100)
			"leadership":
				e.leadership = clampi(int(e.leadership) + int(fx[k]), 0, 100)
			"raise":
				e.salary = int(roundf(float(e.salary) * (1.0 + float(fx[k])) / 100.0) * 100)
	if bool(fx.get("leave", false)):
		sim.state.employees.erase(e)
		for o in sim.state.poach_offers.filter(func(x): return x.employee_id == e.id):
			sim.state.poach_offers.erase(o)
		TeamSystem.on_leave(sim, e)


# --- Textos -------------------------------------------------------------------------

const EFFECT_NAMES := {"spotlight": "holofote", "public": "público", "scientific": "ciência", "government": "governo",
	"board_pressure": "pressão do board", "team_morale": "moral da equipe", "safety": "segurança do modelo"}


## Efeitos em pedaços curtos para a tela: [{text, good}].
static func describe(effects: Dictionary, entry: Dictionary) -> Array:
	var out := []
	for k in effects:
		var v = effects[k]
		match k:
			"cash_months":
				out.append(_chip("%s%s" % ["+" if v > 0.0 else "-", FinanceSystem.format_money_short(absi(money(float(v), entry)))], v > 0.0))
			"research_days":
				out.append(_chip("pesquisa %s %d %s" % ["adianta" if v > 0.0 else "atrasa", int(absf(v)), "dia" if absf(v) < 2.0 else "dias"], v > 0.0))
			"culture":
				out.append({"text": "cultura mais %s" % ("cuidadosa" if v > 0.0 else "veloz"), "good": null})
			"relation":
				out.append(_chip("relação com %s %+d" % [entry.cast.r.name, int(v)], v > 0.0))
			"bond":
				out.append(_chip(fill("relação de {a} e {b} %+d" % int(v), entry.cast), v > 0.0))
			"candidate":
				out.append(_chip("estrela entre os candidatos" if str(v) == "star" else "talento entre os candidatos", true))
			"people":
				for role in v:
					out.append_array(_person_chips(v[role], fill("{%s}" % role, entry.cast)))
			_:
				if absf(v) >= BIG_CHANGE:
					out.append(_chip("%s %s%s" % [EFFECT_NAMES[k], "+" if v > 0.0 else "", Simulation.fmt(float(v)).trim_suffix(",0")], (v > 0.0) != (k == "board_pressure")))
	return out


static func _person_chips(fx: Dictionary, name: String) -> Array:
	var out := []
	for k in fx:
		match k:
			"morale":
				out.append(_chip("moral de %s %+d" % [name, int(fx[k])], fx[k] > 0.0))
			"skill":
				out.append(_chip("habilidade de %s %+d" % [name, int(fx[k])], fx[k] > 0.0))
			"leadership":
				out.append(_chip("liderança de %s %+d" % [name, int(fx[k])], fx[k] > 0.0))
			"raise":
				out.append(_chip("salário de %s +%d%%" % [name, int(roundf(fx[k] * 100.0))], false))
			"leave":
				out.append(_chip("%s sai do lab" % name, false))
	return out


static func _chip(text: String, good: bool) -> Dictionary:
	return {"text": text, "good": good}


const STAKE_NAMES := {"cash_months": "dinheiro", "research_days": "pesquisa", "culture": "cultura", "relation": "relação com {r}",
	"bond": "relação de {a} e {b}", "candidate": "um talento novo"}


## O que a volta pode mexer, sem contar como: {items: [textos], leaves: [nomes]}.
static func stakes(later: Dictionary, cast: Dictionary) -> Dictionary:
	var items := []
	var leaves := []
	for side in [later.good, later.bad]:
		var fx: Dictionary = side.get("effects", {})
		for k in fx:
			if k == "people":
				for role in fx.people:
					var name := fill("{%s}" % role, cast)
					if fx.people[role].has("leave") and not name in leaves:
						leaves.append(name)
					elif not fx.people[role].has("leave") and not name in items:
						items.append(name)
			else:
				var text := fill(str(STAKE_NAMES.get(k, EFFECT_NAMES.get(k, k))), cast)
				if not text in items:
					items.append(text)
	return {"items": items, "leaves": leaves}


const AXIS_NAMES := {"morale": "moral de {%s}", "leadership": "liderança de {%s}", "skill": "habilidade de {%s}", "bond": "relação de {a} e {b}",
	"relation": "relação com {r}", "team": "moral da equipe", "culture": "cultura cuidadosa", "public": "reputação com o público",
	"scientific": "reputação científica", "government": "reputação com o governo"}


## Do que a chance depende ("" = só sorte).
static func axis_text(chance: Dictionary, cast: Dictionary) -> String:
	var text := str(AXIS_NAMES.get(str(chance.get("axis", "")), ""))
	return fill(text % str(chance.get("role", "a")) if "%s" in text else text, cast)
