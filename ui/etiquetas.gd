class_name Etiquetas
extends Control
## Plaquinhas presas aos lugares do campus: o número que importa de cada área,
## à vista sem abrir janela. Clicar abre a aba daquela área.

const LARGURA_MIN := 130.0
const LARGURA_MAX := 210.0
const BALOES_MAX := 4        # pensamentos por extenso ao mesmo tempo

var ao_abrir: Callable       # recebe o nome da aba

var _placas := {}            # id da zona -> {no, titulo, valor, barra, marca}
var _nome: Label             # nome de quem está sob o cursor ou selecionado
var _baloes: Array[Balao] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_nome = rotulo()
	add_child(_nome)


# --- Conteúdo ---------------------------------------------------------------------

## O que cada lugar mostra: {titulo, valor, detalhe, parte (0 a 1, ou -1 sem barra)}.
static func conteudo(sim: Simulation, zona: String) -> Dictionary:
	match zona:
		"pesquisa":
			return _so_agentes(sim, "research", _pesquisa(sim))
		"treino":
			return _so_agentes(sim, "training", _treino(sim))
		"produto":
			return _so_agentes(sim, "product", _produto(sim))
		"seguranca":
			return _seguranca(sim)
		"equipe":
			return _equipe(sim)
		"nuvem":
			return _placa("Nuvem", "%s PFLOPS" % UIKit.num(ComputeSystem.total_pflops(sim) - InfraSystem.owned_pflops(sim)),
				"%s/mês" % UIKit.money_short(ComputeSystem.monthly_cost(sim)))
		"terreno":
			return _placa("Terreno", "Construir datacenter", "livre")
		"espaco":
			var espaco := CampusSystem.office(sim)
			return _placa("Espaço livre", "Construir" if SpaceSystem.is_own(espaco) else "Alugar", "%s/mês" % UIKit.money_short(espaco.block.monthly_cost))
		"lote":
			return _lote(sim)
	return _datacenter(sim, zona.trim_prefix("dc_"))


static func _placa(titulo: String, valor: String, detalhe: String = "", parte: float = -1.0) -> Dictionary:
	return {"titulo": titulo, "valor": valor, "detalhe": detalhe, "parte": parte}


## Equipe que funciona sem ninguém avisa no título.
static func _so_agentes(sim: Simulation, equipe: String, placa: Dictionary) -> Dictionary:
	if AutomationSystem.is_unmanned(sim, equipe):
		placa.titulo += " · só agentes"
	return placa


static func _dias(n: int) -> String:
	return "parado" if n < 0 else "faltam %s" % UIKit.days(n)


static func _pesquisa(sim: Simulation) -> Dictionary:
	var alvo := ResearchSystem.current_target(sim)
	if alvo == "":
		return _placa("Pesquisa", "Nada na fila")
	var feito := float(sim.state.research_progress.get(alvo, 0.0)) / maxf(ResearchSystem.cost_of(sim, alvo), 0.001)
	return _placa("Pesquisa", str(sim.data.get_item("tech", alvo).get("name", alvo)), _dias(ResearchSystem.eta_days(sim)), clampf(feito, 0.0, 1.0))


static func _treino(sim: Simulation) -> Dictionary:
	var t: Dictionary = sim.state.training
	if not t.is_empty():
		return _placa("Treino", str(t.name), _dias(ModelSystem.eta_days(sim)), ModelSystem.progress(t))
	for m in sim.state.models:
		if not m.launched and ModelSystem.stage(m) != "pronto":
			return _placa("Treino", str(m.name), ModelSystem.stage_name(m))
	return _placa("Treino", "Nenhum modelo em treino")


## O projeto que entrega antes; sem projeto, o modelo no ar.
static func _produto(sim: Simulation) -> Dictionary:
	var proximo := {}
	for p in sim.state.projects:
		var dias := ProjectSystem.eta_days(sim, p)
		if proximo.is_empty() or (dias >= 0 and (proximo.dias < 0 or dias < proximo.dias)):
			proximo = {"projeto": p, "dias": dias}
	if not proximo.is_empty():
		var p: Dictionary = proximo.projeto
		return _placa("Projetos" if sim.state.projects.size() == 1 else "Projetos · %d" % sim.state.projects.size(), str(p.name), _dias(proximo.dias), clampf(float(p.done) / float(p.work), 0.0, 1.0))
	var m := sim.state.active_model()
	if m.is_empty():
		return _placa("Produto", "Nada no ar")
	if IncidentSystem.is_offline(sim):
		return _placa("Produto", str(m.name), "fora do ar até %s" % UIKit.date_br(sim.state.model_offline_until))
	return _placa("Produto", str(m.name), "%s do mercado" % UIKit.pct(sim.state.market_share))


