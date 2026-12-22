class_name LogoSystem
extends RefCounted
## Logo dos laboratórios, montada por peças (`data/campus/logo.json`). É só
## aparência: nada na partida depende dele.
##
## Uma logo é {shape, color, pattern, detail, symbol, size, turn, ink, border},
## cada campo com o id de uma opção. Forma e símbolo também podem ser FREE, o
## desenho do jogador, com os vértices em `shape_points` e `symbol_points`. O jogador monta o dele; o dos rivais é
## sorteado no começo de cada partida com as mesmas peças. O do rival não tem
## `color`: o fundo é a cor do lab no tema, a mesma da linha dele nos gráficos.

const KEYS := ["shape", "color", "pattern", "detail", "symbol", "size", "turn", "ink", "border"]
## A cor que o jogo escolhe sozinho: preto ou branco no símbolo, e um tom do
## próprio fundo no padrão.
const AUTO := "auto"
## Forma ou símbolo desenhado pelo jogador.
const FREE := "livre"
const STREAM := "lab_logos"

const CLARO := Color("ffffff")
const ESCURO := Color("14181a")


static func cfg(data: DataRegistry) -> Dictionary:
	return data.get_config("lab_logo")


## Opções de um campo. As três cores saem da mesma paleta.
static func options(data: DataRegistry, key: String) -> Array:
	return cfg(data)["color" if key in ["ink", "detail"] else key]


static func option(data: DataRegistry, key: String, id: String) -> Dictionary:
	for o in options(data, key):
		if o.id == id:
			return o
	return {}


# --- Desenho por vértices ---------------------------------------------------------
#
# Um desenho é uma lista de partes, e cada parte uma lista de vértices [x, y,
# curva]. A forma usa a grade de 48 x 48; o símbolo é centrado no zero, para o
# tamanho e o giro continuarem valendo. Vértice de curva puxa a linha sem que ela
# passe por ele: vai do meio de um lado ao meio do outro. Parte dentro de outra
# abre um furo.

const SIDE := 48.0
## Até onde vai um vértice de símbolo. No menor tamanho isso ainda cobre a grade.
const SYMBOL_REACH := 40.0
const MIN_AREA := {"shape": 200.0, "symbol": 6.0}


static func is_free(logo: Dictionary, key: String) -> bool:
	return logo.get(key, "") == FREE


## Os vértices que o editor abre: os do desenho ou os da peça escolhida.
static func parts_of(data: DataRegistry, logo: Dictionary, key: String) -> Array:
	var parts: Array = logo[key + "_points"] if is_free(logo, key) else option(data, key, logo[key]).points
	return parts.duplicate(true)


static func with_parts(logo: Dictionary, key: String, parts: Array) -> Dictionary:
	return logo.merged({key: FREE, key + "_points": parts.duplicate(true)}, true)


## Traçado SVG da peça. A inicial do nome não tem traçado.
static func path_of(data: DataRegistry, logo: Dictionary, key: String) -> String:
	return outline(logo[key + "_points"]) if is_free(logo, key) else str(option(data, key, logo[key]).path)


static func outline(parts: Array) -> String:
	var s := ""
	for part in parts:
		for i in part.size():
			var v := _at(part, i)
			var step := "M" if i == 0 else "L"
			if part[i][2] > 0.5:
				var a := (_at(part, i - 1) + v) / 2.0
				var b := (v + _at(part, (i + 1) % part.size())) / 2.0
				s += "%s%.2f %.2fQ%.2f %.2f %.2f %.2f" % [step, a.x, a.y, v.x, v.y, b.x, b.y]
			else:
				s += "%s%.2f %.2f" % [step, v.x, v.y]
		s += "z"
	return s


static func _at(part: Array, i: int) -> Vector2:
	return Vector2(part[i][0], part[i][1])


static func area(part: Array) -> float:
	var sum := 0.0
	for i in part.size():
		sum += _at(part, i).cross(_at(part, (i + 1) % part.size()))
	return absf(sum) / 2.0


## "" quando o desenho vale. Confere também o tipo, porque ele vem do save.
static func drawing_error(data: DataRegistry, key: String, parts: Variant) -> String:
	if not parts is Array or parts.is_empty():
		return "O desenho está vazio."
	if parts.size() > (1 if key == "shape" else int(cfg(data).max_parts)):
		return "O desenho tem partes demais."
	var low := 0.0 if key == "shape" else -SYMBOL_REACH
	var high := SIDE if key == "shape" else SYMBOL_REACH
	var total := 0.0
	for part in parts:
		if not part is Array or part.size() < 3:
			return "Cada parte precisa de três vértices."
		if part.size() > int(cfg(data).max_points):
			return "Use até %d vértices por parte." % int(cfg(data).max_points)
		for v in part:
			if not v is Array or v.size() != 3 or not v.all(func(n): return (n is float or n is int) and is_finite(n)):
				return "Vértice inválido."
			if minf(v[0], v[1]) < low - 1.0 or maxf(v[0], v[1]) > high + 1.0:
				return "Vértice fora do desenho."
		total += area(part)
	return "" if total >= MIN_AREA[key] else "O desenho ficou pequeno demais."


