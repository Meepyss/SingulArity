class_name Construir
extends VBoxContainer
## Card do modo construção: catálogo de móveis, mudança de prédio, marca do lab
## e o móvel escolhido no campus. Quem desenha a prévia e sabe onde o cursor
## está é o Campus; quem compra é a Simulation.

const ABAS := [["mesa", "Mesas"], ["convivio", "Convívio"], ["trabalho", "Trabalho"], ["conquista", "Conquistas"], ["datacenter", "Datacenter"], ["predio", "Prédio"], ["marca", "Marca"]]
const ALTURA_LISTA := 338.0

var _campus: Campus
var _aba := "mesa"
var _movel := ""          # id do móvel escolhido no campus
var _rolagem: ScrollContainer


## Escolha explícita do jogador: solta o campo de nome, que senão seguraria a
## tela na aba antiga (os botões das abas não tomam o foco).
func _soltar_campo() -> void:
	var foco := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foco is LineEdit and is_ancestor_of(foco):
		foco.release_focus()


func _init(campus: Campus) -> void:
	_campus = campus
	add_theme_constant_override("separation", 8)


func refazer() -> void:
	# Fechar o mês não pode apagar o nome que está sendo digitado.
	var foco := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foco is LineEdit and is_ancestor_of(foco):
		return
	var altura := _rolagem.scroll_vertical if is_instance_valid(_rolagem) and _rolagem.get_meta("aba") == _aba else 0
	UIKit.clear(self)
	var sim := GameState.sim
	_campus.mostrar_calor(_aba == "datacenter")
	if not CampusSystem.find_item(sim, _movel).is_empty():
		_ficha(sim)
		return
	if not RackSystem.find_item(sim, _movel).is_empty():
		_campus.mostrar_calor(true)
		_ficha_datacenter(sim)
		return
	_movel = ""
	var abas := GridContainer.new()
	abas.columns = 3
	for a in ABAS:
		var b := UIKit.button(a[1], _trocar_aba.bind(a[0]))
		b.toggle_mode = true
		b.set_pressed_no_signal(a[0] == _aba)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", UIKit.font_size(12))
		abas.add_child(b)
	add_child(abas)
	_rolagem = ScrollContainer.new()
	_rolagem.custom_minimum_size.y = ALTURA_LISTA
	_rolagem.set_meta("aba", _aba)
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lista := UIKit.vbox(6)
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rolagem.add_child(lista)
	add_child(_rolagem)
	# Depois de comprar, a lista continua onde estava.
	_rolagem.set_deferred.call_deferred("scroll_vertical", altura)
	match _aba:
		"predio":
			_predio(sim, lista)
		"datacenter":
			_datacenter(sim, lista)
		"marca":
			_marca(sim, lista)
			_itens(sim, lista)
		_:
			if _aba == "mesa":
				_mobiliar(sim, lista)
			elif _aba == "convivio":
				_conforto(sim, lista)
			_itens(sim, lista)
	add_child(UIKit.wrap("Clique no chão para colocar · R gira · Esc solta · Ctrl+Z desfaz a última compra do dia", 12))


func _trocar_aba(id: String) -> void:
	_soltar_campo()
	_aba = id
	_campus.soltar()
	refazer()


## Fechou o card: larga o que estava na mão.
func encerrar() -> void:
	_movel = ""
	_campus.soltar()
	_campus.mostrar_calor(false)


# --- Catálogo ---------------------------------------------------------------------

