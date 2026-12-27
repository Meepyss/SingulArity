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

## Valores do tema ativo, preenchidos por apply_tokens() a partir de ui/temas/.
## São variáveis com nome de constante para os painéis lerem UIKit.ACCENT como
## sempre. Atenção: a cor é copiada quando o controle nasce, então elas não podem
## ir para um const nem mudar com a tela já montada.
static var BG: Color
static var CARD: Color
static var CARD_HOVER: Color
static var BORDER: Color
## Divisória dentro de um card ou janela: mais leve que o contorno.
static var LINE: Color
## Título de card, janela e gráfico.
static var TITLE: Color
static var TEXT: Color
static var MUTED: Color
static var ACCENT: Color
static var GOOD: Color
static var BAD: Color
static var WARN: Color
static var INPUT: Color
static var OVERLAY: Color
## Compute que atende a API, ao lado do âmbar do treino.
static var API: Color
## Fundo de botão ligado e a cor do que vai por cima dele.
static var PRESSED: Color
static var ON_PRESSED: Color

## Uma cor fixa por lab, usada em gráficos e no leaderboard.
static var LAB_COLORS: Dictionary = {}
static var LEVEL_COLORS: Dictionary = {}
## Estados da árvore de tecnologia, mais "link" e "link_done" (linhas).
static var TECH_COLORS: Dictionary = {}

## Distância do topo do card até a borda, metade da altura do título.
const TITLE_DROP := 10

## Símbolo de cada nível de mensagem: a cor nunca é o único sinal.
const LEVEL_SYMBOLS := {"error": "◆", "warning": "●", "success": "✓", "rival": "»", "info": "·"}

## O que uma tabela mostra quando não há valor.
const VAZIOS := ["", "-", "—", "?"]

## Quem mostra a janela de confirmação: (título, texto, ação, callback). A tela
## principal preenche; sem ela (testes, protótipos), a ação roda direto.
static var confirmer: Callable
static var button_sound: Callable

static var theme_id: String = ""
static var heading_font: Font
static var number_font: Font
static var _body_font: Font
static var _colors: Dictionary = {}
static var _shape: Dictionary = {}
static var _numero: RegEx


static func _static_init() -> void:
	apply_tokens(ThemeTokens.DEFAULT_ID)


## Troca os valores do tema. Devolve false (e mantém o atual) se o arquivo tem erro.
static func apply_tokens(id: String) -> bool:
	var t := ThemeTokens.read(id)
	if t.is_empty():
		return false
	theme_id = id
	_colors = _to_colors(t.colors)
	_shape = t.shape
	LAB_COLORS = _to_colors(t.labs)
	LEVEL_COLORS = _to_colors(t.levels)
	TECH_COLORS = _to_colors(t.tech)
	BG = _colors.bg
	CARD = _colors.card
	CARD_HOVER = _colors.card_hover
	BORDER = _colors.border
	LINE = _colors.line
	TITLE = _colors.title
	TEXT = _colors.text
	MUTED = _colors.muted
	ACCENT = _colors.accent
	GOOD = _colors.good
	BAD = _colors.bad
	WARN = _colors.warn
	INPUT = _colors.input
	OVERLAY = _colors.overlay
	API = _colors.api
	PRESSED = _colors.button_pressed
	ON_PRESSED = _colors.on_pressed
	_body_font = _font(t.fonts.body)
	heading_font = _font(t.fonts.heading, int(_shape.heading_spacing))
	number_font = _font(t.fonts.number)
	return true


static func _to_colors(section: Dictionary) -> Dictionary:
	var out := {}
	for k in section:
		out[k] = Color(str(section[k]))
	return out


## Fonte do tema com a padrão do Godot como reserva: os arquivos são o recorte
## latino, sem símbolos como a estrela dos talentos.
static func _font(path: String, spacing: int = 0) -> Font:
	if path == "":
		return ThemeDB.fallback_font
	var f := FontVariation.new()
	f.base_font = load(path)
	f.fallbacks = [ThemeDB.fallback_font]
	f.spacing_glyph = spacing
	# Algarismos de mesma largura: sem isto, a Barlow desalinha coluna de número.
	f.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return f


