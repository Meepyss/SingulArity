class_name Construir
extends HBoxContainer
## Barra de baixo do modo construção, no lugar do dock: categorias no título,
## catálogo em quadros que rolam para o lado e, à direita, o item apontado. Com
## um móvel ou sala do campus escolhido, a barra mostra a ficha dele. Quem desenha
## a prévia e sabe onde o cursor está é o Campus; quem compra é a Simulation.

signal trocou_aba

const SALAS := "salas"
## [categoria, nome, ícone]
const ABAS := [["mesa", "Mesas", "mesa"], ["convivio", "Convívio", "sofa"], ["trabalho", "Trabalho", "quadro"], [SALAS, "Salas", "salas"],
	["conquista", "Conquistas", "conquistas"], ["datacenter", "Datacenter", "datacenter"], ["predio", "Prédio", "predio"], ["marca", "Marca", "marca"]]
const ALTURA := 184.0              # do conteúdo: fixa, para a barra não pular entre as abas
const QUADRO := Vector2(132, 172)  # um item do catálogo
const FOTO := 88
const LARGURA_SITUACAO := 190.0
const LARGURA_DETALHE := 262.0

var barra: HBoxContainer           # categorias e ferramentas, na barra de título
var sair: Button

var _campus: Campus
var _aba := "mesa"
var _movel := ""                   # id do móvel escolhido no campus
var _sala := ""                    # id da sala escolhida, no campus ou na lista
var _rolagem: ScrollContainer
var _detalhe: VBoxContainer
var _abas := {}                    # categoria -> botão
var _fotos := {}                   # chave -> Miniatura já desenhada, para não piscar ao refazer


func _init(campus: Campus) -> void:
	_campus = campus
	custom_minimum_size.y = ALTURA
	add_theme_constant_override("separation", 12)
	barra = UIKit.hbox(4)
	barra.size_flags_horizontal = SIZE_EXPAND_FILL
	for a in ABAS:
		var b := UIKit.button(a[1], _trocar_aba.bind(a[0]))
		b.toggle_mode = true
		_com_icone(b, a[2])
		b.add_theme_font_size_override("font_size", UIKit.font_size(13))
		barra.add_child(b)
		_abas[a[0]] = b
	barra.add_child(UIKit.spacer())
	barra.add_child(_com_icone(UIKit.button("", desfazer, "Desfazer a última compra do dia (Ctrl+Z)"), "desfazer"))
	sair = _com_icone(UIKit.button("Sair", _soltar_campo, "Voltar ao jogo (B ou Esc)"), "voltar")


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
	_campus.mostrar_calor(_aba == "datacenter" or no_datacenter)
	_campus.mostrar_ruido(_aba == SALAS or _sala != "")
	for a in _abas:
		_abas[a].set_pressed_no_signal(a == _aba and not tem_escolha())
	if no_datacenter:
		_ficha_datacenter(sim)
	elif _movel != "":
		_ficha(sim)
	elif _sala != "":
		_ficha_sala(sim)
	else:
		_catalogo(sim, rolou)


func _catalogo(sim: Simulation, rolou: int) -> void:
	var situacao := UIKit.vbox(6)
	situacao.custom_minimum_size.x = LARGURA_SITUACAO
	add_child(situacao)
	_situacao(sim, situacao)
	if situacao.get_child_count() == 0:
		situacao.visible = false
	else:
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
			_predio(sim, lista)
		"datacenter":
			_datacenter(sim, lista)
		SALAS:
			_salas(sim, lista)
		"marca":
			_marca(sim, lista)
			lista.add_child(VSeparator.new())
			_itens(sim, lista)
		_:
			_itens(sim, lista)
	# Depois de comprar, a lista continua onde estava.
	_rolagem.set_deferred.call_deferred("scroll_horizontal", rolou)
	if _aba != "predio":
		_detalhe = UIKit.vbox(4)
		_detalhe.custom_minimum_size.x = LARGURA_DETALHE
		add_child(_detalhe)
		_detalhar_da_mao()


