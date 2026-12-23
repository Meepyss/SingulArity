class_name Construir
extends HBoxContainer
## Barra de baixo do modo construção, no lugar do dock: categorias por ícone no
## título e, embaixo, só fotos e preços. O que cada item faz aparece num balão ao
## passar o mouse. Com um móvel ou sala do campus escolhido, a barra mostra a ficha
## dele. Quem desenha a prévia e sabe onde o cursor está é o Campus; quem compra é a
## Simulation.
##
## Regra da casa: a barra mostra o que dá para fazer agora. O que ainda não existe,
## não foi ganho ou não tem lugar some, e aviso só aparece quando há o que resolver.

signal trocou_aba

const SALAS := "salas"
const DECORACAO := "decoracao"
const MARCA := "marca"              # dentro de Decoração, sem botão próprio
const DATACENTER := "datacenter"
const INVENTARIO := "inventario"
## [categoria, nome, ícone]
const ABAS := [["mesa", "Mesas", "mesa"], ["convivio", "Convívio", "sofa"], ["trabalho", "Trabalho", "quadro"], [DECORACAO, "Decoração", "marca"],
	[SALAS, "Salas", "salas"], [DATACENTER, "Datacenter", "datacenter"], ["predio", "Prédio", "predio"], [INVENTARIO, "Inventário", "produtos"]]
const ALTURA := 118.0              # do conteúdo: fixa, para a barra não pular entre as abas
const QUADRO := Vector2(104, 114)  # um item do catálogo
const FOTO := 80
const LARGURA_BALAO := 230.0
## [parte da marca, nome]
const PARTES_DA_MARCA := [["nome", "Nome e logo"], ["color", "Cor"], ["emblem", "Emblema"], ["floor", "Piso"], ["wall", "Parede"]]

var barra: HBoxContainer           # categorias e ferramentas, na barra de título
var sair: Button

var _campus: Campus
var _aba := "mesa"
var _parte := "nome"               # da marca
var _movel := ""                   # id do móvel escolhido no campus
var _sala := ""                    # id da sala escolhida, no campus ou na lista
var _rolagem: ScrollContainer
var _balao: PanelContainer
var _abas := {}                    # categoria -> botão
var _fotos := {}                   # chave -> Miniatura já desenhada, para não piscar ao refazer


func _init(campus: Campus) -> void:
	_campus = campus
	custom_minimum_size.y = ALTURA
	add_theme_constant_override("separation", 12)
	barra = UIKit.hbox(4)
	barra.size_flags_horizontal = SIZE_EXPAND_FILL
	for a in ABAS:
		var b := UIKit.button("", _trocar_aba.bind(a[0]), a[1])
		b.toggle_mode = true
		_com_icone(b, a[2])
		b.custom_minimum_size.x = 44
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", UIKit.font_size(13))
		barra.add_child(b)
		_abas[a[0]] = b
	barra.add_child(UIKit.spacer())
	barra.add_child(_com_icone(UIKit.button("", desfazer, "Desfazer a última compra do dia (Ctrl+Z)"), "desfazer"))
	sair = _com_icone(UIKit.button("Sair", _soltar_campo, "Voltar ao jogo (B ou Esc)"), "voltar")


## Só o ícone; a categoria aberta mostra também o nome.
func _marcar_abas(sim: Simulation) -> void:
	for a in ABAS:
		var b: Button = _abas[a[0]]
		var aberta: bool = (a[0] == _aba or (a[0] == DECORACAO and _aba == MARCA)) and not tem_escolha()
		b.set_pressed_no_signal(aberta)
		b.text = a[1] if aberta else ""
		# Centrado, o ícone ficaria por cima do nome.
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if aberta else HORIZONTAL_ALIGNMENT_CENTER
		b.visible = (a[0] != DATACENTER or not sim.state.datacenters.is_empty()) and (a[0] != INVENTARIO or not CampusSystem.stored(sim).is_empty())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for f in _fotos.values():
			if is_instance_valid(f) and f.get_parent() == null:
				f.free()


## Escolha explícita do jogador: solta o campo de nome, que senão seguraria a
## tela na aba antiga (os botões das abas não tomam o foco).
func _soltar_campo() -> void:
	var foco := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foco is LineEdit and is_ancestor_of(foco):
		foco.release_focus()


func refazer() -> void:
	# Fechar o mês não pode apagar o nome que está sendo digitado.
	var foco := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foco is LineEdit and is_ancestor_of(foco):
		return
	var rolou := _rolagem.scroll_horizontal if is_instance_valid(_rolagem) and _rolagem.get_meta("aba") == _aba else 0
	for f in _fotos.values():
		if f.get_parent() != null:
			f.get_parent().remove_child(f)
	UIKit.clear(self)
	var sim := GameState.sim
	var no_datacenter := not RackSystem.find_item(sim, _movel).is_empty()
	if CampusSystem.find_item(sim, _movel).is_empty() and not no_datacenter:
		_movel = ""
	if _movel != "" or RoomSystem.find(sim, _sala).is_empty():
		_sala = ""
	_campus.movel_escolhido = _movel
	_campus.marcar_sala(_sala)
	if _aba == INVENTARIO and CampusSystem.stored(sim).is_empty():
		_aba = "mesa"
	_campus.mostrar_calor(_aba == DATACENTER or no_datacenter)
	_campus.mostrar_ruido(_aba == SALAS or _sala != "")
	_marcar_abas(sim)
	if no_datacenter:
		_ficha_datacenter(sim)
	elif _movel != "":
		_ficha(sim)
	elif _sala != "":
		_ficha_sala(sim)
	else:
		_catalogo(sim, rolou)


