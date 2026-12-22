class_name TalentSystem
extends RefCounted
## Pessoas avançado: disputa de talentos com os rivais (nos dois sentidos),
## pesquisadores estrela com habilidades únicas e a cultura da empresa.
## Números no bloco `talent` de `balance.json`; habilidades das estrelas em
## `data/people/estrelas.json`.
##
## Rivais tentam levar seus talentos: todo mês, cada pessoa com habilidade
## `poach_min_skill`+ (ou estrela) pode receber proposta de um rival com caixa.
## A chance sobe quando ela ganha abaixo do mercado. A proposta pausa o jogo e
## vale `poach_offer_days` dias: cobrir (salário igual à proposta, moral sobe)
## ou liberar. Sem resposta, ela decide sozinha, pesando a proposta contra o
## salário e a moral.
##
## Você tenta levar os deles: um headhunter (taxa de `hunt_fee_months` salários
## de mercado de uma estrela) traz um candidato de um rival, com boa chance de
## ser estrela e salário mais alto. O rival atrasa o próximo lançamento e a
## relação piora. Uma busca a cada `hunt_cooldown_months`, qualquer que seja o rival.
##
## Estrelas: toda estrela tem uma habilidade única (`star_perk`). Algumas só
## valem na equipe certa (visão de pesquisa só na pesquisa, por exemplo).
##
## Cultura: um eixo de 0 (velocidade) a 100 (segurança), que anda com as
## decisões (red teaming, alinhamento, crunch, lançar inseguro, minimizar
## incidente) e puxa devagar para o alvo da filosofia. Com c = (cultura−50)/50:
## segurança dos modelos +c·`culture_safety_points`, pesquisa e treino
## ×(1 − c·`culture_speed_swing`), moral de quem é de segurança +c·pontos e de
## engenharia −c·pontos.
##
## Por quê: pessoas eram só números de habilidade e salário. Agora a equipe
## tem gente que faz diferença, que pode ir embora, e o jeito do lab trabalhar
## tem consequência.


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.talent


static func ensure_state(sim: Simulation) -> void:
	if sim.state.culture < 0.0:
		sim.state.culture = float(cfg(sim).culture_start)
	for e in sim.state.employees + sim.state.candidates:
		assign_perk(sim, e)


# --- Estrelas -----------------------------------------------------------------------------

## Sorteia a habilidade de uma estrela (stream próprio para não mexer nos
## outros sorteios do candidato).
static func assign_perk(sim: Simulation, person: Dictionary) -> void:
	if not person.get("star", false) or str(person.get("perk", "")) != "":
		return
	var perks := sim.data.get_all("star_perk")
	if perks.is_empty():
		return
	person["perk"] = perks[sim.rng.stream("talent").randi_range(0, perks.size() - 1)].id


static func perk_of(sim: Simulation, person: Dictionary) -> Dictionary:
	return sim.data.get_item("star_perk", str(person.get("perk", "")))


## A estrela está onde a habilidade vale?
static func perk_active(sim: Simulation, person: Dictionary) -> bool:
	var p := perk_of(sim, person)
	if p.is_empty():
		return false
	return str(p.team) == "" or (str(p.team) == str(person.team) and person.get("project", "") == "")


## Soma dos efeitos das habilidades ativas. Cada habilidade conta uma vez só:
## duas estrelas com a mesma habilidade não dobram o efeito.
static func perk_total(sim: Simulation, key: String) -> float:
	var seen := {}
	var total := 0.0
	for e in sim.state.employees:
		if perk_active(sim, e) and not seen.has(e.perk):
			seen[e.perk] = true
			total += float(perk_of(sim, e).effects.get(key, 0.0))
	return total


# --- Cultura ------------------------------------------------------------------------------

## -1 (velocidade) a +1 (segurança).
static func culture_axis(sim: Simulation) -> float:
	return clampf((float(sim.state.culture) - 50.0) / 50.0, -1.0, 1.0)


