class_name DataRegistry
extends RefCounted
## Carrega o conteúdo do jogo (tecnologias, rivais, configs) de arquivos JSON.
##
## Formato de cada arquivo:
##   Coleção: {"type": "tech", "items": [ {"id": "...", ...}, ... ]}
##   Config:  {"type": "config", "id": "balance", "values": { ... }}
##
## Erros não derrubam o jogo: ficam em `errors`, com o arquivo de origem, para
## a interface (ou o teste) mostrar. Campos extras são aceitos, o que deixa um
## arquivo novo funcionar numa versão antiga do jogo.

## Campos obrigatórios e tipos por tipo de conteúdo. Números do JSON chegam
## sempre como float no Godot, por isso os campos numéricos são TYPE_FLOAT.
const SCHEMAS := {
	"tech": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"category": TYPE_STRING,
		"research_cost": TYPE_FLOAT,
		"unlock_year": TYPE_FLOAT,
		"requires": TYPE_ARRAY,
	},
	"rival": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"archetype": TYPE_STRING,
		"start_cash": TYPE_FLOAT,
		"first_release": TYPE_STRING,
		"release_interval_months": TYPE_FLOAT,
		"size_offset": TYPE_FLOAT,
		"budget_mult": TYPE_FLOAT,
		"alignment_share": TYPE_FLOAT,
		"tech_lag_months": TYPE_FLOAT,
		"team_quality": TYPE_FLOAT,
		"price_mult": TYPE_FLOAT,
	},
	"gpu": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"pflops": TYPE_FLOAT,
		"monthly_cost": TYPE_FLOAT,
		"unlock_year": TYPE_FLOAT,
	},
	"datacenter": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"unlock_year": TYPE_FLOAT,
		"build_cost": TYPE_FLOAT,
		"power_kw": TYPE_FLOAT,
		"width": TYPE_FLOAT,
		"depth": TYPE_FLOAT,
		"monthly_fixed": TYPE_FLOAT,
	},
	"dc_item": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"piece": TYPE_STRING,
		"width": TYPE_FLOAT,
		"depth": TYPE_FLOAT,
		"price": TYPE_FLOAT,
		"unlock_year": TYPE_FLOAT,
		"power_kw": TYPE_FLOAT,
	},
	"office": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"piece": TYPE_STRING,
		"description": TYPE_STRING,
		"order": TYPE_FLOAT,
		"width": TYPE_FLOAT,
		"depth": TYPE_FLOAT,
		"move_cost": TYPE_FLOAT,
		"monthly_cost": TYPE_FLOAT,
		"mode": TYPE_STRING,
		"block": TYPE_DICTIONARY,
	},
	"dc_site": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"scene": TYPE_STRING,
		"order": TYPE_FLOAT,
		"land_price": TYPE_FLOAT,
		"license_months": TYPE_FLOAT,
		"grid_kw": TYPE_FLOAT,
		"build_mult": TYPE_FLOAT,
		"energy_mult": TYPE_FLOAT,
		"cooling_mult": TYPE_FLOAT,
		"outage_mult": TYPE_FLOAT,
		"serving": TYPE_FLOAT,
		"crew_monthly": TYPE_FLOAT,
		"tax_chance": TYPE_FLOAT,
	},
	"maintenance_plan": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"order": TYPE_FLOAT,
		"cost_mult": TYPE_FLOAT,
		"failure_mult": TYPE_FLOAT,
		"repair_days": TYPE_FLOAT,
	},
	"room_kind": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"piece": TYPE_STRING,
		"min_area": TYPE_FLOAT,
	},
	"campus_item": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"category": TYPE_STRING,
		"piece": TYPE_STRING,
		"width": TYPE_FLOAT,
		"depth": TYPE_FLOAT,
		"price": TYPE_FLOAT,
	},
	"bet": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"order": TYPE_FLOAT,
		"from_year": TYPE_FLOAT,
		"kind": TYPE_STRING,
		"description": TYPE_STRING,
		"goal": TYPE_STRING,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"months": TYPE_FLOAT,
		"valuation_share": TYPE_FLOAT,
		"during": TYPE_DICTIONARY,
		"reward": TYPE_DICTIONARY,
	},
	"service_level": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"order": TYPE_FLOAT,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"cost_mult": TYPE_FLOAT,
		"leave_mult": TYPE_FLOAT,
		"steal_mult": TYPE_FLOAT,
	},
	"scenario": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"order": TYPE_FLOAT,
		"description": TYPE_STRING,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"icon": TYPE_STRING,
		"conditions": TYPE_ARRAY,
	},
	"ending": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"order": TYPE_FLOAT,
		"description": TYPE_STRING,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"icon": TYPE_STRING,
		"conditions": TYPE_ARRAY,
	},
	"achievement": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"category": TYPE_STRING,
		"level": TYPE_FLOAT,
		"description": TYPE_STRING,
		"conditions": TYPE_ARRAY,
	},
	"product_type": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"short_name": TYPE_STRING,
		"description": TYPE_STRING,
		"unlock_year": TYPE_FLOAT,
		"min_capability": TYPE_FLOAT,
		"work": TYPE_FLOAT,
		"launch_cost": TYPE_FLOAT,
		"monthly_fixed": TYPE_FLOAT,
		"reference_price": TYPE_FLOAT,
		"base_users": TYPE_FLOAT,
		"growth_per_year": TYPE_FLOAT,
		"tokens_m_per_user": TYPE_FLOAT,
		"focus": TYPE_STRING,
	},
	"product_feature": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"unlock_year": TYPE_FLOAT,
		"work": TYPE_FLOAT,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"effects": TYPE_DICTIONARY,
	},
	"internal_project": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"work": TYPE_FLOAT,
		"max_level": TYPE_FLOAT,
		"effects": TYPE_DICTIONARY,
		"spotlight": TYPE_FLOAT,
	},
	"automation_phase": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"level": TYPE_FLOAT,
		"tech": TYPE_STRING,
		"min_capability": TYPE_FLOAT,
		"share": TYPE_FLOAT,
		"speed": TYPE_FLOAT,
		"tokens_m": TYPE_FLOAT,
		"error": TYPE_FLOAT,
		"learning": TYPE_FLOAT,
		"morale": TYPE_FLOAT,
		"review": TYPE_FLOAT,
		"gap": TYPE_FLOAT,
		"description": TYPE_STRING,
	},
	"team_focus": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"team": TYPE_STRING,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"effects": TYPE_DICTIONARY,
	},
	"thought": {
		"id": TYPE_STRING,
		"piece": TYPE_STRING,
		"good": TYPE_ARRAY,
		"bad": TYPE_ARRAY,
	},
	"wish": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"check": TYPE_STRING,
		"value": TYPE_FLOAT,
	},
	"star_perk": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"team": TYPE_STRING,
		"effects": TYPE_DICTIONARY,
	},
	"founder_origin": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"skills": TYPE_DICTIONARY,
		"cash": TYPE_FLOAT,
		"reputation": TYPE_DICTIONARY,
	},
	"founder_skill": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"agenda": TYPE_STRING,
		"description": TYPE_STRING,
		"effects": TYPE_DICTIONARY,
	},
	"founder_perk": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"skill": TYPE_STRING,
		"level": TYPE_FLOAT,
		"description": TYPE_STRING,
		"effects": TYPE_DICTIONARY,
	},
	"model_focus": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"unlock_year": TYPE_FLOAT,
		"capability_mult": TYPE_FLOAT,
		"chat_appeal": TYPE_FLOAT,
		"api_utility": TYPE_FLOAT,
	},
	"enterprise_client": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"unlock_year": TYPE_FLOAT,
		"min_capability": TYPE_FLOAT,
		"min_safety": TYPE_FLOAT,
		"months": TYPE_FLOAT,
		"monthly_value": TYPE_FLOAT,
		"tokens_m": TYPE_FLOAT,
		"penalty": TYPE_FLOAT,
	},
	"supplier": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"lore": TYPE_DICTIONARY,
		"description": TYPE_STRING,
		"gains": TYPE_STRING,
		"pays": TYPE_STRING,
		"relation_speed": TYPE_FLOAT,
		"break_mult": TYPE_FLOAT,
		"services": TYPE_DICTIONARY,
		"perk": TYPE_DICTIONARY,
	},
	"supply_plan": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"order": TYPE_FLOAT,
		"months": TYPE_FLOAT,
		"discount": TYPE_FLOAT,
		"description": TYPE_STRING,
	},
	"supply_crisis": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"start": TYPE_STRING,
		"months": TYPE_FLOAT,
		"price_mult": TYPE_FLOAT,
		"quota_mult": TYPE_FLOAT,
		"description": TYPE_STRING,
	},
	"energy_contract": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"price_mult": TYPE_FLOAT,
		"months": TYPE_FLOAT,
	},
	"model_size": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"params_b": TYPE_FLOAT,
		"base_pflop_days": TYPE_FLOAT,
		"inference_cost": TYPE_FLOAT,
		"unlock_year": TYPE_FLOAT,
	},
	"benchmark": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"capability_weight": TYPE_FLOAT,
		"safety_weight": TYPE_FLOAT,
		"difficulty": TYPE_FLOAT,
		"intro_year": TYPE_FLOAT,
	},
	"trait": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"productivity": TYPE_FLOAT,
		"salary_sensitivity": TYPE_FLOAT,
		"salary_ask": TYPE_FLOAT,
		"pace_tolerance": TYPE_FLOAT,
	},
	"funding_offer": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"amount": TYPE_FLOAT,
		"equity": TYPE_FLOAT,
		"compute_credit": TYPE_FLOAT,
	},
	# --- Fase 2: estratégia --------------------------------------------------
	"rival_archetype": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"burn_base": TYPE_FLOAT,
		"reinvest": TYPE_FLOAT,
		"parent_backing": TYPE_BOOL,
		"raise_chance": TYPE_FLOAT,
		"price_reaction": TYPE_FLOAT,
		"launch_reaction_months": TYPE_FLOAT,
		"launch_budget_boost": TYPE_FLOAT,
		"paper_chance": TYPE_FLOAT,
		"open_weights": TYPE_BOOL,
		"automation_lag_months": TYPE_FLOAT,
		"automation_review": TYPE_FLOAT,
		"branch_preferences": TYPE_ARRAY,
	},
	"milestone": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"earliest": TYPE_STRING,
		"capability": TYPE_FLOAT,
		"maturity_boost": TYPE_FLOAT,
		"spotlight": TYPE_FLOAT,
	},
	"philosophy": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"modifiers": TYPE_DICTIONARY,
	},
	# --- Calendário do mundo e eras ----------------------------------------
	"era": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"start": TYPE_STRING,
		"description": TYPE_STRING,
		"goals": TYPE_ARRAY,
	},
	"world_event": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"month": TYPE_FLOAT,
		"from_year": TYPE_FLOAT,
		"description": TYPE_STRING,
		"default_choice": TYPE_STRING,
		"choices": TYPE_ARRAY,
	},
	"hype_cycle": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"kind": TYPE_STRING,
		"start": TYPE_STRING,
		"months": TYPE_FLOAT,
		"demand_mult": TYPE_FLOAT,
		"valuation_mult": TYPE_FLOAT,
	},
	# --- Segurança e incidentes --------------------------------------------
	"incident": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"description": TYPE_STRING,
		"source": TYPE_STRING,
		"from_year": TYPE_FLOAT,
		"weight": TYPE_FLOAT,
		"effects": TYPE_DICTIONARY,
		"default_response": TYPE_STRING,
		"responses": TYPE_ARRAY,
	},
	"story": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"text": TYPE_STRING,
		"cast": TYPE_DICTIONARY,
		"default_choice": TYPE_STRING,
		"choices": TYPE_ARRAY,
	},
	# --- Reputação com memória e imprensa ----------------------------------
	"reputation_threshold": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"axis": TYPE_STRING,
		"min": TYPE_FLOAT,
		"effect": TYPE_STRING,
		"value": TYPE_FLOAT,
		"description": TYPE_STRING,
	},
	"launch_reaction": {
		"id": TYPE_STRING,
		"archetype": TYPE_STRING,
		"mood": TYPE_STRING,
		"text": TYPE_STRING,
	},
	"headline": {
		"id": TYPE_STRING,
		"kind": TYPE_STRING,
		"tone": TYPE_STRING,
		"text": TYPE_STRING,
	},
	# --- Pesquisa em profundidade -------------------------------------------
	"research_area": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
	},
	"research_branch": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"techs": TYPE_ARRAY,
		"excludes": TYPE_ARRAY,
		"exclusion": TYPE_STRING,
		"delay_cost_mult": TYPE_FLOAT,
	},
	"data_source": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"kind": TYPE_STRING,
		"cost_per_btoken": TYPE_FLOAT,
		"quality": TYPE_FLOAT,
		"max_btokens_per_month": TYPE_FLOAT,
		"unlock_year": TYPE_FLOAT,
		"legal_risk_per_100b": TYPE_FLOAT,
	},
	"investor": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"archetype": TYPE_STRING,
		"valuation_premium": TYPE_FLOAT,
		"min_round": TYPE_FLOAT,
		"board_seat": TYPE_BOOL,
		"patience": TYPE_FLOAT,
		"goals": TYPE_ARRAY,
		"vetoes": TYPE_ARRAY,
	},
	"board_goal": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"metric": TYPE_STRING,
		"mode": TYPE_STRING,
		"target": TYPE_FLOAT,
		"months": TYPE_FLOAT,
		"fail_pressure": TYPE_FLOAT,
		"success_relief": TYPE_FLOAT,
	},
	# --- Glossário (termos explicados na interface) ---------------------------
	"glossary_term": {
		"id": TYPE_STRING,
		"term": TYPE_STRING,
		"category": TYPE_STRING,
		"short": TYPE_STRING,
	},
	"tutorial_step": {
		"id": TYPE_STRING,
		"order": TYPE_FLOAT,
		"name": TYPE_STRING,
		"text": TYPE_STRING,
		"goal": TYPE_STRING,
		"targets": TYPE_ARRAY,
	},
	"tab_guide": {
		"id": TYPE_STRING,
		"points": TYPE_ARRAY,
	},
}