func _catalogo(sim: Simulation, rolou: int) -> void:
	var atalho := _atalho(sim)
	if atalho != null:
		atalho.size_flags_vertical = SIZE_SHRINK_CENTER
		add_child(atalho)
		add_child(VSeparator.new())
	_rolagem = ScrollContainer.new()
	_rolagem.size_flags_horizontal = SIZE_EXPAND_FILL
	_rolagem.set_meta("aba", _aba)
	_rolagem.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lista := UIKit.hbox(8)
	_rolagem.add_child(lista)
	add_child(_rolagem)
	match _aba:
		"predio":
			lista.add_theme_constant_override("separation", 16)
			Obras.enderecos(sim, lista)
		DATACENTER:
			_datacenter(sim, lista)
		SALAS:
			_salas(sim, lista)
		MARCA:
			_marca(sim, lista)
		INVENTARIO:
			_inventario(sim, lista)
		_:
			if _aba == DECORACAO:
				lista.add_child(_quadro_da_marca(sim))
			for def in _a_venda(sim):
				lista.add_child(_quadro(sim, def))
	# Depois de comprar, a lista continua onde estava.
	_rolagem.set_deferred.call_deferred("scroll_horizontal", rolou)


## O que a categoria pede agora, num botão que resolve. Nada a resolver: null.
func _atalho(sim: Simulation) -> Control:
	match _aba:
		"mesa":
			var sem := CampusSystem.without_desk(sim).size()
			if sem > 0:
				var preco := int(sim.data.get_item("campus_item", "mesa_simples").price) * CampusSystem.desks_to_buy(sim)
				return _alerta("● Sem mesa: %d" % sem, "", UIKit.button("Mobiliar por mim" + (" · %s" % UIKit.money_short(preco) if preco > 0 else ""),
					func(): UIKit.act(GameState.sim.furnish()), "Uma mesa para cada pessoa, em lugar livre. As do inventário entram primeiro."))
		"convivio":
			var tem := CampusSystem.comfort(sim)
			var esperado := CampusSystem.comfort_expected(sim)
			if tem < esperado:
				return _alerta("● Conforto %s de %s" % [UIKit.num(tem), UIKit.num(esperado)], "conforto")
		SALAS:
			var perda := RoomSystem.noise_loss(sim)
			if perda >= 0.01:
				return _alerta("● Ruído tira %s" % UIKit.pct(perda, 1), "ruido", UIKit.button("Sentar por equipe", func(): UIKit.act(GameState.sim.seat_by_team()),
					"Junta cada equipe em mesas vizinhas, nas salas dela quando existem. É grátis."))
		INVENTARIO:
			var c := UIKit.vbox(6)
			c.add_child(UIKit.button("Arrumar por mim", _arrumar, "Põe no chão tudo o que couber, mesas primeiro"))
			var na_mao := _guardado_na_mao(sim)
			if not na_mao.is_empty():
				c.add_child(UIKit.button(_texto_venda(CampusSystem.sale_value(sim, na_mao)), vender_escolhido, "Vende o que está na mão (Del)"))
			return c
	return null


func _alerta(texto: String, termo: String, acao: Button = null) -> Control:
	var c := UIKit.vbox(6)
	c.add_child(Glossary.label(texto, termo, 14, UIKit.WARN) if termo != "" else UIKit.label(texto, 14, UIKit.WARN))
	if acao != null:
		c.add_child(acao)
	return c


func _trocar_aba(id: String) -> void:
	_soltar_campo()
	_aba = id
	if id != "datacenter":
		_campus.ir_para(SiteSystem.HOME)  # escritório só existe no campus
	_movel = ""
	_sala = ""
	_campus.soltar()
	refazer()
	trocou_aba.emit()


## Saiu da obra: larga o que estava na mão.
func encerrar() -> void:
	_movel = ""
	_sala = ""
	_campus.soltar()
	_campus.mostrar_calor(false)
	_campus.mostrar_ruido(false)


func tem_escolha() -> bool:
	return _movel != "" or _sala != ""


## Volta ao catálogo, na categoria em que estava.
func limpar_escolha() -> void:
	if tem_escolha():
		_movel = ""
		_sala = ""
		_campus.soltar()
		refazer()


static func _com_icone(b: Button, icone: String) -> Button:
	b.focus_mode = FOCUS_NONE
	b.icon = Icones.textura(icone, 18)
	b.add_theme_constant_override("icon_max_width", 18)
	b.add_theme_constant_override("h_separation", 6)
	b.add_theme_color_override("icon_normal_color", UIKit.MUTED)
	b.add_theme_color_override("icon_hover_color", UIKit.ACCENT)
	b.add_theme_color_override("icon_pressed_color", UIKit.ON_PRESSED)
	b.add_theme_color_override("icon_hover_pressed_color", UIKit.ON_PRESSED)
	return b


