extends GamePanel
## Glossário: todos os termos do jogo, com busca, por categoria. À esquerda a
## lista, à direita o verbete aberto (resumo, explicação, fórmula, ganha e paga,
## efeitos da técnica ligada e termos relacionados).
##
## Os textos vêm de data/glossary/glossario.json, via Glossary. A aba não depende
## da partida: funciona antes da rodada seed e depois do fim de jogo.

var _query := ""
var _selected := ""
var _search: LineEdit
var _list: VBoxContainer
var _detail: VBoxContainer


func _ready() -> void:
	var head := UIKit.card("Glossário")
	head.add_child(UIKit.wrap("Todo termo com um ? ao lado, em qualquer aba, abre aqui. Os números das fórmulas vêm do balanceamento atual da partida.", 13))
	_search = LineEdit.new()
	_search.placeholder_text = "Buscar termo (ex.: diluição, MoE, runway)"
	_search.custom_minimum_size.x = 420
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(t): _query = t; _build_list())
	head.add_child(_search)
	content.add_child(head.get_parent())

	var row := UIKit.hbox(12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)
	var left := UIKit.card()
	left.get_parent().custom_minimum_size.x = 300
	_list = UIKit.vbox(2)
	left.add_child(_list)
	row.add_child(left.get_parent())
	_detail = UIKit.card()
	_detail.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.get_parent().size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_detail.get_parent())


func rebuild() -> void:
	if _list == null:
		return
	if _selected == "" and not Glossary.all_terms().is_empty():
		_selected = "llm"
	_build_list()
	_build_detail()


## Abre a aba já no termo (chamado pelo botão "?" de qualquer aba).
func focus_term(id: String) -> void:
	_selected = id
	_query = ""
	if _search != null:
		_search.text = ""
	rebuild()


func _build_list() -> void:
	UIKit.clear(_list)
	var found := Glossary.search(_query)
	if found.is_empty():
		_list.add_child(UIKit.muted("Nenhum termo encontrado."))
		return
	for cat in DataRegistry.GLOSSARY_CATEGORIES:
		var terms := found.filter(func(t): return t.category == cat)
		if terms.is_empty():
			continue
		terms.sort_custom(func(a, b): return Glossary.normalize(a.term) < Glossary.normalize(b.term))
		_list.add_child(UIKit.label(Glossary.CATEGORY_NAMES.get(cat, cat), 14, UIKit.ACCENT))
		for t in terms:
			var b := Button.new()
			b.text = t.term
			b.flat = t.id != _selected
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = Glossary.wrap_text(Glossary.field(t, "short"))
			b.pressed.connect(func(): _selected = t.id; _build_list(); _build_detail())
			_list.add_child(b)


func _build_detail() -> void:
	UIKit.clear(_detail)
	var t := Glossary.get_term(_selected)
	if t.is_empty():
		_detail.add_child(UIKit.muted("Escolha um termo na lista."))
		return
	_detail.add_child(UIKit.label(t.term, 24, UIKit.TEXT))
	var meta: String = str(Glossary.CATEGORY_NAMES.get(t.category, t.category))
	if t.has("tab"):
		meta += " · aparece na aba %s" % t.tab
	_detail.add_child(UIKit.muted(meta, 13))
	_detail.add_child(UIKit.wrap(Glossary.field(t, "short"), 16, UIKit.TEXT))
	if t.has("long"):
		_detail.add_child(UIKit.wrap(Glossary.field(t, "long"), 14))
	if t.has("formula"):
		_section("Como é calculado")
		var f := UIKit.wrap(Glossary.field(t, "formula"), 14, UIKit.WARN)
		var bg := UIKit.control_box(UIKit.INPUT, UIKit.BORDER, 10)
		f.add_theme_stylebox_override("normal", bg)
		_detail.add_child(f)
	if t.has("gains") or t.has("pays"):
		_section("Trade-off")
		if t.has("gains"):
			_detail.add_child(UIKit.wrap("Ganha: " + Glossary.field(t, "gains"), 14, UIKit.GOOD))
		if t.has("pays"):
			_detail.add_child(UIKit.wrap("Paga: " + Glossary.field(t, "pays"), 14, UIKit.BAD))
	var tech := Glossary.data().get_item("tech", str(t.get("tech", "")))
	if not tech.is_empty():
		_section("No jogo")
		var kind := "técnica de modelo (marque na spec do treino)" if tech.get("kind", "global") == "model" else "técnica global (vale para todo modelo)"
		_detail.add_child(UIKit.wrap("%s · %s · disponível em %d · %d pontos de pesquisa" % [tech.name, kind, int(tech.unlock_year), int(tech.research_cost)], 14, UIKit.TEXT))
		_detail.add_child(UIKit.wrap("Efeitos: " + TechTreeView.effects_text(tech), 14, UIKit.TEXT))
	var related: Array = t.get("related", [])
	if not related.is_empty():
		_section("Veja também")
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		for rid in related:
			var r := Glossary.get_term(str(rid))
			if r.is_empty():
				continue
			var b := UIKit.button(r.term, func(): _selected = r.id; _build_list(); _build_detail(), Glossary.wrap_text(Glossary.field(r, "short")))
			flow.add_child(b)
		_detail.add_child(flow)


func _section(text: String) -> void:
	_detail.add_child(HSeparator.new())
	_detail.add_child(UIKit.label(text, 15, UIKit.ACCENT))
