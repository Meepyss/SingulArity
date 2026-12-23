class_name Mudanca
extends VBoxContainer
## Janela de mudança do escritório: uma foto por endereço, com tamanho e aluguel.
## Escolher um prédio mostra a conta antes de assinar: o que se ganha, o que fica
## para trás e o que vai para o inventário. Mudar ainda pede confirmação. As fotos são maquetes do Blender.

## Abre esta janela. Recebe o id de um endereço para ir direto à conta dele, ou "".
static var abridor: Callable

signal mudou      # o lab está no endereço novo
signal fechar

const FOTO := Vector2i(204, 176)
const FOTO_GRANDE := Vector2i(400, 330)
const ALTURA := 372.0

var _escolhido := ""
var _terrenos := false
var _confirmando := false


func _init(escolhido: String = "") -> void:
	_escolhido = escolhido
	add_theme_constant_override("separation", 14)
	refazer()


## Foto de um endereço. A mesma peça serve para a barra de Construir.
static func foto(sim: Simulation, o: Dictionary, tamanho: Vector2i) -> Miniatura:
	return Miniatura.new(sim, o, 0, tamanho)


## "70 m² · $20 mil/mês"
static func resumo(area: int, aluguel: int) -> String:
	return "%d m² · %s/mês" % [area, UIKit.money_short(aluguel)]


func refazer() -> void:
	UIKit.clear(self)
	if _confirmando:
		_confirmar(GameState.sim)
	elif _escolhido != "":
		_conta(GameState.sim)
	else:
		_vitrine(GameState.sim)


# --- Vitrine ----------------------------------------------------------------------

func _vitrine(sim: Simulation) -> void:
	var topo := UIKit.hbox(8)
	topo.add_child(UIKit.heading("Mudar de prédio", 20))
	topo.add_child(UIKit.spacer())
	for aba in [[false, "Alugar"], [true, "Comprar terreno"]]:
		var b := UIKit.button(aba[1], func():
			_terrenos = aba[0]
			refazer())
		b.toggle_mode = true
		b.set_pressed_no_signal(_terrenos == aba[0])
		topo.add_child(b)
	add_child(topo)
	var fila := UIKit.hbox(12)
	fila.custom_minimum_size.y = ALTURA
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(fila)
	for o in SpaceSystem.plots(sim) if _terrenos else CampusSystem.offices(sim):
		fila.add_child(_terreno(sim, o) if _terrenos else _predio(sim, o))
	var pe := UIKit.hbox(8)
	pe.add_child(UIKit.button("Voltar", fechar.emit, "Esc"))
	pe.add_child(UIKit.spacer())
	pe.add_child(Glossary.label("Terreno próprio" if _terrenos else "Como funciona o aluguel", "terreno_proprio" if _terrenos else "espacos", 13))
	add_child(pe)