static func lab_color(lab_id: String) -> Color:
	return LAB_COLORS.get(lab_id, MUTED)


## Tamanho de fonte ajustado ao tema (fonte monoespaçada ocupa mais largura).
static func font_size(size: int) -> int:
	return maxi(12, roundi(size * float(_shape.font_scale)))


## Intensidade das linhas de tela do tema (0 = sem efeito).
static func scanlines() -> float:
	return float(_shape.scanlines)


static func heading_text(text: String) -> String:
	return text.to_upper() if _shape.uppercase_headings else text


static func build_theme() -> Theme:
	var t := Theme.new()
	var c := _colors
	var r := int(_shape.radius_control)
	t.default_font = _body_font
	t.default_font_size = font_size(15)
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", card_box())
	t.set_stylebox("normal", "Button", _box(c.button, BORDER, r, 10))
	t.set_stylebox("hover", "Button", _box(c.button_hover, c.button_hover_border, r, 10))
	t.set_stylebox("pressed", "Button", _box(c.button_pressed, c.button_hover_border, r, 10))
	t.set_stylebox("disabled", "Button", _box(c.button_disabled, BORDER, r, 10))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for type in ["Button", "OptionButton"]:
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, TEXT)
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_pressed_color", type, c.on_pressed)
		t.set_color("font_hover_pressed_color", type, c.on_pressed)
		t.set_color("font_disabled_color", type, c.text_disabled)
	t.set_constant("modulate_arrow", "OptionButton", 1)
	# Caixa de seleção: marcada não vira botão "aceso", só a caixinha muda.
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckBox", _box(Color.TRANSPARENT, Color.TRANSPARENT, r, 6))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "CheckBox", TEXT)
	t.set_color("font_disabled_color", "CheckBox", c.text_disabled)
	# Os ícones padrão do Godot foram feitos para fundo escuro: no claro, a caixa
	# vazia vira um quadrado cinza que parece marcado, e o puxador da barra some.
	t.set_icon("unchecked", "CheckBox", Icones.caixa(false, INPUT, MUTED))
	t.set_icon("checked", "CheckBox", Icones.caixa(true, c.button_pressed, ACCENT))
	t.set_icon("unchecked_disabled", "CheckBox", Icones.caixa(false, c.button_disabled, BORDER))
	t.set_icon("checked_disabled", "CheckBox", Icones.caixa(true, c.button_disabled, c.text_disabled))
	t.set_icon("grabber", "HSlider", Icones.puxador(CARD, ACCENT))
	t.set_icon("grabber_highlight", "HSlider", Icones.puxador(c.button_pressed, ACCENT))
	t.set_icon("grabber_disabled", "HSlider", Icones.puxador(c.button_disabled, BORDER))
	# O TabContainer tem itens próprios e ignora os do TabBar.
	for type in ["TabContainer", "TabBar"]:
		var selected := _box(CARD, BORDER, 0, 6)
		selected.border_width_bottom = 0
		selected.border_width_top = 2
		selected.border_color = ACCENT
		t.set_stylebox("tab_selected", type, selected)
		t.set_stylebox("tab_unselected", type, _box(BG, BORDER, 0, 6))
		t.set_stylebox("tab_hovered", type, _box(CARD_HOVER, BORDER, 0, 6))
		t.set_stylebox("tab_focus", type, StyleBoxEmpty.new())
		t.set_color("font_selected_color", type, TEXT)
		t.set_color("font_hovered_color", type, TEXT)
		t.set_color("font_unselected_color", type, MUTED)
	t.set_stylebox("panel", "TabContainer", _box(BG, BG, 0, 0))
	t.set_stylebox("normal", "LineEdit", _box(INPUT, BORDER, r, 8))
	t.set_stylebox("focus", "LineEdit", _box(Color.TRANSPARENT, ACCENT, r, 8))
	t.set_stylebox("read_only", "LineEdit", _box(c.button_disabled, BORDER, r, 8))
	t.set_color("font_uneditable_color", "LineEdit", c.text_disabled)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("clear_button_color", "LineEdit", MUTED)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	for arrow in ["up", "down"]:
		t.set_color(arrow + "_icon_modulate", "SpinBox", MUTED)
		t.set_color(arrow + "_hover_icon_modulate", "SpinBox", TEXT)
		t.set_color(arrow + "_pressed_icon_modulate", "SpinBox", ACCENT)
	t.set_stylebox("panel", "PopupMenu", _box(CARD, BORDER, r, 6))
	t.set_stylebox("hover", "PopupMenu", _box(CARD_HOVER, CARD_HOVER, 0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", TEXT)
	t.set_color("font_disabled_color", "PopupMenu", c.text_disabled)
	t.set_stylebox("panel", "TooltipPanel", _box(CARD_HOVER, BORDER, r, 12))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)
	var bar := mini(r, 4)
	t.set_stylebox("background", "ProgressBar", _box(INPUT, BORDER, bar, 0))
	t.set_stylebox("fill", "ProgressBar", _box(c.progress, c.progress, bar, 0))
	t.set_stylebox("slider", "HSlider", _box(INPUT, BORDER, bar, 4))
	t.set_stylebox("grabber_area", "HSlider", _box(c.progress, c.progress, bar, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT, ACCENT, bar, 4))
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, _box(CARD_HOVER, CARD_HOVER, bar, 4))
		t.set_stylebox("grabber", type, _box(BORDER, BORDER, bar, 4))
		t.set_stylebox("grabber_highlight", type, _box(MUTED, MUTED, bar, 4))
		t.set_stylebox("grabber_pressed", type, _box(ACCENT, ACCENT, bar, 4))
	for type in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = LINE
		line.vertical = type == "VSeparator"
		t.set_stylebox("separator", type, line)
	return t


