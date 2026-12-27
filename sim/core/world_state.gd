class_name WorldState
extends RefCounted
## Estado da empresa do jogador e do mundo. Só dados: as regras ficam nos
## sistemas de sim/systems, chamados pela Simulation.
##
## Entidades (funcionários, clusters, modelos...) são Dictionary simples, como
## linhas de uma tabela. Por quê: o save vira uma cópia direta, a migração de
## versão é mexer em chaves e a telemetria lê os mesmos campos.
## Custo: um erro de digitação numa chave não é pego pelo compilador. Por isso
## cada entidade tem um construtor único no sistema dono dela, e os testes
## comparam o estado completo antes e depois do save.
##
## Dinheiro é int (dólares inteiros) para não acumular erro de ponto flutuante.

const MAX_NOTIFICATIONS := 100

var company_name: String = "Novo Lab"
var cash: int = 0
## Custo mensal recorrente (salários + compute + escritório), recalculado todo dia.
var monthly_fixed_costs: int = 0

# Métricas resumidas, atualizadas no fechamento do mês (colunas da telemetria).
var compute_pflops: float = 0.0
var market_share: float = 0.0
var capability_score: float = 0.0
var safety_score: float = 0.0
## Métricas de campus e equipes, que precisam das regras para sair do estado.
## A Simulation refaz a cada ação e a cada mês; metrics() junta às outras.
var summary: Dictionary = {}

# Financiamento
var funding_offer_id: String = ""   # vazio = ainda não captou a rodada seed
var founder_equity: float = 1.0      # fração da empresa que ainda é do fundador
var compute_credit: int = 0          # créditos de nuvem que pagam compute antes do caixa

# Fundador (ver FounderSystem). Vazio = partida sem fundador criado.
# {name, origin, look, skills: {id: nível}, xp: {id: pontos}, focus, focus_since, perks: [ids], log}
var founder: Dictionary = {}

# Pessoas
var next_id: int = 1
var employees: Array = []
var candidates: Array = []
var jobs: Dictionary = {}             # vagas (ver PeopleSystem.open_jobs): {area, since}. Vazio = ninguém se candidata
var work_pace: String = "normal"

# Equipes (ver TeamSystem)
var teams: Dictionary = {}            # equipe -> {name, leader, focus, focus_since}
var bonds: Dictionary = {}            # "id|id" -> {value, chemistry, mediated}

# Projetos e produtos (ver ProjectSystem)
var projects: Array = []               # em andamento
var products: Array = []               # prontos e lançados
var internal: Dictionary = {}          # projeto interno -> nível
var projects_done: int = 0             # entregas desde o começo

# Modelos que trabalham no lab (ver AutomationSystem)
var automation: Dictionary = {}        # {model_id, compute_share, seen, teams}

# Compute
var clusters: Array = []
# Fornecedoras (ver SupplierSystem)
var suppliers: Dictionary = {}        # id -> {relation, launches, storage, processing, deal, last, codev, log}
var supply_contracts: Array = []      # armazenamento e processamento; os de GPU são os clusters
var training_share: float = 0.7      # fração do compute que vai para treino; o resto serve a API

# Campus construído pelo jogador (ver CampusSystem)
var lab_logos: Dictionary = {}        # lab id (ou "player") -> peças da logo (LogoSystem)
var campus: Dictionary = {}           # {office, items, stored, rooms, blocks, land, plot, office_paid, color, emblem, floor, wall}
var achievements: Dictionary = {}     # conquista -> data em que saiu (ver AchievementSystem)

