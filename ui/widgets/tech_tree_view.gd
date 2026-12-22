class_name TechTreeView
extends Control
## As técnicas como uma rede neural: cada uma é um neurônio, cada pré-requisito é
## uma conexão, e a rede acende da esquerda para a direita conforme a pesquisa
## avança. Clique em um neurônio para colocá-lo na fila; passe o mouse para ver o
## caminho até ele e o que ele abre.
##
## As camadas saem dos dados: técnica nova no JSON entra na rede sozinha.

signal tech_clicked(tech_id: String)

const TOPO := 14.0
const SINAIS := 3          # pulsos ao mesmo tempo em cada conexão
const DURACAO := 1.8       # segundos de uma ponta à outra
const APAGADO := 0.22      # opacidade do que não é do caminho em foco
const EM_ESPERA := 0.65    # opacidade da conexão que ainda não acendeu

var _buttons: Dictionary = {}   # tech id -> Neuronio
var _camadas: Array = []        # [[tech id, ...], ...], de cima para baixo
var _conexoes: Array = []       # {de, para, acesa, ativa, pontos}
var _pais: Dictionary = {}
var _filhos: Dictionary = {}
var _foco: Dictionary = {}      # ids do caminho sob o mouse; vazio = rede inteira
var _estado: Array = []         # o que faz a rede mudar de desenho
var _pulsos: Control
var _tempo := 0.0


func build(sim: Simulation) -> void:
	UIKit.clear(self)
	_buttons.clear()
	_conexoes.clear()
	_pais.clear()
	_filhos.clear()
	_foco.clear()
	_estado = _ler_estado(sim)
	var techs := sim.data.get_all("tech")
	_camadas = ordenar(techs, camadas(techs))
	# Os pulsos ficam entre as conexões e os neurônios, num nó só deles: a cada
	# quadro se redesenham alguns pontos, não a rede inteira.
	_pulsos = Control.new()
	_pulsos.mouse_filter = MOUSE_FILTER_IGNORE
	_pulsos.set_anchors_preset(PRESET_FULL_RECT)
	_pulsos.draw.connect(_desenhar_pulsos)
	add_child(_pulsos)
	for t in techs:
		_pais[t.id] = t.requires
		for r in t.requires:
			_filhos.get_or_add(r, []).append(t.id)
			_conexoes.append({"de": r, "para": t.id, "acesa": r in sim.state.researched,
				"ativa": ResearchSystem.status(sim, t.id) == ResearchSystem.Status.RESEARCHING, "pontos": PackedVector2Array()})
	for camada in _camadas:
		for id in camada:
			_add_neuronio(sim, sim.data.get_item("tech", id))
	var maior: int = _camadas.map(func(c): return c.size()).max()
	custom_minimum_size = Vector2(_camadas.size() * Neuronio.CELULA.x, 2.0 * TOPO + maior * Neuronio.CELULA.y)
	_posicionar()


## O dia passou: anda o anel da pesquisa atual e só refaz a rede se algo mudou.
func atualizar(sim: Simulation) -> void:
	if _ler_estado(sim) != _estado:
		build(sim)
		return
	var alvo := ResearchSystem.current_target(sim)
	if _buttons.has(alvo):
		_por_progresso(sim, _buttons[alvo], alvo)


static func _ler_estado(sim: Simulation) -> Array:
	return [sim.state.researched.duplicate(), sim.state.research_queue.duplicate(), sim.clock.date.year, ResearchSystem.current_target(sim)]


# --- Camadas ----------------------------------------------------------------------

## Camada de cada técnica: sempre depois dos pré-requisitos e, dentro disso, perto
## do ano dela, sem encher demais nenhuma. O número de camadas é o da cadeia mais
## longa. Por que não uma coluna por ano: técnica e pré-requisito do mesmo ano
## ficariam na mesma coluna, e 14 colunas não cabem na janela.
static func camadas(techs: Array) -> Dictionary:
	var por_id := {}
	var filhos := {}
	for t in techs:
		por_id[t.id] = t
		for r in t.requires:
			filhos.get_or_add(r, []).append(t.id)
	var antes := {}
	var depois := {}
	for t in techs:
		_cadeia(t.id, func(id): return por_id[id].requires, antes)
		_cadeia(t.id, func(id): return filhos.get(id, []), depois)
	var total: int = antes.values().max() + 1
	var cheia := ceili(float(techs.size()) / total)
	var anos := techs.map(func(t): return int(t.unlock_year))
	var inicio: int = anos.min()
	var duracao := maxf(anos.max() - inicio, 1.0)
	var ordem := techs.duplicate()
	ordem.sort_custom(func(a, b): return [antes[a.id], int(a.unlock_year), a.id] < [antes[b.id], int(b.unlock_year), b.id])
	var out := {}
	var ocupacao := []
	ocupacao.resize(total)
	ocupacao.fill(0)
	for t in ordem:
		var minima := 0
		for r in t.requires:
			minima = maxi(minima, out[r] + 1)
		var ideal := (int(t.unlock_year) - inicio) / duracao * (total - 1)
		var melhor := minima
		var menor := INF
		for c in range(minima, total - depois[t.id]):
			var custo := 10.0 * maxi(0, ocupacao[c] + 1 - cheia) + absf(c - ideal)
			if custo < menor:
				menor = custo
				melhor = c
		out[t.id] = melhor
		ocupacao[melhor] += 1
	return out