static func _equipe(sim: Simulation) -> Dictionary:
	var gente := sim.state.employees
	var candidatos := "%d candidatos" % sim.state.candidates.size() if PeopleSystem.jobs_open(sim) else "vagas fechadas"
	if gente.is_empty():
		return _placa("Equipe", "Só você", candidatos)
	var moral: float = gente.reduce(func(soma, e): return soma + float(e.morale), 0.0) / gente.size()
	return _placa("Equipe", "%d %s · moral %d" % [gente.size(), "pessoa" if gente.size() == 1 else "pessoas", int(moral)], candidatos)


static func _seguranca(sim: Simulation) -> Dictionary:
	var a := AuditSystem.current_audit(sim)
	if not a.is_empty():
		return _placa("Segurança", "Auditoria: %s" % sim.state.get_model(str(a.model_id)).get("name", "modelo"), _dias(AuditSystem.audit_days(sim)), float(a.done) / float(a.needed))
	if AuditSystem.need(sim) <= 0.0:
		return _placa("Segurança", "Nada para revisar")
	return _placa("Segurança", "Revisa %s do trabalho" % UIKit.pct(AuditSystem.coverage(sim), 0))


static func _lote(sim: Simulation) -> Dictionary:
	var terreno := SpaceSystem.plot(sim)
	if not SpaceSystem.has_deed(sim):
		return _placa("Terreno do lab", "Escritura", "sai em %s" % UIKit.date_br(terreno.ready), SpaceSystem.deed_progress(sim))
	return _placa("Terreno do lab", "Construir", "%d de %d blocos" % [terreno.blocks.size(), SpaceSystem.total(SpaceSystem.plot_office(sim))])


static func _datacenter(sim: Simulation, id: String) -> Dictionary:
	var dc := sim.state.find_by_id(sim.state.datacenters, id)
	if dc.is_empty():
		return _placa("Datacenter", "")
	if FaultSystem.in_blackout(dc):
		return _placa(dc.name, "%s PFLOPS" % UIKit.num(dc.out.pflops), "▲ sem energia até %s" % UIKit.date_br(dc.blackout.until))
	var quebradas := FaultSystem.broken(dc).size()
	if quebradas > 0:
		return _placa(dc.name, "%s PFLOPS" % UIKit.num(dc.out.pflops), "▲ 1 peça quebrada" if quebradas == 1 else "▲ %d peças quebradas" % quebradas)
	var uso := RackSystem.used_kw(sim, dc)
	var kw := RackSystem.capacity_kw(sim, dc)
	var quentes := RackSystem.hot_racks(sim, dc)
	return _placa(dc.name, "%s PFLOPS" % UIKit.num(dc.out.pflops),
		"▲ %d racks quentes" % quentes if quentes > 1 else ("▲ 1 rack quente" if quentes == 1 else "%s de %s kW" % [UIKit.num(uso, 0), UIKit.num(kw, 0)]), uso / maxf(kw, 1.0))


# --- Tela -------------------------------------------------------------------------

## Refaz textos e barras. `niveis`: aba -> pior pendência, para a marca.
func atualizar(sim: Simulation, zonas: Array, niveis: Dictionary) -> void:
	var vistas := {}
	for z in zonas:
		vistas[z.id] = true
		if not _placas.has(z.id):
			_placas[z.id] = _nova(z.painel)
		var placa: Dictionary = _placas[z.id]
		var c := conteudo(sim, z.id)
		placa.titulo.text = UIKit.heading_text(c.titulo)
		placa.valor.text = c.valor
		var letras: float = placa.valor.get_theme_font("font").get_string_size(c.valor, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.font_size(14)).x
		placa.valor.custom_minimum_size.x = minf(ceilf(letras) + 2.0, LARGURA_MAX)
		placa.detalhe.text = c.detalhe
		placa.detalhe.visible = c.detalhe != ""
		placa.barra.visible = c.parte >= 0.0
		placa.barra.value = maxf(c.parte, 0.0) * 100.0
		var nivel: String = niveis.get(z.painel, "")
		placa.marca.text = UIKit.LEVEL_SYMBOLS.get(nivel, "") if nivel in [Pendencias.URGENTE, Pendencias.ATENCAO] else ""
		placa.marca.add_theme_color_override("font_color", UIKit.LEVEL_COLORS.get(nivel, UIKit.TEXT))
		placa.no.reset_size()
	for id in _placas.keys():
		if not vistas.has(id):
			_placas[id].no.queue_free()
			_placas.erase(id)


