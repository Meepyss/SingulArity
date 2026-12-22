class_name CriacaoFundador
extends VBoxContainer
## Tela "Quem é você?": aparência, nome, origem, pontos de habilidade e onde o
## fundador começa. Só guarda o rascunho; quem valida e cria é a simulação.

signal pronto
signal voltou

## Quem mostra a tela. A tela principal preenche.
static var abridor: Callable

var _sim: Simulation
var _nome: LineEdit
var _visual: VisualFundador
var _origem := ""
var _pontos := {}
var _foco := ""
var _lado: VBoxContainer
var _aviso: Label
var _criar: Button


## `inicial`: rascunho() de antes, para quem foi ao mundo e voltou. `com_volta`
## mostra o botão Voltar.
func _init(sim: Simulation, inicial: Dictionary = {}, com_volta: bool = false) -> void:
	_sim = sim
	add_theme_constant_override("separation", 10)
	add_child(UIKit.heading("Quem é você?", 26))
	var colunas := UIKit.hbox(22)
	add_child(colunas)
	var esquerda := UIKit.vbox(8)
	colunas.add_child(esquerda)
	_nome = LineEdit.new()
	_nome.placeholder_text = "Seu nome no jogo"
	_nome.max_length = int(FounderSystem.cfg(sim).name_max)
	_nome.text = inicial.get("name", "")
	_nome.text_changed.connect(func(_t): _conferir())
	esquerda.add_child(_nome)
	_visual = VisualFundador.new(sim.data.get_config("founder_look"), inicial.get("look", FounderSystem.default_look(sim)), Vector2(250, 400))
	esquerda.add_child(_visual)
	esquerda.add_child(UIKit.button("Sortear visual", _visual.sortear))
	_lado = UIKit.vbox(8)
	_lado.size_flags_horizontal = SIZE_EXPAND_FILL
	colunas.add_child(_lado)
	var pe := UIKit.hbox(12)
	if com_volta:
		pe.add_child(UIKit.button("Voltar", voltou.emit, "Esc: volta às configurações do mundo"))
	_aviso = UIKit.wrap("", 14)
	_aviso.size_flags_horizontal = SIZE_EXPAND_FILL
	pe.add_child(_aviso)
	_criar = UIKit.button("Começar", _confirmar)
	pe.add_child(_criar)
	add_child(pe)
	_escolher_origem(inicial.get("origin", sim.data.get_all("founder_origin")[0].id))
	if not inicial.is_empty():
		_pontos = inicial.points
		_foco = inicial.focus
		_refazer()


func rascunho() -> Dictionary:
	return {"name": _nome.text, "origin": _origem, "look": _visual.look, "points": _pontos, "focus": _foco}


func _confirmar() -> void:
	if UIKit.act(_sim.create_founder(rascunho())):
		pronto.emit()


func _escolher_origem(id: String) -> void:
	_origem = id
	_pontos = {}
	# O foco começa no ponto forte da origem.
	var base: Dictionary = _sim.data.get_item("founder_origin", id).skills
	_foco = base.keys().reduce(func(a, b): return b if float(base[b]) > float(base[a]) else a)
	_refazer()


func _sobra() -> int:
	return FounderSystem.points_for(_sim, _origem) - _pontos.values().reduce(func(a, v): return a + v, 0)