## O que a categoria pede agora e o atalho para quem não quer arrumar na mão.
func _situacao(sim: Simulation, caixa: VBoxContainer) -> void:
	match _aba:
		"mesa":
			_mobiliar(sim, caixa)
		"convivio":
			_conforto(sim, caixa)
		SALAS:
			var perda := RoomSystem.noise_loss(sim)
			caixa.add_child(Glossary.label("Ruído tira %s" % UIKit.pct(perda, 1), "ruido", 13, UIKit.GOOD if perda < 0.01 else UIKit.WARN))
			caixa.add_child(UIKit.button("Sentar por equipe", func(): UIKit.act(GameState.sim.seat_by_team()),
				"Junta cada equipe em mesas vizinhas, nas salas dela quando existem. É grátis."))


func _trocar_aba(id: String) -> void:
	_soltar_campo()
	_aba = id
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


func _itens(sim: Simulation, lista: HBoxContainer) -> void:
	var itens := sim.data.get_all("campus_item").filter(func(d): return d.category == _aba)
	itens.sort_custom(func(a, b): return a.price < b.price or (a.price == b.price and a.name < b.name))
	for def in itens:
		lista.add_child(_quadro(sim, def))


static func _motivo(sim: Simulation, def: Dictionary) -> String:
	return RackSystem.block_reason(sim, def.id) if RackSystem.is_dc_item(sim, def.id) else CampusSystem.block_reason(sim, def.id)


static func _preco(def: Dictionary) -> String:
	return "grátis" if int(def.price) == 0 else UIKit.money(def.price)


## Um item à venda: foto, nome e preço. O resto aparece ao lado, quando o
## cursor passa por ele.
func _quadro(sim: Simulation, def: Dictionary) -> Control:
	var motivo := _motivo(sim, def)
	var tem := _todos(sim).filter(func(i): return i.item_id == def.id).size()
	var b := _moldura_do_quadro(_foto(sim, def), def.name, _preco(def), "tem %d" % tem if tem > 0 else "", _campus.item_na_mao() == def.id, motivo != "")
	b.pressed.connect(func(): pegar(def.id))
	b.mouse_entered.connect(func(): _detalhar(def))
	b.mouse_exited.connect(_detalhar_da_mao)
	return b


## Bloqueado continua respondendo ao cursor: é passando nele que se lê o porquê.
func _moldura_do_quadro(foto: Control, nome: String, pe: String, canto: String, aceso: bool, apagado: bool = false) -> Button:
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
	var titulo := UIKit.wrap(nome, 13, UIKit.TEXT)
	titulo.size_flags_vertical = SIZE_EXPAND_FILL
	titulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var preco := UIKit.label(pe, 14, UIKit.MUTED if apagado else (UIKit.ON_PRESSED if aceso else UIKit.ACCENT))
	for l in [titulo, preco]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = MOUSE_FILTER_IGNORE
		caixa.add_child(l)
	b.add_child(caixa)
	if canto != "":
		var selo := UIKit.label(canto, 12, UIKit.ON_PRESSED if aceso else UIKit.MUTED)
		selo.mouse_filter = MOUSE_FILTER_IGNORE
		selo.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
		selo.grow_horizontal = GROW_DIRECTION_BEGIN
		selo.offset_left = -6
		selo.offset_right = -6
		selo.offset_top = 3
		b.add_child(selo)
	return b


## O item em detalhe, à direita: o que está sob o cursor ou o que está na mão.
func _detalhar(def: Dictionary) -> void:
	if not is_instance_valid(_detalhe):
		return
	UIKit.clear(_detalhe)
	var sim := GameState.sim
	_detalhe.add_child(UIKit.nome(def.name, 16))
	if def.has("min_area"):
		_detalhe.add_child(UIKit.wrap(efeito_sala(def), 13, UIKit.TEXT))
		_detalhe.add_child(UIKit.wrap(pede(sim, def), 13, UIKit.TEXT))
	else:
		_detalhe.add_child(UIKit.wrap(efeito(def), 13, UIKit.TEXT))
		var motivo := _motivo(sim, def)
		if motivo != "":
			_detalhe.add_child(UIKit.wrap("▲ " + motivo, 13, UIKit.WARN))
	_detalhe.add_child(UIKit.wrap(def.description, 13))