static func shift_culture(sim: Simulation, delta: float, why: String = "") -> void:
	if delta == 0.0:
		return
	sim.state.culture = snappedf(clampf(float(sim.state.culture) + delta, 0.0, 100.0), 0.01)
	if why != "":
		sim.state.culture_log.append({"date": sim.clock.date.to_iso(), "delta": delta, "why": why})
		while sim.state.culture_log.size() > 20:
			sim.state.culture_log.pop_front()


static func culture_name(sim: Simulation) -> String:
	var v := float(sim.state.culture)
	if v >= 70.0:
		return "segurança acima de tudo"
	if v >= 55.0:
		return "cuidadosa"
	if v > 45.0:
		return "equilibrada"
	if v > 30.0:
		return "rápida"
	return "mover rápido e quebrar coisas"


## Modificadores somados de estrelas, cultura e projetos internos. Multiplicadores (velocidade,
## talento) vêm como fator; segurança vem em pontos.
static func modifier(sim: Simulation, key: String) -> float:
	var c := cfg(sim)
	var axis := culture_axis(sim)
	match key:
		"research_speed", "training_speed":
			return (1.0 + perk_total(sim, key)) * (1.0 + ProjectSystem.bonus(sim, key)) * (1.0 - axis * float(c.culture_speed_swing))
		"safety":
			return perk_total(sim, "safety") + ProjectSystem.bonus(sim, "safety") + axis * float(c.culture_safety_points)
		"talent":
			return 1.0 + perk_total(sim, "talent")
	return 0.0


## Termo de moral pela cultura: quem é de segurança gosta de cultura cuidadosa,
## quem é de engenharia prefere velocidade.
static func morale_term(sim: Simulation, person: Dictionary) -> float:
	var pts := float(cfg(sim).culture_morale_points) * culture_axis(sim)
	match str(person.get("specialty", "")):
		"safety":
			return pts
		"engineering":
			return -pts
	return 0.0


# Ganchos chamados por outros sistemas.

static func on_training_done(sim: Simulation, alignment_share: float) -> void:
	var c := cfg(sim)
	if alignment_share >= float(c.culture_alignment_from):
		shift_culture(sim, float(c.culture_alignment), "Treino com alinhamento alto")
	elif alignment_share <= 0.0:
		shift_culture(sim, float(c.culture_no_alignment), "Treino sem alinhamento")


static func on_launch(sim: Simulation, model: Dictionary) -> void:
	var c := cfg(sim)
	if int(model.get("red_team_rounds", 0)) > 0:
		shift_culture(sim, float(c.culture_red_team), "Red teaming antes de lançar %s" % model.name)
	if float(model.safety) < float(c.culture_unsafe_launch_below):
		shift_culture(sim, float(c.culture_unsafe_launch), "Lançou %s com segurança baixa" % model.name)


static func on_incident_response(sim: Simulation, response_id: String) -> void:
	if response_id == "minimizar":
		shift_culture(sim, float(cfg(sim).culture_minimize), "Minimizou um incidente")


# --- Rivais levando seus talentos ---------------------------------------------------------

static func poach_target(sim: Simulation, person: Dictionary) -> bool:
	var best := 0.0
	for k in PeopleSystem.SKILLS:
		best = maxf(best, float(person.skills[k]))
	return person.get("star", false) or best >= float(cfg(sim).poach_min_skill)


static func poach_chance(sim: Simulation, person: Dictionary) -> float:
	var c := cfg(sim)
	var market := float(PeopleSystem.market_salary(sim, person))
	var underpaid := maxf(0.0, market / maxf(float(person.salary), 1.0) - 1.0)
	var resist := float(perk_of(sim, person).get("effects", {}).get("poach_resist", 0.0)) if perk_active(sim, person) else 0.0
	return clampf(float(c.poach_base_chance) * (1.0 + float(c.poach_underpaid_weight) * underpaid) * (1.0 - resist) * (1.0 - FounderSystem.bonus(sim, "poach_resist")), 0.0, float(c.poach_max_chance))