## Foto de um item. A mesma volta à tela quando a barra se refaz; muda só quando
## a marca do lab, que pinta as peças, muda. A peça entra na chave porque a sala
## e o móvel "copa" têm o mesmo id.
func _foto(sim: Simulation, def: Dictionary, lado: int = FOTO) -> Miniatura:
	var chave := "%s %s %d %d" % [def.id, def.piece, lado, hash([sim.state.campus.get("style", {}), LogoSystem.logo_of(sim, "player"), sim.state.company_name.left(1)])]
	if not _fotos.has(chave) or _fotos[chave].get_parent() != null:
		_fotos[chave] = Miniatura.new(sim, def, lado)
	return _fotos[chave]


# --- Catálogo ---------------------------------------------------------------------

## O que o item faz, em uma linha.
static func efeito(def: Dictionary) -> String:
	if def.get("rack", false):
		return "%s PF · %s kW" % [UIKit.num(def.pflops), UIKit.num(def.power_kw, 0)]
	if def.has("cooling_kw"):
		return "esfria %s kW ao redor · gasta %s kW" % [UIKit.num(def.cooling_kw, 0), UIKit.num(def.power_kw, 0)]
	if def.has("ports"):
		return "liga %d racks · gasta %s kW" % [int(def.ports), UIKit.num(def.power_kw, 0)]
	if def.has("backup_share"):
		return "segura %s do prédio %s" % [UIKit.pct(def.backup_share, 0), "por 1 dia" if def.has("backup_days") else "até a energia voltar"]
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


## O que a categoria aberta vende hoje, do mais barato para o mais caro. O que ainda não foi
## lançado, pesquisado ou ganho fica de fora: aparece quando der para ter.
func _a_venda(sim: Simulation) -> Array:
	var itens := sim.data.get_all("campus_item").filter(func(d):
		var onde: String = DECORACAO if d.category in [MARCA, CampusSystem.AWARD] else d.category
		return onde == _aba and CampusSystem.is_available(sim, d.id))
	itens.sort_custom(func(a, b): return a.price < b.price or (a.price == b.price and a.name < b.name))
	return itens


static func _motivo(sim: Simulation, def: Dictionary) -> String:
	return RackSystem.block_reason(sim, def.id) if RackSystem.is_dc_item(sim, def.id) else CampusSystem.block_reason(sim, def.id)


static func _preco(def: Dictionary) -> String:
	return "grátis" if int(def.price) == 0 else UIKit.money(def.price)


## Um item à venda: foto e preço. O resto está no balão.
func _quadro(sim: Simulation, def: Dictionary) -> Control:
	var motivo := _motivo(sim, def)
	var b := _moldura_do_quadro(_foto(sim, def), _preco(def), _campus.item_na_mao() == def.id, motivo != "")
	b.pressed.connect(func(): pegar(def.id))
	_com_balao(b, def.name, [efeito(def)], motivo)
	return b


## Bloqueado continua respondendo ao cursor: é passando nele que se lê o porquê.
func _moldura_do_quadro(foto: Control, pe: String, aceso: bool, apagado: bool = false, alerta: bool = false) -> Button:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.toggle_mode = true
	b.disabled = apagado
	b.set_pressed_no_signal(aceso)
	b.custom_minimum_size = QUADRO
	var caixa := UIKit.vbox(0)
	caixa.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 5)
	caixa.mouse_filter = MOUSE_FILTER_IGNORE
	foto.size_flags_horizontal = SIZE_SHRINK_CENTER
	foto.modulate.a = 0.45 if apagado else 1.0
	caixa.add_child(foto)
	var texto := UIKit.label(pe, 14, UIKit.MUTED if apagado else (UIKit.ON_PRESSED if aceso else (UIKit.WARN if alerta else UIKit.TEXT)))
	texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texto.mouse_filter = MOUSE_FILTER_IGNORE
	texto.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caixa.add_child(texto)
	b.add_child(caixa)
	return b


## Balão em cima do quadro, só enquanto o cursor está nele: nome, o que faz e, se
## houver, o que impede.
func _com_balao(b: Button, nome: String, linhas: Array, motivo: String = "") -> void:
	b.mouse_entered.connect(func():
		_fechar_balao()
		_balao = PanelContainer.new()
		_balao.top_level = true
		_balao.mouse_filter = MOUSE_FILTER_IGNORE
		_balao.add_theme_stylebox_override("panel", Janela.moldura())
		var c := UIKit.vbox(2)
		c.custom_minimum_size.x = LARGURA_BALAO
		c.add_child(UIKit.nome(nome, 16))
		for l in linhas:
			c.add_child(UIKit.wrap(l, 13, UIKit.TEXT))
		if motivo != "":
			c.add_child(UIKit.wrap("▲ " + motivo, 13, UIKit.WARN))
		_balao.add_child(c)
		b.add_child(_balao)
		var onde := func():
			if is_instance_valid(_balao) and _balao.get_parent() == b:
				var x := b.global_position.x + (b.size.x - _balao.size.x) / 2.0
				_balao.global_position = Vector2(clampf(x, 8.0, get_viewport_rect().size.x - _balao.size.x - 8.0), b.global_position.y - _balao.size.y - 52.0).round()
		_balao.resized.connect(onde)
		onde.call())
	b.mouse_exited.connect(_fechar_balao)