## Tamanho da cadeia mais longa que sai de `id`, guardando em `memo`.
static func _cadeia(id: String, vizinhos: Callable, memo: Dictionary) -> int:
	if not memo.has(id):
		var maior := 0
		for v in vizinhos.call(id):
			maior = maxi(maior, 1 + _cadeia(v, vizinhos, memo))
		memo[id] = maior
	return memo[id]


## Ordem dentro de cada camada: cada técnica perto da média das vizinhas, em
## algumas passadas, para as conexões se cruzarem menos.
static func ordenar(techs: Array, camada_de: Dictionary) -> Array:
	var vizinhos := {}
	var out := []
	for i in camada_de.values().max() + 1:
		out.append([])
	for t in techs:
		out[camada_de[t.id]].append(t.id)
		for r in t.requires:
			vizinhos.get_or_add(t.id, []).append(r)
			vizinhos.get_or_add(r, []).append(t.id)
	var altura := {}  # 0 no centro da camada
	var medir := func(camada: Array):
		for i in camada.size():
			altura[camada[i]] = i - (camada.size() - 1) / 2.0
	for camada in out:
		medir.call(camada)
	for passada in 12:
		for camada in out:
			var media := {}
			for id in camada:
				var perto: Array = vizinhos.get(id, [])
				media[id] = altura[id] if perto.is_empty() else perto.reduce(func(s, v): return s + altura[v], 0.0) / perto.size()
			camada.sort_custom(func(a, b): return media[a] < media[b] or (media[a] == media[b] and a < b))
			medir.call(camada)
	return out


# --- Neurônios --------------------------------------------------------------------

func _add_neuronio(sim: Simulation, t: Dictionary) -> void:
	var st := ResearchSystem.status(sim, t.id)
	var n := Neuronio.new()
	n.situacao = st
	n.icone = "area_" + str(t.category)
	n.de_modelo = t.get("kind", "global") == "model"
	n.linhas = Neuronio.quebrar(t.name)
	n.accessibility_name = t.name
	n.na_fila = sim.state.research_queue.find(t.id) + 1
	match st:
		ResearchSystem.Status.AVAILABLE:
			n.etiqueta = UIKit.num(ResearchSystem.cost_of(sim, t.id), 0)
		ResearchSystem.Status.LOCKED_YEAR:
			n.etiqueta = str(int(t.unlock_year))
		ResearchSystem.Status.LOCKED_AREA:
			n.etiqueta = "nível %d" % ResearchSystem.required_level(t)
	_por_progresso(sim, n, t.id)
	n.tooltip_text = "%s\n%s\n\n%s\n\nEfeitos: %s%s%s" % [t.name, situacao_text(sim, t, st), Glossary.wrap_text(t.get("description", "")),
		Glossary.wrap_text(effects_text(t)), Glossary.wrap_text(project_text(sim, t, st)), Glossary.wrap_text(branch_text(sim, t.id))]
	var term_id := Glossary.for_tech(t.id)
	if term_id != "":
		n.tooltip_text += "\n\n" + Glossary.wrap_text(Glossary.field(Glossary.get_term(term_id), "short")) + "\n(Mais na aba Glossário.)"
	n.pressed.connect(func(): tech_clicked.emit(t.id))
	n.mouse_entered.connect(_focar.bind(t.id))
	n.mouse_exited.connect(_focar.bind(""))
	n.focus_entered.connect(_focar.bind(t.id))
	n.focus_exited.connect(_focar.bind(""))
	add_child(n)
	_buttons[t.id] = n


func _por_progresso(sim: Simulation, n: Neuronio, id: String) -> void:
	n.progresso = float(sim.state.research_progress.get(id, 0.0)) / maxf(ResearchSystem.cost_of(sim, id), 1.0)
	if n.situacao == ResearchSystem.Status.RESEARCHING:
		n.etiqueta = "%d%%" % mini(int(n.progresso * 100.0), 100)
	n.queue_redraw()