func _detalhar_da_mao() -> void:
	if not is_instance_valid(_detalhe):
		return
	UIKit.clear(_detalhe)
	var sim := GameState.sim
	var na_mao := _campus.item_na_mao()
	if na_mao == "":
		return
	var sala := _campus.marcando_sala()
	var def := sim.data.get_item("room_kind", na_mao.trim_prefix("sala:")) if sala else sim.data.get_item("campus_item", na_mao)
	_detalhar(def if not def.is_empty() else RackSystem.def_of(sim, na_mao))
	_detalhe.add_child(UIKit.muted("R muda a porta · Esc solta" if sala else "R gira · Esc solta", 12))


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


func _mobiliar(sim: Simulation, lista: VBoxContainer) -> void:
	var sem := CampusSystem.without_desk(sim).size()
	if sem == 0:
		if not sim.state.employees.is_empty():
			lista.add_child(UIKit.wrap("✓ Todos têm mesa", 13, UIKit.GOOD))
		return
	var preco := int(sim.data.get_item("campus_item", "mesa_simples").price) * sem
	lista.add_child(UIKit.wrap("● Sem mesa: %d" % sem, 13, UIKit.WARN))
	lista.add_child(UIKit.button("Mobiliar por mim (%s)" % UIKit.money(preco), func(): UIKit.act(GameState.sim.furnish()),
		"Compra uma mesa simples para cada pessoa sem mesa e escolhe o lugar"))


func _conforto(sim: Simulation, lista: VBoxContainer) -> void:
	var tem := CampusSystem.comfort(sim)
	var esperado := CampusSystem.comfort_expected(sim)
	lista.add_child(Glossary.label("Conforto %s · espera %s" % [UIKit.num(tem), UIKit.num(esperado)], "conforto", 13,
		UIKit.GOOD if tem >= esperado else UIKit.WARN))


# --- Datacenter -------------------------------------------------------------------

func _datacenter(sim: Simulation, lista: HBoxContainer) -> void:
	var prontos := RackSystem.ready_dcs(sim)
	if prontos.is_empty():
		var obras: Array = sim.state.datacenters
		var aviso := UIKit.vbox(0)
		aviso.custom_minimum_size.x = LARGURA_SITUACAO
		lista.add_child(aviso)
		aviso.add_child(UIKit.wrap("Nenhum datacenter ainda. A obra começa na aba Compute." if obras.is_empty()
			else "Em obra até %s. Depois é só montar aqui." % UIKit.date_br(obras[0].ready), 13, UIKit.TEXT))
	for dc in prontos:
		lista.add_child(_resumo_datacenter(sim, dc))
	var pecas := ComputeSystem.available_offers(sim).slice(-3)
	pecas.reverse()
	for g in pecas:
		lista.add_child(_quadro(sim, RackSystem.def_of(sim, g.id)))
	for def in sim.data.get_all("dc_item"):
		lista.add_child(_quadro(sim, def))