## Campos opcionais: só checa o tipo quando o campo existe.
const OPTIONAL := {
	"office": {"land": TYPE_FLOAT, "start_blocks": TYPE_FLOAT},
	"gpu": {"power_kw": TYPE_FLOAT},
	"dc_item": {"cooling_kw": TYPE_FLOAT, "cooling_kind": TYPE_STRING, "reach": TYPE_FLOAT, "ports": TYPE_FLOAT,
		"power_share": TYPE_FLOAT, "max_per_building": TYPE_FLOAT, "failure": TYPE_FLOAT, "leak_reach": TYPE_FLOAT,
		"backup_share": TYPE_FLOAT, "backup_days": TYPE_FLOAT, "monthly_cost": TYPE_FLOAT},
	"campus_item": {"unlock_year": TYPE_FLOAT, "seat": TYPE_BOOL, "walkable": TYPE_BOOL, "productivity": TYPE_FLOAT,
		"comfort": TYPE_FLOAT, "serves": TYPE_FLOAT, "noise": TYPE_FLOAT,
		"review": TYPE_FLOAT, "agents": TYPE_FLOAT, "tech": TYPE_STRING},
	"room_kind": {"team": TYPE_STRING, "productivity": TYPE_FLOAT, "boost": TYPE_FLOAT, "desks": TYPE_FLOAT, "needs": TYPE_ARRAY},
	"bet": {"target_mult": TYPE_FLOAT, "min_safety": TYPE_FLOAT, "min_government": TYPE_FLOAT},
	"scenario": {"until": TYPE_STRING, "overrides": TYPE_DICTIONARY, "multiply": TYPE_DICTIONARY, "setup": TYPE_DICTIONARY},
	"ending": {"tab": TYPE_STRING, "action": TYPE_STRING, "trust": TYPE_DICTIONARY, "win": TYPE_DICTIONARY, "lose": TYPE_DICTIONARY},
	"achievement": {"item": TYPE_STRING, "secret": TYPE_BOOL, "streak": TYPE_FLOAT},
	"automation_phase": {"stations": TYPE_BOOL},
	"supplier": {"rival_share": TYPE_FLOAT, "signing_credit": TYPE_FLOAT},
	"energy_contract": {"reputation": TYPE_DICTIONARY},
	"enterprise_client": {"focus": TYPE_STRING, "reputation_done": TYPE_DICTIONARY},
	"tech": {"kind": TYPE_STRING, "description": TYPE_STRING, "effects": TYPE_DICTIONARY, "tier": TYPE_FLOAT, "risk": TYPE_FLOAT},
	"research_area": {"description": TYPE_STRING},
	"world_event": {"to_year": TYPE_FLOAT, "every_years": TYPE_FLOAT},
	"hype_cycle": {"description": TYPE_STRING},
	"story": {"from_year": TYPE_FLOAT, "conditions": TYPE_ARRAY, "weight": TYPE_FLOAT, "chain": TYPE_BOOL},
	"reputation_threshold": {"event": TYPE_STRING, "data_kind": TYPE_STRING},
	"rival": {"description": TYPE_STRING, "entry": TYPE_STRING},
	"rival_archetype": {"description": TYPE_STRING},
	"philosophy": {"reputation_gain": TYPE_DICTIONARY, "branch_cost_mult": TYPE_DICTIONARY, "restrictions": TYPE_DICTIONARY},
	"research_branch": {"description": TYPE_STRING},
	"data_source": {"description": TYPE_STRING, "risk_from_year": TYPE_FLOAT, "lawsuit_cost_min": TYPE_FLOAT,
		"lawsuit_cost_max": TYPE_FLOAT, "lawsuit_reputation": TYPE_DICTIONARY,
		"acquire_reputation_per_100b": TYPE_DICTIONARY, "requires_capability": TYPE_FLOAT},
	"investor": {"description": TYPE_STRING, "requires_philosophy": TYPE_ARRAY, "requires_reputation": TYPE_DICTIONARY},
	"board_goal": {"recurring": TYPE_BOOL},
	"glossary_term": {"long": TYPE_STRING, "formula": TYPE_STRING, "gains": TYPE_STRING, "pays": TYPE_STRING,
		"aliases": TYPE_ARRAY, "related": TYPE_ARRAY, "tab": TYPE_STRING, "tech": TYPE_STRING},
	"tutorial_step": {"needs": TYPE_ARRAY, "pause": TYPE_BOOL},
}

