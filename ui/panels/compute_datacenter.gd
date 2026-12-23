class_name ComputeDatacenter
extends RefCounted
## Datacenter próprio: a gaveta resume o hardware e leva à compra, aos lugares e
## à energia. A planta de cada prédio é montada no campus (Construir, aba
## Datacenter); aqui se compra já montado.

var painel: GamePanel
var _lugar := SiteSystem.HOME


func _init(p_painel: GamePanel) -> void:
	painel = p_painel


func montar(pilha: Control) -> void:
	var sim := painel.sim
	var partes: Array = painel.gaveta(pilha, "Datacenter próprio")
	var corpo: VBoxContainer = partes[1]
	corpo.add_child(ListaEscolha.par("Funcionando", "%s PFLOPS" % UIKit.num(InfraSystem.owned_pflops(sim)), UIKit.TEXT, true))
	var usa := InfraSystem.power_used(sim)
	var cabe := InfraSystem.power_capacity(sim)
	corpo.add_child(ListaEscolha.par("Energia em uso", "%s de %s kW" % [UIKit.num(usa, 0), UIKit.num(cabe, 0)] if cabe > 0.0 else "nenhum prédio pronto"))
	var barra := BarraMetas.new(usa, maxf(cabe, 1.0))
	barra.custom_minimum_size.y = 12
	corpo.add_child(barra)
	corpo.add_child(ListaEscolha.par("Operação por mês", UIKit.money_short(InfraSystem.monthly_operating(sim))))
	corpo.add_child(ListaEscolha.par("Perda de valor por mês", UIKit.money_short(InfraSystem.depreciation(sim))))
	if not sim.state.owned_gpus.is_empty():
		corpo.add_child(ListaEscolha.trecho("GPUs do lab"))
		corpo.add_child(_minhas_gpus())
	var pe := UIKit.hbox(8)
	for par in [["Lugares e prédios", "lugares"], ["Energia e manutenção", "energia"]]:
		var b := UIKit.button(par[0], painel.trocar_sub.bind(par[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pe.add_child(b)
	partes[2].add_child(pe)
	partes[2].add_child(UIKit.principal(UIKit.button("Comprar GPUs", painel.trocar_sub.bind("compra"))))


## Cinco fotos lado a lado pedem a tela inteira.
func montar_lugares(pilha: Control) -> void:
	Lugares.montar(painel.sim, painel.gaveta(pilha, "Lugares e prédios", null, _voltar, 0.0)[1], _lugar, func(id):
		_lugar = id
		painel.rebuild())


func montar_energia(pilha: Control) -> void:
	var corpo: VBoxContainer = painel.gaveta(pilha, "Energia e manutenção", null, _voltar, 720.0)[1]
	corpo.add_child(_energia())
	corpo.add_child(Obras.manutencao(painel.sim))


## Sem prédio não há gaveta do datacenter: volta para o fluxo.
func _voltar() -> void:
	painel.trocar_sub("geral" if painel.sim.state.datacenters.is_empty() else "datacenter")


func _minhas_gpus() -> Control:
	var sim := painel.sim
	var rows := []
	for lot in sim.state.owned_gpus:
		var lid: String = lot.id
		rows.append(["%d x %s" % [int(lot.qty), _geracao(lot.gpu_id)], "em uso" if RackSystem.has_arrived(sim, lot) else "chega em %s" % UIKit.month_br(str(lot.arrives).left(7)),
			UIKit.money_short(InfraSystem.resale_value(sim, lot)), UIKit.button("Vender 1", _vender.bind(lid), "Comprada em %s" % UIKit.date_br(lot.bought))])
	return UIKit.table(["GPUs", "Situação", "Revenda", ""], rows)


## No dia da compra volta tudo, então desfazer é um clique. Depois se perde
## dinheiro, e a venda pergunta antes.
func _vender(lote: String) -> void:
	var sim := painel.sim
	var lot := sim.state.find_by_id(sim.state.owned_gpus, lote)
	var volta := InfraSystem.resale_value(sim, lot)
	var vender := func(): UIKit.act(sim.sell_gpus(lote, 1))
	if volta >= int(lot.unit_price):
		vender.call()
		return
	UIKit.confirm("Vender uma %s?" % _geracao(lot.gpu_id), "Ela custou %s e volta %s para o caixa. O lab perde %s PFLOPS." % [
		UIKit.money(lot.unit_price), UIKit.money(volta), UIKit.num(float(lot.pflops_each))], "Vender", vender)


func _geracao(gpu_id: String) -> String:
	return SupplierSystem.short_gpu(painel.sim.data.get_item("gpu", gpu_id))


func _energia() -> Control:
	var sim := painel.sim
	var card := UIKit.card("Contrato de energia")
	card.add_child(ListaEscolha.par("Preço de hoje", "%s por MWh" % UIKit.money(int(InfraSystem.energy_price(sim)))))
	var ate := str(sim.state.energy.get("until", ""))
	if ate != "":
		card.add_child(ListaEscolha.par("Contrato até", UIKit.date_br(ate)))
	for e in sim.data.get_all("energy_contract"):
		var eid: String = e.id
		var atual := eid == str(sim.state.energy.get("contract_id", "spot"))
		var h := UIKit.hbox(12)
		var b := UIKit.button("Em vigor" if atual else "Assinar", func(): UIKit.act(sim.sign_energy_contract(eid)))
		b.custom_minimum_size.x = 100
		b.disabled = atual
		h.add_child(b)
		var nome := UIKit.label(e.name, 14)
		nome.custom_minimum_size.x = 150
		h.add_child(nome)
		var d := UIKit.wrap(e.description, 14)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(d)
		card.add_child(h)
	return card.get_parent()