static func _poach_month(sim: Simulation) -> void:
	var c := cfg(sim)
	var s := sim.state
	var rivals := RivalSystem.active_rivals(sim).filter(func(r): return int(s.rivals[r.id].get("cash", 0)) >= int(c.poach_rival_min_cash))
	if rivals.is_empty():
		return
	var busy := {}
	for o in s.poach_offers:
		busy[o.employee_id] = true
	var rng := sim.rng.stream("talent")
	for e in s.employees:
		if busy.has(e.id) or not poach_target(sim, e):
			continue
		if rng.randf() >= poach_chance(sim, e):
			continue
		var r: Dictionary = rivals[rng.randi_range(0, rivals.size() - 1)]
		var salary := int(roundf(float(e.salary) * rng.randf_range(float(c.poach_offer_min), float(c.poach_offer_max)) / 100.0) * 100)
		var deadline := sim.clock.date.copy()
		for i in int(c.poach_offer_days):
			deadline.advance_day()
		s.poach_offers.append({"id": s.new_id("po"), "employee_id": e.id, "name": e.name, "rival_id": r.id, "rival_name": r.name,
			"salary": salary, "deadline": deadline.to_iso()})
		sim.notify("%s recebeu proposta de %s: %s por mês (hoje ganha %s). Cubra a proposta ou libere." % [e.name, r.name,
			FinanceSystem.format_money(salary), FinanceSystem.format_money(int(e.salary))], "warning", true)
		return  # uma proposta por mês, para não empilhar decisões


static func counter_offer(sim: Simulation, offer_id: String) -> String:
	var s := sim.state
	var o := s.find_by_id(s.poach_offers, offer_id)
	if o.is_empty():
		return "Proposta não encontrada."
	var e := s.find_by_id(s.employees, str(o.employee_id))
	s.poach_offers.erase(o)
	if e.is_empty():
		return "Essa pessoa não está mais no lab."
	e.salary = int(o.salary)
	e.morale = clampf(float(e.morale) + float(cfg(sim).poach_counter_morale), 0.0, 100.0)
	sim.notify("%s ficou: você cobriu a proposta de %s." % [e.name, o.rival_name], "success")
	return ""


static func release(sim: Simulation, offer_id: String) -> String:
	var s := sim.state
	var o := s.find_by_id(s.poach_offers, offer_id)
	if o.is_empty():
		return "Proposta não encontrada."
	s.poach_offers.erase(o)
	_leave(sim, o)
	return ""


static func _leave(sim: Simulation, o: Dictionary) -> void:
	var e := sim.state.find_by_id(sim.state.employees, str(o.employee_id))
	if e.is_empty():
		return
	sim.state.employees.erase(e)
	sim.state.talent_lost += 1
	IntelSystem.log_event(sim, str(o.rival_id), "Contratou %s do seu lab" % e.name)
	sim.notify("%s foi para %s." % [e.name, o.rival_name], "warning")
	TeamSystem.on_leave(sim, e)


## Propostas vencidas: a pessoa decide pela proposta, salário e moral.
static func _expire_offers(sim: Simulation) -> void:
	var c := cfg(sim)
	var s := sim.state
	var today := sim.clock.date.to_iso()
	var rng := sim.rng.stream("talent")
	for o in s.poach_offers.duplicate():
		if today < str(o.deadline):
			continue
		s.poach_offers.erase(o)
		var e := s.find_by_id(s.employees, str(o.employee_id))
		if e.is_empty():
			continue
		var leave := clampf(float(o.salary) / maxf(float(e.salary), 1.0) - 1.0 + (60.0 - float(e.morale)) / 100.0,
			float(c.poach_leave_min), float(c.poach_leave_max))
		if rng.randf() < leave:
			_leave(sim, o)
		else:
			sim.notify("%s recusou a proposta de %s e ficou." % [e.name, o.rival_name], "info")


# --- Você levando os talentos deles -------------------------------------------------------