## Listas fechadas da Fase 2. Mesma ideia de TECH_EFFECTS: um nome fora da
## lista é erro, para um erro de digitação não passar calado.
const PHILOSOPHY_MODIFIERS := ["research_speed", "talent", "safety", "revenue", "board_pressure",
	"paper_reputation", "ecosystem_growth", "lawsuit_risk"]
const PHILOSOPHY_RESTRICTIONS := ["min_launch_safety", "closed_launch_reputation"]
const REPUTATION_AXES := ["public", "scientific", "government"]
const BRANCH_EXCLUSIONS := ["delay", "lock"]
const DATA_SOURCE_KINDS := ["public", "web", "licensed", "synthetic"]
const BOARD_METRICS := ["annual_revenue", "models_launched", "safety", "capability", "market_share"]
const BOARD_GOAL_MODES := ["multiply", "add", "at_least"]
## Ações que um investidor pode vetar (ids usados por StrategySystem.check_veto).
const VETOABLE_ACTIONS := ["release_weights", "publish_paper", "change_philosophy"]

## Efeitos que uma tecnologia pode ter. Um nome fora desta lista é erro, porque
## um efeito com erro de digitação não faria nada e passaria calado.
## Calendário do mundo e eras: métricas das metas, efeitos das escolhas e
## recompensas, eixos que mexem na chance de uma escolha dar certo.
const ERA_METRICS := ["models_launched", "capability", "papers", "techs_researched", "market_share", "spotlight",
	"area_level", "safety", "milestones_won", "rep_public", "rep_scientific", "rep_government", "annual_revenue"]
