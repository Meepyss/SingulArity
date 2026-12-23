class_name FluxoCompute
extends VBoxContainer
## De onde vem o compute e para onde ele vai, numa imagem só: origens à esquerda,
## a coluna que o jogador arrasta no meio e os destinos à direita. A largura de
## cada faixa é a quantidade de PFLOPS.
##
## Os textos mudam no lugar (`atualizar`), sem refazer nada: é o que deixa a tela
## acompanhar o arraste, o pedido em montagem e os dias de jogo.

const LARGURA_ORIGEM := 300.0
const LARGURA_DESTINO := 342.0
## A divisão anda de 5 em 5%.
const PASSO := 0.05
## Onde nasce a faixa do pedido ainda não assinado: na borda da gaveta.
const X_PREVIA := 420.0

## Fatia do treino à vista. Vale para a partida só quando o jogador solta.
var fatia: float
## PFLOPS do pedido em montagem.
var previa := 0.0:
	set(v):
		previa = v
		atualizar()

var _sim: Simulation
var _corpo: HBoxContainer
var _coluna := Coluna.new()
var _origens := []  # [[botão, PFLOPS], ...]
var _total: Label
var _custo: Label
var _treino := Destino.new()
var _api := Destino.new()
var _interno: Control
var _texto_interno: Label


## `ao_abrir` recebe a origem clicada: o id da fornecedora ou "proprio".
func _init(sim: Simulation, ao_abrir: Callable, ao_alugar: Callable, ao_ver_contratos: Callable) -> void:
	_sim = sim
	fatia = sim.state.training_share
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	add_child(_titulos(ao_ver_contratos))
	_corpo = UIKit.hbox(0)
	_corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_corpo.draw.connect(_desenhar_faixas)
	_corpo.sort_children.connect(_corpo.queue_redraw)
	add_child(_corpo)
	_corpo.add_child(_lado_das_origens(ao_abrir, ao_alugar))
	_corpo.add_child(UIKit.spacer())
	_coluna.mudou.connect(func(v):
		fatia = v
		atualizar())
	_coluna.soltou.connect(func(): UIKit.act(sim.set_training_share(fatia)))
	_corpo.add_child(_coluna)
	_corpo.add_child(UIKit.spacer())
	var destinos := UIKit.vbox(10)
	destinos.custom_minimum_size.x = LARGURA_DESTINO
	destinos.add_child(_treino)
	destinos.add_child(_api)
	if AutomationSystem.is_visible(sim):
		_interno = _modelo_da_casa()
		destinos.add_child(_interno)
	_corpo.add_child(destinos)
	atualizar()


## Casa decimal só entre 0 e 10, onde ela ainda muda a leitura.
static func pf(v: float) -> String:
	return UIKit.num(v, 0 if v >= 9.95 or is_zero_approx(v) else 1)


func _titulos(ao_ver_contratos: Callable) -> Control:
	var h := UIKit.hbox(0)
	var esquerda := UIKit.hbox(8)
	esquerda.custom_minimum_size.x = LARGURA_ORIGEM
	esquerda.add_child(UIKit.heading("De onde vem", 14))
	esquerda.add_child(UIKit.spacer())
	if not _sim.state.clusters.is_empty() or not _sim.state.supply_contracts.is_empty():
		var contratos := UIKit.button("Contratos", ao_ver_contratos)
		contratos.focus_mode = Control.FOCUS_NONE
		esquerda.add_child(contratos)
	h.add_child(esquerda)
	var meio := UIKit.hbox(10)
	meio.alignment = BoxContainer.ALIGNMENT_CENTER
	meio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_total = Glossary.attach(UIKit.nome("", 20), "pflops")
	_custo = UIKit.label("", 14)
	_custo.tooltip_text = "GPUs, dados e datacenter"
	_custo.mouse_filter = Control.MOUSE_FILTER_STOP
	meio.add_child(_total)
	meio.add_child(_custo)
	h.add_child(meio)
	var direita := Glossary.heading("Para onde vai", "divisao_compute")
	direita.custom_minimum_size.x = LARGURA_DESTINO
	h.add_child(direita)
	return h


# --- Origens ------------------------------------------------------------------------