## Situação e custo, na segunda linha do tooltip.
static func situacao_text(sim: Simulation, t: Dictionary, st: ResearchSystem.Status) -> String:
	var tipo := "técnica de modelo" if t.get("kind", "global") == "model" else "técnica global"
	var line := ""
	match st:
		ResearchSystem.Status.DONE:
			return "Concluída · " + tipo
		ResearchSystem.Status.LOCKED_YEAR:
			line = "Em %d" % int(t.unlock_year)
		ResearchSystem.Status.LOCKED_BRANCH:
			line = "Ramo fechado"
		ResearchSystem.Status.LOCKED_AREA:
			line = "Pede %s nível %d" % [ResearchSystem.area_name(sim, t.category), ResearchSystem.required_level(t)]
		ResearchSystem.Status.LOCKED_PREREQ:
			line = "Falta pré-requisito"
		ResearchSystem.Status.RESEARCHING:
			line = "Pesquisando"
		_:
			line = "Disponível"
	var custo := UIKit.num(ResearchSystem.cost_of(sim, t.id), 0)
	var feito := float(sim.state.research_progress.get(t.id, 0.0))
	return "%s · %s pontos · %s" % [line, custo if feito <= 0.0 else "%s de %s" % [UIKit.num(feito, 0), custo], tipo]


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


# --- Desenho ----------------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_posicionar()


## Camadas espalhadas pela largura e centradas na altura.
func _posicionar() -> void:
	if _camadas.is_empty():
		return
	var area := size.max(custom_minimum_size)
	var passo := area.x / _camadas.size()
	for c in _camadas.size():
		var topo: float = (area.y - _camadas[c].size() * Neuronio.CELULA.y) / 2.0
		for i in _camadas[c].size():
			_buttons[_camadas[c][i]].position = Vector2((c + 0.5) * passo - Neuronio.CELULA.x / 2.0, topo + i * Neuronio.CELULA.y).round()
	for x in _conexoes:
		var a: Vector2 = _buttons[x.de].position + Neuronio.CENTRO + Vector2(Neuronio.RAIO, 0)
		var b: Vector2 = _buttons[x.para].position + Neuronio.CENTRO - Vector2(Neuronio.RAIO, 0)
		var puxao := Vector2(minf((b.x - a.x) * 0.5, passo * 0.7), 0)
		var pontos := PackedVector2Array()
		for i in 25:
			pontos.append(a.bezier_interpolate(a + puxao, b - puxao, b, i / 24.0))
		x.pontos = pontos
	queue_redraw()


## O caminho de uma técnica: tudo o que ela pede, até a entrada da rede, e o que
## ela abre logo depois.
func caminho(id: String) -> Dictionary:
	var out := {id: true}
	var falta: Array = [id]
	while not falta.is_empty():
		for r in _pais[falta.pop_back()]:
			if not out.has(r):
				out[r] = true
				falta.append(r)
	for f in _filhos.get(id, []):
		out[f] = true
	return out


func _focar(id: String) -> void:
	_foco = caminho(id) if id != "" else {}
	for n in _buttons:
		_buttons[n].modulate.a = 1.0 if _foco.is_empty() or _foco.has(n) else APAGADO
	queue_redraw()


func _draw() -> void:
	draw_style_box(UIKit.card_box(), Rect2(Vector2.ZERO, size))
	# As acesas por último, para não ficarem embaixo das apagadas.
	for acesa in [false, true]:
		for x in _conexoes:
			if x.acesa != acesa:
				continue
			var no_foco: bool = _foco.has(x.de) and _foco.has(x.para)
			var cor: Color = UIKit.TECH_COLORS.link_done if acesa else UIKit.TECH_COLORS.link
			if x.ativa or no_foco:
				cor = UIKit.ACCENT
			elif not _foco.is_empty():
				cor.a = APAGADO
			elif not acesa:
				cor.a = EM_ESPERA
			draw_polyline(x.pontos, cor, 2.5 if acesa or no_foco else 1.2, true)


## Sinais correndo até a técnica em pesquisa. Param junto com o relógio.
func _process(delta: float) -> void:
	if not is_visible_in_tree() or GameClock.is_paused() or not _conexoes.any(func(x): return x.ativa):
		return
	_tempo = fmod(_tempo + delta / DURACAO, 1.0)
	_pulsos.queue_redraw()


func _desenhar_pulsos() -> void:
	for x in _conexoes:
		if not x.ativa:
			continue
		for i in SINAIS:
			var onde: float = fmod(_tempo + float(i) / SINAIS, 1.0) * (x.pontos.size() - 1)
			var p: Vector2 = x.pontos[int(onde)].lerp(x.pontos[int(onde) + 1], fmod(onde, 1.0))
			_pulsos.draw_circle(p, 5.0, UIKit.ACCENT, true, -1.0, true)
			_pulsos.draw_circle(p, 3.5, UIKit.PRESSED, true, -1.0, true)
