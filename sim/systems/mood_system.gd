class_name MoodSystem
extends RefCounted
## O que está afetando cada pessoa agora, para o bem ou para o mal, e a frase que
## ela pensaria sobre isso. Só lê: os números são os de `PeopleSystem.morale_parts`
## e do `RoomSystem`, e nenhuma regra depende daqui.
##
## Motivos de moral valem em pontos e os de produção em pontos percentuais. Os dois
## disputam a atenção da pessoa na mesma escala.
##
## Frases em `data/people/pensamentos.json`: `good` e `bad` por motivo, com {colega},
## {lider}, {foco}, {desejo} e {historia} trocados pelo nome certo.

## Entram na conta da moral, mas ninguém pensa sobre a própria personalidade.
const SILENT := ["personalidade"]


## [{id, text, value, unit ("" = pontos de moral, "%" = produção)}], do mais forte
## para o mais fraco.
static func reasons(sim: Simulation, e: Dictionary) -> Array:
	var out := PeopleSystem.morale_parts(sim, e).filter(func(x): return not x.id in SILENT)
	for x in out:
		x["unit"] = ""
	out.append_array(_work_parts(sim, e))
	out.sort_custom(func(a, b): return absf(a.value) > absf(b.value))
	return out


## O que o lugar em que a pessoa senta faz com a produção dela.
static func _work_parts(sim: Simulation, e: Dictionary) -> Array:
	var desk := CampusSystem.desk_of(sim, e.id)
	if desk.is_empty():
		return []
	var out := [
		{"id": "ruido", "text": "Ruído", "value": -100.0 * RoomSystem.noise_penalty(sim, float(e.get("noise", 0.0)))},
		{"id": "mesa_boa", "text": "Mesa", "value": 100.0 * float(CampusSystem.def_of(sim, desk).get("productivity", 0.0))},
	]
	var room := RoomSystem.find(sim, RoomSystem.room_at(sim, Vector2i(int(desk.x), int(desk.z))))
	if not room.is_empty() and RoomSystem.kind_of(sim, room).get("team", "-") == e.team and RoomSystem.has_function(sim, room):
		out.append({"id": "sala", "text": "Sala da equipe", "value": 100.0 * float(RoomSystem.kind_of(sim, room).get("productivity", 0.0))})
	for x in out:
		x["unit"] = "%"
	return out.filter(func(x): return x.value != 0.0)


## Motivos fortes o bastante para virar pensamento.
static func strong(sim: Simulation, e: Dictionary) -> Array:
	return reasons(sim, e).filter(func(x): return absf(x.value) >= float(sim.cfg.people.thought_min_weight))


## Um dos motivos fortes, com mais chance para o mais forte, e a frase dele:
## {id, text, value, unit, good, line, piece}. {} quando nada pesa. `pick` escolhe:
## o mesmo número dá sempre o mesmo pensamento, sem gastar sorteio da partida.
static func thought(sim: Simulation, e: Dictionary, pick: int) -> Dictionary:
	var list := strong(sim, e)
	if list.is_empty():
		return {}
	var left: float = pick % 1000 / 1000.0 * list.reduce(func(acc, x): return acc + absf(x.value), 0.0)
	var chosen: Dictionary = list[0]
	for x in list:
		chosen = x
		left -= absf(x.value)
		if left < 0.0:
			break
	return _with_line(sim, e, chosen, pick / 1000)


static func _with_line(sim: Simulation, e: Dictionary, reason: Dictionary, pick: int) -> Dictionary:
	var def := sim.data.get_item("thought", reason.id)
	var good: bool = reason.value > 0.0
	var lines: Array = def.get("good" if good else "bad", [])
	if lines.is_empty():
		return {}
	var out := reason.duplicate()
	out.merge({"good": good, "line": str(lines[pick % lines.size()]).format(_names(sim, e, reason, good)), "piece": def.piece})
	return out


## Nomes que as frases citam. O colega é o melhor ou o pior da equipe, conforme o caso.
static func _names(sim: Simulation, e: Dictionary, reason: Dictionary, good: bool) -> Dictionary:
	var bonds := TeamSystem.bonds_of(sim, e)
	var mate: String = bonds[0 if good else -1].person.name if not bonds.is_empty() else "a equipe"
	return {"colega": mate.get_slice(" ", 0) if not bonds.is_empty() else mate,
		"lider": str(TeamSystem.leader_of(sim, e.team).get("name", "")).get_slice(" ", 0),
		"foco": str(TeamSystem.focus_of(sim, e.team).get("name", "")).to_lower(),
		"historia": str(reason.text),
		"desejo": str(sim.data.get_item("wish", str(e.get("wish", ""))).get("name", "")).to_lower()}