## O que o item faz, em uma linha.
static func efeito(def: Dictionary) -> String:
	if def.get("rack", false):
		return "%s PF · %s kW" % [UIKit.num(def.pflops), UIKit.num(def.power_kw, 0)]
	if def.has("cooling_kw"):
		return "esfria %s kW ao redor · gasta %s kW" % [UIKit.num(def.cooling_kw, 0), UIKit.num(def.power_kw, 0)]
	if def.has("ports"):
		return "liga %d racks · gasta %s kW" % [int(def.ports), UIKit.num(def.power_kw, 0)]
	if def.has("power_share"):
		return "+%s de energia no prédio" % UIKit.pct(def.power_share, 0)
	var partes := []
	if def.has("comfort"):
		partes.append("conforto +%s" % UIKit.num(float(def.comfort)))
	if float(def.get("productivity", 0.0)) > 0.0:
		partes.append("produção +%s" % UIKit.pct(float(def.productivity), 0))
	if def.has("review"):
		partes.append("revisão da Segurança +%s" % UIKit.pct(float(def.review), 0))
	if def.has("agents"):
		partes.append("%d postos de agentes" % int(def.agents))
	if def.has("serves"):
		partes.append("atende %d" % int(def.serves))
	if partes.is_empty():
		return "decoração" if def.category == CampusSystem.AWARD else "o básico para trabalhar"
	return " · ".join(partes)


func _itens(sim: Simulation, lista: VBoxContainer) -> void:
	var itens := sim.data.get_all("campus_item").filter(func(d): return d.category == _aba)
	itens.sort_custom(func(a, b): return a.price < b.price or (a.price == b.price and a.name < b.name))
	for def in itens:
		lista.add_child(_linha(sim, def))