func _resumo_datacenter(sim: Simulation, dc: Dictionary) -> Control:
	var c := UIKit.card(dc.name)
	c.custom_minimum_size.x = 230
	c.add_theme_constant_override("separation", 4)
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
	var dados := _coluna()
	if it.lot != "":
		if it.on:
			var rende := RackSystem.performance(sim, it)
			dados.add_child(Glossary.label("✓ Frio, rende tudo" if it.cool >= 0.995 else "▲ Quente: rende %s" % UIKit.pct(rende, 0), "calor_racks", 13,
				UIKit.GOOD if it.cool >= 0.995 else UIKit.WARN))
			dados.add_child(Glossary.label("✓ Em rede para treinar" if it.net else "Fora da rede: treina pior", "rede_treino", 13, UIKit.GOOD if it.net else UIKit.MUTED))
		else:
			dados.add_child(Glossary.label("Chega em %s" % UIKit.date_br(RackSystem.lot_of(sim, it).arrives), "fila_entrega", 13, UIKit.TEXT))
	_acoes(it, _texto_venda(RackSystem.sale_value(sim, it)))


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
	var b := _moldura_do_quadro(_foto_da_funcao(sim, RoomSystem.kind_of(sim, r)), RoomSystem.kind_of(sim, r).name, "%d m²" % RoomSystem.rect_of(r).get_area(),
		"sua" if falta == "" else "▲", false)
	b.tooltip_text = "Falta: %s" % falta if falta != "" else ""
	b.pressed.connect(func():
		_sala = r.id
		refazer())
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
	var b := _moldura_do_quadro(_foto_da_funcao(sim, def), def.name, "%d m² ou mais" % int(def.min_area), "", _campus.item_na_mao() == "sala:" + def.id)
	b.pressed.connect(func(): marcar(def.id))
	b.mouse_entered.connect(func(): _detalhar(def))
	b.mouse_exited.connect(_detalhar_da_mao)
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
	_cabecalho(_foto_da_funcao(sim, def), def.name, "%d x %d m · %d pessoas" % [int(r.w), int(r.d), RoomSystem.people_in(sim, r).size()], def.description)
	var dados := _coluna()
	var falta := RoomSystem.missing(sim, r)
	if falta != "":
		dados.add_child(Glossary.label("▲ Falta: %s" % falta, "funcao_sala", 13, UIKit.WARN))
	elif RoomSystem.has_function(sim, r):
		dados.add_child(Glossary.label("✓ %s" % efeito_sala(def), "funcao_sala", 13, UIKit.GOOD))
	var reforma := RoomSystem.change_cost(sim, r)
	dados.add_child(UIKit.muted("Mudar a função custa %s" % UIKit.money(reforma), 12))
	var funcoes := sim.data.get_all("room_kind")
	dados.add_child(_lista_curta(funcoes.map(func(k): return [k.name, k.id]), funcoes.map(func(k): return k.id).find(r.kind), _confirmar_reforma.bind(uid, reforma)))
	var acoes := _grade_de_acoes()
	acoes.add_child(_acao("Mudar a porta", "girar", func(): UIKit.act(GameState.sim.move_room_door(uid)), "Leva a porta para o próximo lugar livre da parede. É grátis. (R)"))
	acoes.add_child(_acao("Derrubar e receber %s" % UIKit.money(CampusSystem.sale_value(sim, r)), "vender", func(): UIKit.act(GameState.sim.remove_room(uid)),
		"Tira as paredes. Os móveis ficam onde estão. (Del)"))
	acoes.add_child(_acao("Voltar às salas", "voltar", func():
		_aba = SALAS
		limpar_escolha()))


func _confirmar_reforma(funcao: String, uid: String, preco: int) -> void:
	var sim := GameState.sim
	if RoomSystem.find(sim, uid).get("kind", "") == funcao:
		return
	UIKit.confirm("Mudar para %s?" % str(sim.data.get_item("room_kind", funcao).name).to_lower(), "A reforma custa %s. As paredes e os móveis ficam." % UIKit.money(preco),
		"Reformar", func(): UIKit.act(GameState.sim.set_room_kind(uid, funcao)))
	refazer.call_deferred()  # a lista volta à função atual se ele desistir


# --- Prédio -----------------------------------------------------------------------

func _predio(sim: Simulation, lista: HBoxContainer) -> void:
	var atual := CampusSystem.office(sim)
	for o in CampusSystem.offices(sim).filter(func(x): return int(x.order) >= int(atual.order)):
		var c := UIKit.card(o.name)
		c.custom_minimum_size.x = 230
		c.add_theme_constant_override("separation", 6)
		c.tooltip_text = Glossary.wrap_text(o.description)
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

