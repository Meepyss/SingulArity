class_name WorldSetup
extends RefCounted
## Configurações do mundo escolhidas no menu inicial. Viram overrides do balance,
## que a Simulation já guarda no save: cada partida carrega as próprias regras,
## sem campo novo no estado. Opções em data/config/mundo.json.
##
## Rascunho: {scenario, lab, difficulty, rivals, days, seed}. `seed` é texto; vazio = sorteada.


static func cfg(data: DataRegistry) -> Dictionary:
	return data.get_config("world_setup")


static func default_draft(data: DataRegistry) -> Dictionary:
	var base := data.get_config("balance")
	return {
		"scenario": str(base.scenario),
		"lab": str(base.company_name),
		"difficulty": str(cfg(data).default_difficulty),
		"rivals": max_rivals(data),
		"days": int(base.clock.visible_days_per_month),
		"seed": "",
	}


static func max_rivals(data: DataRegistry) -> int:
	return data.get_all("rival").size()


static func days_options(data: DataRegistry) -> Array:
	var c: Dictionary = data.get_config("balance").clock
	return range(int(c.visible_days_min), int(c.visible_days_max) + 1)


## Minutos reais de um mês na velocidade 1x.
static func month_minutes(data: DataRegistry, days: int) -> float:
	return days * float(data.get_config("balance").clock.day_seconds) / 60.0


static func difficulty(data: DataRegistry, id: String) -> Dictionary:
	for d in cfg(data).difficulties:
		if d.id == id:
			return d
	return {}


## "" quando dá para começar; senão, o que corrigir.
static func error(data: DataRegistry, draft: Dictionary) -> String:
	var name := str(draft.lab).strip_edges()
	var longest := int(data.get_config("balance").campus.name_max_length)
	if data.get_item("scenario", str(draft.scenario)).is_empty():
		return "Escolha um cenário."
	if name == "":
		return "Dê um nome ao laboratório."
	if name.length() > longest:
		return "O nome do laboratório pode ter até %d letras." % longest
	if difficulty(data, str(draft.difficulty)).is_empty():
		return "Escolha uma dificuldade."
	if int(draft.rivals) < int(cfg(data).rivals_min) or int(draft.rivals) > max_rivals(data):
		return "Escolha de %d a %d labs rivais." % [int(cfg(data).rivals_min), max_rivals(data)]
	if not int(draft.days) in days_options(data):
		return "O mês pode ter de %d a %d dias." % [days_options(data)[0], days_options(data)[-1]]
	var text := str(draft.seed).strip_edges()
	if text != "" and (not text.is_valid_int() or text.to_int() < 0 or text.to_int() > SeededRng.MAX_SEED):
		return "A seed é um número de 0 a %d." % SeededRng.MAX_SEED
	return ""


static func overrides(data: DataRegistry, draft: Dictionary) -> Dictionary:
	var out: Dictionary = difficulty(data, str(draft.difficulty)).overrides.duplicate(true)
	var scenario := data.get_item("scenario", str(draft.scenario))
	out.merge(scenario.get("overrides", {}), true)
	# O cenário multiplica o que a dificuldade deixou, em vez de apagar a escolha dela.
	var mult: Dictionary = scenario.get("multiply", {})
	var base := Simulation.build_config(data, out)
	for path in mult:
		out[path] = read(base, path) * float(mult[path])
	out["scenario"] = str(draft.scenario)
	out["company_name"] = str(draft.lab).strip_edges()
	out["strategy.rivals.max_labs"] = int(draft.rivals)
	out["clock.visible_days_per_month"] = int(draft.days)
	return out


## Número num caminho com ponto do balance ("market.growth_per_year").
static func read(config: Dictionary, path: String) -> float:
	var node = config
	for key in path.split("."):
		node = node[key]
	return float(node)


## Cenários na ordem do menu, a partida livre primeiro.
static func scenarios(data: DataRegistry) -> Array:
	var out := data.get_all("scenario")
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


## Ano em que o jogador assume o lab.
static func start_year(data: DataRegistry, id: String) -> int:
	var from := str(data.get_item("scenario", id).get("setup", {}).get("from", ""))
	return int(from.left(4)) if from != "" else int(data.get_config("balance").start_year)


## -1 = sortear.
static func seed_of(draft: Dictionary) -> int:
	var text := str(draft.seed).strip_edges()
	return text.to_int() if text.is_valid_int() else -1