func _linha(sim: Simulation, def: Dictionary) -> Control:
	var no_datacenter := RackSystem.is_dc_item(sim, def.id)
	var motivo := RackSystem.block_reason(sim, def.id) if no_datacenter else CampusSystem.block_reason(sim, def.id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.disabled = motivo != ""
	b.set_pressed_no_signal(_campus.item_na_mao() == def.id)
	b.tooltip_text = Glossary.wrap_text(def.description)
	b.custom_minimum_size.y = Miniatura.LADO + 10
	b.pressed.connect(func(): pegar(def.id))
	var caixa := UIKit.hbox(8)
	caixa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var foto := Miniatura.new(sim, def)
	foto.modulate.a = 0.45 if motivo != "" else 1.0
	caixa.add_child(foto)
	var textos := UIKit.vbox(0)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	textos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tem := _todos(sim).filter(func(i): return i.item_id == def.id).size()
	textos.add_child(UIKit.wrap(def.name, 13, UIKit.TEXT))
	textos.add_child(UIKit.wrap(motivo if motivo != "" else efeito(def), 12, UIKit.ON_PRESSED if b.button_pressed else UIKit.MUTED))
	var preco := "grátis" if int(def.price) == 0 else UIKit.money(def.price)
	textos.add_child(UIKit.label(preco + ("  ·  tem %d" % tem if tem > 0 else ""), 13, UIKit.MUTED if motivo != "" else (UIKit.ON_PRESSED if b.button_pressed else UIKit.ACCENT)))
	for t in textos.get_children():
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa.add_child(textos)
	b.add_child(caixa)
	return b


## Clicar de novo no item que já está na mão solta.
func pegar(item_id: String) -> void:
	if _campus.item_na_mao() == item_id:
		_campus.soltar()
	else:
		_campus.segurar(item_id)
	refazer()


## Compra ou muda de lugar onde a prévia está. Devolve {erro, preco}.
func colocar() -> Dictionary:
	var sim := GameState.sim
	var p := _campus.previa()
	if p.erro != "":
		return {"erro": p.erro, "preco": 0}
	if p.movendo != "":
		var erro := sim.move_item(p.movendo, p.x, p.z, p.rot) if p.dc == "" else sim.move_rack_item(p.movendo, p.dc, p.x, p.z, p.rot)
		_campus.soltar()
		return {"erro": erro, "preco": 0}
	if p.dc != "":
		return {"preco": int(RackSystem.def_of(sim, p.item_id).price), "erro": sim.place_rack_item(p.dc, p.item_id, p.x, p.z, p.rot)}
	var def := sim.data.get_item("campus_item", p.item_id)
	var err := sim.buy_item(p.item_id, p.x, p.z, p.rot)
	# Continua na mão para pôr outro igual, menos o que só existe uma vez.
	if def.category == CampusSystem.AWARD:
		_campus.soltar()
	return {"erro": err, "preco": int(def.price)}


## Tudo o que foi posto no escritório e nos datacenters.
static func _todos(sim: Simulation) -> Array:
	var r: Array = sim.state.campus.items.duplicate()
	for dc in sim.state.datacenters:
		r.append_array(dc.items)
	return r


## Devolve a última compra, se foi hoje: o dinheiro volta inteiro.
func desfazer() -> void:
	var sim := GameState.sim
	var ultimo := {}
	for it in _todos(sim):
		# O número do id cresce a cada compra, no escritório ou no datacenter.
		if str(it.bought) == sim.clock.date.to_iso() and int(it.paid) > 0 and (ultimo.is_empty() or int(it.id) > int(ultimo.id)):
			ultimo = it
	if ultimo.is_empty():
		EventBus.notify.emit("Nada para desfazer hoje. Clique num móvel para vender.", "info")
		return
	var no_datacenter := RackSystem.is_dc_item(sim, ultimo.item_id)
	var nome: String = (RackSystem.def_of(sim, ultimo.item_id) if no_datacenter else CampusSystem.def_of(sim, ultimo)).name
	if UIKit.act(sim.sell_rack_item(ultimo.id) if no_datacenter else sim.sell_item(ultimo.id)):
		EventBus.notify.emit("Compra desfeita: %s. O dinheiro voltou inteiro." % nome.to_lower(), "info")


func _mobiliar(sim: Simulation, lista: VBoxContainer) -> void:
	var sem := CampusSystem.without_desk(sim).size()
	if sem == 0:
		return
	var preco := int(sim.data.get_item("campus_item", "mesa_simples").price) * sem
	lista.add_child(UIKit.wrap("● Sem mesa: %d" % sem, 13, UIKit.WARN))
	lista.add_child(UIKit.button("Mobiliar por mim (%s)" % UIKit.money(preco), func(): UIKit.act(GameState.sim.furnish()),
		"Compra uma mesa simples para cada pessoa sem mesa e escolhe o lugar"))


func _conforto(sim: Simulation, lista: VBoxContainer) -> void:
	var tem := CampusSystem.comfort(sim)
	var esperado := CampusSystem.comfort_expected(sim)
	lista.add_child(Glossary.label("Conforto %s · a equipe espera %s" % [UIKit.num(tem), UIKit.num(esperado)], "conforto", 13,
		UIKit.GOOD if tem >= esperado else UIKit.WARN))


# --- Datacenter -------------------------------------------------------------------

func _datacenter(sim: Simulation, lista: VBoxContainer) -> void:
	var prontos := RackSystem.ready_dcs(sim)
	if prontos.is_empty():
		var obras: Array = sim.state.datacenters
		lista.add_child(UIKit.wrap("Nenhum datacenter ainda. A obra começa na aba Compute." if obras.is_empty()
			else "Em obra até %s. Depois é só montar aqui." % UIKit.date_br(obras[0].ready), 13, UIKit.TEXT))
	for dc in prontos:
		lista.add_child(_resumo_datacenter(sim, dc))
	var pecas := ComputeSystem.available_offers(sim).slice(-3)
	pecas.reverse()
	for g in pecas:
		lista.add_child(_linha(sim, RackSystem.def_of(sim, g.id)))
	for def in sim.data.get_all("dc_item"):
		lista.add_child(_linha(sim, def))


func _resumo_datacenter(sim: Simulation, dc: Dictionary) -> Control:
	var c := UIKit.card(dc.name)
	var usa := RackSystem.used_kw(sim, dc)
	var cabe := RackSystem.capacity_kw(sim, dc)
	c.add_child(Glossary.label("%s de %s kW · %s PF" % [UIKit.num(usa, 0), UIKit.num(cabe, 0), UIKit.num(dc.out.pflops)], "energia_datacenter", 12))
	c.add_child(UIKit.progress(usa, cabe))
	var racks := RackSystem.racks(sim, dc)
	if racks.is_empty():
		return c.get_parent()
	var quentes := racks.filter(func(it): return float(it.cool) < 0.995).size()
	var ligados := racks.filter(func(it): return it.net).size()
	c.add_child(Glossary.label("✓ Todos os racks frios" if quentes == 0 else "▲ %d de %d racks quentes" % [quentes, racks.size()], "calor_racks", 12,
		UIKit.GOOD if quentes == 0 else UIKit.WARN))
	c.add_child(Glossary.label("%d de %d racks em rede" % [ligados, racks.size()], "rede_treino", 12))
	c.add_child(UIKit.button("Montar por mim", _confirmar_montagem.bind(dc), "Arruma os racks em fileiras e compra a refrigeração que falta"))
	return c.get_parent()


func _confirmar_montagem(dc: Dictionary) -> void:
	var sim := GameState.sim
	var conta := RackSystem.tidy_quote(sim, dc.id)
	if conta.erro != "":
		UIKit.act(conta.erro)
		return
	UIKit.confirm("Montar %s?" % str(dc.name).to_lower(), "Os racks mudam de lugar, em fileiras com corredor. %s A rede continua por sua conta." % [
		"Nada a comprar." if conta.custo == 0 else "A refrigeração que falta custa %s." % UIKit.money(conta.custo)], "Montar",
		func(): UIKit.act(GameState.sim.tidy_datacenter(dc.id)))


func _ficha_datacenter(sim: Simulation) -> void:
	var it := RackSystem.find_item(sim, _movel)
	var def := RackSystem.def_of(sim, it.item_id)
	_topo(sim, def)
	add_child(UIKit.wrap(def.description, 13))
	if it.lot != "":
		if it.on:
			var rende := RackSystem.performance(sim, it)
			add_child(Glossary.label("✓ Frio, rende tudo" if it.cool >= 0.995 else "▲ Quente: rende %s" % UIKit.pct(rende, 0), "calor_racks", 13,
				UIKit.GOOD if it.cool >= 0.995 else UIKit.WARN))
			add_child(Glossary.label("✓ Em rede para treinar" if it.net else "Fora da rede: treina pior", "rede_treino", 13, UIKit.GOOD if it.net else UIKit.MUTED))
		else:
			add_child(Glossary.label("Chega em %s" % UIKit.date_br(RackSystem.lot_of(sim, it).arrives), "fila_entrega", 13, UIKit.TEXT))
	var valor := RackSystem.sale_value(sim, it)
	var uid: String = it.id
	_acoes(it, "Vender por %s" % UIKit.money(valor) if valor > 0 else "Remover", func(): UIKit.act(GameState.sim.sell_rack_item(uid)))


# --- Prédio -----------------------------------------------------------------------

func _predio(sim: Simulation, lista: VBoxContainer) -> void:
	var atual := CampusSystem.office(sim)
	lista.add_child(UIKit.muted("Não dá para voltar a um lugar menor.", 13))
	for o in CampusSystem.offices(sim).filter(func(x): return int(x.order) >= int(atual.order)):
		var c := UIKit.card(o.name)
		c.add_child(UIKit.wrap(o.description, 12))
		c.add_child(UIKit.wrap("%d x %d m · aluguel %s/mês" % [int(o.width), int(o.depth), UIKit.money(o.monthly_cost)], 12, UIKit.TEXT))
		if o.id == atual.id:
			c.add_child(UIKit.label("✓ Vocês estão aqui", 13, UIKit.GOOD))
		else:
			var b := UIKit.button("Mudar por %s" % UIKit.money_short(o.move_cost), _confirmar_mudanca.bind(o, atual))
			b.disabled = int(o.move_cost) > sim.state.cash - InfraSystem.committed(sim)
			b.tooltip_text = "Caixa insuficiente" if b.disabled else ""
			c.add_child(b)
		lista.add_child(c.get_parent())


func _confirmar_mudanca(o: Dictionary, atual: Dictionary) -> void:
	UIKit.confirm("Mudar para %s?" % str(o.name).to_lower(), "Custa %s agora, e o aluguel passa de %s para %s por mês. Não dá para voltar." % [
		UIKit.money(o.move_cost), UIKit.money(atual.monthly_cost), UIKit.money(o.monthly_cost)], "Mudar", func(): UIKit.act(GameState.sim.move_office(o.id)))


# --- Marca ------------------------------------------------------------------------

func _marca(sim: Simulation, lista: VBoxContainer) -> void:
	var linha := UIKit.hbox(6)
	var nome := LineEdit.new()
	nome.text = sim.state.company_name
	nome.max_length = int(CampusSystem.cfg(sim).name_max_length)
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nome.text_submitted.connect(func(t): UIKit.act(GameState.sim.rename_lab(t)))
	linha.add_child(nome)
	linha.add_child(UIKit.button("Mudar", func(): UIKit.act(GameState.sim.rename_lab(nome.text)), "Nome do lab: letreiro, placar e manchetes"))
	lista.add_child(linha)
	var logo := UIKit.hbox(10)
	logo.add_child(LogoLab.do_lab("player", 56))
	var editar := UIKit.button("Editar logo", func(): EditorLogo.abridor.call(), "Forma, símbolo, padrão e cores")
	editar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.add_child(editar)
	lista.add_child(logo)
	for grupo in [["color", "Cor"], ["emblem", "Emblema"], ["floor", "Piso"], ["wall", "Parede"]]:
		lista.add_child(UIKit.muted("%s: %s" % [grupo[1], CampusSystem.style_of(sim, grupo[0]).name], 12))
		var opcoes := HFlowContainer.new()
		for o in CampusSystem.style_options(sim, grupo[0]):
			opcoes.add_child(_opcao(sim, grupo[0], o))
		lista.add_child(opcoes)


func _opcao(sim: Simulation, chave: String, o: Dictionary) -> Control:
	var b := UIKit.button("", func(): UIKit.act(GameState.sim.set_campus_style(chave, o.id)), o.name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(30, 30)
	var atual: bool = CampusSystem.style_of(sim, chave).id == o.id
	if o.has("hex"):
		for estado in ["normal", "hover", "pressed"]:
			var s := UIKit.control_box(Color(str(o.hex)), UIKit.TEXT if atual else UIKit.BORDER, 5)
			s.set_border_width_all(3 if atual else 1)
			b.add_theme_stylebox_override(estado, s)
	elif chave == "emblem":
		var foto := Miniatura.new(sim, {"width": 1, "depth": 1, "piece": o.piece})
		foto.custom_minimum_size = Vector2(38, 38)
		foto.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.custom_minimum_size = Vector2(42, 42)
		b.add_child(foto)
	else:
		b.text = o.name
		b.add_theme_font_size_override("font_size", UIKit.font_size(12))
	if atual and not o.has("hex"):
		b.toggle_mode = true
		b.set_pressed_no_signal(true)
	return b


# --- Móvel escolhido --------------------------------------------------------------

func escolher_movel(id: String) -> void:
	_soltar_campo()
	_movel = id
	if not RackSystem.find_item(GameState.sim, id).is_empty():
		_aba = "datacenter"


func _ficha(sim: Simulation) -> void:
	var it := CampusSystem.find_item(sim, _movel)
	var def := CampusSystem.def_of(sim, it)
	_topo(sim, def)
	add_child(UIKit.wrap(def.description, 13))
	if def.category == CampusSystem.AWARD:
		add_child(UIKit.wrap("Conquistado em %s." % UIKit.date_br(sim.state.achievements[AchievementSystem.of_item(sim, def.id).id]), 13, UIKit.TEXT))
	elif int(it.paid) > 0:
		add_child(UIKit.wrap("Comprado em %s por %s." % [UIKit.date_br(it.bought), UIKit.money(it.paid)], 13, UIKit.TEXT))
	if bool(def.get("seat", false)):
		_quem_senta(sim, it)
	elif def.has("agents"):
		_equipe_da_estacao(sim, it)
	var uid: String = it.id
	var valor := CampusSystem.sale_value(sim, it)
	_acoes(it, "Guardar" if def.category == CampusSystem.AWARD else ("Vender por %s" % UIKit.money(valor) if valor > 0 else "Remover"),
		func(): UIKit.act(GameState.sim.sell_item(uid)))


func _topo(sim: Simulation, def: Dictionary) -> void:
	var topo := UIKit.hbox(8)
	topo.add_child(Miniatura.new(sim, def))
	var textos := UIKit.vbox(0)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.add_child(UIKit.wrap(def.name, 16, UIKit.TEXT))
	textos.add_child(UIKit.wrap(efeito(def), 12))
	topo.add_child(textos)
	add_child(topo)


## Mover, vender e voltar ao catálogo.
func _acoes(it: Dictionary, texto_venda: String, ao_vender: Callable) -> void:
	var acoes := UIKit.hbox(6)
	var mover := UIKit.button("Mover", func(): _campus.segurar(it.item_id, int(it.rot), it.id), "Depois clique no lugar novo; R gira")
	mover.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acoes.add_child(mover)
	var vender := UIKit.button(texto_venda, ao_vender)
	vender.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acoes.add_child(vender)
	add_child(acoes)
	add_child(UIKit.button("Ver o catálogo", func():
		_movel = ""
		_campus.soltar()
		refazer()))


func _equipe_da_estacao(sim: Simulation, it: Dictionary) -> void:
	add_child(Glossary.label("Trabalha com a equipe de", "estacao_agentes", 12))
	var opcoes := AutomationSystem.TEAMS.map(func(t): return [PeopleSystem.TEAM_NAMES[t], t])
	var atual := AutomationSystem.TEAMS.find(it.team)
	if atual < 0:
		atual = 0
		opcoes.push_front(["Nenhuma", ""])
	var uid: String = it.id
	var troca := UIKit.option(opcoes, atual, func(t):
		if t != "":
			UIKit.act(GameState.sim.assign_station(uid, t)))
	troca.fit_to_longest_item = false
	troca.clip_text = true
	add_child(troca)
	if it.team != "" and not AutomationSystem.uses_stations(sim, AutomationSystem.level_of(sim, it.team)):
		add_child(UIKit.wrap("Desligada: só a equipe autônoma usa estações. Suba a autonomia na aba Pessoas.", 12, UIKit.WARN))


func _quem_senta(sim: Simulation, it: Dictionary) -> void:
	var opcoes := []
	var atual := -1
	for e in sim.state.employees:
		if e.team == "":
			continue
		if e.id == it.person:
			atual = opcoes.size()
		opcoes.append(["%s (%s)" % [e.name, PeopleSystem.TEAM_NAMES[e.team]], e.id])
	if opcoes.is_empty():
		add_child(UIKit.wrap("Ninguém para sentar aqui ainda.", 13))
		return
	if atual < 0:
		atual = 0
		opcoes.push_front(["Mesa vaga", ""])
	add_child(UIKit.muted("Quem usa esta mesa", 12))
	var uid: String = it.id
	var troca := UIKit.option(opcoes, atual, func(id):
		if id != "":
			UIKit.act(GameState.sim.seat_person(uid, id)))
	troca.fit_to_longest_item = false
	troca.clip_text = true
	add_child(troca)