# Pesquisa
var researched: Array = []            # ids, na ordem em que foram concluídos
var research_progress: Dictionary = {} # tech id -> pontos acumulados
var research_queue: Array = []        # ids na ordem de prioridade
var research_points_month: float = 0.0
# Calendário do mundo e eras
var era_id: String = ""               # era atual
var era_goals: Dictionary = {}        # meta da era atual -> data em que foi cumprida
var era_history: Array = []           # [{era_id, done, total, ended}]
var pending_events: Array = []        # [{key, event_id, created}] decisões do calendário em aberto
var event_log: Array = []             # [{date, event_id, choice_id, success}] (últimos 40, para a tela)
var events_joined: int = 0            # eventos em que o lab participou, desde o começo
# Reputação com memória, limiares e imprensa
var reputation_log: Array = []       # [{date, axis, delta, source}]
var reputation_scars: Array = []     # [{axis, amount, source, date}] tetos abaixo de 100
var thresholds_active: Dictionary = {} # limiar -> data em que ligou
var press: Array = []                 # [{date, kind, tone, text}] manchetes
# Compute avançado
var datacenters: Array = []           # [{id, tier, name, site, items, out, blackout}] (ver RackSystem)
var sites: Array = []                 # [{id, ready, paid, announced, tax_until}] terrenos fora do campus (ver SiteSystem)
var owned_gpus: Array = []            # [{id, gpu_id, name, qty, pflops_each, power_kw, unit_price, bought, arrives}]
var energy: Dictionary = {}           # {contract_id, price (por MWh), until}
var upkeep: Dictionary = {}           # {plan, breaks, outages} (ver FaultSystem)
var chat: Dictionary = {}             # {launched, price, users, launched_on, served}
var enterprise_offers: Array = []     # ofertas abertas (cópia do cliente + id, client_id, expires)
var enterprise_contracts: Array = []  # contratos ativos (oferta + months_left, started)
var enterprise_log: Array = []        # [{date, text}]
var api_apps: float = 0.0             # apps de terceiros sobre a API
var culture: float = -1.0             # 0 (velocidade) a 100 (segurança); -1 = ainda não iniciada
var culture_log: Array = []           # [{date, delta, why}]
var poach_offers: Array = []          # propostas de rivais: [{id, employee_id, name, rival_id, rival_name, salary, deadline}]
var hunt_last: Dictionary = {}        # rival id -> data da última abordagem do headhunter
var talent_lost: int = 0              # pessoas levadas por rivais
# Segurança e incidentes
var pending_incidents: Array = []     # [{key, incident_id, model_id, created}] respostas em aberto
var incident_log: Array = []          # [{date, incident_id, model, response_id, success, default}]
var incidents_total: int = 0          # incidentes do jogador desde o começo
var last_incident: String = ""        # data do último incidente (para o intervalo)
var model_offline_until: String = ""  # API fora do ar até essa data (resposta a incidente)
# Dinheiro que aperta (ver BetSystem e CustomerSystem)
var bets: Dictionary = {}             # {active, perks, log, ended}
var customers: Dictionary = {}        # {service, raids, gone, price_cap, ...}
# Histórias inesperadas (ver StorySystem)
var stories: Dictionary = {}          # {next, seen, pending, later, news, log, decided}
var area_xp: Dictionary = {}          # área -> experiência (custo base das técnicas concluídas + descobertas)
var research_attempts: Dictionary = {} # tech id -> tentativas que falharam (zera ao concluir)

# Modelos e produto
var training: Dictionary = {}         # treino em andamento (vazio = nenhum)
var models: Array = []                # modelos do jogador já treinados
var active_model_id: String = ""      # modelo servido na API
var api_price: float = 2.0            # dólares por milhão de tokens

# Mundo
var rivals: Dictionary = {}           # rival id -> {next_release, releases}
var leaderboard: Array = []           # todos os modelos lançados, de todos os labs
var last_market: Dictionary = {}      # resultado do mercado no último mês fechado

# Contabilidade
var month_acc: Dictionary = {}        # custos do mês corrente, acumulados por dia
var statements: Array = []            # DRE de cada mês fechado
var history: Array = []               # linha de métricas de cada mês fechado
var share_history: Dictionary = {}    # lab id -> [market share por mês]
var notifications: Array = []
var months_negative: int = 0
var game_over: Dictionary = {}        # vazio = partida em andamento

# Estratégia (Fase 2). Saves antigos não têm esses campos e carregam com os
# valores padrão abaixo; a reputação é iniciada pela Simulation.
var reputation: Dictionary = {}       # eixo -> 0 a 100
var philosophy: String = ""           # id da filosofia (vazio = nenhuma)
var philosophy_since: String = ""     # data ISO da última escolha
var philosophy_history: Array = []    # [{id, date}]
var branches: Array = []              # ramos exclusivos escolhidos
var papers: Array = []                # [{tech_id, date}]
var talent_boosts: Array = []         # [{until, value, source}]
var ecosystem: float = 0.0            # 0 a 100
var data_stock: Dictionary = {}       # fonte -> {btokens, quality}
var data_bought_month: Dictionary = {} # fonte -> bi de tokens comprados no mês
var lawsuits: Array = []
var funding_rounds: Array = []        # rodadas fechadas depois da seed
var round_offers: Array = []          # propostas na mesa
var board: Array = []                 # ids dos investidores com assento
var board_goals: Array = []
var board_pressure: float = 0.0       # 0 a 100
var valuation: float = 0.0
var ipo: Dictionary = {}              # vazio = capital fechado
var rival_papers: Array = []          # técnicas publicadas por rivais
var maturity_bonus: float = 0.0       # soma dos bônus dos marcos históricos já batidos
var maturity: float = 0.0             # maturidade do mercado no último mês fechado (telemetria)
var spotlight: Dictionary = {}        # lab id -> holofote (0 a 100)
var spotlight_log: Array = []         # últimos ganhos de holofote: {date, lab_id, source, amount}
var milestones: Dictionary = {}       # marco id -> {lab_id, date}
var auto_pause: bool = true           # pausa o relógio em marcos que pedem decisão
var scenario: Dictionary = {}         # {id, start, inherited, result, result_date} (ver ScenarioSystem)
var tutorial: String = ""             # passo do tutorial guiado (ver Roteiro); "" = desligado


