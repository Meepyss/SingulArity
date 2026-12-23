extends GamePanel
## Compute numa tela só: de onde vem, para onde vai e se basta (FluxoCompute). O
## resto abre numa gaveta por cima das origens, com o fluxo ainda à vista ao lado:
## alugar, comprar, dados, contratos, fornecedoras e datacenter.
##
## As sub-abas da base viram as gavetas: `sub` diz qual está aberta, e "geral" é
## nenhuma. Assim o "?" explica a gaveta à vista e um aviso leva direto a ela.

const LARGURA := 420.0
## O que rola na gaveta nunca some atrás do pedido. Com a interface ampliada, é a
## aba que rola.
const LISTA_MINIMA := 170.0

var fluxo: FluxoCompute
var _rolagem: ScrollContainer
var _gaveta: Control
var _aluguel := ComputeLoja.new(self, SupplierSystem.COMPUTE)
var _compra := ComputeCompra.new(self)
var _guardar := ComputeLoja.new(self, SupplierSystem.STORAGE)
var _tratar := ComputeLoja.new(self, SupplierSystem.PROCESSING)
var _dados := _guardar
var _contratos := ComputeContratos.new(self)
var _empresas := ComputeFornecedoras.new(self)
var _datacenter := ComputeDatacenter.new(self)


func _init() -> void:
	super()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(func():
		if is_instance_valid(_gaveta):
			_gaveta.custom_minimum_size.y = _altura_da_gaveta())


func _altura_da_gaveta() -> float:
	return maxf(size.y - 32.0, 0.0)


func subabas() -> Array:
	return [["geral", "Divisão"], ["gpus", "Alugar GPUs"], ["compra", "Comprar GPUs"], ["dados", "Dados"], ["contratos", "Contratos"],
		["fornecedoras", "Fornecedoras"], ["datacenter", "Datacenter próprio"], ["lugares", "Lugares e prédios"], ["energia", "Energia e manutenção"]]


func rebuild() -> void:
	var rolou := _rolagem.scroll_vertical if is_instance_valid(_rolagem) else 0
	UIKit.clear(content)
	_rolagem = null
	fluxo = null
	if sim == null:
		return
	if not subabas().any(func(a): return a[0] == sub) or (sub == "contratos" and _contratos.acabou()):
		sub = "geral"
	var pilha := MarginContainer.new()
	pilha.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(pilha)
	var tela := UIKit.vbox(14)
	pilha.add_child(tela)
	fluxo = FluxoCompute.new(sim, _abrir_origem, trocar_sub.bind("gpus"), trocar_sub.bind("contratos"))
	tela.add_child(fluxo)
	var pe := UIKit.hbox(14)
	pe.add_child(_resumo_dos_dados())
	pe.add_child(_empresas.tira())
	tela.add_child(pe)
	match sub:
		"gpus":
			_aluguel.montar(pilha)
		"compra":
			_compra.montar(pilha)
		"dados":
			_dados.montar(pilha)
		"contratos":
			_contratos.montar(pilha)
		"fornecedoras":
			_empresas.montar(pilha)
		"datacenter":
			_datacenter.montar(pilha)
		"lugares":
			_datacenter.montar_lugares(pilha)
		"energia":
			_datacenter.montar_energia(pilha)
	if rolou > 0 and _rolagem != null:
		# A altura da lista só existe depois que a gaveta se arruma.
		var r := _rolagem
		r.get_v_scroll_bar().changed.connect(func(): r.scroll_vertical = rolou, CONNECT_ONE_SHOT)


func refresh_live() -> void:
	if fluxo != null and not fluxo._coluna._puxando:
		fluxo.atualizar()


## Pedir uma gaveta pelo nome começa do começo dela, não de onde parou.
func trocar_sub(id: String) -> void:
	_contratos.ver_todos()
	_rolagem = null
	super(id)


func _abrir_origem(id: String) -> void:
	if id == "proprio":
		trocar_sub("datacenter")
	else:
		ver_contratos(id)


func ver_contratos(fornecedora: String) -> void:
	_rolagem = null
	_contratos.ver_da(fornecedora)
	sub = "contratos"
	rebuild()


func ver_fornecedora(id: String) -> void:
	_empresas.aberta = id
	trocar_sub("fornecedoras")


# --- Gaveta -------------------------------------------------------------------------