func _fechar_balao() -> void:
	if is_instance_valid(_balao):
		_balao.queue_free()
	_balao = null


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
	if p.has("sala"):
		var preco := RoomSystem.cost(sim, p.area)
		var falha := sim.build_room(p.sala, p.area.position.x, p.area.position.y, p.area.size.x, p.area.size.y, p.rot)
		_campus.recomecar_sala()
		return {"erro": falha, "preco": preco}
	if p.movendo != "":
		var erro := sim.move_item(p.movendo, p.x, p.z, p.rot) if p.dc == "" else sim.move_rack_item(p.movendo, p.dc, p.x, p.z, p.rot)
		_campus.soltar()
		refazer()  # continua escolhido, com a ficha à vista
		return {"erro": erro, "preco": 0}
	if p.guardado != "":
		var it := sim.state.find_by_id(CampusSystem.stored(sim), p.guardado)
		var erro := sim.place_stored(p.guardado, p.x, p.z, p.rot)
		if erro == "":
			# Continua na mão enquanto houver outro igual guardado.
			var iguais := CampusSystem.stored_of(sim, p.item_id)
			if iguais.is_empty():
				_campus.soltar()
			else:
				_campus.segurar_guardado(iguais[0], int(it.rot))
			refazer()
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
	for it in _todos(sim) + RoomSystem.rooms(sim):
		# O número do id cresce a cada compra, sala, móvel ou peça de datacenter.
		if str(it.bought) == sim.clock.date.to_iso() and int(it.paid) > 0 and (ultimo.is_empty() or int(it.id) > int(ultimo.id)):
			ultimo = it
	if ultimo.is_empty():
		EventBus.notify.emit("Nada para desfazer hoje. Clique num móvel para vender.", "info")
		return
	if ultimo.has("door"):
		if UIKit.act(sim.remove_room(ultimo.id)):
			EventBus.notify.emit("Obra desfeita: %s. O dinheiro voltou inteiro." % str(RoomSystem.kind_of(sim, ultimo).name).to_lower(), "info")
		return
	var no_datacenter := RackSystem.is_dc_item(sim, ultimo.item_id)
	var nome: String = (RackSystem.def_of(sim, ultimo.item_id) if no_datacenter else CampusSystem.def_of(sim, ultimo)).name
	if UIKit.act(sim.sell_rack_item(ultimo.id) if no_datacenter else sim.sell_item(ultimo.id)):
		EventBus.notify.emit("Compra desfeita: %s. O dinheiro voltou inteiro." % nome.to_lower(), "info")


# --- Inventário -------------------------------------------------------------------

## Um quadro por tipo de móvel, com quantos há. Clicar põe na mão, sem custo.
func _inventario(sim: Simulation, lista: HBoxContainer) -> void:
	var vistos := {}
	for it in CampusSystem.stored(sim):
		vistos.get_or_add(it.item_id, []).append(it)
	for item_id in vistos:
		var iguais: Array = vistos[item_id]
		var def := sim.data.get_item("campus_item", item_id)
		var b := _moldura_do_quadro(_foto(sim, def), "× %d" % iguais.size(), _campus.item_na_mao() == item_id)
		b.pressed.connect(func():
			if _campus.item_na_mao() == item_id:
				_campus.soltar()
			else:
				_campus.segurar_guardado(iguais[0])
			refazer())
		_com_balao(b, def.name, [efeito(def)])
		lista.add_child(b)


func _arrumar() -> void:
	_campus.soltar()
	var sim := GameState.sim
	if UIKit.act(sim.arrange_stored()):
		var resto := CampusSystem.stored(sim).size()
		if resto > 0:
			EventBus.notify.emit("Não coube tudo: %d no inventário." % resto, "warning")


func _guardado_na_mao(sim: Simulation) -> Dictionary:
	return sim.state.find_by_id(CampusSystem.stored(sim), _campus.guardado_na_mao())


# --- Datacenter -------------------------------------------------------------------

func _datacenter(sim: Simulation, lista: HBoxContainer) -> void:
	var predios := SiteSystem.buildings(sim, _campus.lugar)
	if predios.is_empty():
		var aviso := UIKit.vbox(0)
		aviso.custom_minimum_size.x = 230
		lista.add_child(aviso)
		aviso.add_child(UIKit.wrap("Nenhum datacenter aqui. Construa um na aba Compute.", 13, UIKit.TEXT))
	for dc in predios:
		lista.add_child(_resumo_datacenter(sim, dc))
	var pecas := ComputeSystem.available_offers(sim).slice(-3)
	pecas.reverse()
	for g in pecas:
		lista.add_child(_quadro(sim, RackSystem.def_of(sim, g.id)))
	for def in sim.data.get_all("dc_item"):
		lista.add_child(_quadro(sim, def))