## Moldura de card, também usada pelos gráficos.
static func card_box() -> StyleBoxFlat:
	var s := _box(CARD, BORDER, int(_shape.radius_card))
	s.set_content_margin_all(14)
	return s


## Moldura com a borda de cima 9 px abaixo do topo: o título fica sobre a linha.
static func titled_card_box() -> StyleBoxFlat:
	var s := card_box()
	if not titulo_com_linha():
		s.expand_margin_top = -TITLE_DROP
		s.content_margin_top = 0
	return s


## Título dentro do card com uma linha embaixo, em vez de sobre a borda.
static func titulo_com_linha() -> bool:
	return _shape.title_rule


## Desenha a linha sob o primeiro filho de `caixa` (título), de borda a borda.
static func linha_sob_titulo(caixa: VBoxContainer, margem: float) -> void:
	caixa.sort_children.connect(caixa.queue_redraw)
	caixa.draw.connect(func():
		var t := caixa.get_child(0) as Control if caixa.get_child_count() > 0 else null
		if t != null and t.visible:
			var y := roundf(t.position.y + t.size.y + caixa.get_theme_constant("separation") / 2.0)
			caixa.draw_rect(Rect2(-margem, y, caixa.size.x + margem * 2.0, 1), LINE))


## Tarja fina na altura da linha, para a borda não riscar o texto do título.
static func title_strip() -> StyleBox:
	if titulo_com_linha():
		return StyleBoxEmpty.new()
	var s := StyleBoxFlat.new()
	s.bg_color = CARD
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.expand_margin_top = -(TITLE_DROP - 2)
	s.expand_margin_bottom = -(TITLE_DROP - 2)
	return s


## Caixa com o raio de canto dos controles do tema.
static func control_box(bg: Color, border: Color, margin: int) -> StyleBoxFlat:
	return _box(bg, border, int(_shape.radius_control), margin)


