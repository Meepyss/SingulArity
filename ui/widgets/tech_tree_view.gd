class_name TechTreeView
extends Control
## Árvore de tecnologia: uma coluna por ano de desbloqueio, linhas ligando cada
## técnica aos pré-requisitos. Clique em uma técnica para colocá-la na fila.

signal tech_clicked(tech_id: String)

const NODE_SIZE := Vector2(270, 72)  # três linhas de texto
const COL_GAP := 60.0
const ROW_GAP := 14.0
const TOP := 34.0

## Estado da técnica -> token de cor do tema (UIKit.TECH_COLORS).
const STATUS_TOKENS := {
	ResearchSystem.Status.DONE: "done",
	ResearchSystem.Status.RESEARCHING: "researching",
	ResearchSystem.Status.AVAILABLE: "available",
	ResearchSystem.Status.LOCKED_PREREQ: "locked_prereq",
	ResearchSystem.Status.LOCKED_YEAR: "locked_year",
	ResearchSystem.Status.LOCKED_BRANCH: "locked_branch",
	ResearchSystem.Status.LOCKED_AREA: "locked_area",
}

var _positions: Dictionary = {}  # tech id -> Vector2 (canto superior esquerdo)
var _years: Array = []
var _buttons: Dictionary = {}


func build(sim: Simulation) -> void:
	UIKit.clear(self)
	_positions.clear()
	_buttons.clear()
	var by_year := {}
	for t in sim.data.get_all("tech"):
		by_year.get_or_add(int(t.unlock_year), []).append(t)
	_years = by_year.keys()
	_years.sort()
	var max_rows := 0
	for col in _years.size():
		var techs: Array = by_year[_years[col]]
		# Ordena pela posição média dos pré-requisitos para reduzir cruzamentos.
		techs.sort_custom(func(a, b): return _req_y(a) < _req_y(b) or (_req_y(a) == _req_y(b) and a.id < b.id))
		for row in techs.size():
			var pos := Vector2(col * (NODE_SIZE.x + COL_GAP), TOP + row * (NODE_SIZE.y + ROW_GAP))
			_positions[techs[row].id] = pos
			_add_node(sim, techs[row], pos)
		max_rows = maxi(max_rows, techs.size())
	custom_minimum_size = Vector2(_years.size() * (NODE_SIZE.x + COL_GAP), TOP + max_rows * (NODE_SIZE.y + ROW_GAP))
	queue_redraw()


## Posição horizontal da coluna de um ano (ou da última, se passou do fim).
func year_x(year: int) -> float:
	var col := 0
	for i in _years.size():
		if int(_years[i]) <= year:
			col = i
	return col * (NODE_SIZE.x + COL_GAP)


func _req_y(t: Dictionary) -> float:
	if t.requires.is_empty():
		return 0.0
	var total := 0.0
	for r in t.requires:
		total += _positions.get(r, Vector2.ZERO).y
	return total / t.requires.size()


func _add_node(sim: Simulation, t: Dictionary, pos: Vector2) -> void:
	var st := ResearchSystem.status(sim, t.id)
	var b := Button.new()
	b.position = pos
	b.size = NODE_SIZE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	var queued: int = sim.state.research_queue.find(t.id)
	var line2 := ""
	match st:
		ResearchSystem.Status.DONE:
			line2 = "Concluída"
		ResearchSystem.Status.LOCKED_YEAR:
			line2 = "Em %d" % int(t.unlock_year)
		ResearchSystem.Status.LOCKED_BRANCH:
			line2 = "Ramo fechado"
		ResearchSystem.Status.LOCKED_AREA:
			line2 = "Pede %s nível %d" % [ResearchSystem.area_name(sim, t.category), ResearchSystem.required_level(t)]
		_:
			var prog: float = sim.state.research_progress.get(t.id, 0.0)
			var custo := UIKit.num(ResearchSystem.cost_of(sim, t.id), 0)
			line2 = "%s pontos" % (custo if prog <= 0.0 else "%s de %s" % [UIKit.num(prog, 0), custo])
			if queued >= 0:
				line2 += "  ·  fila #%d" % (queued + 1)
	var kind := "modelo" if t.get("kind", "global") == "model" else "global"
	var area := ResearchSystem.area_name(sim, t.category)
	b.text = "%s\n%s %d · %s\n%s" % [t.name, area, ResearchSystem.tier_of(t), kind, line2]
	b.tooltip_text = "%s\n\n%s\n\nEfeitos: %s%s%s" % [t.name, Glossary.wrap_text(t.get("description", "")), Glossary.wrap_text(effects_text(t)),
		Glossary.wrap_text(project_text(sim, t, st)), Glossary.wrap_text(branch_text(sim, t.id))]
	var term_id := Glossary.for_tech(t.id)
	if term_id != "":
		b.tooltip_text += "\n\n" + Glossary.wrap_text(Glossary.field(Glossary.get_term(term_id), "short")) + "\n(Mais na aba Glossário.)"
	var box := UIKit.control_box(UIKit.TECH_COLORS[STATUS_TOKENS[st]], UIKit.ACCENT if st == ResearchSystem.Status.RESEARCHING else UIKit.BORDER, 8)
	b.add_theme_stylebox_override("normal", box)
	b.add_theme_font_size_override("font_size", UIKit.font_size(13))
	if st in [ResearchSystem.Status.LOCKED_YEAR, ResearchSystem.Status.LOCKED_BRANCH]:
		b.add_theme_color_override("font_color", UIKit.MUTED)
	b.pressed.connect(func(): tech_clicked.emit(t.id))
	add_child(b)
	_buttons[t.id] = b