## Energia usada, o que está errado e o atalho. Rack frio e em rede não vira texto:
## as tampas coloridas no chão já mostram.
func _resumo_datacenter(sim: Simulation, dc: Dictionary) -> Control:
	var lados := UIKit.hbox(12)
	var c := UIKit.vbox(4)
	c.custom_minimum_size.x = 190
	lados.add_child(c)
	c.add_child(UIKit.nome(dc.name, 16))
	var usa := RackSystem.used_kw(sim, dc)
	var cabe := RackSystem.capacity_kw(sim, dc)
	c.add_child(Glossary.label("%s de %s kW" % [UIKit.num(usa, 0), UIKit.num(cabe, 0)], "energia_datacenter", 13, UIKit.TEXT))
	c.add_child(UIKit.progress(usa, cabe))
	var racks := RackSystem.racks(sim, dc)
	if not racks.is_empty():
		var quentes := racks.filter(func(it): return float(it.cool) < 0.995).size()
		c.add_child(UIKit.no_pe(UIKit.button("Montar por mim" if quentes == 0 else "▲ %d quentes · Montar por mim" % quentes, _confirmar_montagem.bind(dc),
			"Arruma os racks em fileiras e compra a refrigeração que falta")))
	var parado := UIKit.vbox(4)
	Obras.falhas(sim, dc, parado)
	if parado.get_child_count() > 0:
		lados.add_child(parado)
	else:
		parado.free()
	lados.add_child(VSeparator.new())
	return lados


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
	var dados := _topo(sim, def)
	if not Obras.peca_parada(sim, RackSystem.dc_of_item(sim, it.id), it, dados) and it.lot != "":
		if it.on:
			var rende := RackSystem.performance(sim, it)
			dados.add_child(Glossary.label("✓ Frio, rende tudo" if it.cool >= 0.995 else "▲ Quente: rende %s" % UIKit.pct(rende, 0), "calor_racks", 13,
				UIKit.GOOD if it.cool >= 0.995 else UIKit.WARN))
			if not it.net:
				dados.add_child(Glossary.label("Fora da rede: treina pior", "rede_treino", 13, UIKit.MUTED))
		elif RackSystem.has_arrived(sim, RackSystem.lot_of(sim, it)):
			dados.add_child(Glossary.label("▲ Desligado: falta energia", "queda_energia", 13, UIKit.WARN))
		else:
			dados.add_child(Glossary.label("Chega em %s" % UIKit.date_br(RackSystem.lot_of(sim, it).arrives), "fila_entrega", 13, UIKit.TEXT))
	_acoes(it, RackSystem.sale_value(sim, it))


# --- Salas ------------------------------------------------------------------------

func _salas(sim: Simulation, lista: HBoxContainer) -> void:
	for r in RoomSystem.rooms(sim):
		lista.add_child(_quadro_da_sala(sim, r))
	if not RoomSystem.rooms(sim).is_empty():
		lista.add_child(VSeparator.new())
	# A mais simples primeiro.
	var funcoes := sim.data.get_all("room_kind")
	funcoes.sort_custom(func(a, b): return a.min_area < b.min_area or (a.min_area == b.min_area and a.name < b.name))
	for def in funcoes:
		lista.add_child(_quadro_da_funcao(sim, def))


## Uma sala que já existe: clicar abre a ficha dela.
func _quadro_da_sala(sim: Simulation, r: Dictionary) -> Control:
	var falta := RoomSystem.missing(sim, r)
	var def := RoomSystem.kind_of(sim, r)
	var b := _moldura_do_quadro(_foto_da_funcao(sim, def), ("▲ " if falta != "" else "✓ ") + "%d m²" % RoomSystem.rect_of(r).get_area(), false, false, falta != "")
	b.pressed.connect(func():
		_sala = r.id
		refazer())
	_com_balao(b, def.name, [efeito_sala(def)], "Falta: " + falta if falta != "" else "")
	return b


func _foto_da_funcao(sim: Simulation, def: Dictionary) -> Miniatura:
	return _foto(sim, def.merged({"width": 1, "depth": 1}))


## O que a função dá, em uma linha.
static func efeito_sala(def: Dictionary) -> String:
	if def.has("productivity"):
		return "%s: produção +%s" % [PeopleSystem.TEAM_NAMES[def.team], UIKit.pct(def.productivity, 0)]
	if def.has("boost"):
		return "móveis de dentro rendem +%s" % UIKit.pct(float(def.boost) - 1.0, 0)
	return "segura o ruído"


static func pede(sim: Simulation, def: Dictionary) -> String:
	var partes := ["%d m²" % int(def.min_area)]
	if int(def.get("desks", 0)) > 0:
		partes.append("%d mesas" % int(def.desks))
	for opcoes in def.get("needs", []):
		partes.append(" ou ".join(opcoes.map(func(id): return str(sim.data.get_item("campus_item", id).name).to_lower())))
	return "pede " + ", ".join(partes)


func _quadro_da_funcao(sim: Simulation, def: Dictionary) -> Control:
	var b := _moldura_do_quadro(_foto_da_funcao(sim, def), str(def.name).trim_prefix("Sala de ").replace("Sala sem", "Sem").trim_prefix("Estúdio de ").get_slice(" e ", 0), _campus.item_na_mao() == "sala:" + def.id)
	b.pressed.connect(func(): marcar(def.id))
	_com_balao(b, def.name, [efeito_sala(def), pede(sim, def)])
	return b