func _marca(sim: Simulation, lista: HBoxContainer) -> void:
	var nome_e_logo := UIKit.vbox(10)
	nome_e_logo.custom_minimum_size.x = 230
	lista.add_child(nome_e_logo)
	var linha := UIKit.hbox(6)
	var nome := LineEdit.new()
	nome.text = sim.state.company_name
	nome.max_length = int(CampusSystem.cfg(sim).name_max_length)
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nome.text_submitted.connect(func(t): UIKit.act(GameState.sim.rename_lab(t)))
	linha.add_child(nome)
	linha.add_child(UIKit.button("Mudar", func(): UIKit.act(GameState.sim.rename_lab(nome.text)), "Nome do lab: letreiro, placar e manchetes"))
	nome_e_logo.add_child(linha)
	var logo := UIKit.hbox(10)
	logo.add_child(LogoLab.do_lab("player", 56))
	var editar := UIKit.button("Editar logo", func(): EditorLogo.abridor.call(), "Forma, símbolo, padrão e cores")
	editar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.add_child(editar)
	nome_e_logo.add_child(logo)
	for grupo in [["color", "Cor"], ["emblem", "Emblema"], ["floor", "Piso"], ["wall", "Parede"]]:
		lista.add_child(VSeparator.new())
		var coluna := UIKit.vbox(6)
		coluna.add_child(UIKit.muted("%s: %s" % [grupo[1], CampusSystem.style_of(sim, grupo[0]).name], 12))
		var todas := CampusSystem.style_options(sim, grupo[0])
		var opcoes := GridContainer.new()
		opcoes.columns = ceili(todas.size() / 3.0)
		for o in todas:
			opcoes.add_child(_opcao(sim, grupo[0], o))
		coluna.add_child(opcoes)
		lista.add_child(coluna)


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
	_campus.soltar()
	_movel = id
	_sala = ""
	if not RackSystem.find_item(GameState.sim, id).is_empty():
		_aba = "datacenter"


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
		_campus.soltar()
		refazer()
		return
	var no_datacenter := RackSystem.is_dc_item(sim, it.item_id)
	var nome: String = (RackSystem.def_of(sim, it.item_id) if no_datacenter else CampusSystem.def_of(sim, it)).name
	var valor := RackSystem.sale_value(sim, it) if no_datacenter else CampusSystem.sale_value(sim, it)
	if UIKit.act(sim.sell_rack_item(it.id) if no_datacenter else sim.sell_item(it.id)):
		EventBus.notify.emit("%s: %s" % [nome, "vendido por %s." % UIKit.money(valor) if valor > 0 else "fora do campus."], "info")


func _ficha(sim: Simulation) -> void:
	var it := CampusSystem.find_item(sim, _movel)
	var def := CampusSystem.def_of(sim, it)
	_topo(sim, def)
	var dados := _coluna()
	if def.category == CampusSystem.AWARD:
		dados.add_child(UIKit.wrap("Conquistado em %s." % UIKit.date_br(sim.state.achievements[AchievementSystem.of_item(sim, def.id).id]), 13, UIKit.TEXT))
	elif int(it.paid) > 0:
		dados.add_child(UIKit.wrap("Comprado em %s por %s." % [UIKit.date_br(it.bought), UIKit.money(it.paid)], 13, UIKit.TEXT))
	if def.has("serves"):
		dados.add_child(Glossary.label("Atende %d das %d pessoas que sentam perto" % [mini(int(def.serves), RoomSystem.served(sim, it)), RoomSystem.served(sim, it)], "alcance", 13, UIKit.TEXT))
	if bool(def.get("seat", false)):
		_quem_senta(sim, it, dados)
		_ruido_na_mesa(sim, it, dados)
	elif def.has("agents"):
		_equipe_da_estacao(sim, it, dados)
	_acoes(it, "Guardar" if def.category == CampusSystem.AWARD else _texto_venda(CampusSystem.sale_value(sim, it)))


static func _texto_venda(valor: int) -> String:
	return "Vender por %s" % UIKit.money(valor) if valor > 0 else "Remover"


func _topo(sim: Simulation, def: Dictionary) -> void:
	_cabecalho(_foto(sim, def), def.name, efeito(def), def.description)


## Primeira coluna da ficha: foto, nome, o que faz e a descrição.
func _cabecalho(foto: Control, nome: String, resumo: String, descricao: String) -> void:
	foto.modulate.a = 1.0
	foto.size_flags_vertical = SIZE_SHRINK_BEGIN
	add_child(foto)
	var textos := UIKit.vbox(4)
	textos.size_flags_horizontal = SIZE_EXPAND_FILL
	textos.add_child(UIKit.nome(nome, 20))
	textos.add_child(UIKit.wrap(resumo, 14, UIKit.TEXT))
	textos.add_child(UIKit.wrap(descricao, 13))
	add_child(textos)
	add_child(VSeparator.new())