const WORLD_EFFECTS := ["cash", "spotlight", "public", "scientific", "government", "board_pressure"]
const WORLD_CHANCE_AXES := ["public", "scientific", "government", "model_safety", "review"]
const WORLD_REQUIRES := ["researched", "launched_model"]
const HYPE_KINDS := ["hype", "inverno"]
const TECH_EFFECTS := ["capability", "safety", "inference", "train_cost", "training_speed"]
const TECH_KINDS := ["global", "model"]
const THRESHOLD_EFFECTS := ["government_contract", "event_chance", "data_discount", "valuation_mult"]
const HEADLINE_TONES := ["good", "neutral", "bad", "any"]
const HEADLINE_KINDS := ["launch", "record", "paper", "open_weights", "milestone", "lawsuit", "event_success",
	"event_fail", "threshold_gain", "threshold_loss", "rival_bankrupt", "philosophy", "rival_launch",
	"rival_record", "rival_paper", "partnership", "incident", "rival_incident"]
const CAMPUS_CATEGORIES := ["mesa", "convivio", "trabalho", "marca", "conquista"]
## Campos que cada tipo de aposta exige além do esquema.
const BET_KINDS := {"record": [], "share": ["target_mult"], "research": [], "contract": ["min_safety", "min_government"]}
const BET_EFFECTS := ["capability_mult", "appeal", "loyalty", "spotlight", "income_mult", "months"]
const COOLING_KINDS := ["ar", "liquida"]
const ACHIEVEMENT_CATEGORIES := ["modelos", "pesquisa", "negocio", "pessoas", "infra", "seguranca", "desafios", "finais"]
## O que uma fornecedora vende, com os campos de cada serviço, e o benefício de parceira.
const SUPPLIER_SERVICES := {
	"compute": ["perf", "price", "delay", "delay_spread", "perf_spread", "quota"],
	"storage": ["price", "improve"],
	"processing": ["price", "improve", "quality", "quality_per_year"],
}
const SUPPLIER_PERKS := ["inference_capacity", "training_speed", "break_fee", "processing_quality", "lawsuit_risk"]
const SUPPLIER_LORE := ["founded", "base", "founder", "motto", "story"]
## Histórias inesperadas: quem pode estar no elenco, o que muda e do que a chance depende.
const STORY_PICKS := ["any", "veteran", "newcomer", "unhappy", "leader", "partner", "rival", "model",
	"research", "engineering", "data", "safety"]
const STORY_EFFECTS := ["cash_months", "spotlight", "public", "scientific", "government", "board_pressure", "team_morale",
	"research_days", "culture", "safety", "relation", "bond", "candidate", "people"]
const STORY_PERSON_EFFECTS := ["morale", "skill", "leadership", "raise", "leave"]
const STORY_AXES := ["morale", "leadership", "skill", "bond", "relation", "team", "culture", "public", "scientific", "government"]
## O que o começo de um cenário sabe arrumar (ver ScenarioSystem).
const SCENARIO_SETUP := ["from", "bot", "reputation", "techs", "techs_until", "philosophy", "morale", "board_pressure", "offline_months", "cash"]
const GOAL_FORMATS := ["", "pct", "money", "flag"]
const INCIDENT_SOURCES := ["api", "open_weights", "internal", "control"]

var errors: Array[String] = []
var warnings: Array[String] = []

var _items: Dictionary = {}    # type -> { id -> Dictionary }
var _sources: Dictionary = {}  # "type:id" -> caminho do arquivo
var _configs: Dictionary = {}  # id -> Dictionary


## Carrega todos os .json de `root` e subpastas, em ordem alfabética (a ordem do
## DirAccess muda entre sistemas operacionais, e isso mudaria a ordem dos itens).
## `allow_override`: um id repetido substitui o anterior. É o que um mod vai usar.
func load_dir(root: String, allow_override: bool = false) -> void:
	for path in _list_json_files(root):
		load_file(path, allow_override)