## Clicar de novo na função que já está na mão solta.
func marcar(funcao: String) -> void:
	if _campus.item_na_mao() == "sala:" + funcao:
		_campus.soltar()
	else:
		_campus.segurar_sala(funcao)
	refazer()


func escolher_sala(id: String) -> void:
	_soltar_campo()
	_campus.soltar()
	_movel = ""
	_sala = id


func _ficha_sala(sim: Simulation) -> void:
	var r := RoomSystem.find(sim, _sala)
	var def := RoomSystem.kind_of(sim, r)
	var uid: String = r.id
	var dados := _cabecalho(_foto_da_funcao(sim, def), def.name, efeito_sala(def), def.description)
	var falta := RoomSystem.missing(sim, r)
	if falta != "":
		dados.add_child(Glossary.label("▲ Falta: %s" % falta, "funcao_sala", 13, UIKit.WARN))
	var reforma := RoomSystem.change_cost(sim, r)
	var funcoes := sim.data.get_all("room_kind")
	var lista := _lista_curta(funcoes.map(func(k): return [k.name, k.id]), funcoes.map(func(k): return k.id).find(r.kind), _confirmar_reforma.bind(uid, reforma))
	lista.tooltip_text = "Mudar a função custa %s" % UIKit.money(reforma)
	dados.add_child(lista)
	_botoes([_acao("", "girar", func(): UIKit.act(GameState.sim.move_room_door(uid)), "Mudar a porta de lugar (R)"),
		_acao(UIKit.money_short(CampusSystem.sale_value(sim, r)), "vender", func(): UIKit.act(GameState.sim.remove_room(uid)), "Derrubar as paredes e receber este valor. Os móveis ficam. (Del)"),
		_acao("", "fechar", func():
			_aba = SALAS
			limpar_escolha(), "Voltar às salas (Esc)")])


func _confirmar_reforma(funcao: String, uid: String, preco: int) -> void:
	var sim := GameState.sim
	if RoomSystem.find(sim, uid).get("kind", "") == funcao:
		return
	UIKit.confirm("Mudar para %s?" % str(sim.data.get_item("room_kind", funcao).name).to_lower(), "A reforma custa %s. As paredes e os móveis ficam." % UIKit.money(preco),
		"Reformar", func(): UIKit.act(GameState.sim.set_room_kind(uid, funcao)))
	refazer.call_deferred()  # a lista volta à função atual se ele desistir


# --- Marca ------------------------------------------------------------------------

func _quadro_da_marca(sim: Simulation) -> Control:
	var b := _moldura_do_quadro(_foto(sim, {"id": "emblema", "width": 1, "depth": 1, "piece": CampusSystem.style_of(sim, "emblem").piece}), "Pintar", false)
	b.pressed.connect(_trocar_aba.bind(MARCA))
	_com_balao(b, "Marca do lab", ["Nome, logo, cor, emblema, piso e parede"])
	return b


## Uma parte da marca por vez.
func _marca(sim: Simulation, lista: HBoxContainer) -> void:
	var partes := GridContainer.new()
	partes.columns = 3
	partes.size_flags_vertical = SIZE_SHRINK_CENTER
	for parte in PARTES_DA_MARCA:
		var b := UIKit.button(parte[1], func():
			_soltar_campo()
			_parte = parte[0]
			refazer())
		b.focus_mode = FOCUS_NONE
		b.toggle_mode = true
		b.set_pressed_no_signal(_parte == parte[0])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		partes.add_child(b)
	lista.add_child(partes)
	lista.add_child(VSeparator.new())
	if _parte != "nome":
		var opcoes := UIKit.hbox(8)
		opcoes.size_flags_vertical = SIZE_SHRINK_CENTER
		for o in CampusSystem.style_options(sim, _parte):
			opcoes.add_child(_opcao(sim, _parte, o))
		lista.add_child(opcoes)
		return
	var nome := LineEdit.new()
	nome.text = sim.state.company_name
	nome.max_length = int(CampusSystem.cfg(sim).name_max_length)
	nome.custom_minimum_size.x = 220
	nome.text_submitted.connect(func(t): UIKit.act(GameState.sim.rename_lab(t)))
	for c in [LogoLab.do_lab("player", 72), UIKit.button("Editar logo", func(): EditorLogo.abridor.call(), "Forma, símbolo, padrão e cores"),
			VSeparator.new(), nome, UIKit.button("Mudar nome", func(): UIKit.act(GameState.sim.rename_lab(nome.text)), "Letreiro, placar e manchetes")]:
		if not c is VSeparator:
			c.size_flags_vertical = SIZE_SHRINK_CENTER
		lista.add_child(c)