static func _box(bg: Color, border: Color, radius: int, margin: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	if _shape.get("chamfer", false) and radius >= 6:
		# corner_detail 1 troca o arco por uma reta: vira canto chanfrado.
		s.corner_detail = 1
		s.corner_radius_top_left = radius
		s.corner_radius_bottom_right = radius
	else:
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
		l.add_theme_font_size_override("font_size", font_size(size))
	if color != TEXT:
		l.add_theme_color_override("font_color", color)
	return l


## Título de card, janela ou marca, na fonte de título do tema.
static func heading(text: String, size: int = 16, color: Color = TITLE) -> Label:
	var l := label(text, size, color)
	l.uppercase = _shape.uppercase_headings
	l.add_theme_font_override("font", heading_font)
	return l


## Nome próprio em destaque (técnica, modelo, produto): peso de título, mas
## escrito como é, sem maiúsculas.
static func nome(text: String, size: int = 16, color: Color = TITLE) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", number_font)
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
	if button_sound.is_valid():
		b.pressed.connect(button_sound)
	return b


## A ação que decide a tela, em âmbar cheio. No máximo uma à vista por vez.
static func principal(b: Button) -> Button:
	for state in ["normal", "hover"]:
		b.add_theme_stylebox_override(state, control_box(PRESSED, _colors.button_hover_border if state == "normal" else TEXT, 10))
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(state, ON_PRESSED)
	b.add_theme_font_override("font", number_font)
	b.custom_minimum_size.y = 40
	return b


## Uma opção entre poucas, lado a lado: a escolhida tem contorno âmbar e fundo
## claro, para o âmbar cheio ficar só no botão que age.
static func opcao(b: Button, escolhida: bool) -> void:
	b.toggle_mode = true
	b.set_pressed_no_signal(escolhida)
	var caixa := control_box(_colors.button_hover, ACCENT, 10)
	caixa.set_border_width_all(2)
	for state in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, caixa)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, TEXT)


## Pede confirmação antes de uma ação grave ou sem volta. Só para esses casos:
## confirmar tudo ensina a clicar sem ler. `action` nomeia a ação no botão, e
## `custo` é o que se paga por ela (multa), em vermelho e numa linha própria.
static func confirm(title: String, text: String, action: String, callback: Callable, custo: String = "") -> void:
	if confirmer.is_valid():
		confirmer.call(title, text, action, callback, custo)
	else:
		callback.call()


static func card(title: String = "") -> VBoxContainer:
	## Devolve a VBox de dentro do card; o card em si é o pai dela.
	var pc := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pc.add_child(box)
	if title != "":
		pc.add_theme_stylebox_override("panel", titled_card_box())
		var h := heading(title, 15)
		h.add_theme_stylebox_override("normal", title_strip())
		h.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(h)
		if titulo_com_linha():
			box.add_theme_constant_override("separation", 12)
			linha_sob_titulo(box, 14)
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


## Linha de uma escolha: "✓" no que ela ganha, "●" no que ela paga.
static func ganho(text: String) -> Control:
	return _com_sinal("✓", GOOD, text)


static func preco_a_pagar(text: String) -> Control:
	return _com_sinal("●", WARN, text)


static func _com_sinal(sinal: String, cor: Color, text: String) -> Control:
	var h := hbox(8)
	var s := label(sinal, 14, cor)
	s.custom_minimum_size.x = 14
	s.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(s)
	var t: Label = UIKit.wrap(text, 14, TEXT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	return h


static func kpi(title: String, value: String, sub: String = "", value_color: Color = TEXT) -> Control:
	var box := card()
	var caption := muted(title, 12)
	caption.uppercase = _shape.uppercase_headings
	box.add_child(caption)
	var v := label(value, 26, value_color)
	v.add_theme_font_override("font", number_font)
	box.add_child(v)
	if sub != "":
		# Quebra em vez de alargar: seis KPIs lado a lado empurravam a coluna de
		# notificações para fora da tela.
		box.add_child(UIKit.wrap(sub, 12))
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box.get_parent()


## Tabela simples com GridContainer. `rows` é uma lista de listas de Control ou String.
## Coluna só de números vai para a direita, com o cabeçalho junto: assim as casas
## se alinham e dá para comparar os tamanhos sem ler cada valor.
static func table(headers: Array, rows: Array, expand_col: int = 0) -> Tabela:
	var g := Tabela.new()
	g.columns = headers.size()
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 9)
	for i in headers.size():
		# Cabeçalho pode ser um Control (ex.: Glossary.label com "?").
		var h: Control = headers[i] if headers[i] is Control else muted(str(headers[i]))
		if i == expand_col:
			h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(h)
	for row in rows:
		for cell in row:
			g.add_child(cell if cell is Control else label(str(cell)))
	for col in headers.size():
		if col != expand_col:
			_alinhar_numeros(g, col)
	return g