## Área, nível e chances do projeto no tooltip.
static func project_text(sim: Simulation, t: Dictionary, st: ResearchSystem.Status) -> String:
	var area := ResearchSystem.area_name(sim, t.category)
	var line := "\n\nÁrea: %s, nível %d (pede a área no nível %d; hoje: %d)." % [area, ResearchSystem.tier_of(t),
		ResearchSystem.required_level(t), ResearchSystem.effective_area_level(sim, t.category)]
	if st != ResearchSystem.Status.DONE:
		line += " Chance de dar certo: %d%%. Chance de descoberta: %d%%." % [int(roundf(100 * ResearchSystem.success_chance(sim, t.id))),
			int(roundf(100 * ResearchSystem.breakthrough_chance(sim, t.id)))]
	return line


## Aviso de ramo exclusivo no tooltip (Fase 2).
static func branch_text(sim: Simulation, tech_id: String) -> String:
	var b := IdentitySystem.branch_of(sim, tech_id)
	if b.is_empty():
		return ""
	var rivals := ", ".join(Array(b.excludes).map(func(x): return sim.data.get_item("research_branch", x).get("name", x)))
	var state := IdentitySystem.branch_state(sim, b.id)
	var line := ""
	match state:
		"open":
			line = "Começar esta pesquisa escolhe o ramo %s e %s %s." % [b.name, "fecha" if b.exclusion == "lock" else "encarece", rivals]
		"chosen":
			line = "Ramo %s escolhido." % b.name
		"delayed":
			line = "Ramo %s atrasado pela escolha de %s: custa %sx." % [b.name, IdentitySystem.blocking_branch(sim, b.id).name, UIKit.num(IdentitySystem.research_cost_mult(sim, tech_id))]
		"locked":
			line = "Ramo %s fechado pela escolha de %s." % [b.name, IdentitySystem.blocking_branch(sim, b.id).name]
	return "\n\nRamo exclusivo: %s" % line


static func effects_text(t: Dictionary) -> String:
	var names := {"capability": "capacidade", "safety": "segurança", "inference": "custo de inferência",
		"train_cost": "custo de treino", "training_speed": "velocidade de treino"}
	var parts := []
	var fx: Dictionary = t.get("effects", {})
	for k in fx:
		var v := float(fx[k])
		if k in ["inference", "train_cost", "training_speed"]:
			parts.append("%s %s%d%%" % [names[k], "+" if v > 0 else "", int(roundf(v * 100))])
		else:
			parts.append("%s %s%s" % [names[k], "+" if v > 0 else "", UIKit.num(v, 0)])
	return ", ".join(parts) if not parts.is_empty() else "nenhum"


func _draw() -> void:
	var font := UIKit.heading_font
	for col in _years.size():
		draw_string(font, Vector2(col * (NODE_SIZE.x + COL_GAP), 20), str(_years[col]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIKit.ACCENT)
	var sim := GameState.sim
	if sim == null:
		return
	for id in _positions:
		var t := sim.data.get_item("tech", id)
		for req in t.requires:
			if not _positions.has(req):
				continue
			var a: Vector2 = _positions[req] + Vector2(NODE_SIZE.x, NODE_SIZE.y / 2)
			var b: Vector2 = _positions[id] + Vector2(0, NODE_SIZE.y / 2)
			var color: Color = UIKit.TECH_COLORS.link_done if req in sim.state.researched else UIKit.TECH_COLORS.link
			var mid := (a.x + b.x) / 2
			draw_polyline(PackedVector2Array([a, Vector2(mid, a.y), Vector2(mid, b.y), b]), color, 2.0)