func _opcao(sim: Simulation, chave: String, o: Dictionary) -> Control:
	var b := UIKit.button("", func(): UIKit.act(GameState.sim.set_campus_style(chave, o.id)), o.name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44)
	var atual: bool = CampusSystem.style_of(sim, chave).id == o.id
	if o.has("hex"):
		for estado in ["normal", "hover", "pressed"]:
			var s := UIKit.control_box(Color(str(o.hex)), UIKit.TEXT if atual else UIKit.BORDER, 5)
			s.set_border_width_all(3 if atual else 1)
			b.add_theme_stylebox_override(estado, s)
	elif chave == "emblem":
		var foto := Miniatura.new(sim, {"width": 1, "depth": 1, "piece": o.piece})
		foto.custom_minimum_size = Vector2(58, 58)
		foto.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.custom_minimum_size = Vector2(62, 62)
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
	_campus.soltar()
	_movel = id
	_sala = ""
	if not RackSystem.find_item(GameState.sim, id).is_empty():
		_aba = DATACENTER


func _escolhido() -> Dictionary:
	var it := CampusSystem.find_item(GameState.sim, _movel)
	return it if not it.is_empty() else RackSystem.find_item(GameState.sim, _movel)


## Escolhe o móvel e já o põe na mão, preso onde o cursor o pegou.
func pegar_movel(id: String, pelo_cursor: bool = true) -> void:
	escolher_movel(id)
	var it := _escolhido()
	_campus.segurar(it.item_id, int(it.rot), id, pelo_cursor)
	refazer()


## R sem nada na mão: gira o escolhido no lugar, em volta do próprio centro.
func girar_escolhido() -> void:
	var sim := GameState.sim
	if _sala != "":
		UIKit.act(sim.move_room_door(_sala))
		return
	var it := _escolhido()
	if it.is_empty():
		return
	var rot := (int(it.rot) + 1) % 4
	var no_datacenter := RackSystem.is_dc_item(sim, it.item_id)
	var def := RackSystem.def_of(sim, it.item_id) if no_datacenter else CampusSystem.def_of(sim, it)
	var centro := Rect2(CampusSystem.footprint(def, int(it.x), int(it.z), int(it.rot))).get_center()
	var tamanho := CampusSystem.footprint(def, 0, 0, rot).size
	var x := floori(centro.x - tamanho.x / 2.0)
	var z := floori(centro.y - tamanho.y / 2.0)
	if not no_datacenter:
		UIKit.act(sim.move_item(it.id, x, z, rot))
		return
	for dc in sim.state.datacenters:
		if dc.items.any(func(i): return i.id == it.id):
			UIKit.act(sim.move_rack_item(it.id, dc.id, x, z, rot))
			return


## Del: vende o escolhido, esteja no chão ou na mão. Compra na mão só é largada.
func vender_escolhido() -> void:
	var sim := GameState.sim
	if _sala != "":
		UIKit.act(sim.remove_room(_sala))
		return
	var it := _escolhido()
	if it.is_empty():
		it = _guardado_na_mao(sim)
	if it.is_empty():
		_campus.soltar()
		refazer()
		return
	var no_datacenter := RackSystem.is_dc_item(sim, it.item_id)
	var nome: String = (RackSystem.def_of(sim, it.item_id) if no_datacenter else CampusSystem.def_of(sim, it)).name
	var valor := RackSystem.sale_value(sim, it) if no_datacenter else CampusSystem.sale_value(sim, it)
	if _movel == "":
		_campus.soltar()
	if UIKit.act(sim.sell_rack_item(it.id) if no_datacenter else sim.sell_item(it.id)):
		EventBus.notify.emit("%s: %s" % [nome, "vendido por %s." % UIKit.money(valor) if valor > 0 else "fora do campus."], "info")


func _ficha(sim: Simulation) -> void:
	var it := CampusSystem.find_item(sim, _movel)
	var def := CampusSystem.def_of(sim, it)
	var dados := _topo(sim, def)
	if def.has("serves"):
		var perto := RoomSystem.served(sim, it)
		dados.add_child(Glossary.label("Atende %d de %d por perto" % [mini(int(def.serves), perto), perto], "alcance", 13, UIKit.TEXT))
	if bool(def.get("seat", false)):
		_quem_senta(sim, it, dados)
		_ruido_na_mesa(sim, it, dados)
	elif def.has("agents"):
		_equipe_da_estacao(sim, it, dados)
	_acoes(it, CampusSystem.sale_value(sim, it))


static func _texto_venda(valor: int) -> String:
	return "Vender por %s" % UIKit.money(valor) if valor > 0 else "Descartar"


func _topo(sim: Simulation, def: Dictionary) -> VBoxContainer:
	return _cabecalho(_foto(sim, def), def.name, efeito(def), def.description)


## Foto, nome e o que faz. Devolve a coluna em que entram a situação e as escolhas; a
## descrição fica na dica do nome.
func _cabecalho(foto: Control, nome: String, resumo: String, descricao: String) -> VBoxContainer:
	foto.modulate.a = 1.0
	foto.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(foto)
	var textos := UIKit.vbox(2)
	textos.alignment = BoxContainer.ALIGNMENT_CENTER
	textos.custom_minimum_size.x = 250
	var titulo := UIKit.nome(nome, 20)
	titulo.tooltip_text = Glossary.wrap_text(descricao)
	titulo.mouse_filter = MOUSE_FILTER_PASS
	textos.add_child(titulo)
	textos.add_child(UIKit.wrap(resumo, 13))
	add_child(textos)
	add_child(VSeparator.new())
	var dados := UIKit.vbox(6)
	dados.alignment = BoxContainer.ALIGNMENT_CENTER
	dados.custom_minimum_size.x = 280
	add_child(dados)
	add_child(UIKit.spacer())
	return dados