func _nova(painel: String) -> Dictionary:
	var no := PanelContainer.new()
	no.custom_minimum_size.x = LARGURA_MIN
	var moldura := UIKit.control_box(UIKit.CARD, UIKit.BORDER, 8)
	moldura.shadow_color = Color(0, 0, 0, 0.25)
	moldura.shadow_size = 4
	moldura.content_margin_top = 3
	moldura.content_margin_bottom = 5
	no.add_theme_stylebox_override("panel", moldura)
	no.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	no.tooltip_text = "Abrir %s" % painel
	no.mouse_entered.connect(func(): moldura.border_color = UIKit.ACCENT)
	no.mouse_exited.connect(func(): moldura.border_color = UIKit.BORDER)
	no.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			no.accept_event()
			ao_abrir.call(painel))
	var caixa := UIKit.vbox(0)
	no.add_child(caixa)
	var topo := UIKit.hbox(6)
	var titulo := UIKit.heading("", 12)
	var marca := UIKit.label("", 13)
	var detalhe := UIKit.muted("", 12)
	topo.add_child(titulo)
	topo.add_child(marca)
	topo.add_child(UIKit.spacer())
	topo.add_child(detalhe)
	caixa.add_child(topo)
	var valor := UIKit.label("", 14)
	valor.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caixa.add_child(valor)
	var barra := UIKit.progress(0.0)
	barra.custom_minimum_size.y = 6
	caixa.add_child(barra)
	for c in [caixa, topo, titulo, marca, valor, barra, detalhe] + topo.get_children():
		c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(no)
	return {"no": no, "titulo": titulo, "valor": valor, "detalhe": detalhe, "barra": barra, "marca": marca}


## Segue a câmera. `livre` é a área entre as barras; `ocupados`, os cards
## abertos: a placa que ficaria embaixo de um deles some.
func posicionar(campus: Campus, livre: Rect2, ocupados: Array) -> void:
	var postas: Array[Rect2] = []
	var zonas: Array = campus.planta.get("zonas", []).filter(func(z): return _placas.has(z.id))
	# De baixo para cima na tela: quando duas placas se encostam, a de cima sobe
	# e se afasta do prédio.
	zonas.sort_custom(func(a, b): return campus.camera.na_tela(a.ancora).y > campus.camera.na_tela(b.ancora).y)
	for z in zonas:
		var no: Control = _placas[z.id].no
		var ponto := campus.camera.na_tela(z.ancora)
		var lateral: bool = z.id in ["pesquisa", "treino", "produto", "seguranca", "equipe"]
		var r := Rect2(ponto - Vector2(no.size.x + 4.0 if lateral else no.size.x / 2.0, no.size.y), no.size)
		for outra in postas:
			if r.grow(3.0).intersects(outra):
				r.position.y = outra.position.y - r.size.y - 5.0
		no.visible = livre.has_point(ponto) and livre.encloses(r) and not ocupados.any(func(o): return o.intersects(r))
		if no.visible:
			postas.append(r)
		no.position = r.position.round()


## Texto que sobe e some a partir de um ponto da tela: o preço de uma compra.
func flutuar(texto: String, cor: Color, onde: Vector2) -> void:
	var l := UIKit.label(texto, 16, cor)
	l.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, cor, 5))
	l.mouse_filter = MOUSE_FILTER_IGNORE
	get_parent().add_child(l)
	l.reset_size()
	l.position = (onde - Vector2(l.size.x / 2.0, l.size.y + 20.0)).round()
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position:y", l.position.y - 46.0, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.6)
	t.chain().tween_callback(l.queue_free)


## Pensamentos por extenso: o de quem está sob o cursor ou selecionado e, com a
## câmera perto, os dos outros. Quem ganha texto perde o balão 3D.
func pensar(campus: Campus, quem: String, livre: Rect2) -> void:
	var falas := campus.pensamentos.falas(campus, quem) if visible else []
	var com_texto := {}
	var postos: Array[Rect2] = []
	if _nome.visible:
		postos.append(Rect2(_nome.position, _nome.size))
	for f in falas:
		if com_texto.size() == BALOES_MAX:
			break
		while _baloes.size() <= com_texto.size():
			_baloes.append(Balao.new())
			add_child(_baloes[-1])
		var b := _baloes[com_texto.size()]
		b.escrever(f)
		var ponto := campus.cabeca_na_tela(f.pessoa) - Vector2(0, _nome.size.y + 6.0 if f.pessoa == quem and _nome.visible else 0.0)
		var r := b.lugar(ponto)
		if not livre.encloses(r) or postos.any(func(p): return p.intersects(r)):
			continue
		b.position = r.position.round()
		postos.append(r)
		com_texto[f.pessoa] = true
	for i in _baloes.size():
		_baloes[i].visible = i < com_texto.size()
	campus.pensamentos.com_texto = com_texto


func nomear(texto: String, onde: Vector2) -> void:
	escrever(_nome, texto, onde)


## Etiqueta solta sobre o mundo, para um nome ou uma dica junto do cursor.
static func rotulo() -> Label:
	var l := UIKit.label("", 13)
	l.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, UIKit.ACCENT, 5))
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.visible = false
	return l


static func escrever(l: Label, texto: String, onde: Vector2) -> void:
	l.visible = texto != "" and onde != Vector2.INF
	if l.visible:
		l.text = texto
		l.reset_size()
		l.position = (onde - Vector2(l.size.x / 2.0, l.size.y + 4.0)).round()