static func logo_of(sim: Simulation, lab_id: String) -> Dictionary:
	return sim.state.lab_logos.get(lab_id, {})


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
static func colors(data: DataRegistry, logo: Dictionary, lab: Color) -> Dictionary:
	var chosen := option(data, "color", str(logo.get("color", "")))
	var color := lab if chosen.is_empty() else Color(str(chosen.hex))
	var ink := CLARO if contrast(CLARO, color) >= 3.0 else ESCURO
	if logo.get("ink", AUTO) != AUTO:
		ink = Color(str(option(data, "ink", logo.ink).hex))
	# O tom automático se afasta do símbolo, para o padrão nunca atrapalhar.
	var detail := color.lerp(ESCURO if _light(ink) > _light(color) else CLARO, 0.22)
	if logo.get("detail", AUTO) != AUTO:
		detail = Color(str(option(data, "detail", logo.detail).hex))
	return {"color": color, "ink": ink, "detail": detail}


## "" quando a logo vale. O símbolo precisa se ler sobre o fundo e o padrão.
static func error(data: DataRegistry, logo: Dictionary) -> String:
	for key in KEYS:
		if key in ["ink", "detail"] and logo.get(key, "") == AUTO:
			continue
		if key in ["shape", "symbol"] and is_free(logo, key):
			var wrong := drawing_error(data, key, logo.get(key + "_points"))
			if wrong != "":
				return wrong
			continue
		if option(data, key, str(logo.get(key, ""))).is_empty():
			return "Opção não encontrada."
	var c := colors(data, logo, CLARO)
	var least := float(cfg(data).min_contrast)
	if contrast(c.ink, c.color) < least:
		return "O símbolo some nesse fundo."
	if logo.pattern != "liso" and contrast(c.ink, c.detail) < least:
		return "O símbolo some nesse padrão."
	return ""


## Troca um campo. Se as cores deixarem de se ler juntas, as outras voltam ao
## automático. Quando nem assim dá, o resultado não passa em error(): o editor
## mostra essa opção desligada.
static func change(data: DataRegistry, logo: Dictionary, key: String, id: String) -> Dictionary:
	var out := logo.duplicate()
	out[key] = id
	for other in ["detail", "ink"]:
		if other != key and error(data, out) != "":
			out[other] = AUTO
	return out


# --- Sorteio ------------------------------------------------------------------

## Uma logo ao acaso, sem usar as formas e os símbolos de `taken` enquanto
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


## Dá logo a quem ainda não tem: partida nova e save antigo. Vale também para o
## rival que só abre depois, porque ele já aparece na lista de labs. O stream é
## próprio, então nenhum outro sorteio da partida muda.
static func ensure_state(sim: Simulation) -> void:
	var logos := sim.state.lab_logos
	for id in ["player"] + RivalSystem.in_game(sim).map(func(r): return r.id):
		if logos.has(id):
			continue
		var logo := draw(sim.data, sim.rng.stream(STREAM), logos.values())
		if id != "player":
			# Sem cor escolhida, preto ou branco é o que garante a leitura.
			logo.erase("color")
			logo.merge({"ink": AUTO, "detail": AUTO}, true)
		logos[id] = logo


static func set_logo(sim: Simulation, logo: Dictionary) -> String:
	var err := error(sim.data, logo)
	if err == "":
		var clean := {}
		for key in KEYS:
			clean[key] = str(logo[key])
		# O desenho fica guardado mesmo com outra peça escolhida, para dar para voltar.
		for key in ["shape_points", "symbol_points"]:
			if logo.has(key) and drawing_error(sim.data, key.trim_suffix("_points"), logo[key]) == "":
				clean[key] = logo[key].map(func(part): return part.map(func(v): return v.map(func(n): return float(n))))
		sim.state.lab_logos["player"] = clean
	return err


## A logo montada antes de a partida começar. Os rivais são sorteados de novo,
## para nenhum sair com a forma ou o símbolo que o jogador escolheu.
static func start_with(sim: Simulation, logo: Dictionary) -> String:
	var err := set_logo(sim, logo)
	if err == "":
		sim.state.lab_logos = {"player": logo_of(sim, "player")}
		ensure_state(sim)
	return err
