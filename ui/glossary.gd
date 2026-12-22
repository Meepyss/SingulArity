class_name Glossary
extends RefCounted
## Termos do jogo explicados na própria interface: tooltips, botão "?" e a aba
## Glossário. O texto mora em data/glossary/glossario.json (tipo glossary_term).
##
## Por que texto em dados: dá para corrigir uma explicação sem tocar em código, e
## o DataRegistry valida categorias e termos relacionados. Custo: o texto pode
## ficar para trás quando uma fórmula muda. Duas defesas: {cfg:caminho} e
## {pct:caminho} puxam o número atual do balanceamento, e um teste confere que
## todo id usado na interface existe no JSON.

## Nome de cada categoria na aba (as ids estão em DataRegistry.GLOSSARY_CATEGORIES).
const CATEGORY_NAMES := {
	"basico": "Básico",
	"compute": "Compute",
	"pesquisa": "Pesquisa e técnicas",
	"modelos": "Modelos",
	"mercado": "Mercado",
	"pessoas": "Pessoas",
	"financas": "Finanças",
	"investidores": "Investidores",
	"estrategia": "Estratégia",
}

## Largura máxima de linha dos tooltips. O tooltip padrão do Godot não quebra
## linha, então um texto longo vira uma faixa da largura da tela.
const TOOLTIP_WIDTH := 64

## Quem abre a aba Glossário num termo. A tela principal preenche ao montar; nos
## testes e no smoke fica vazio e o botão "?" só mostra o tooltip.
static var opener: Callable

static var _token_re: RegEx


static func data() -> DataRegistry:
	return GameState.data


static func get_term(id: String) -> Dictionary:
	return data().get_item("glossary_term", id) if data() != null else {}


static func all_terms() -> Array:
	return data().get_all("glossary_term") if data() != null else []


## Config usado para trocar {cfg:...}: o da partida atual, ou o dos arquivos se
## ainda não há partida.
static func current_cfg() -> Dictionary:
	if GameState.has_game():
		return GameState.sim.cfg
	return Simulation.build_config(data(), {})


## Troca {cfg:a.b.c} pelo número e {pct:a.b.c} pela porcentagem. Caminho que não
## existe fica visível como "?", para o erro aparecer em vez de sumir.
static func resolve(text: String, cfg: Dictionary) -> String:
	if not "{" in text:
		return text
	if _token_re == null:
		_token_re = RegEx.create_from_string("\\{(cfg|pct):([A-Za-z0-9_.]+)\\}")
	var out := text
	for m in _token_re.search_all(text):
		var value = lookup(cfg, m.get_string(2))
		var shown := "?"
		if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
			shown = _fmt(float(value) * (100.0 if m.get_string(1) == "pct" else 1.0)) + ("%" if m.get_string(1) == "pct" else "")
		out = out.replace(m.get_string(0), shown)
	return out


static func lookup(cfg: Dictionary, path: String):
	var node = cfg
	for key in path.split("."):
		if typeof(node) != TYPE_DICTIONARY or not node.has(key):
			return null
		node = node[key]
	return node