static func _alinhar_numeros(g: GridContainer, col: int) -> void:
	var celulas := []
	var algum := false
	for i in range(col + g.columns, g.get_child_count(), g.columns):
		var l := g.get_child(i) as Label
		if l == null or not (l.text in VAZIOS or eh_numero(l.text)):
			return
		algum = algum or not l.text in VAZIOS
		celulas.append(l)
	if not algum:
		return
	for l in celulas:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var titulo := g.get_child(col)
	if titulo is Label:
		titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	elif titulo is BoxContainer:
		titulo.alignment = BoxContainer.ALIGNMENT_END


## "$1,2 mi", "-40%", "12.300", "104,0 tri tokens" e "+3" são números; data,
## fração ("3/5") e texto não.
static func eh_numero(texto: String) -> bool:
	if _numero == null:
		_numero = RegEx.create_from_string("^[-+~]?\\$?\\d[\\d.,]*%?( (mil|mi|bi|tri))?( tokens| kW)?$")
	return _numero.search(texto) != null


## Nome de lab: a cor vai na logo e o texto fica neutro, porque nem toda
## cor de lab tem contraste para leitura. O jogador fica em âmbar, como no Placar.
static func lab_tag(nome: String, lab_id: String, size: int = 0) -> HBoxContainer:
	var h := hbox(8)
	h.add_child(LogoLab.do_lab(lab_id, 20))
	h.add_child(label(nome, size, ACCENT if lab_id == "player" else TEXT))
	return h


## Botão no pé do card: em cards lado a lado, todos ficam na mesma altura.
static func no_pe(b: Control) -> Control:
	b.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	return b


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
	var p := BlockBar.new() if _shape.block_bars else ProgressBar.new()
	p.max_value = max_value
	p.value = value
	p.custom_minimum_size = Vector2(120, 16)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.show_percentage = false
	return p


## Símbolo colorido do nível, para acompanhar um texto em cor neutra.
static func level_mark(level: String, size: int = 14) -> Label:
	var l := label(LEVEL_SYMBOLS.get(level, "·"), size, LEVEL_COLORS.get(level, MUTED))
	l.custom_minimum_size.x = 14
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return l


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


## A partir de mil, separa o milhar e larga as casas: "148,2", "16.000".
static func num(value: float, decimals: int = 1) -> String:
	if absf(value) >= 1000.0:
		return money(roundi(value)).replace("$", "")
	return String.num(value, decimals).replace(".", ",")


## Preço por milhão de tokens: sempre com duas casas ("$1,00").
static func preco(valor: float) -> String:
	return "$" + ("%.2f" % valor).replace(".", ",")


## Fôlego do caixa. Casa decimal só perto do fim, quando meio mês importa.
static func runway(meses: float) -> String:
	if meses < 0.0:
		return "sem queima"
	return "%s meses" % num(meses, 1 if meses < 10.0 else 0)


## Variação para texto pequeno: "▲ 1,2 pp", "▼ 0,4 pp" ou "estável".
static func delta(change: float, text: String) -> String:
	if is_zero_approx(change):
		return "estável"
	return "%s %s" % ["▲" if change > 0.0 else "▼", text]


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


## 9.5 -> "9h30".
static func hour(value: float) -> String:
	var minutes := roundi(fmod(value, 1.0) * 60.0)
	return "%dh" % int(value) if minutes == 0 else "%dh%02d" % [int(value), minutes]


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