func load_file(path: String, allow_override: bool = false) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty() and FileAccess.get_open_error() != OK:
		errors.append("%s: não foi possível abrir (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	load_text(text, path, allow_override)


func load_text(text: String, source: String = "<texto>", allow_override: bool = false) -> void:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s:%d: JSON inválido: %s" % [source, json.get_error_line(), json.get_error_message()])
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		errors.append("%s: o arquivo deve ser um objeto JSON" % source)
		return
	var doc: Dictionary = json.data
	var type := str(doc.get("type", ""))
	if type == "config":
		_register_config(doc, source, allow_override)
	elif SCHEMAS.has(type):
		var items = doc.get("items")
		if typeof(items) != TYPE_ARRAY:
			errors.append("%s: falta a lista \"items\"" % source)
			return
		for i in items.size():
			_register_item(type, items[i], "%s[%d]" % [source, i], allow_override)
	else:
		errors.append("%s: tipo desconhecido \"%s\"" % [source, type])


func _register_config(doc: Dictionary, source: String, allow_override: bool) -> void:
	var id := str(doc.get("id", ""))
	if id.is_empty() or typeof(doc.get("values")) != TYPE_DICTIONARY:
		errors.append("%s: config precisa de \"id\" e \"values\"" % source)
		return
	if _configs.has(id) and not allow_override:
		errors.append("%s: config \"%s\" duplicado" % [source, id])
		return
	_configs[id] = doc["values"]


func _register_item(type: String, item, source: String, allow_override: bool) -> void:
	if typeof(item) != TYPE_DICTIONARY:
		errors.append("%s: item deve ser um objeto" % source)
		return
	var schema: Dictionary = SCHEMAS[type]
	var ok := true
	for field in schema:
		if not item.has(field):
			errors.append("%s: campo obrigatório \"%s\" ausente" % [source, field])
			ok = false
		elif typeof(item[field]) != schema[field]:
			errors.append("%s: campo \"%s\" deveria ser %s" % [source, field, type_string(schema[field])])
			ok = false
	for field in OPTIONAL.get(type, {}):
		if item.has(field) and typeof(item[field]) != OPTIONAL[type][field]:
			errors.append("%s: campo \"%s\" deveria ser %s" % [source, field, type_string(OPTIONAL[type][field])])
			ok = false
	if ok and type == "tech":
		ok = _check_tech(item, source)
	if ok and type == "glossary_term":
		ok = _check_glossary_term(item, source)
	if ok:
		ok = _check_strategy_item(type, item, source)
	if not ok:
		return
	var id: String = item["id"]
	var bucket: Dictionary = _items.get_or_add(type, {})
	var key := "%s:%s" % [type, id]
	if bucket.has(id):
		if not allow_override:
			errors.append("%s: id \"%s\" duplicado (já definido em %s)" % [source, id, _sources[key]])
			return
		warnings.append("%s: \"%s\" substitui a versão de %s" % [source, id, _sources[key]])
	bucket[id] = item
	_sources[key] = source


func _check_tech(item: Dictionary, source: String) -> bool:
	var ok := true
	if not str(item.get("kind", "global")) in TECH_KINDS:
		errors.append("%s: \"kind\" deve ser um de %s" % [source, TECH_KINDS])
		ok = false
	var effects: Dictionary = item.get("effects", {})
	for key in effects:
		if not key in TECH_EFFECTS:
			errors.append("%s: efeito desconhecido \"%s\" (válidos: %s)" % [source, key, ", ".join(TECH_EFFECTS)])
			ok = false
		elif typeof(effects[key]) != TYPE_FLOAT:
			errors.append("%s: efeito \"%s\" deve ser número" % [source, key])
			ok = false
	return ok


## Valores de listas fechadas nos tipos da Fase 2.
func _check_strategy_item(type: String, item: Dictionary, source: String) -> bool:
	var n := errors.size()
	match type:
		"philosophy":
			_check_keys(item.modifiers, PHILOSOPHY_MODIFIERS, source, "modificador")
			_check_keys(item.get("restrictions", {}), PHILOSOPHY_RESTRICTIONS, source, "restrição")
			_check_keys(item.get("reputation_gain", {}), REPUTATION_AXES, source, "eixo de reputação")
		"research_branch":
			_check_value(item.exclusion, BRANCH_EXCLUSIONS, source, "exclusion")
		"data_source":
			_check_value(item.kind, DATA_SOURCE_KINDS, source, "kind")
			_check_keys(item.get("lawsuit_reputation", {}), REPUTATION_AXES, source, "eixo de reputação")
			_check_keys(item.get("acquire_reputation_per_100b", {}), REPUTATION_AXES, source, "eixo de reputação")
		"investor":
			_check_keys(item.get("requires_reputation", {}), REPUTATION_AXES, source, "eixo de reputação")
			for v in item.vetoes:
				_check_value(v, VETOABLE_ACTIONS, source, "veto")
		"board_goal":
			_check_value(item.metric, BOARD_METRICS, source, "metric")
			_check_value(item.mode, BOARD_GOAL_MODES, source, "mode")
		"era":
			_check_era(item, source)
		"world_event":
			_check_world_event(item, source)
		"reputation_threshold":
			_check_value(item.axis, REPUTATION_AXES, source, "axis")
			_check_value(item.effect, THRESHOLD_EFFECTS, source, "effect")
			if item.effect == "event_chance" and not item.has("event"):
				errors.append("%s: limiar event_chance precisa de \"event\"" % source)
			if item.effect == "data_discount":
				_check_value(item.get("data_kind", ""), DATA_SOURCE_KINDS, source, "data_kind")
		"supplier":
			_check_keys(item.services, SUPPLIER_SERVICES.keys(), source, "serviço")
			for kind in item.services:
				for field in SUPPLIER_SERVICES.get(kind, []):
					if not item.services[kind].has(field):
						errors.append("%s: serviço \"%s\" sem o campo \"%s\"" % [source, kind, field])
			_check_value(item.perk.get("effect", ""), SUPPLIER_PERKS, source, "perk")
			for field in SUPPLIER_LORE:
				if not item.lore.has(field):
					errors.append("%s: história de \"%s\" sem o campo \"%s\"" % [source, item.id, field])
		"supply_crisis":
			if SimDate.from_iso(str(item.start) + "-01") == null:
				errors.append("%s: \"start\" deve ser AAAA-MM" % source)
		"office":
			_check_value(item.mode, [SpaceSystem.RENT, SpaceSystem.OWN], source, "mode")
			for field in ["width", "depth", "price", "monthly_cost"]:
				if typeof(item.block.get(field)) != TYPE_FLOAT:
					errors.append("%s: bloco de \"%s\" precisa do número \"%s\"" % [source, item.id, field])
					return false
			if int(item.width) % int(item.block.width) != 0 or (int(item.depth) - CampusSystem.RECEPTION_ROWS) % int(item.block.depth) != 0:
				errors.append("%s: os blocos de \"%s\" não fecham a área do prédio" % [source, item.id])
			if item.mode == SpaceSystem.OWN and not item.has("land"):
				errors.append("%s: terreno \"%s\" precisa de \"land\"" % [source, item.id])
			if item.mode == SpaceSystem.RENT and int(item.get("start_blocks", 0)) < 1:
				errors.append("%s: prédio \"%s\" precisa de \"start_blocks\"" % [source, item.id])
		"dc_item":
			if item.has("cooling_kw"):
				_check_value(item.get("cooling_kind", ""), COOLING_KINDS, source, "cooling_kind")
			if (item.has("cooling_kw") or item.has("ports")) and not item.has("reach"):
				errors.append("%s: item \"%s\" precisa de \"reach\"" % [source, item.id])
		"campus_item":
			_check_value(item.category, CAMPUS_CATEGORIES, source, "category")
			if (item.has("comfort") or item.has("productivity") or item.has("review")) and not item.get("seat", false) and not item.has("serves"):
				errors.append("%s: item \"%s\" com efeito precisa de \"serves\"" % [source, item.id])
		"achievement":
			_check_achievement(item, source)
		"bet":
			_check_value(item.kind, BET_KINDS.keys(), source, "kind")
			_check_keys(item.during, BET_EFFECTS, source, "efeito")
			_check_keys(item.reward, BET_EFFECTS, source, "prêmio")
			for field in BET_KINDS.get(item.kind, []):
				if not item.has(field):
					errors.append("%s: aposta \"%s\" precisa de \"%s\"" % [source, item.id, field])
		"scenario":
			_check_goals(item, source)
			_check_keys(item.get("setup", {}), SCENARIO_SETUP, source, "começo")
			_check_keys(item.get("setup", {}).get("reputation", {}), REPUTATION_AXES, source, "eixo de reputação")
			if not item.conditions.is_empty() and SimDate.from_iso(str(item.get("until", "")) + "-01") == null:
				errors.append("%s: cenário \"%s\" precisa de \"until\" (AAAA-MM)" % [source, item.id])
		"ending":
			_check_goals(item, source)
			if item.has("win") and not item.has("action"):
				errors.append("%s: final \"%s\" precisa do texto do botão em \"action\"" % [source, item.id])
			if item.has("trust") and not item.has("lose"):
				errors.append("%s: final \"%s\" tem sorteio e não diz como dá errado (\"lose\")" % [source, item.id])
		"incident":
			_check_incident(item, source)
		"story":
			_check_story(item, source)
		"launch_reaction":
			_check_value(item.mood, LaunchSystem.HUMORES, source, "mood")
		"headline":
			_check_value(item.tone, HEADLINE_TONES, source, "tone")
			_check_value(item.kind, HEADLINE_KINDS, source, "kind")
		"hype_cycle":
			_check_value(item.kind, HYPE_KINDS, source, "kind")
			if SimDate.from_iso(str(item.start) + "-01") == null:
				errors.append("%s: \"start\" deve ser AAAA-MM" % source)
	return errors.size() == n


func _check_achievement(item: Dictionary, source: String) -> void:
	_check_value(item.category, ACHIEVEMENT_CATEGORIES, source, "category")
	if int(item.level) < 1 or int(item.level) > 3:
		errors.append("%s: \"level\" deve ser de 1 a 3" % source)
	if item.conditions.is_empty():
		errors.append("%s: conquista \"%s\" sem condições sairia de graça" % [source, item.id])
	for c in item.conditions:
		if typeof(c) != TYPE_DICTIONARY or not c.has("metric") or not (c.has("min") or c.has("max") or c.has("is")):
			errors.append("%s: condição da conquista \"%s\" precisa de metric e de min, max ou is" % [source, item.id])


func _check_goals(item: Dictionary, source: String) -> void:
	for c in item.conditions:
		if typeof(c) != TYPE_DICTIONARY or not c.has("metric") or not c.has("label") or not (c.has("min") or c.has("max") or c.has("min_cfg")):
			errors.append("%s: condição de \"%s\" precisa de metric, label e de min, max ou min_cfg" % [source, item.id])
		else:
			_check_value(c.get("format", ""), GOAL_FORMATS, source, "format")


func _check_era(item: Dictionary, source: String) -> void:
	if SimDate.from_iso(str(item.start) + "-01") == null:
		errors.append("%s: \"start\" deve ser AAAA-MM" % source)
	for g in item.goals:
		if typeof(g) != TYPE_DICTIONARY or not g.has("id") or not g.has("name") or typeof(g.get("target")) != TYPE_FLOAT:
			errors.append("%s: meta da era precisa de id, name e target numérico" % source)
			continue
		_check_value(g.get("metric", ""), ERA_METRICS, source, "metric")
		_check_keys(g.get("reward", {}), WORLD_EFFECTS, source, "recompensa")


func _check_world_event(item: Dictionary, source: String) -> void:
	if int(item.month) < 1 or int(item.month) > 12:
		errors.append("%s: \"month\" deve ser de 1 a 12" % source)
	var ids := []
	for c in item.choices:
		if typeof(c) != TYPE_DICTIONARY or not c.has("id") or not c.has("name") or typeof(c.get("cost")) != TYPE_FLOAT:
			errors.append("%s: escolha precisa de id, name e cost numérico" % source)
			continue
		ids.append(c.id)
		_check_keys(c.get("effects", {}), WORLD_EFFECTS, source, "efeito")
		_check_keys(c.get("fail_effects", {}), WORLD_EFFECTS, source, "efeito")
		_check_keys(c.get("requires", {}), WORLD_REQUIRES, source, "requisito")
		if c.has("chance"):
			_check_value(c.chance.get("axis", ""), WORLD_CHANCE_AXES, source, "chance.axis")
	if not item.default_choice in ids:
		errors.append("%s: default_choice \"%s\" não é uma das escolhas" % [source, item.default_choice])


## Respostas a incidentes seguem o formato das escolhas do calendário, mais
## `offline_months`, `safety_patch`, `max_autonomy`, `gap_cut` e, nas crises de
## controle, `stop_loop`, `fail_next` e `fail_end`; o custo é opcional.
func _check_incident(item: Dictionary, source: String) -> void:
	_check_value(item.source, INCIDENT_SOURCES, source, "source")
	_check_keys(item.effects, WORLD_EFFECTS, source, "efeito")
	var ids := []
	for r in item.responses:
		if typeof(r) != TYPE_DICTIONARY or not r.has("id") or not r.has("name"):
			errors.append("%s: resposta precisa de id e name" % source)
			continue
		ids.append(r.id)
		_check_keys(r.get("effects", {}), WORLD_EFFECTS, source, "efeito")
		_check_keys(r.get("fail_effects", {}), WORLD_EFFECTS, source, "efeito")
		if r.has("chance"):
			_check_value(r.chance.get("axis", ""), WORLD_CHANCE_AXES, source, "chance.axis")
	if not item.default_response in ids:
		errors.append("%s: default_response \"%s\" não é uma das respostas" % [source, item.default_response])


## Erro de digitação em papel, efeito ou eixo deixaria a história muda ou com chance errada.
func _check_story(item: Dictionary, source: String) -> void:
	for role in item.cast:
		_check_value(item.cast[role], STORY_PICKS, source, "cast.%s" % role)
	var ids := []
	var texts := [item.text]
	for c in item.choices:
		if typeof(c) != TYPE_DICTIONARY or not c.has("id") or not c.has("name"):
			errors.append("%s: escolha precisa de id e name" % source)
			continue
		ids.append(c.id)
		texts.append(c.name)
		_check_story_effects(item, c.get("effects", {}), source)
		if not c.has("later"):
			continue
		if not c.later.has_all(["months", "chance", "good", "bad"]) or not c.later.chance.has("base"):
			errors.append("%s: volta de \"%s\" precisa de months, chance, good e bad" % [source, c.id])
			continue
		var chance: Dictionary = c.later.chance
		if chance.has("axis"):
			_check_value(chance.axis, STORY_AXES, source, "chance.axis")
			var needs := {"bond": "b", "relation": "r"}
			var role := str(chance.get("role", "a" if chance.axis in StorySystem.PEOPLE_AXES else needs.get(chance.axis, "")))
			if role != "" and not item.cast.has(role):
				errors.append("%s: a chance de \"%s\" usa o papel \"%s\", fora do elenco" % [source, c.id, role])
		for side in [c.later.good, c.later.bad]:
			texts.append(str(side.get("text", "")))
			_check_story_effects(item, side.get("effects", {}), source)
	if not item.default_choice in ids:
		errors.append("%s: default_choice \"%s\" não é uma das escolhas" % [source, item.default_choice])
	var re := RegEx.create_from_string("\\{(\\w*)\\}")
	for t in texts:
		if str(t) == "":
			errors.append("%s: texto vazio" % source)
		for m in re.search_all(str(t)):
			if not item.cast.has(m.get_string(1)):
				errors.append("%s: \"%s\" cita um papel fora do elenco" % [source, t])


func _check_story_effects(item: Dictionary, effects: Dictionary, source: String) -> void:
	_check_keys(effects, STORY_EFFECTS, source, "efeito")
	if (effects.has("relation") and not item.cast.has("r")) or (effects.has("bond") and not item.cast.has("b")):
		errors.append("%s: efeito de relação sem o papel no elenco" % source)
	for role in effects.get("people", {}):
		if not item.cast.has(role):
			errors.append("%s: efeito em \"%s\", fora do elenco" % [source, role])
		_check_keys(effects.people[role], STORY_PERSON_EFFECTS, source, "efeito")


func _check_keys(d: Dictionary, valid: Array, source: String, what: String) -> void:
	for key in d:
		if not key in valid:
			errors.append("%s: %s desconhecido \"%s\" (válidos: %s)" % [source, what, key, ", ".join(valid)])


func _check_value(value, valid: Array, source: String, field: String) -> void:
	if not str(value) in valid:
		errors.append("%s: \"%s\" inválido em \"%s\" (válidos: %s)" % [source, value, field, ", ".join(valid)])


## Referências da Fase 2: técnicas dos ramos, ramos excluídos, metas dos
## investidores, filosofias exigidas. Um ramo também precisa excluir de volta
## quem o exclui, senão a escolha fica de mão única.
func _validate_strategy_references() -> void:
	var techs: Dictionary = _items.get("tech", {})
	var branches: Dictionary = _items.get("research_branch", {})
	var owner := {}
	for id in branches:
		for t in branches[id].techs:
			if not techs.has(t):
				errors.append("ramo \"%s\": técnica \"%s\" não existe" % [id, t])
			elif owner.has(t):
				errors.append("técnica \"%s\" está em dois ramos (%s e %s)" % [t, owner[t], id])
			owner[t] = id
		for ex in branches[id].excludes:
			if not branches.has(ex):
				errors.append("ramo \"%s\": ramo excluído \"%s\" não existe" % [id, ex])
			elif not id in branches[ex].excludes:
				errors.append("ramo \"%s\" exclui \"%s\", mas não o contrário" % [id, ex])
	var archetypes: Dictionary = _items.get("rival_archetype", {})
	if not archetypes.is_empty():
		var reactions: Dictionary = _items.get("launch_reaction", {})
		for id in reactions:
			if not archetypes.has(reactions[id].archetype):
				errors.append("reação \"%s\": arquétipo \"%s\" não existe" % [id, reactions[id].archetype])
		for id in archetypes:
			for b in archetypes[id].branch_preferences:
				if not branches.has(b):
					errors.append("arquétipo \"%s\": ramo \"%s\" não existe" % [id, b])
		var rivals: Dictionary = _items.get("rival", {})
		for id in rivals:
			if not archetypes.has(rivals[id].archetype):
				errors.append("rival \"%s\": arquétipo \"%s\" não existe" % [id, rivals[id].archetype])
	var milestones: Dictionary = _items.get("milestone", {})
	for id in milestones:
		var parts := str(milestones[id].earliest).split("-")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			errors.append("marco \"%s\": earliest \"%s\" não é AAAA-MM" % [id, milestones[id].earliest])
	var philosophies: Dictionary = _items.get("philosophy", {})
	for id in philosophies:
		for b in philosophies[id].get("branch_cost_mult", {}):
			if not branches.has(b):
				errors.append("filosofia \"%s\": ramo \"%s\" não existe" % [id, b])
	var goals: Dictionary = _items.get("board_goal", {})
	var investors: Dictionary = _items.get("investor", {})
	for id in investors:
		for g in investors[id].goals:
			if not goals.has(g):
				errors.append("investidor \"%s\": meta \"%s\" não existe" % [id, g])
		for p in investors[id].get("requires_philosophy", []):
			if not philosophies.has(p):
				errors.append("investidor \"%s\": filosofia \"%s\" não existe" % [id, p])


## Checa referências entre itens depois de tudo carregado: pré-requisitos de
## tecnologia que não existem e ciclos na árvore (A exige B que exige A).
func validate_references() -> void:
	# Afinidade vale nos dois sentidos: se só um lado declara, a relação mudaria
	# conforme a ordem em que as duas pessoas entraram na equipe.
	var traits: Dictionary = _items.get("trait", {})
	for id in traits:
		for list in ["gets_along", "clashes"]:
			for other in traits[id].get(list, []):
				if not traits.has(other):
					errors.append("personalidade \"%s\": \"%s\" não existe" % [id, other])
				elif not id in traits[other].get(list, []):
					errors.append("personalidade \"%s\": falta \"%s\" em %s" % [other, id, list])
	for kind in get_all("room_kind"):
		for any in kind.get("needs", []):
			for item in any:
				if get_item("campus_item", item).is_empty():
					errors.append("sala \"%s\": móvel \"%s\" não existe" % [kind.id, item])
	var techs: Dictionary = _items.get("tech", {})
	for id in techs:
		for req in techs[id]["requires"]:
			if not techs.has(req):
				errors.append("tech \"%s\": pré-requisito \"%s\" não existe" % [id, req])
	var state := {}  # id -> 1 visitando, 2 concluído
	for id in techs:
		_find_cycle(id, techs, state, [])
	# Com áreas carregadas, a categoria de cada técnica precisa ser uma área:
	# um erro de digitação criaria uma área solta, sem nível nem pesquisadores.
	var areas: Dictionary = _items.get("research_area", {})
	for id in techs:
		if not areas.is_empty() and not areas.has(str(techs[id]["category"])):
			errors.append("tech \"%s\": área \"%s\" não existe" % [id, techs[id]["category"]])
		var tier := int(techs[id].get("tier", 1))
		if tier < 1 or tier > 5:
			errors.append("tech \"%s\": \"tier\" deve ser de 1 a 5" % id)
	for item in get_all("campus_item"):
		if item.has("tech") and not techs.is_empty() and not techs.has(str(item.tech)):
			errors.append("item \"%s\": técnica \"%s\" não existe" % [item.id, item.tech])
	# Cada objeto de conquista vem de uma conquista só: sem dono, ninguém o ganha.
	var given := {}
	for a in get_all("achievement"):
		if a.has("item"):
			if given.has(a.item) or get_item("campus_item", a.item).get("category", "") != "conquista":
				errors.append("conquista \"%s\": objeto \"%s\" repetido ou fora da categoria conquista" % [a.id, a.item])
			given[a.item] = true
	for item in get_all("campus_item"):
		if item.category == "conquista" and not given.has(item.id):
			errors.append("item \"%s\": nenhuma conquista dá este objeto" % item.id)
	for sc in get_all("scenario"):
		var setup: Dictionary = sc.get("setup", {})
		for t in setup.get("techs", []):
			if not techs.has(t):
				errors.append("cenário \"%s\": técnica \"%s\" não existe" % [sc.id, t])
		if setup.has("philosophy") and get_item("philosophy", setup.philosophy).is_empty():
			errors.append("cenário \"%s\": filosofia \"%s\" não existe" % [sc.id, setup.philosophy])
	for p in get_all("automation_phase"):
		if not techs.is_empty() and not techs.has(str(p.tech)):
			errors.append("fase \"%s\": técnica \"%s\" não existe" % [p.id, p.tech])
		if float(p.share) <= 0.0 or float(p.share) > 1.0:
			errors.append("fase \"%s\": \"share\" deve ficar entre 0 e 1" % p.id)
	for inc in get_all("incident"):
		for r in inc.responses:
			if r.has("fail_next") and not _items["incident"].has(str(r.fail_next)):
				errors.append("incidente \"%s\": fail_next \"%s\" não existe" % [inc.id, r.fail_next])
	for st in get_all("story"):
		for c in st.choices:
			for side in [c.get("later", {}).get("good", {}), c.get("later", {}).get("bad", {})]:
				if side.has("next") and not bool(get_item("story", side.next).get("chain", false)):
					errors.append("história \"%s\": next \"%s\" não existe ou não é \"chain\"" % [st.id, side.next])
	_validate_strategy_references()
	_validate_glossary_references()
	for perk in get_all("founder_perk"):
		if get_item("founder_skill", perk.skill).is_empty():
			errors.append("founder_perk \"%s\": habilidade \"%s\" não existe" % [perk.id, perk.skill])
	var focuses: Dictionary = _items.get("model_focus", {})
	for t in _items.get("product_type", {}).values():
		if str(t.focus) != "" and not focuses.is_empty() and not focuses.has(str(t.focus)):
			errors.append("produto \"%s\": foco \"%s\" não existe" % [t.id, t.focus])
	for cl in _items.get("enterprise_client", {}).values():
		if str(cl.get("focus", "")) != "" and not focuses.is_empty() and not focuses.has(str(cl.focus)):
			errors.append("cliente \"%s\": foco \"%s\" não existe" % [cl.id, cl.focus])
	var events: Dictionary = _items.get("world_event", {})
	for t in _items.get("reputation_threshold", {}).values():
		if t.effect == "event_chance" and not events.is_empty() and not events.has(str(t.get("event", ""))):
			errors.append("limiar \"%s\": evento \"%s\" não existe" % [t.id, t.get("event", "")])


func _find_cycle(id: String, techs: Dictionary, state: Dictionary, path: Array) -> void:
	if state.get(id, 0) == 2 or not techs.has(id):
		return
	if state.get(id, 0) == 1:
		errors.append("ciclo na árvore de tecnologia: %s" % " -> ".join(path + [id]))
		return
	state[id] = 1
	for req in techs[id]["requires"]:
		_find_cycle(str(req), techs, state, path + [id])
	state[id] = 2


func has_errors() -> bool:
	return not errors.is_empty()


func get_item(type: String, id: String) -> Dictionary:
	return _items.get(type, {}).get(id, {})


## Itens de um tipo, ordenados por id para a ordem ser sempre a mesma.
func get_all(type: String) -> Array:
	var bucket: Dictionary = _items.get(type, {})
	var ids := bucket.keys()
	ids.sort()
	var out := []
	for id in ids:
		out.append(bucket[id])
	return out


func count(type: String) -> int:
	return _items.get(type, {}).size()


func get_config(id: String) -> Dictionary:
	return _configs.get(id, {})


static func _list_json_files(root: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	var files := Array(dir.get_files())
	files.sort()
	for f in files:
		if f.ends_with(".json"):
			out.append(root.path_join(f))
	var subdirs := Array(dir.get_directories())
	subdirs.sort()
	for sub in subdirs:
		out.append_array(_list_json_files(root.path_join(sub)))
	return out


# --- Glossário -------------------------------------------------------------------

## Categorias do glossário, na ordem em que aparecem na aba. Lista fechada pelo
## mesmo motivo de TECH_EFFECTS: um erro de digitação criaria uma categoria solta.
const GLOSSARY_CATEGORIES := ["basico", "compute", "pesquisa", "modelos", "mercado", "pessoas",
	"financas", "investidores", "estrategia"]


func _check_glossary_term(item: Dictionary, source: String) -> bool:
	var n := errors.size()
	_check_value(item.category, GLOSSARY_CATEGORIES, source, "category")
	return errors.size() == n


## Termos relacionados e técnicas ligadas precisam existir. Roda depois de tudo
## carregado, porque um verbete pode citar outro de um arquivo carregado depois.
func _validate_glossary_references() -> void:
	var terms: Dictionary = _items.get("glossary_term", {})
	var techs: Dictionary = _items.get("tech", {})
	for id in terms:
		for rel in terms[id].get("related", []):
			if not terms.has(str(rel)):
				errors.append("glossary_term \"%s\": termo relacionado \"%s\" não existe" % [id, rel])
		var tech := str(terms[id].get("tech", ""))
		if tech != "" and not techs.has(tech):
			errors.append("glossary_term \"%s\": técnica \"%s\" não existe" % [id, tech])