func _init() -> void:
	reset_month_acc()


func reset_month_acc() -> void:
	month_acc = {"salaries": 0.0, "compute": 0.0, "severance": 0, "funding": 0, "data": 0, "legal": 0, "grants": 0,
		"events": 0, "awards": 0, "intel": 0, "incidents": 0, "infra": 0.0, "suppliers": 0.0, "capex": 0,
		"products": 0, "chat_revenue": 0, "enterprise_revenue": 0, "software_revenue": 0, "talent": 0,
		"bets": 0, "bet_income": 0, "service": 0}


func is_funded() -> bool:
	return funding_offer_id != ""


func is_game_over() -> bool:
	return not game_over.is_empty()


func find_by_id(list: Array, id: String) -> Dictionary:
	for item in list:
		if item.id == id:
			return item
	return {}


func new_id(prefix: String) -> String:
	var id := "%s%d" % [prefix, next_id]
	next_id += 1
	return id


func get_model(id: String) -> Dictionary:
	return find_by_id(models, id)


func active_model() -> Dictionary:
	return get_model(active_model_id) if active_model_id != "" else {}


func to_dict() -> Dictionary:
	var d := {}
	for key in _FIELDS:
		var v = get(key)
		d[key] = v.duplicate(true) if (v is Dictionary or v is Array) else v
	return d


static func from_dict(d: Dictionary) -> WorldState:
	var s := WorldState.new()
	for key in _FIELDS:
		if not d.has(key):
			continue
		var current = s.get(key)
		var v = d[key]
		if current is Dictionary or current is Array:
			if typeof(v) == typeof(current):
				s.set(key, v.duplicate(true))
		elif current is int:
			s.set(key, int(v))
		elif current is float:
			s.set(key, float(v))
		elif current is bool:
			s.set(key, bool(v))
		else:
			s.set(key, str(v))
	s._normalize_after_load()
	return s


