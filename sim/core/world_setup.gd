class_name WorldSetup
extends RefCounted
## Configurações do mundo escolhidas no menu inicial. Viram overrides do balance,
## que a Simulation já guarda no save: cada partida carrega as próprias regras,
## sem campo novo no estado. Opções em data/config/mundo.json.
##
## Rascunho: {lab, difficulty, rivals, days, seed}. `seed` é texto; vazio = sorteada.


static func cfg(data: DataRegistry) -> Dictionary:
	return data.get_config("world_setup")


static func default_draft(data: DataRegistry) -> Dictionary:
	var base := data.get_config("balance")
	return {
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
	out["company_name"] = str(draft.lab).strip_edges()
	out["strategy.rivals.max_labs"] = int(draft.rivals)
	out["clock.visible_days_per_month"] = int(draft.days)
	return out


## -1 = sortear.
static func seed_of(draft: Dictionary) -> int:
	var text := str(draft.seed).strip_edges()
	return text.to_int() if text.is_valid_int() else -1