func _coluna() -> VBoxContainer:
	var c := UIKit.vbox(8)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(c)
	add_child(VSeparator.new())
	return c


func _grade_de_acoes() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	g.size_flags_vertical = SIZE_SHRINK_BEGIN
	add_child(g)
	return g


func _acao(texto: String, icone: String, acao: Callable, dica: String = "") -> Button:
	var b := _com_icone(UIKit.button(texto, acao, dica), icone)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(180, 40)
	b.size_flags_horizontal = SIZE_FILL
	return b


## Mover, girar, vender, repetir e voltar ao catálogo.
func _acoes(it: Dictionary, texto_venda: String) -> void:
	var g := _grade_de_acoes()
	var na_mao := _campus.construindo()
	var mover := _acao("Mover", "mover", func():
		if _campus.construindo():
			_campus.soltar()
			refazer()
		else:
			pegar_movel(it.id, false), "Ou clique no móvel, ou arraste. Esc devolve ao lugar.")
	mover.toggle_mode = true
	mover.set_pressed_no_signal(na_mao)
	g.add_child(mover)
	g.add_child(_acao("Girar", "girar", func():
		if _campus.construindo():
			_campus.girar_previa()
		else:
			girar_escolhido(), "R"))
	var sim := GameState.sim
	var def := RackSystem.def_of(sim, it.item_id) if RackSystem.is_dc_item(sim, it.item_id) else CampusSystem.def_of(sim, it)
	if def.get("category", "") != CampusSystem.AWARD:
		var outro := _acao("Comprar outro", "copiar", func():
			_aba = def.get("category", "datacenter")
			_movel = ""
			_campus.segurar(it.item_id, int(it.rot))
			refazer(), "Põe um igual na mão, virado para o mesmo lado")
		outro.disabled = _motivo(sim, def) != ""
		if outro.disabled:
			outro.tooltip_text = _motivo(sim, def)
		g.add_child(outro)
	g.add_child(_acao(texto_venda, "vender", vender_escolhido, "Del"))
	g.add_child(_acao("Ver o catálogo", "voltar", limpar_escolha, "Esc"))


## Lista de escolha que não alarga a ficha com o nome mais comprido.
static func _lista_curta(opcoes: Array, atual: int, ao_escolher: Callable) -> OptionButton:
	var o := UIKit.option(opcoes, atual, ao_escolher)
	o.fit_to_longest_item = false
	o.clip_text = true
	return o


func _equipe_da_estacao(sim: Simulation, it: Dictionary, caixa: VBoxContainer) -> void:
	caixa.add_child(Glossary.label("Trabalha com a equipe de", "estacao_agentes", 12))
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
		caixa.add_child(UIKit.wrap("Desligada: só a equipe autônoma usa estações. Suba a autonomia na aba Pessoas.", 12, UIKit.WARN))


func _ruido_na_mesa(sim: Simulation, it: Dictionary, caixa: VBoxContainer) -> void:
	var e := sim.state.find_by_id(sim.state.employees, it.person)
	if e.is_empty():
		return
	var ruido := float(e.get("noise", 0.0))
	var perda := UIKit.pct(RoomSystem.noise_penalty(sim, ruido), 1)
	caixa.add_child(Glossary.label(["✓ Lugar silencioso", "▲ Ruído em volta: produção -%s" % perda, "▲ Muito ruído: produção -%s" % perda][RoomSystem.noise_level(sim, ruido)], "ruido", 13,
		UIKit.GOOD if RoomSystem.noise_level(sim, ruido) == 0 else UIKit.WARN))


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
	caixa.add_child(UIKit.muted("Quem usa esta mesa", 12))
	var uid: String = it.id
	caixa.add_child(_lista_curta(opcoes, atual, func(id):
		if id != "":
			UIKit.act(GameState.sim.seat_person(uid, id))))