## O JSON devolve todo número como float. Campos de dinheiro e contadores voltam
## a ser int aqui, para a partida carregada se comportar igual à original.
func _normalize_after_load() -> void:
	for e in employees + candidates:
		_ints(e, ["salary", "leadership"])
		for k in e.skills:
			e.skills[k] = int(e.skills[k])
	for k in ["skills", "xp", "look"]:
		var d: Dictionary = founder.get(k, {})
		for id in d:
			if d[id] is float:
				d[id] = int(d[id])
	for c in clusters:
		_ints(c, ["qty", "monthly_cost"])
	for c in supply_contracts:
		_ints(c, ["qty", "monthly_cost"])
	for l in owned_gpus:
		_ints(l, ["qty", "unit_price"])
	for dc in datacenters:
		for it in dc.get("items", []):
			_ints(it, ["x", "z", "rot", "paid"])
	for s in sites:
		_ints(s, ["paid"])
	_ints(campus, ["office_paid", "land"])
	_ints(stories, ["decided"])
	for x in stories.get("pending", []) + stories.get("later", []):
		_ints(x, ["scale"])
	_ints(upkeep, ["breaks", "outages"])
	_ints(campus.get("plot", {}), ["paid"])
	for b in campus.get("blocks", []) + campus.get("plot", {}).get("blocks", []):
		_ints(b, ["block", "paid"])
	for r in campus.get("rooms", []):
		_ints(r, ["x", "z", "w", "d", "paid"])
		r.door = r.door.map(func(v): return int(v))
	for it in campus.get("items", []) + campus.get("stored", []):
		_ints(it, ["x", "z", "rot", "paid"])
	for r in rivals.values():
		_ints(r, ["releases", "cash", "months_negative", "autonomy"])
	for row in statements:
		for k in row:
			if k != "month":
				row[k] = int(row[k])
	for r in funding_rounds + round_offers:
		_ints(r, ["amount", "pre_money"])
	for l in lawsuits:
		_ints(l, ["cost"])
	_ints(ipo, ["amount", "last_quarter_revenue"])
	_ints(bets.get("active", {}), ["total", "installment", "paid", "months_left"])
	for p in bets.get("perks", []):
		_ints(p, ["income"])
	for l in bets.get("log", []):
		_ints(l, ["paid"])
	_ints(customers, ["raids_total", "raids_held"])
	for r in customers.get("raids", []):
		_ints(r, ["value", "cost"])
	talent_lost = int(talent_lost)
	for o in poach_offers:
		_ints(o, ["salary"])
	_ints(training, ["min_days", "days", "generation"])
	for m in models:
		_ints(m, ["stage_days_left", "red_team_rounds", "announce_days", "generation"])
	for k in enterprise_offers + enterprise_contracts:
		_ints(k, ["months", "monthly_value", "penalty", "min_capability", "min_safety"])
		if k.has("months_left"):
			k.months_left = int(k.months_left)
	for p in products:
		_ints(p, ["version"])
	for k in internal:
		internal[k] = int(internal[k])
	_ints(automation, ["seen"])
	_ints(automation.get("loop", {}), ["blind"])
	for t in automation.get("teams", {}).values():
		_ints(t, ["level"])
	for k in ["severance", "funding", "data", "legal", "grants", "events", "awards", "products", "chat_revenue", "enterprise_revenue", "software_revenue", "talent", "bets", "bet_income", "service"]:
		month_acc[k] = int(month_acc.get(k, 0))
	for k in ["salaries", "compute"]:
		month_acc[k] = float(month_acc.get(k, 0.0))


static func _ints(d: Dictionary, keys: Array) -> void:
	for k in keys:
		if d.has(k):
			d[k] = int(d[k])


## Métricas de negócio do mês, na ordem das colunas do CSV de telemetria.
## As seis primeiras vêm da Fase 0 e não mudam de posição.
## Média de um campo entre os rivais ativos (inteligência, relação).
func _rival_avg(key: String) -> float:
	var total := 0.0
	var n := 0
	for id in rivals:
		var st: Dictionary = rivals[id]
		if bool(st.get("alive", true)):
			total += float(st.get(key, 0.0))
			n += 1
	return snappedf(total / n, 0.01) if n > 0 else 0.0


func metrics() -> Dictionary:
	var out := _base_metrics()
	out.merge(summary)
	return out


