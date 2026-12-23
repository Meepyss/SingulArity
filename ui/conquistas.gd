class_name Conquistas
extends RefCounted
## Peças de interface das conquistas, usadas na aba, no menu inicial e no aviso.

## Categoria (DataRegistry.ACHIEVEMENT_CATEGORIES) -> [nome, ícone].
const CATEGORIAS := {
	"modelos": ["Modelos", "modelos"],
	"pesquisa": ["Pesquisa", "pesquisa"],
	"negocio": ["Negócio", "financas"],
	"pessoas": ["Pessoas", "pessoas"],
	"infra": ["Infraestrutura", "compute"],
	"seguranca": ["Segurança", "area_alinhamento"],
	"desafios": ["Desafios", "estrategia"],
	"finais": ["Finais", "log"],
}
const NIVEIS := ["", "Fácil", "Média", "Difícil"]
const LARGURA := 360.0
const LADO_EMBLEMA := 64.0
const DINHEIRO := ["revenue", "valuation", "cash"]
const PORCENTO := ["market_share", "founder_equity"]


## As de uma categoria, das fáceis para as difíceis.
static func da_categoria(data: DataRegistry, id: String) -> Array:
	var out := data.get_all("achievement").filter(func(d): return d.category == id)
	out.sort_custom(func(a, b): return a.level < b.level or (a.level == b.level and a.name < b.name))
	return out


## Emblema: o ícone próprio da conquista, colorido se já saiu e apagado se não.
static func emblema(id: String, ganha: bool) -> Control:
	var quadro := PanelContainer.new()
	quadro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quadro.custom_minimum_size = Vector2(LADO_EMBLEMA, LADO_EMBLEMA)
	quadro.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	quadro.add_theme_stylebox_override("panel", UIKit.control_box(UIKit.CARD if ganha else UIKit.CARD_HOVER, UIKit.BORDER, 7))
	var icone := TextureRect.new()
	icone.texture = Icones.conquista(id, ganha)
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quadro.add_child(icone)
	return quadro


## `aqui`: data em que saiu nesta partida ("" = não saiu).
## `antes`: registro da Colecao ({} = nunca).
static func cartao(sim: Simulation, def: Dictionary, aqui: String, antes: Dictionary, progresso: Dictionary = {}) -> Control:
	var ganha := aqui != "" or not antes.is_empty()
	var secreta: bool = def.get("secret", false) and not ganha
	var quadro := UIKit.card()
	quadro.get_parent().custom_minimum_size.x = LARGURA
	quadro.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quadro.get_parent().size_flags_vertical = Control.SIZE_FILL
	var linha := UIKit.hbox(12)
	quadro.add_child(linha)
	linha.add_child(emblema("secreta" if secreta else str(def.id), aqui != "" if sim != null else ganha))
	var textos := UIKit.vbox(3)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha.add_child(textos)
	var topo := UIKit.hbox(6)
	var nome := UIKit.nome("Conquista secreta" if secreta else str(def.name), 14, UIKit.TITLE if ganha else UIKit.MUTED)
	nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(nome)
	var estrelas := UIKit.label("★".repeat(int(def.level)), 13, UIKit.ACCENT if ganha else UIKit.MUTED)
	estrelas.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	estrelas.mouse_filter = Control.MOUSE_FILTER_PASS
	estrelas.tooltip_text = NIVEIS[int(def.level)]
	topo.add_child(estrelas)
	textos.add_child(topo)
	textos.add_child(UIKit.wrap("Só dá para saber depois que acontece." if secreta else str(def.description), 13))
	if sim != null and def.has("item"):
		textos.add_child(UIKit.wrap("Para o escritório: %s" % sim.data.get_item("campus_item", def.item).name, 12))
	if aqui != "":
		textos.add_child(UIKit.label("✓ %s" % UIKit.date_br(aqui), 13, UIKit.GOOD))
	elif not progresso.is_empty():
		textos.add_child(_barra(progresso))
	if aqui == "" and not antes.is_empty():
		textos.add_child(UIKit.wrap("✓ Na coleção desde o lab %s" % antes.lab, 12, UIKit.GOOD))
	return quadro.get_parent()


static func _barra(p: Dictionary) -> Control:
	var h := UIKit.hbox(8)
	h.add_child(BarraMetas.new(float(p.value), float(p.target)))
	h.add_child(UIKit.muted("%s de %s%s" % [_valor(p, p.value), _valor(p, p.target), " " + p.unit if p.unit != "" else ""], 12))
	return h


static func _valor(p: Dictionary, v: float) -> String:
	if p.metric in DINHEIRO:
		return UIKit.money_short(v)
	if p.metric in PORCENTO:
		return UIKit.pct(v, 0)
	return UIKit.num(floorf(v), 0)


## Título da categoria com quantas já saíram, e os cartões em `colunas`.
static func categoria(id: String, ganhas: int, total: int, cartoes: Array, colunas: int) -> Control:
	var caixa := UIKit.vbox(8)
	var topo := UIKit.hbox(8)
	topo.add_child(Icones.novo(CATEGORIAS[id][1], UIKit.MUTED, 18))
	topo.add_child(UIKit.heading(CATEGORIAS[id][0], 16))
	topo.add_child(UIKit.muted("%d de %d" % [ganhas, total], 13))
	caixa.add_child(topo)
	caixa.add_child(HSeparator.new())
	var grade := GridContainer.new()
	grade.columns = colunas
	grade.add_theme_constant_override("h_separation", 12)
	grade.add_theme_constant_override("v_separation", 12)
	for c in cartoes:
		grade.add_child(c)
	# Linha incompleta: sem os vazios, um cartão sozinho tomaria a largura toda.
	for i in posmod(-cartoes.size(), colunas):
		var vazio := UIKit.spacer()
		vazio.custom_minimum_size.x = LARGURA
		grade.add_child(vazio)
	caixa.add_child(grade)
	return caixa