func _refazer() -> void:
	UIKit.clear(_lado)
	_lado.add_child(UIKit.label("De onde você vem", 15, UIKit.ACCENT))
	var linha := UIKit.hbox(6)
	var origem := {}
	for o in _sim.data.get_all("founder_origin"):
		var b := UIKit.button(o.name, _escolher_origem.bind(o.id))
		b.toggle_mode = true
		b.set_pressed_no_signal(o.id == _origem)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		linha.add_child(b)
		if o.id == _origem:
			origem = o
	_lado.add_child(linha)
	_lado.add_child(UIKit.wrap(origem.description, 14, UIKit.TEXT))
	_lado.add_child(_efeitos_da_origem(origem))
	_lado.add_child(HSeparator.new())
	_lado.add_child(UIKit.label("No que você é bom · %d pontos para distribuir" % _sobra(), 15, UIKit.ACCENT))
	for s in _sim.data.get_all("founder_skill"):
		_lado.add_child(_habilidade(s, int(origem.skills[s.id])))
	_lado.add_child(HSeparator.new())
	_lado.add_child(Glossary.attach(UIKit.label("Onde você passa o dia no começo", 15, UIKit.ACCENT), "foco_fundador"))
	var itens: Array = _sim.data.get_all("founder_skill").map(func(s): return ["%s (%s)" % [s.agenda, s.name], s.id])
	_lado.add_child(UIKit.option(itens, itens.find_custom(func(i): return i[1] == _foco), func(id): _foco = id))
	_conferir()


func _efeitos_da_origem(o: Dictionary) -> Control:
	var linha := UIKit.hbox(16)
	# Num save antigo a partida já começou: origem só define as habilidades.
	if _sim.state.is_funded():
		linha.add_child(UIKit.muted("A partida já começou: caixa e reputação não mudam."))
		return linha
	var caixa := int(o.cash)
	linha.add_child(UIKit.label("%s%s no caixa" % ["+" if caixa > 0 else "", UIKit.money(caixa)], 14, UIKit.GOOD if caixa > 0 else UIKit.BAD))
	for eixo in o.reputation:
		var v := float(o.reputation[eixo])
		linha.add_child(UIKit.label("%+d de reputação: %s" % [int(v), ReputationSystem.NAMES[eixo].to_lower()], 14, UIKit.GOOD if v > 0 else UIKit.BAD))
	if int(o.get("extra_points", 0)) > 0:
		linha.add_child(UIKit.label("+%d pontos livres" % int(o.extra_points), 14, UIKit.GOOD))
	return linha


func _habilidade(s: Dictionary, base: int) -> Control:
	var extra := int(_pontos.get(s.id, 0))
	var nivel := base + extra
	var linha := UIKit.hbox(8)
	var nome := UIKit.label(s.name, 15)
	nome.custom_minimum_size.x = 120
	linha.add_child(nome)
	var menos := UIKit.button("−", _mexer.bind(s.id, -1), "Tirar um ponto")
	menos.disabled = extra <= 0
	linha.add_child(menos)
	var valor := UIKit.label(str(nivel), 18, UIKit.ACCENT if extra > 0 else UIKit.TEXT)
	valor.custom_minimum_size.x = 22
	valor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	linha.add_child(valor)
	var teto := int(FounderSystem.cfg(_sim).start_max)
	var mais := UIKit.button("+", _mexer.bind(s.id, 1), "No começo, uma habilidade vai até %d" % teto)
	mais.disabled = _sobra() <= 0 or nivel >= teto
	linha.add_child(mais)
	# O número por nível, e não só a frase: é ele que o jogador compara.
	var texto := UIKit.wrap("", 13)
	for k in s.effects:
		texto.text = FounderSystem.effect_text(k, float(s.effects[k])) + " por nível"
	texto.tooltip_text = s.description
	texto.mouse_filter = MOUSE_FILTER_PASS
	texto.size_flags_horizontal = SIZE_EXPAND_FILL
	texto.size_flags_vertical = SIZE_SHRINK_CENTER
	linha.add_child(texto)
	return linha


func _mexer(id: String, quanto: int) -> void:
	_pontos[id] = int(_pontos.get(id, 0)) + quanto
	_refazer()


func _conferir() -> void:
	var falta := ""
	if _nome.text.strip_edges() == "":
		falta = "Falta o nome."
	elif _sobra() > 0:
		falta = "Faltam %d pontos." % _sobra() if _sobra() > 1 else "Falta 1 ponto."
	_criar.disabled = falta != ""
	_aviso.text = falta if falta != "" else "O visual dá para trocar depois. Origem e pontos, não."