## As GPUs alugadas somadas por fornecedora, da maior para a menor, e o hardware
## próprio no fim. São no máximo seis linhas, por mais contratos que haja.
static func origens(sim: Simulation) -> Array:
	var por_empresa := {}
	for c in sim.state.clusters:
		var o: Dictionary = por_empresa.get_or_add(c.supplier_id, {"id": c.supplier_id, "nome": SupplierSystem.get_def(sim, c.supplier_id).name,
			"linhas": [], "unidades": 0, "pflops": 0.0, "custo": 0.0})
		o.linhas.append(c)
		o.unidades += int(c.qty)
		o.pflops += c.qty * c.pflops_each
		o.custo += SupplierSystem.row_cost(sim, c)
	var out: Array = por_empresa.values()
	out.sort_custom(func(a, b): return a.pflops > b.pflops)
	for o in out:
		var c: Dictionary = o.linhas[0]
		o.detalhe = "%d contratos, %d GPUs" % [o.linhas.size(), o.unidades] if o.linhas.size() > 1 else "%d x %s, %s" % [int(c.qty),
			SupplierSystem.short_gpu(sim.data.get_item("gpu", c.gpu_id)), "até %s" % UIKit.month_br(str(c.until).left(7)) if SupplierSystem.is_term(c) else "avulso"]
	if not sim.state.datacenters.is_empty():
		var chega := 0.0
		var racks := 0
		for lot in sim.state.owned_gpus:
			racks += int(lot.qty)
			if not RackSystem.has_arrived(sim, lot):
				chega += int(lot.qty) * float(lot.pflops_each)
		out.append({"id": "proprio", "nome": "Datacenter próprio", "linhas": [], "unidades": racks, "pflops": InfraSystem.owned_pflops(sim),
			"custo": float(InfraSystem.monthly_operating(sim)),
			"detalhe": "+%s PFLOPS a caminho" % UIKit.num(chega, 0) if chega > 0.0 else ("%d GPUs compradas" % racks if racks > 0 else "sem GPUs ainda")})
	return out


func _lado_das_origens(ao_abrir: Callable, ao_alugar: Callable) -> Control:
	var v := UIKit.vbox(8)
	v.custom_minimum_size.x = LARGURA_ORIGEM
	var lista := origens(_sim)
	if lista.is_empty():
		var vazio := UIKit.card()
		vazio.add_child(UIKit.nome("Nenhuma GPU ainda", 16))
		vazio.add_child(UIKit.wrap("Sem compute não há treino nem API.", 14))
		v.add_child(vazio.get_parent())
	# Seis origens cabem na mesma altura de três.
	var altura := clampf(350.0 / maxi(lista.size(), 1) - 8.0, 50.0, 92.0)
	for o in lista:
		var b := _cartao(o, altura, ao_abrir.bind(o.id))
		_origens.append([b, float(o.pflops)])
		v.add_child(b)
	v.add_child(UIKit.principal(UIKit.button("Mais GPUs", ao_alugar)))
	return v