## Cartão: foto, nome, um número grande e um pequeno. Quem chama põe os botões.
func _cartao(sim: Simulation, o: Dictionary, numero: String, detalhe: String, apagado: bool) -> VBoxContainer:
	var c := UIKit.card()
	c.get_parent().tooltip_text = Glossary.wrap_text(o.description)
	c.add_theme_constant_override("separation", 6)
	var f := foto(sim, o, FOTO)
	f.modulate.a = 0.4 if apagado else 1.0
	c.add_child(f)
	for l in [UIKit.nome(o.name, 16), UIKit.label(numero, 20, UIKit.MUTED if apagado else UIKit.ACCENT), UIKit.muted(detalhe, 13)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(l)
	c.add_child(UIKit.no_pe(Control.new()))
	return c


func _predio(sim: Simulation, o: Dictionary) -> Control:
	var aqui: bool = o.id == CampusSystem.office(sim).id
	var q := SpaceSystem.move_quote(sim, o.id)
	var menor: bool = not aqui and not SpaceSystem.is_own(CampusSystem.office(sim)) and int(o.order) < int(CampusSystem.office(sim).order)
	var area: int = SpaceSystem.area_of(o, SpaceSystem.blocks(sim).size()) if aqui else q.area
	var aluguel: int = CampusSystem.monthly_cost(sim) if aqui else q.aluguel
	var c := _cartao(sim, o, "%s/mês" % UIKit.money_short(aluguel), "%d m²" % area, menor)
	if aqui:
		var l := UIKit.label("✓ Você está aqui", 13, UIKit.GOOD)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(l)
	elif not menor:
		c.add_child(_escolher(o.id))
	return c.get_parent()


func _escolher(id: String) -> Button:
	return UIKit.button("Ver mudança", func():
		_escolhido = id
		refazer())


## Um terreno por vez: com um comprado, os outros esperam a venda dele.
func _terreno(sim: Simulation, o: Dictionary) -> Control:
	var seu: bool = SpaceSystem.plot(sim).get("office", "") == o.id
	var aqui: bool = o.id == CampusSystem.office(sim).id
	var c := _cartao(sim, o, UIKit.money_short(o.land), "até %d m²" % SpaceSystem.area_of(o, SpaceSystem.total(o)), not seu and not aqui and not SpaceSystem.plot(sim).is_empty())
	if aqui or seu:
		var l := UIKit.label("✓ Você está aqui" if aqui else "✓ Seu. Construa na barra", 13, UIKit.GOOD)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(l)
		return c.get_parent()
	for negociar in [false, true]:
		var meses := int(sim.cfg.land.haggle_months if negociar else sim.cfg.land.deed_months)
		var id: String = o.id
		var b := UIKit.button("%s em %s" % [UIKit.money_short(SpaceSystem.land_price(sim, o, negociar)), "1 mês" if meses == 1 else "%d meses" % meses], func():
			if UIKit.act(GameState.sim.buy_land(id, negociar)):
				fechar.emit(), "Negociar sai mais barato e demora mais" if negociar else "Pagar o preço pedido")
		Obras.travar(b, SpaceSystem.land_error(sim, id, negociar))
		c.add_child(b)
	return c.get_parent()


# --- A conta ----------------------------------------------------------------------

func _conta(sim: Simulation) -> void:
	var o := sim.data.get_item("office", _escolhido)
	var agora := CampusSystem.office(sim)
	var q := SpaceSystem.move_quote(sim, _escolhido)
	var linha := UIKit.hbox(24)
	linha.custom_minimum_size.y = ALTURA
	add_child(linha)
	var f := foto(sim, o, FOTO_GRANDE)
	f.size_flags_vertical = SIZE_SHRINK_CENTER
	linha.add_child(f)
	var c := UIKit.vbox(12)
	c.custom_minimum_size.x = 400
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	linha.add_child(c)
	c.add_child(UIKit.heading(o.name, 26))
	c.add_child(_de_para("Espaço", "%d m²" % SpaceSystem.area_of(agora, SpaceSystem.blocks(sim).size()), "%d m²" % q.area))
	c.add_child(_de_para("Por mês", UIKit.money_short(CampusSystem.monthly_cost(sim)), UIKit.money_short(q.aluguel)))
	c.add_child(HSeparator.new())
	var moveis: int = sim.state.campus.items.size()
	c.add_child(_aviso("produtos", UIKit.GOOD, "Vai para o inventário", "1 móvel" if moveis == 1 else "%d móveis" % moveis))
	c.add_child(_aviso("vender", UIKit.BAD, "Fica para trás", _fica(sim)))
	if q.volta > 0:
		c.add_child(_aviso("financas", UIKit.GOOD, "Venda do terreno de hoje", UIKit.money_short(q.volta)))
	if q.erro != "":
		c.add_child(UIKit.wrap("▲ " + q.erro, 13, UIKit.WARN))
	var pe := UIKit.hbox(8)
	add_child(pe)
	pe.add_child(UIKit.button("Ver outros", func():
		_escolhido = ""
		_terrenos = SpaceSystem.is_own(o)
		refazer()))
	pe.add_child(UIKit.spacer())
	var ir := UIKit.button("Mudar por %s" % UIKit.money_short(q.custo), func():
		_confirmando = true
		refazer())
	Obras.travar(ir, q.erro)
	pe.add_child(ir)


func _fica(sim: Simulation) -> String:
	var salas := RoomSystem.rooms(sim).size()
	var fica := "a construção" if SpaceSystem.is_own(CampusSystem.office(sim)) else "os espaços"
	return fica if salas == 0 else fica + " e " + ("1 sala" if salas == 1 else "%d salas" % salas)


## Última chance: mudar não tem volta. Fica nesta janela, para "Voltar" cair na conta.
func _confirmar(sim: Simulation) -> void:
	var o := sim.data.get_item("office", _escolhido)
	var perde := SpaceSystem.lost_on_move(sim)
	var c := UIKit.vbox(14)
	c.custom_minimum_size.x = 520
	add_child(c)
	c.add_child(UIKit.heading("Mudar para %s?" % o.name, 20))
	c.add_child(UIKit.wrap("▲ Você vai perder tudo o que construiu aqui. Não dá para desfazer.", 16, UIKit.BAD))
	c.add_child(_aviso("vender", UIKit.BAD, "Você perde", _fica(sim) + (" (%s já pagos)" % UIKit.money_short(perde) if perde > 0 else "")))
	c.add_child(_aviso("produtos", UIKit.GOOD, "Você mantém", "os móveis, no inventário"))
	var pe := UIKit.hbox(8)
	c.add_child(pe)
	pe.add_child(UIKit.button("Voltar", func():
		_confirmando = false
		refazer()))
	pe.add_child(UIKit.spacer())
	var ir := UIKit.button("Mudar e perder a obra", func():
		if UIKit.act(GameState.sim.move_office(o.id)):
			mudou.emit())
	ir.add_theme_color_override("font_color", UIKit.BAD)
	pe.add_child(ir)


func _de_para(rotulo: String, de: String, para: String) -> Control:
	var l := UIKit.hbox(10)
	var r := UIKit.muted(rotulo, 14)
	r.custom_minimum_size.x = 76
	l.add_child(r)
	l.add_child(UIKit.label(de, 20, UIKit.MUTED))
	l.add_child(UIKit.muted("▸", 16))
	l.add_child(UIKit.label(para, 26, UIKit.ACCENT))
	return l


func _aviso(icone: String, cor: Color, rotulo: String, texto: String) -> Control:
	var l := UIKit.hbox(10)
	l.add_child(Icones.novo(icone, cor, 20))
	l.add_child(UIKit.muted(rotulo, 14))
	l.add_child(UIKit.label(texto, 14, UIKit.TEXT))
	return l
