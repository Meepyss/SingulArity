class_name IconSystem
extends RefCounted
## Ícone dos laboratórios, montado por peças (`data/campus/icone.json`). É só
## aparência: nada na partida depende dele.
##
## Um ícone é {shape, color, pattern, detail, symbol, size, turn, ink, border},
## cada campo com o id de uma opção. O jogador monta o dele; o dos rivais é
## sorteado no começo de cada partida com as mesmas peças. O do rival não tem
## `color`: o fundo é a cor do lab no tema, a mesma da linha dele nos gráficos.

const KEYS := ["shape", "color", "pattern", "detail", "symbol", "size", "turn", "ink", "border"]
## A cor que o jogo escolhe sozinho: preto ou branco no símbolo, e um tom do
## próprio fundo no padrão.
const AUTO := "auto"
const STREAM := "lab_icons"

const CLARO := Color("ffffff")
const ESCURO := Color("14181a")


static func cfg(data: DataRegistry) -> Dictionary:
	return data.get_config("lab_icon")


## Opções de um campo. As três cores saem da mesma paleta.
static func options(data: DataRegistry, key: String) -> Array:
	return cfg(data)["color" if key in ["ink", "detail"] else key]


static func option(data: DataRegistry, key: String, id: String) -> Dictionary:
	for o in options(data, key):
		if o.id == id:
			return o
	return {}


static func icon_of(sim: Simulation, lab_id: String) -> Dictionary:
	return sim.state.lab_icons.get(lab_id, {})


# --- Cores --------------------------------------------------------------------

## Contraste entre duas cores pela conta da WCAG, de 1 a 21.
static func contrast(a: Color, b: Color) -> float:
	var la := _light(a) + 0.05
	var lb := _light(b) + 0.05
	return maxf(la, lb) / minf(la, lb)


static func _light(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


## As cores finais: {color, ink, detail}. `lab` é o fundo de quem não escolheu cor.
static func colors(data: DataRegistry, icon: Dictionary, lab: Color) -> Dictionary:
	var chosen := option(data, "color", str(icon.get("color", "")))
	var color := lab if chosen.is_empty() else Color(str(chosen.hex))
	var ink := CLARO if contrast(CLARO, color) >= 3.0 else ESCURO
	if icon.get("ink", AUTO) != AUTO:
		ink = Color(str(option(data, "ink", icon.ink).hex))
	# O tom automático se afasta do símbolo, para o padrão nunca atrapalhar.
	var detail := color.lerp(ESCURO if _light(ink) > _light(color) else CLARO, 0.22)
	if icon.get("detail", AUTO) != AUTO:
		detail = Color(str(option(data, "detail", icon.detail).hex))
	return {"color": color, "ink": ink, "detail": detail}


## "" quando o ícone vale. O símbolo precisa se ler sobre o fundo e o padrão.
static func error(data: DataRegistry, icon: Dictionary) -> String:
	for key in KEYS:
		if key in ["ink", "detail"] and icon.get(key, "") == AUTO:
			continue
		if option(data, key, str(icon.get(key, ""))).is_empty():
			return "Opção não encontrada."
	var c := colors(data, icon, CLARO)
	var least := float(cfg(data).min_contrast)
	if contrast(c.ink, c.color) < least:
		return "O símbolo some nesse fundo."
	if icon.pattern != "liso" and contrast(c.ink, c.detail) < least:
		return "O símbolo some nesse padrão."
	return ""


## Troca um campo. Se as cores deixarem de se ler juntas, as outras voltam ao
## automático. Quando nem assim dá, o resultado não passa em error(): o editor
## mostra essa opção desligada.
static func change(data: DataRegistry, icon: Dictionary, key: String, id: String) -> Dictionary:
	var out := icon.duplicate()
	out[key] = id
	for other in ["detail", "ink"]:
		if other != key and error(data, out) != "":
			out[other] = AUTO
	return out


# --- Sorteio ------------------------------------------------------------------

## Um ícone ao acaso, sem usar as formas e os símbolos de `taken` enquanto
## houver outros.
static func draw(data: DataRegistry, rng: RandomNumberGenerator, taken: Array = []) -> Dictionary:
	var out := {"turn": "0"}  # girado, muito símbolo perde o sentido: fica para o jogador
	for key in ["shape", "symbol"]:
		var used := taken.map(func(i): return i.get(key, ""))
		var free := options(data, key).filter(func(o): return not o.id in used)
		out[key] = _pick(free if not free.is_empty() else options(data, key), rng)
	for key in ["color", "pattern", "size", "border"]:
		out[key] = _pick(options(data, key), rng)
	out.merge({"ink": AUTO, "detail": AUTO})
	for key in ["ink", "detail"]:
		var id := _pick(options(data, key), rng)
		if rng.randf() < 0.5 and error(data, out.merged({key: id}, true)) == "":
			out[key] = id
	return out


static func _pick(list: Array, rng: RandomNumberGenerator) -> String:
	return list[rng.randi_range(0, list.size() - 1)].id


## Dá ícone a quem ainda não tem: partida nova e save antigo. Vale também para o
## rival que só abre depois, porque ele já aparece na lista de labs. O stream é
## próprio, então nenhum outro sorteio da partida muda.
static func ensure_state(sim: Simulation) -> void:
	var icons := sim.state.lab_icons
	for id in ["player"] + RivalSystem.in_game(sim).map(func(r): return r.id):
		if icons.has(id):
			continue
		var icon := draw(sim.data, sim.rng.stream(STREAM), icons.values())
		if id != "player":
			# Sem cor escolhida, preto ou branco é o que garante a leitura.
			icon.erase("color")
			icon.merge({"ink": AUTO, "detail": AUTO}, true)
		icons[id] = icon


static func set_icon(sim: Simulation, icon: Dictionary) -> String:
	var err := error(sim.data, icon)
	if err == "":
		var clean := {}
		for key in KEYS:
			clean[key] = str(icon[key])
		sim.state.lab_icons["player"] = clean
	return err


## O ícone montado antes de a partida começar. Os rivais são sorteados de novo,
## para nenhum sair com a forma ou o símbolo que o jogador escolheu.
static func start_with(sim: Simulation, icon: Dictionary) -> String:
	var err := set_icon(sim, icon)
	if err == "":
		sim.state.lab_icons = {"player": icon_of(sim, "player")}
		ensure_state(sim)
	return err