func _cartao(o: Dictionary, altura: float, acao: Callable) -> Button:
	var b := UIKit.button("", acao, "Ver o datacenter" if o.id == "proprio" else "Rever os contratos com a %s" % o.nome)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = altura
	b.add_theme_stylebox_override("normal", UIKit.control_box(UIKit.CARD, UIKit.BORDER, 10))
	var h := UIKit.hbox(10)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
	h.offset_left = 8
	h.offset_right = -12
	var foto := TextureRect.new()
	foto.texture = load("res://assets/compute/%s.png" % ("rack6" if o.unidades > 5 else "rack3" if o.unidades > 2 or o.id == "proprio" else "rack1"))
	foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	foto.custom_minimum_size = Vector2(70, altura - 8.0)
	h.add_child(foto)
	var quem := UIKit.vbox(0)
	quem.alignment = BoxContainer.ALIGNMENT_CENTER
	quem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nome := UIKit.hbox(6)
	if o.id != "proprio":
		nome.add_child(Icones.fornecedora(o.id, 20))
	nome.add_child(UIKit.nome(o.nome, 14))
	quem.add_child(nome)
	quem.add_child(UIKit.muted(o.detalhe, 12))
	h.add_child(quem)
	var quanto := UIKit.vbox(0)
	quanto.alignment = BoxContainer.ALIGNMENT_CENTER
	for l in [UIKit.nome(pf(o.pflops), 20), UIKit.muted(UIKit.money_short(o.custo), 12)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quanto.add_child(l)
	h.add_child(quanto)
	b.add_child(h)
	for no in [h] + h.find_children("*", "Control", true, false):
		no.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


# --- Destinos -----------------------------------------------------------------------

func atualizar() -> void:
	if _total == null:
		return
	var p := ComputeSystem.split(_sim, fatia, previa)
	_total.text = "%s%s PFLOPS" % [pf(p.total - previa), " +%s" % pf(previa) if previa > 0.0 else ""]
	_custo.text = "%s/mês" % UIKit.money_short(ComputeSystem.monthly_cost(_sim) + SupplierSystem.monthly_cost(_sim) + InfraSystem.monthly_operating(_sim))
	_mostrar_treino(p)
	_mostrar_api(p)
	if _texto_interno != null:
		_texto_interno.text = "%s PFLOPS" % pf(p.internal)
	_coluna.mostrar(fatia, ComputeSystem.internal_share(_sim), p.total)
	_corpo.queue_redraw()


func _mostrar_treino(p: Dictionary) -> void:
	var job: Dictionary = _sim.state.training
	var linhas := []
	if absf(p.network) >= 0.5:
		linhas.append(["Rede do datacenter", "%s%s PFLOPS" % ["+" if p.network > 0.0 else "−", pf(absf(p.network))], UIKit.GOOD if p.network > 0.0 else UIKit.WARN])
	if job.is_empty():
		var parado: bool = p.training > 0.0
		_treino.mostrar("Treino", p.training, 0.0, ["● Nenhum modelo em treino" if parado else "Nenhum modelo em treino", UIKit.WARN if parado else UIKit.MUTED],
			linhas, "Treinar um modelo", func(): GamePanel.abridor.call("Modelos"))
		return
	var falta := ModelSystem.pflops_for_deadline(_sim)
	var dias := ModelSystem.eta_days(_sim, p.training)
	var minimo := int(job.get("min_days", 0)) - int(job.get("days", 0))
	var estado := ["Pronto em %s, no prazo mínimo" % UIKit.days(dias), UIKit.TEXT]
	if ModelSystem.compute_pronto(job):
		estado = ["✓ Compute completo. Faltam %s de prazo" % UIKit.days(maxi(minimo, 0)), UIKit.GOOD]
	elif dias < 0:
		estado = ["▲ Parado: falta %s" % ("gente no treino" if ModelSystem.training_speed(_sim) <= 0.0 else "compute"), UIKit.BAD]
	elif minimo <= 0:
		estado = ["Pronto em %s" % UIKit.days(dias), UIKit.TEXT]
	elif dias > minimo:
		estado = ["● Pronto em %s, %d além do mínimo" % [UIKit.days(dias), dias - minimo], UIKit.WARN]
	var botao := ""
	if is_finite(falta):
		var sobra: float = p.training - falta
		if falta > 0.0:
			linhas.append(["Precisa de", "%s PFLOPS" % pf(falta), UIKit.TEXT])
		linhas.append(["Sobra" if sobra >= 0.0 else "Falta", "%s PFLOPS" % pf(absf(sobra)), UIKit.TEXT if absf(sobra) < 0.05 else UIKit.WARN])
		if previa <= 0.0 and _fatia_que_basta(falta) < fatia - 0.001 and not _sim.state.active_model().is_empty():
			botao = "Passar a sobra para a API"
	_treino.mostrar("Treino do %s" % job.name, p.training, ModelSystem.progress(job), estado, linhas, botao,
		func(): UIKit.act(_sim.set_training_share(_fatia_que_basta(ModelSystem.pflops_for_deadline(_sim)))))


## A menor fatia, de 5 em 5%, que ainda entrega `pflops` ao treino.
func _fatia_que_basta(pflops: float) -> float:
	var cheio: float = ComputeSystem.split(_sim, 1.0).training
	return minf(1.0, ceilf(pflops / cheio / PASSO - 0.0001) * PASSO) if cheio > 0.0 else 1.0


func _mostrar_api(p: Dictionary) -> void:
	var m := _sim.state.active_model()
	if m.is_empty():
		_api.mostrar("API", p.inference, 0.0, ["● Nenhum modelo no ar" if p.inference > 0.0 else "Nenhum modelo no ar", UIKit.WARN if p.inference > 0.0 else UIKit.MUTED], [])
		return
	var linhas := []
	var reserva := ProductSystem.reserved_tokens(_sim)
	if reserva > 0.0:
		linhas.append(["Reservado para produtos", "%s PFLOPS" % pf(minf(p.inference, reserva / maxf(MarketSystem.capacity_per_pflops(_sim, m), 0.001))), UIKit.TEXT])
	var pedido := float(_sim.state.last_market.get("player_demand", 0.0))
	var cabe := ProductSystem.api_capacity(_sim, m, p.inference)
	var uso := pedido / cabe if cabe > 0.0 else INF
	var estado := ["✓ Atende todos os pedidos", UIKit.GOOD]
	if IncidentSystem.is_offline(_sim):
		estado = ["▲ API fora do ar", UIKit.BAD]
	elif pedido <= 0.0:
		estado = ["Nenhum pedido no último mês", UIKit.MUTED]
	elif uso > 1.0:
		estado = ["▲ %s dos pedidos sem resposta" % UIKit.pct(1.0 - cabe / pedido, 0), UIKit.BAD]
	if pedido > 0.0:
		linhas.append(["Uso da capacidade", UIKit.pct(uso, 0) if uso < 10.0 else "acima de 1.000%", UIKit.BAD if uso > 1.0 else UIKit.TEXT])
		linhas.append(["Pedidos no último mês", UIKit.tokens(pedido), UIKit.TEXT])
	_api.mostrar("API, com o %s" % m.name, p.inference, minf(uso, 1.25) / 1.25 if pedido > 0.0 else 0.0, estado, linhas, "", Callable(), [0.8], uso > 1.0 and pedido > 0.0)


## Fatia do modelo da casa: sai antes da divisão entre treino e API.
func _modelo_da_casa() -> Control:
	var card := UIKit.vbox(4)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", Destino.caixa())
	pc.add_child(card)
	var topo := UIKit.hbox(8)
	topo.add_child(Glossary.heading("Modelo da casa", "compute_interno"))
	topo.add_child(UIKit.spacer())
	_texto_interno = UIKit.nome("", 16)
	topo.add_child(_texto_interno)
	card.add_child(topo)
	var barra := HSlider.new()
	barra.focus_mode = Control.FOCUS_NONE
	barra.max_value = float(_sim.cfg.automation.max_compute_share) * 100.0
	barra.step = 1
	barra.value = roundf(ComputeSystem.internal_share(_sim) * 100)
	barra.value_changed.connect(func(v): _texto_interno.text = "%s PFLOPS" % pf(ComputeSystem.total_pflops(_sim) * v / 100.0))
	barra.drag_ended.connect(func(_mudou): UIKit.act(_sim.set_internal_share(barra.value / 100.0)))
	card.add_child(barra)
	var pe := UIKit.hbox(8)
	pe.add_child(UIKit.muted("Equipes pedem %s PFLOPS" % pf(AutomationSystem.compute_need(_sim)), 13))
	pe.add_child(UIKit.spacer())
	var reservar := Equipes.botao_reserva(_sim)
	reservar.text = "Reservar %s" % UIKit.pct(AutomationSystem.share_needed(_sim), 0)
	pe.add_child(reservar)
	card.add_child(pe)
	return pc


# --- Faixas -------------------------------------------------------------------------

func _desenhar_faixas() -> void:
	var total := ComputeSystem.total_pflops(_sim) + previa
	if total <= 0.0:
		return
	var alto := _coluna.size.y
	var meio := _lugar(_coluna).grow_individual(-Coluna.SOBRA, 0, -Coluna.SOBRA, 0)
	var y := meio.position.y
	for i in _origens.size():
		var de := _lugar(_origens[i][0])
		var grossura: float = _origens[i][1] / total * alto
		var sai := minf(de.size.y - 12.0, grossura)
		_faixa(Vector2(de.end.x, de.get_center().y - sai / 2.0), sai, Vector2(meio.position.x, y), grossura, UIKit.PRESSED.lerp(UIKit.CARD, 0.45 + 0.13 * (i % 3)))
		y += grossura
	if previa > 0.0:
		var grossura := previa / total * alto
		var sai := minf(110.0, grossura)
		_faixa(Vector2(X_PREVIA, meio.end.y - sai - 16.0), sai, Vector2(meio.position.x, y), grossura, UIKit.PRESSED.lerp(UIKit.CARD, 0.8), true)
	y = meio.position.y
	var cortes := _coluna.cortes()
	var destinos := [[_treino, UIKit.PRESSED.lerp(UIKit.CARD, 0.3)], [_api, UIKit.API.lerp(UIKit.CARD, 0.4)], [_interno, UIKit.BORDER.lerp(UIKit.CARD, 0.3)]]
	for i in 3:
		var grossura: float = cortes[i] * alto
		if destinos[i][0] != null and grossura >= 1.0:
			var para := _lugar(destinos[i][0])
			var chega := minf(para.size.y - 24.0, grossura)
			_faixa(Vector2(meio.end.x, y), grossura, Vector2(para.position.x, para.position.y + 12.0), chega, destinos[i][1])
		y += grossura


func _lugar(c: Control) -> Rect2:
	return Rect2(c.global_position - _corpo.global_position, c.size)


## Faixa em curva de `a` até `b`, cada ponta com a própria grossura.
func _faixa(a: Vector2, grossura_a: float, b: Vector2, grossura_b: float, cor: Color, tracejada: bool = false) -> void:
	if maxf(grossura_a, grossura_b) < 1.0 or b.x <= a.x:
		return
	var cima := PackedVector2Array()
	var baixo := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var s := smoothstep(0.0, 1.0, t)
		var y := lerpf(a.y, b.y, s)
		cima.append(Vector2(lerpf(a.x, b.x, t), y))
		baixo.append(Vector2(lerpf(a.x, b.x, t), y + maxf(lerpf(grossura_a, grossura_b, s), 1.0)))
	# Um trecho por vez: polígono inteiro falha ao triangular quando a faixa é fina.
	for i in 24:
		_corpo.draw_colored_polygon([cima[i], cima[i + 1], baixo[i + 1], baixo[i]], cor)
	for borda in [cima, baixo]:
		if tracejada:
			for i in range(0, 24, 2):
				_corpo.draw_line(borda[i], borda[i + 1], UIKit.ACCENT, 1.5, true)
		else:
			_corpo.draw_polyline(borda, cor, 1.0, true)


# --- Peças --------------------------------------------------------------------------

## Um destino do compute. Os rótulos nascem uma vez e só trocam de texto.
class Destino:
	extends PanelContainer

	const LINHAS := 4

	var _nome := UIKit.heading("", 14)
	var _pflops := UIKit.nome("", 16)
	var _barra := BarraMetas.new(0.0, 1.0)
	var _estado := UIKit.wrap("", 14, UIKit.TEXT)
	var _linhas := []
	var _botao: Button
	var _acao: Callable

	func _init() -> void:
		add_theme_stylebox_override("panel", caixa())
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		var v := UIKit.vbox(5)
		add_child(v)
		var topo := UIKit.hbox(8)
		_nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		topo.add_child(_nome)
		topo.add_child(_pflops)
		v.add_child(topo)
		_barra.custom_minimum_size.y = 12
		_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(_barra)
		v.add_child(_estado)
		for i in LINHAS:
			var linha := ListaEscolha.par("", "")
			_linhas.append(linha)
			v.add_child(linha)
		_botao = UIKit.button("", func(): _acao.call())
		_botao.focus_mode = Control.FOCUS_NONE
		_botao.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(_botao)

	static func caixa() -> StyleBoxFlat:
		var s := UIKit.card_box()
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		return s

	## `estado` = [texto, cor]; `linhas` = [[rótulo, valor, cor], ...].
	func mostrar(nome: String, pflops: float, feito: float, estado: Array, linhas: Array, botao: String = "", acao: Callable = Callable(), metas: Array = [], cheia: bool = false) -> void:
		_nome.text = nome
		_nome.tooltip_text = nome
		_pflops.text = "%s PFLOPS" % FluxoCompute.pf(pflops)
		_barra.value = feito
		_barra.metas = metas
		if cheia:
			_barra.add_theme_stylebox_override("fill", UIKit.control_box(UIKit.BAD, UIKit.BAD, 0))
		else:
			_barra.remove_theme_stylebox_override("fill")
		_barra.queue_redraw()
		_estado.text = estado[0]
		_estado.add_theme_color_override("font_color", estado[1])
		for i in LINHAS:
			_linhas[i].visible = i < linhas.size()
			if i < linhas.size():
				_linhas[i].get_child(0).text = linhas[i][0]
				_linhas[i].get_child(2).text = linhas[i][1]
				_linhas[i].get_child(2).add_theme_color_override("font_color", linhas[i][2])
		_botao.visible = botao != ""
		_botao.text = botao
		_acao = acao


## A coluna do meio: treino em cima, API embaixo e o modelo da casa no pé. Clicar
## ou arrastar muda a divisão.
class Coluna:
	extends Control

	signal mudou(fatia: float)
	signal soltou

	## O puxador passa dos dois lados da coluna.
	const SOBRA := 20.0
	const PUXADOR := 28.0

	var _fatia := 0.0
	var _interno := 0.0
	var _total := 0.0
	var _puxando := false

	func _init() -> void:
		custom_minimum_size = Vector2(120.0 + SOBRA * 2.0, 300)
		mouse_default_cursor_shape = Control.CURSOR_VSIZE
		tooltip_text = "Arraste para dividir o compute entre treino e API"

	func mostrar(fatia: float, interno: float, total: float) -> void:
		_fatia = fatia
		_interno = interno
		_total = total
		queue_redraw()

	## Parte da altura de cada destino: treino, API e modelo da casa.
	func cortes() -> Array:
		return [(1.0 - _interno) * _fatia, (1.0 - _interno) * (1.0 - _fatia), _interno]

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_puxando = event.pressed
			if event.pressed:
				_levar(event.position.y)
			else:
				soltou.emit()
			accept_event()
		elif event is InputEventMouseMotion and _puxando:
			_levar(event.position.y)

	func _levar(y: float) -> void:
		var livre := size.y * (1.0 - _interno)
		var nova := clampf(snappedf(y / maxf(livre, 1.0), PASSO), 0.0, 1.0)
		if not is_equal_approx(nova, _fatia):
			mudou.emit(nova)

	func _draw() -> void:
		var x := SOBRA
		var largura := size.x - SOBRA * 2.0
		var cores := [UIKit.PRESSED, UIKit.API, UIKit.BORDER]
		var nomes := ["treino", "API", "da casa"]
		var partes := cortes()
		var y := 0.0
		for i in 3:
			var alto: float = partes[i] * size.y
			draw_rect(Rect2(x, y, largura, alto), cores[i] if _total > 0.0 else cores[i].lerp(UIKit.CARD, 0.6))
			if alto > 56.0:
				var centro := y + alto / 2.0
				_escrever(FluxoCompute.pf(_total * partes[i]), centro + 2.0, 22, UIKit.number_font)
				_escrever(nomes[i], centro + 20.0, 14, get_theme_default_font())
			y += alto
		draw_rect(Rect2(x, 0, largura, size.y), UIKit.ACCENT, false, 1.0)
		var corte := clampf(size.y * partes[0], PUXADOR / 2.0, size.y - PUXADOR / 2.0)
		var puxador := StyleBoxFlat.new()
		puxador.bg_color = UIKit.TEXT
		puxador.set_corner_radius_all(int(PUXADOR / 2.0))
		draw_style_box(puxador, Rect2(0, corte - PUXADOR / 2.0, size.x, PUXADOR))
		_escrever("▲ %s · %s ▼" % [UIKit.pct(_fatia, 0), UIKit.pct(1.0 - _fatia, 0)], corte + 5.0, 14, UIKit.number_font, UIKit.CARD)

	func _escrever(texto: String, base: float, tamanho: int, fonte: Font, cor: Color = UIKit.TEXT) -> void:
		draw_string(fonte, Vector2(0, base), texto, HORIZONTAL_ALIGNMENT_CENTER, size.x, UIKit.font_size(tamanho), cor)