func _base_metrics() -> Dictionary:
	var last: Dictionary = statements.back() if not statements.is_empty() else {}
	var morale := 0.0
	for e in employees:
		morale += e.morale
	return {
		"cash": cash,
		"monthly_fixed_costs": monthly_fixed_costs,
		"compute_pflops": compute_pflops,
		"market_share": market_share,
		"capability_score": capability_score,
		"safety_score": safety_score,
		"revenue": last.get("revenue", 0),
		"costs": last.get("total_costs", 0),
		"net_income": last.get("net_income", 0),
		"headcount": employees.size(),
		"avg_morale": morale / employees.size() if not employees.is_empty() else 0.0,
		"research_points": research_points_month,
		"techs_researched": researched.size(),
		"models_launched": models.filter(func(m): return m.launched).size(),
		"supplier_cost": last.get("suppliers", 0),
		"tokens_served_m": float(last_market.get("player_served", 0.0)),
		"api_price": api_price,
		"founder_equity": founder_equity,
		"rep_public": reputation.get("public", 0.0),
		"rep_scientific": reputation.get("scientific", 0.0),
		"rep_government": reputation.get("government", 0.0),
		"philosophy": philosophy,
		"ecosystem": ecosystem,
		"papers": papers.size(),
		"open_models": models.filter(func(m): return m.get("open_weights", false)).size(),
		"data_btokens_bought": _data_bought_total(),
		"lawsuits": lawsuits.size(),
		"valuation": valuation,
		"board_pressure": board_pressure,
		"is_public": not ipo.is_empty(),
		"rivals_active": rivals.values().filter(func(r): return r.get("alive", true)).size(),
		"grants": last.get("grants", 0),
		"spotlight": spotlight.get("player", 0.0),
		"milestones_won": milestones.values().filter(func(m): return m.lab_id == "player").size(),
		"maturity": maturity,
		"area_xp_total": area_xp.values().reduce(func(a, b): return a + float(b), 0.0),
		"era_goals_done": era_goals.size() + era_history.reduce(func(a, e): return a + int(e.get("done", 0)), 0),
		"world_events_joined": events_joined,
		"thresholds_active": thresholds_active.size(),
		"intel_avg": _rival_avg("intel"),
		"incidents_total": incidents_total,
		"stories_seen": stories.get("seen", {}).size(),
		"stories_decided": int(stories.get("decided", 0)),
		"owned_units": owned_gpus.reduce(func(acc, l): return acc + int(l.qty), 0),
		"datacenters": datacenters.size(),
		"dc_sites": sites.size(),
		"dc_breaks": int(upkeep.get("breaks", 0)),
		"dc_outages": int(upkeep.get("outages", 0)),
		"office_blocks": campus.get("blocks", []).size(),
		"owns_land": int(campus.get("land", 0)) > 0,
		"chat_users": int(chat.get("users", 0.0)),
		"enterprise_active": enterprise_contracts.size(),
		"api_apps": api_apps,
		"culture": culture,
		"stars": employees.filter(func(e): return e.get("star", false)).size(),
		"talent_lost": talent_lost,
		"product_revenue": int(last.get("chat_revenue", 0)) + int(last.get("enterprise_revenue", 0)) + int(last.get("software_revenue", 0)),
		"products_live": products.filter(func(p): return p.launched != "").size(),
		"projects_active": projects.size(),
		"projects_done": projects_done,
		"relation_avg": _rival_avg("relation"),
		"reputation_scars": reputation_scars.reduce(func(a, sc): return a + float(sc.amount), 0.0),
		"founder_level": founder.get("skills", {}).values().reduce(func(a, v): return a + int(v), 0),
		"founder_focus": founder.get("focus", ""),
		"founder_perks": founder.get("perks", []).size(),
		"achievements": achievements.size(),
		"service_cost": last.get("service", 0),
		"bet_cost": last.get("bets", 0),
		"bets_won": bets.get("log", []).filter(func(l): return l.result == "ganha").size(),
		"bets_lost": bets.get("log", []).filter(func(l): return l.result != "ganha").size(),
		"raids_total": int(customers.get("raids_total", 0)),
		"raids_held": int(customers.get("raids_held", 0)),
		"customers_gone": customers.get("gone", []).reduce(func(a, g): return a + float(g.slice), 0.0),
	}


func _data_bought_total() -> float:
	var total := 0.0
	for st in data_stock.values():
		total += float(st.btokens)
	return total


const _FIELDS := [
	"company_name", "cash", "monthly_fixed_costs", "compute_pflops", "market_share",
	"capability_score", "safety_score", "funding_offer_id", "founder_equity",
	"compute_credit", "next_id", "employees", "candidates", "jobs", "work_pace", "clusters",
	"training_share", "researched", "research_progress", "research_queue",
	"research_points_month", "training", "models", "active_model_id", "api_price",
	"rivals", "leaderboard", "last_market", "month_acc", "statements", "history",
	"share_history", "notifications", "months_negative", "game_over",
	"reputation", "philosophy", "philosophy_since", "philosophy_history", "branches",
	"papers", "talent_boosts", "ecosystem", "data_stock", "data_bought_month", "lawsuits",
	"funding_rounds", "round_offers", "board", "board_goals", "board_pressure", "valuation", "ipo",
	"rival_papers", "maturity_bonus", "maturity", "spotlight", "spotlight_log", "milestones", "auto_pause",
	"area_xp", "research_attempts",
	"era_id", "era_goals", "era_history", "pending_events", "event_log", "events_joined",
	"reputation_log", "reputation_scars", "thresholds_active", "press",
	"pending_incidents", "incident_log", "incidents_total", "last_incident", "model_offline_until", "stories", "bets", "customers",
	"datacenters", "sites", "owned_gpus", "energy", "upkeep", "suppliers", "supply_contracts", "chat", "enterprise_offers", "enterprise_contracts", "enterprise_log", "api_apps", "culture", "culture_log", "poach_offers", "hunt_last", "talent_lost",
	"campus", "lab_logos", "founder", "teams", "bonds", "summary",
	"projects", "products", "internal", "projects_done", "automation", "tutorial", "achievements", "scenario",
]