static func hunt_fee(sim: Simulation) -> int:
	var ref := {"skills": {"research": 95, "engineering": 40, "data": 40, "safety": 40}}
	return int(PeopleSystem.market_salary(sim, ref) * float(cfg(sim).hunt_fee_months))


static func hunt_block_reason(sim: Simulation, rival_id: String) -> String:
	if not RivalSystem.is_active(sim, rival_id):
		return "Esse lab não está no mercado."
	var last := ""
	for id in sim.state.hunt_last:
		if str(sim.state.hunt_last[id]) > last:
			last = str(sim.state.hunt_last[id])
	if last != "":
		var since := SimDate.from_iso(last)
		var wait := int(cfg(sim).hunt_cooldown_months) - sim.clock.date.months_since(since)
		if wait > 0:
			return "O headhunter só faz outra busca em %d meses." % wait
	if hunt_fee(sim) > sim.state.cash:
		return "Caixa insuficiente: o headhunter cobra %s." % FinanceSystem.format_money(hunt_fee(sim))
	return ""


static func hunt(sim: Simulation, rival_id: String) -> String:
	var err := hunt_block_reason(sim, rival_id)
	if err != "":
		return err
	var c := cfg(sim)
	var s := sim.state
	var rival := sim.data.get_item("rival", rival_id)
	var rng := sim.rng.stream("talent")
	var person := PeopleSystem.generate_candidate(sim)
	var spec: String = person.specialty
	if rng.randf() < float(c.hunt_star_chance):
		person.star = true
		person.skills[spec] = rng.randi_range(int(c.hunt_star_skill_min), int(c.hunt_star_skill_max))
	else:
		person.skills[spec] = maxi(int(person.skills[spec]), rng.randi_range(int(c.hunt_skill_min), int(c.hunt_skill_max)))
	person.erase("perk")
	assign_perk(sim, person)
	person.from_lab = rival_id
	person.hunted = true
	person.salary = int(roundf(PeopleSystem.market_salary(sim, person) * float(c.hunt_salary_mult) / 100.0) * 100)
	s.candidates.push_front(person)
	s.month_acc.talent = int(s.month_acc.get("talent", 0)) + hunt_fee(sim)
	s.hunt_last[rival_id] = sim.clock.date.to_iso()
	IntelSystem.change_relation(sim, rival_id, float(c.hunt_relation), "você foi atrás do pessoal deles")
	IntelSystem.log_event(sim, rival_id, "Seu headhunter abordou %s" % person.name)
	var st: Dictionary = s.rivals.get(rival_id, {})
	if not st.is_empty():
		var due := SimDate.from_iso(str(st.next_release))
		if due != null:
			for i in int(c.hunt_rival_delay_months):
				due = RivalSystem._add_month(due)
			st.next_release = due.to_iso()
	sim.notify("O headhunter trouxe %s, de %s%s. Contrate na aba Pessoas antes que os candidatos se renovem." % [
		person.name, rival.get("name", rival_id), " (estrela)" if person.star else ""], "success")
	return ""


# --- Dia e mês ----------------------------------------------------------------------------

static func tick_day(sim: Simulation) -> void:
	if not sim.state.poach_offers.is_empty():
		_expire_offers(sim)


static func tick_month(sim: Simulation) -> void:
	var c := cfg(sim)
	var s := sim.state
	match s.work_pace:
		"crunch":
			shift_culture(sim, float(c.culture_crunch_month), "Mês em crunch")
		"tranquilo":
			shift_culture(sim, float(c.culture_calm_month))
	var target := float(c.culture_philosophy_target.get(s.philosophy, 50.0))
	shift_culture(sim, (target - float(s.culture)) * float(c.culture_drift))
	var spot := perk_total(sim, "spotlight_month")
	if spot > 0.0:
		SpotlightSystem.gain(sim, SpotlightSystem.PLAYER, spot, "Estrelas do lab na mídia")
	_poach_month(sim)