## 0,05 -> "0,05"; 20.0 -> "20"; 1300000 -> "1.300.000".
static func _fmt(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		var s := str(int(roundf(v)))
		var neg := s.begins_with("-")
		if neg:
			s = s.substr(1)
		var parts := []
		while s.length() > 3:
			parts.push_front(s.right(3))
			s = s.left(s.length() - 3)
		parts.push_front(s)
		return ("-" if neg else "") + ".".join(parts)
	var t := String.num(v, 2)
	return t.replace(".", ",")


## Campo de um termo já com os números trocados.
static func field(term: Dictionary, key: String) -> String:
	return resolve(str(term.get(key, "")), current_cfg())


## Texto do tooltip de um termo: nome, resumo e onde ler mais.
static func tooltip(id: String) -> String:
	var t := get_term(id)
	if t.is_empty():
		push_warning("Glossário: termo \"%s\" não existe" % id)
		return ""
	return "%s\n%s\n\n%s" % [t.term, wrap_text(field(t, "short")), "Clique no ? para a explicação completa."]


## Quebra um texto em linhas de até `width` caracteres, respeitando palavras e
## quebras que já existem.
static func wrap_text(text: String, width: int = TOOLTIP_WIDTH) -> String:
	var out := []
	for para in text.split("\n"):
		var line := ""
		for word in para.split(" ", false):
			if line != "" and line.length() + 1 + word.length() > width:
				out.append(line)
				line = word
			else:
				line = word if line == "" else line + " " + word
		out.append(line)
	return "\n".join(out)


## Liga um controle já existente a um termo: tooltip no hover e cursor de ajuda.
static func attach(c: Control, id: String) -> Control:
	var tip := tooltip(id)
	if tip == "":
		return c
	c.tooltip_text = tip if c.tooltip_text == "" else c.tooltip_text + "\n\n" + tip
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_HELP
	return c


## Botão "?" pequeno: tooltip no hover, abre o verbete no clique.
static func help_button(id: String) -> Button:
	var b := Button.new()
	b.text = "?"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", UIKit.font_size(12))
	b.add_theme_color_override("font_color", UIKit.ACCENT)
	b.add_theme_color_override("font_hover_color", UIKit.TEXT)
	b.custom_minimum_size = Vector2(18, 18)
	# Sem as margens de botão, o "?" não estica a linha do rótulo.
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = tooltip(id)
	b.mouse_default_cursor_shape = Control.CURSOR_HELP
	b.pressed.connect(func(): open(id))
	return b


## Rótulo com "?" ao lado. Use no lugar de UIKit.muted/label quando o rótulo é
## um termo do jogo.
static func label(text: String, id: String, size: int = 14, color: Color = UIKit.MUTED) -> HBoxContainer:
	var h := UIKit.hbox(2)
	h.add_child(attach(UIKit.label(text, size, color), id))
	h.add_child(help_button(id))
	return h


## Subtítulo dentro de um card, com "?" ao lado.
static func heading(text: String, id: String) -> HBoxContainer:
	var h := UIKit.hbox(2)
	h.add_child(attach(UIKit.heading(text, 14), id))
	h.add_child(help_button(id))
	return h


## Põe o "?" ao lado do título de um card de UIKit.card().
static func title(card_box: VBoxContainer, id: String) -> VBoxContainer:
	if card_box.get_child_count() == 0 or not card_box.get_child(0) is Label:
		return card_box
	var t: Label = card_box.get_child(0)
	var h := UIKit.hbox(0)
	card_box.add_child(h)
	card_box.move_child(h, 0)
	card_box.remove_child(t)
	h.add_child(attach(t, id))
	var b := help_button(id)
	b.flat = false
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, UIKit.title_strip())
	h.add_child(b)
	return card_box


## Liga o título de um UIKit.kpi() a um termo.
static func kpi(kpi_card: Control, id: String) -> Control:
	var box := kpi_card.get_child(0)
	if box != null and box.get_child_count() > 0 and box.get_child(0) is Label:
		var t: Label = box.get_child(0)
		var h := UIKit.hbox(2)
		box.add_child(h)
		box.move_child(h, 0)
		box.remove_child(t)
		h.add_child(attach(t, id))
		h.add_child(help_button(id))
	return kpi_card


static func open(id: String) -> void:
	if opener.is_valid():
		opener.call(id)


## Termos cujo nome, apelidos ou resumo contêm a busca (sem acento, sem caixa).
static func search(query: String) -> Array:
	var q := normalize(query.strip_edges())
	var out := []
	for t in all_terms():
		if q == "":
			out.append(t)
			continue
		var hay := [t.term, t.get("short", "")] + Array(t.get("aliases", []))
		for h in hay:
			if normalize(str(h)).contains(q):
				out.append(t)
				break
	return out


static func normalize(s: String) -> String:
	var from := "áàâãäéèêëíìîïóòôõöúùûüç"
	var to := "aaaaaeeeeiiiiooooouuuuc"
	var out := s.to_lower()
	for i in from.length():
		out = out.replace(from[i], to[i])
	return out


## Verbete ligado a uma técnica (campo "tech"), ou "" se não há.
static func for_tech(tech_id: String) -> String:
	for t in all_terms():
		if str(t.get("tech", "")) == tech_id:
			return t.id
	return ""