## Cartão à esquerda, por cima das origens. Devolve [topo, corpo que rola, pé fixo].
## `largura` 0 cobre a tela inteira.
func gaveta(pilha: Control, titulo: String, icone: Control = null, voltar: Callable = trocar_sub.bind("geral"), largura: float = LARGURA) -> Array:
	var pc := PanelContainer.new()
	var caixa := UIKit.card_box()
	caixa.shadow_color = Color(0, 0, 0, 0.22)
	caixa.shadow_size = 8
	pc.add_theme_stylebox_override("panel", caixa)
	if largura > 0.0:
		pc.custom_minimum_size.x = largura
		pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		# Da altura da janela, e não do fluxo: o botão do pé fica à vista.
		pc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pc.custom_minimum_size.y = _altura_da_gaveta()
		_gaveta = pc
	pilha.add_child(pc)
	var v := UIKit.vbox(10)
	pc.add_child(v)
	var topo := UIKit.hbox(10)
	var b := UIKit.button("←", voltar, "Voltar")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(36, 34)
	topo.add_child(b)
	if icone != null:
		topo.add_child(icone)
	var nome := UIKit.nome(titulo, 20)
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(nome)
	v.add_child(topo)
	_rolagem = ScrollContainer.new()
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rolagem.custom_minimum_size.y = LISTA_MINIMA
	v.add_child(_rolagem)
	# Quando a barra de rolagem aparece, os números se afastam dela.
	var margem := MarginContainer.new()
	margem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var barra := _rolagem.get_v_scroll_bar()
	barra.visibility_changed.connect(func(): margem.add_theme_constant_override("margin_right", 10 if barra.visible else 0))
	_rolagem.add_child(margem)
	var corpo := UIKit.vbox(10)
	margem.add_child(corpo)
	var pe := UIKit.vbox(8)
	v.add_child(pe)
	return [topo, corpo, pe]


## Botões que trocam o que está à vista dentro da gaveta: [[id, texto], ...].
func escolha(opcoes: Array, atual: String, ao_trocar: Callable) -> Control:
	var h := UIKit.hbox(6)
	for par in opcoes:
		var b := UIKit.button(par[1], ao_trocar.bind(par[0]))
		UIKit.opcao(b, par[0] == atual)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	return h


## Aluguel ou compra, no alto das duas gavetas de GPU.
func aluguel_ou_compra() -> Control:
	return escolha([["gpus", "Aluguel"], ["compra", "Compra"]], sub, trocar_sub)


func servico_de_dados() -> Control:
	return escolha([[SupplierSystem.STORAGE, "Armazenamento"], [SupplierSystem.PROCESSING, "Processamento"]], _dados.kind, func(id):
		_dados = _guardar if id == SupplierSystem.STORAGE else _tratar
		trocar_sub("dados"))


# --- Dados --------------------------------------------------------------------------

func _resumo_dos_dados() -> Control:
	var card := UIKit.vbox(6)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", FluxoCompute.Destino.caixa())
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(card)
	var topo := UIKit.hbox(12)
	topo.add_child(UIKit.heading("Dados", 14))
	topo.add_child(UIKit.spacer())
	var aviso := _aviso_dos_dados()
	if aviso != "":
		topo.add_child(UIKit.label("● " + aviso, 13, UIKit.WARN))
	topo.add_child(UIKit.muted("%s/mês" % UIKit.money_short(SupplierSystem.monthly_cost(sim)), 13))
	card.add_child(topo)
	var linha := UIKit.hbox(20)
	var tem := SupplierSystem.stored_btokens(sim)
	var cabe := float(SupplierSystem.cfg(sim).free_storage_btokens) + SupplierSystem.contracted(sim, SupplierSystem.STORAGE)
	linha.add_child(_medida("Espaço", "armazenamento", "%s de %s bi" % [UIKit.num(tem, 0), UIKit.num(cabe, 0)], tem, maxf(cabe, tem), [cabe] if tem > cabe else []))
	var q := DataSystem.avg_quality(sim)
	linha.add_child(_medida("Qualidade", "processamento_dados", UIKit.pct(q, 0), q, 1.0, []))
	var b := UIKit.button("Contratar", trocar_sub.bind("dados"))
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(b)
	card.add_child(linha)
	return pc


func _aviso_dos_dados() -> String:
	for c in sim.state.supply_contracts:
		if c.service == SupplierSystem.PROCESSING and SupplierSystem.processable(sim, c.supplier_id) <= 0.0:
			return "Processamento da %s sem uso" % SupplierSystem.get_def(sim, c.supplier_id).name
	var fora := SupplierSystem.storage_overflow(sim)
	return "%s bi sem contrato" % UIKit.num(fora, 0) if fora >= 1.0 else ""


func _medida(nome: String, termo: String, valor: String, v: float, maximo: float, metas: Array) -> Control:
	var caixa := UIKit.vbox(4)
	caixa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UIKit.hbox(8)
	h.add_child(Glossary.label(nome, termo))
	h.add_child(UIKit.spacer())
	h.add_child(UIKit.label(valor, 14))
	caixa.add_child(h)
	var barra := BarraMetas.new(v, maximo, metas)
	barra.custom_minimum_size.y = 12
	caixa.add_child(barra)
	return caixa
