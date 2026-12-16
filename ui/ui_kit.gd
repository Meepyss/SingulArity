class_name UIKit
extends RefCounted
## Peças de interface reaproveitadas por todas as telas: tema, cores, cards,
## tabelas e formatação de números.
##
## A interface é montada em código, sem layout no editor. Por quê: cada painel
## é um script só, fácil de revisar em diff e de reescrever quando o layout do
## Figma chegar. Custo: não dá para ajustar posição arrastando no editor. Quando
## o visual final existir, os painéis podem virar cenas .tscn sem mudar a
## simulação.

const BG := Color("0f141a")
const CARD := Color("19212b")
const CARD_HOVER := Color("222c38")
const BORDER := Color("2a3644")
const TEXT := Color("e6edf3")
const MUTED := Color("8b98a5")
const ACCENT := Color("4fc3f7")
const GOOD := Color("66bb6a")
const BAD := Color("ef5350")
const WARN := Color("ffb74d")

## Uma cor fixa por lab, usada em gráficos e no leaderboard.
const LAB_COLORS := {
	"player": Color("4fc3f7"),
	"helix": Color("ab47bc"),
	"vanta": Color("ff7043"),
	"meridian": Color("9ccc65"),
	"kairo": Color("ffca28"),
	"aegis": Color("26a69a"),
	"sable": Color("ec407a"),
}

const LEVEL_COLORS := {
	"info": Color("8b98a5"),
	"success": Color("66bb6a"),
	"warning": Color("ffb74d"),
	"error": Color("ef5350"),
	"rival": Color("ce93d8"),
}


static func lab_color(lab_id: String) -> Color:
	return LAB_COLORS.get(lab_id, MUTED)


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	var panel := _box(CARD, BORDER, 8)
	panel.set_content_margin_all(14)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("normal", "Button", _box(Color("263241"), BORDER, 6, 10))
	t.set_stylebox("hover", "Button", _box(Color("2f3e50"), ACCENT.darkened(0.3), 6, 10))
	t.set_stylebox("pressed", "Button", _box(ACCENT.darkened(0.45), ACCENT, 6, 10))
	t.set_stylebox("disabled", "Button", _box(Color("1b222b"), BORDER, 6, 10))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", MUTED.darkened(0.3))
	t.set_stylebox("panel", "TabContainer", _box(BG, BG, 0, 0))
	t.set_stylebox("tab_selected", "TabBar", _box(CARD, ACCENT, 6, 12))
	t.set_stylebox("tab_unselected", "TabBar", _box(BG, BORDER, 6, 12))
	t.set_stylebox("tab_hovered", "TabBar", _box(CARD_HOVER, BORDER, 6, 12))
	t.set_color("font_selected_color", "TabBar", TEXT)
	t.set_color("font_unselected_color", "TabBar", MUTED)
	t.set_stylebox("normal", "LineEdit", _box(Color("10161d"), BORDER, 6, 8))
	t.set_stylebox("panel", "PopupMenu", _box(CARD, BORDER, 6, 6))
	t.set_stylebox("background", "ProgressBar", _box(Color("10161d"), BORDER, 4, 0))
	t.set_stylebox("fill", "ProgressBar", _box(ACCENT.darkened(0.2), ACCENT.darkened(0.2), 4, 0))
	return t


static func _box(bg: Color, border: Color, radius: int, margin: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	if margin >= 0:
		s.content_margin_left = margin
		s.content_margin_right = margin
		s.content_margin_top = margin * 0.5
		s.content_margin_bottom = margin * 0.5
	return s


# --- Construtores ---------------------------------------------------------------

static func label(text: String, size: int = 0, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	if color != TEXT:
		l.add_theme_color_override("font_color", color)
	return l


static func muted(text: String, size: int = 13) -> Label:
	return label(text, size, MUTED)


static func wrap(text: String, size: int = 14, color: Color = MUTED) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 120
	return l


static func button(text: String, callback: Callable, tooltip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.pressed.connect(callback)
	return b


static func card(title: String = "") -> VBoxContainer:
	## Devolve a VBox de dentro do card; o card em si é o pai dela.
	var pc := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pc.add_child(box)
	if title != "":
		box.add_child(label(title, 17, ACCENT))
	return box


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func kpi(title: String, value: String, sub: String = "", value_color: Color = TEXT) -> Control:
	var box := card()
	box.add_child(muted(title))
	box.add_child(label(value, 24, value_color))
	if sub != "":
		box.add_child(muted(sub, 12))
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box.get_parent()


## Tabela simples com GridContainer. `rows` é uma lista de listas de Control ou String.
static func table(headers: Array, rows: Array, expand_col: int = 0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = headers.size()
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 6)
	for i in headers.size():
		# Cabeçalho pode ser um Control (ex.: Glossary.label com "?").
		var h: Control = headers[i] if headers[i] is Control else muted(str(headers[i]))
		if i == expand_col:
			h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(h)
	for row in rows:
		for cell in row:
			g.add_child(cell if cell is Control else label(str(cell)))
	return g


static func option(items: Array, selected: int, on_select: Callable) -> OptionButton:
	## items = [[texto, id_texto], ...]; on_select recebe o id em texto.
	var o := OptionButton.new()
	for i in items.size():
		o.add_item(str(items[i][0]), i)
		o.set_item_metadata(i, items[i][1])
	o.select(selected)
	o.item_selected.connect(func(idx): on_select.call(o.get_item_metadata(idx)))
	return o


static func progress(value: float, max_value: float = 100.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = max_value
	p.value = value
	p.custom_minimum_size = Vector2(120, 16)
	p.show_percentage = false
	return p


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# --- Formatação ------------------------------------------------------------------

static func money(value) -> String:
	return FinanceSystem.format_money(int(value))


static func money_short(value) -> String:
	return FinanceSystem.format_money_short(float(value))


static func pct(value: float, decimals: int = 1) -> String:
	return (String.num(value * 100.0, decimals) + "%").replace(".", ",")


static func num(value: float, decimals: int = 1) -> String:
	return String.num(value, decimals).replace(".", ",")


## 1234567 -> "1,2 mi"; para tokens e PF-dias.
static func big(value: float) -> String:
	if value >= 1e12:
		return num(value / 1e12) + " tri"
	if value >= 1e9:
		return num(value / 1e9) + " bi"
	if value >= 1e6:
		return num(value / 1e6) + " mi"
	if value >= 1e3:
		return num(value / 1e3) + " mil"
	return num(value, 0 if value >= 100 else 1)


## Quantidade em milhões de tokens (unidade da simulação) para texto: "2,7 tri tokens".
static func tokens(millions: float) -> String:
	return big(millions * 1e6) + " tokens"


static func days(n: int) -> String:
	return "%d dia" % n if n == 1 else "%d dias" % n


## "2017-03-01" -> "01/03/2017"
static func date_br(iso: String) -> String:
	var p := iso.split("-")
	if p.size() != 3:
		return iso
	return "%s/%s/%s" % [p[2], p[1], p[0]]


const MONTHS := ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]


## "2017-03" -> "mar/17"
static func month_br(ym: String) -> String:
	var p := ym.split("-")
	if p.size() < 2:
		return ym
	return "%s/%s" % [MONTHS[clampi(p[1].to_int() - 1, 0, 11)], p[0].right(2)]


## Mostra um erro de ação na barra de mensagens. Devolve true se deu certo.
static func act(err: String) -> bool:
	if err != "":
		EventBus.notify.emit(err, "error")
		return false
	return true