## Ações da ficha, à direita: ícone grande, com o nome na dica.
func _botoes(lista: Array) -> void:
	var linha := UIKit.hbox(8)
	linha.size_flags_vertical = SIZE_SHRINK_CENTER
	for b in lista:
		linha.add_child(b)
	add_child(linha)


func _acao(texto: String, icone: String, acao: Callable, dica: String) -> Button:
	var b := _com_icone(UIKit.button(texto, acao, dica), icone)
	b.add_theme_constant_override("icon_max_width", 24)
	b.icon = Icones.textura(icone, 24)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if texto != "" else HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(52, 52)
	return b


## Girar, repetir, guardar, vender e voltar ao catálogo. Mover é clicar no móvel.
func _acoes(it: Dictionary, valor: int) -> void:
	var sim := GameState.sim
	var no_datacenter := RackSystem.is_dc_item(sim, it.item_id)
	var def := RackSystem.def_of(sim, it.item_id) if no_datacenter else CampusSystem.def_of(sim, it)
	var premio: bool = def.get("category", "") == CampusSystem.AWARD
	var lista := [_acao("", "girar", func():
		if _campus.construindo():
			_campus.girar_previa()
		else:
			girar_escolhido(), "Girar (R)")]
	if not premio:
		var motivo := _motivo(sim, def)
		var outro := _acao("", "copiar", func():
			_aba = DATACENTER if no_datacenter else (def.category if def.category != MARCA else DECORACAO)
			_movel = ""
			_campus.segurar(it.item_id, int(it.rot))
			refazer(), "Comprar outro igual por %s" % UIKit.money(def.price))
		Obras.travar(outro, motivo)
		lista.append(outro)
	if not no_datacenter:
		lista.append(_acao("", "guardar", guardar_escolhido, "Guardar no inventário"))
	if not premio:
		lista.append(_acao(UIKit.money_short(valor) if valor > 0 else "", "vender", vender_escolhido, _texto_venda(valor) + " (Del)"))
	lista.append(_acao("", "fechar", limpar_escolha, "Voltar ao catálogo (Esc)"))
	_botoes(lista)


func guardar_escolhido() -> void:
	_campus.soltar()
	UIKit.act(GameState.sim.store_item(_movel))


## Lista de escolha que não alarga a ficha com o nome mais comprido.
static func _lista_curta(opcoes: Array, atual: int, ao_escolher: Callable) -> OptionButton:
	var o := UIKit.option(opcoes, atual, ao_escolher)
	o.fit_to_longest_item = false
	o.clip_text = true
	return o


func _equipe_da_estacao(sim: Simulation, it: Dictionary, caixa: VBoxContainer) -> void:
	caixa.add_child(Glossary.label("Equipe", "estacao_agentes", 12))
	var opcoes := AutomationSystem.TEAMS.map(func(t): return [PeopleSystem.TEAM_NAMES[t], t])
	var atual := AutomationSystem.TEAMS.find(it.team)
	if atual < 0:
		atual = 0
		opcoes.push_front(["Nenhuma", ""])
	var uid: String = it.id
	caixa.add_child(_lista_curta(opcoes, atual, func(t):
		if t != "":
			UIKit.act(GameState.sim.assign_station(uid, t))))
	if it.team != "" and not AutomationSystem.uses_stations(sim, AutomationSystem.level_of(sim, it.team)):
		caixa.add_child(UIKit.wrap("▲ Só a equipe autônoma usa estações", 12, UIKit.WARN))


func _ruido_na_mesa(sim: Simulation, it: Dictionary, caixa: VBoxContainer) -> void:
	var e := sim.state.find_by_id(sim.state.employees, it.person)
	if e.is_empty():
		return
	var ruido := float(e.get("noise", 0.0))
	if RoomSystem.noise_level(sim, ruido) > 0:
		caixa.add_child(Glossary.label("▲ Ruído: produção -%s" % UIKit.pct(RoomSystem.noise_penalty(sim, ruido), 1), "ruido", 13, UIKit.WARN))


func _quem_senta(sim: Simulation, it: Dictionary, caixa: VBoxContainer) -> void:
	var opcoes := []
	var atual := -1
	for e in sim.state.employees:
		if e.team == "":
			continue
		if e.id == it.person:
			atual = opcoes.size()
		opcoes.append(["%s (%s)" % [e.name, PeopleSystem.TEAM_NAMES[e.team]], e.id])
	if opcoes.is_empty():
		caixa.add_child(UIKit.wrap("Ninguém para sentar aqui ainda.", 13))
		return
	if atual < 0:
		atual = 0
		opcoes.push_front(["Mesa vaga", ""])
	var uid: String = it.id
	caixa.add_child(_lista_curta(opcoes, atual, func(id):
		if id != "":
			UIKit.act(GameState.sim.seat_person(uid, id))))
