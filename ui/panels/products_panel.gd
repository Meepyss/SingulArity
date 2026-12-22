extends GamePanel
## Produtos: projetos em andamento, rascunho do próximo, produtos no ar, chat e
## contratos enterprise.

## Largura do botão ou do motivo que impede aceitar um contrato: o texto quebra
## em linhas em vez de alargar a aba.
const LARGURA_MOTIVO := 120.0
## Nome comprido de cliente termina em reticências; inteiro, só na dica.
const LARGURA_CLIENTE := 210.0

## Projeto que o jogador está montando. Fica aqui porque a aba se refaz a cada
## ação e no fechamento do mês.
var _rascunho := {"opcao": "", "nome": "", "recursos": [], "ritmo": "normal", "pessoas": []}
var _andamento := {}   # id do projeto -> {barra, texto}
var _previsao: Label


func rebuild() -> void:
	# Fechar o mês não pode apagar o nome que está sendo digitado.
	var foco := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foco is LineEdit and is_ancestor_of(foco):
		return
	UIKit.clear(content)
	_andamento.clear()
	_previsao = null
	if sim == null:
		return
	content.add_child(_projetos().get_parent())
	content.add_child(_novo_projeto().get_parent())
	content.add_child(_produtos().get_parent())
	content.add_child(_chat_card().get_parent())
	content.add_child(_enterprise_card().get_parent())


func refresh_live() -> void:
	if sim == null:
		return
	for id in _andamento:
		var p := sim.state.find_by_id(sim.state.projects, id)
		if not p.is_empty() and is_instance_valid(_andamento[id].barra):
			_atualizar(p)


# --- Projetos ---------------------------------------------------------------------

func _projetos() -> VBoxContainer:
	var s := sim.state
	var box := Glossary.title(UIKit.card("Projetos em andamento (%d de %d)" % [s.projects.size(), int(ProjectSystem.cfg(sim).max_active)]), "projetos")
	box.add_child(UIKit.wrap("Quem entra num projeto deixa de produzir na equipe até a entrega. Gente a mais ajuda cada vez menos."))
	if s.projects.is_empty():
		box.add_child(UIKit.muted("Nenhum projeto agora.", 14))
	for p in s.projects:
		box.add_child(HSeparator.new())
		var topo := UIKit.hbox(12)
		topo.add_child(UIKit.label(p.name, 16))
		var barra := UIKit.progress(0.0, float(p.work))
		barra.size_flags_horizontal = SIZE_EXPAND_FILL
		barra.size_flags_vertical = SIZE_SHRINK_CENTER
		topo.add_child(barra)
		var texto := UIKit.label("", 14)
		topo.add_child(texto)
		topo.add_child(UIKit.button("Cancelar", func(): UIKit.confirm("Cancelar %s?" % p.name, "O trabalho feito até aqui se perde. As pessoas voltam para as equipes.",
			"Cancelar projeto", func(): UIKit.act(sim.cancel_project(p.id)))))
		box.add_child(topo)
		_andamento[p.id] = {"barra": barra, "texto": texto}
		_atualizar(p)
		var gente := HFlowContainer.new()
		gente.add_theme_constant_override("h_separation", 6)
		for e in ProjectSystem.squad(sim, p.id):
			gente.add_child(UIKit.button("%s · %d  ×" % [e.name, int(ProjectSystem.fit(sim, e))], func(): UIKit.act(sim.assign_project(e.id, "")), "Devolver à equipe %s" % TeamSystem.team_name(sim, e.team)))
		var livres := _livres()
		if not livres.is_empty():
			var opcoes := [["Adicionar pessoa…", ""]]
			opcoes.append_array(livres.map(func(e): return [_rotulo(e), e.id]))
			gente.add_child(UIKit.option(opcoes, 0, func(uid): UIKit.act(sim.assign_project(uid, p.id) if uid != "" else "")))
		box.add_child(gente)
	return box


func _atualizar(p: Dictionary) -> void:
	var dias := ProjectSystem.eta_days(sim, p)
	_andamento[p.id].barra.value = float(p.done)
	_andamento[p.id].texto.text = "%s · %s" % ["parado, sem ninguém" if dias < 0 else "faltam %s" % UIKit.days(dias),
		"ritmo %s" % str(ProjectSystem.cfg(sim).paces[p.pace].name).to_lower() if p.kind == "interno" or dias < 0 else "qualidade prevista %d" % int(ProjectSystem.expected_quality(sim, p))]


## Quem pode entrar num projeto agora, do mais apto ao menos.
func _livres() -> Array:
	var out := sim.state.employees.filter(func(e): return e.get("project", "") == "" and ProjectSystem.assign_block_reason(sim, e) == "")
	out.sort_custom(func(a, b): return ProjectSystem.fit(sim, a) > ProjectSystem.fit(sim, b))
	return out


func _rotulo(e: Dictionary) -> String:
	return "%s · aptidão %d · %s" % [e.name, int(ProjectSystem.fit(sim, e)), TeamSystem.team_name(sim, e.team)]


## O que dá para começar agora: [[texto, "tipo:alvo"]].
func _opcoes() -> Array:
	var out := []
	for t in ProjectSystem.available_types(sim):
		if ProjectSystem.start_block_reason(sim, "novo", t.id) == "":
			out.append(["Produto novo: %s" % t.name, "novo:" + t.id])
	for p in ProjectSystem.live(sim):
		if ProjectSystem.start_block_reason(sim, "versao", p.id) == "":
			out.append(["Versão %d de %s" % [int(p.version) + 1, p.name], "versao:" + p.id])
	for i in sim.data.get_all("internal_project"):
		if ProjectSystem.start_block_reason(sim, "interno", i.id) == "":
			out.append(["Para o lab: %s" % i.name, "interno:" + i.id])
	return out


func _novo_projeto() -> VBoxContainer:
	var box := UIKit.card("Novo projeto")
	var opcoes := _opcoes()
	if opcoes.is_empty():
		box.add_child(UIKit.muted("O lab já toca projetos demais. Entregue ou cancele um antes." if sim.state.projects.size() >= int(ProjectSystem.cfg(sim).max_active) else "Nada novo para começar agora.", 14))
		return box
	var ids := opcoes.map(func(o): return o[1])
	if not _rascunho.opcao in ids:
		_escolher(ids[0])
	var livres := _livres().map(func(e): return e.id)
	_rascunho.pessoas = _rascunho.pessoas.filter(func(id): return id in livres)
	var kind: String = _rascunho.opcao.get_slice(":", 0)
	var alvo: String = _rascunho.opcao.get_slice(":", 1)
	var linha := UIKit.hbox(10)
	linha.add_child(UIKit.option(opcoes, ids.find(_rascunho.opcao), func(id): _escolher(id); rebuild()))
	if kind == "novo":
		var nome := LineEdit.new()
		nome.text = _rascunho.nome
		nome.placeholder_text = ProjectSystem.suggested_name(sim, alvo)
		nome.max_length = int(ProjectSystem.cfg(sim).name_max_length)
		nome.custom_minimum_size.x = 260
		nome.tooltip_text = "Nome do produto"
		nome.text_changed.connect(func(t): _rascunho.nome = t)
		nome.text_submitted.connect(func(_t): nome.release_focus())
		linha.add_child(nome)
	var ritmos: Dictionary = ProjectSystem.cfg(sim).paces
	linha.add_child(UIKit.option(ritmos.keys().map(func(r): return ["%s (trabalho ×%s, qualidade %+d)" % [ritmos[r].name, UIKit.num(ritmos[r].work, 2), int(ritmos[r].quality)], r]),
		ritmos.keys().find(_rascunho.ritmo), func(r): _rascunho.ritmo = r; _prever()))
	box.add_child(linha)
	box.add_child(UIKit.wrap(_descricao(kind, alvo), 14))
	if kind != "interno":
		box.add_child(Glossary.label("Recursos (até %d)" % int(ProjectSystem.cfg(sim).max_features), "recursos_produto", 13))
		var grade := GridContainer.new()
		grade.columns = 2
		grade.add_theme_constant_override("h_separation", 24)
		for f in ProjectSystem.available_features(sim):
			var c := CheckBox.new()
			c.text = f.name
			c.button_pressed = f.id in _rascunho.recursos
			c.toggled.connect(func(ligado): _marcar(_rascunho.recursos, f.id, ligado, int(ProjectSystem.cfg(sim).max_features), c))
			grade.add_child(c)
			grade.add_child(UIKit.muted("Ganha: %s · Paga: %s" % [str(f.gains).to_lower(), str(f.pays).to_lower()], 13))
		box.add_child(grade)
	box.add_child(UIKit.muted("Quem vai fazer", 13))
	if livres.is_empty():
		box.add_child(UIKit.wrap("Ninguém livre: contrate, dê uma equipe a alguém ou devolva gente de outro projeto. Líderes não entram.", 13, UIKit.WARN))
	var gente := GridContainer.new()
	gente.columns = 2
	gente.add_theme_constant_override("h_separation", 24)
	for e in _livres():
		var c := CheckBox.new()
		c.text = _rotulo(e)
		c.button_pressed = e.id in _rascunho.pessoas
		c.toggled.connect(func(ligado): _marcar(_rascunho.pessoas, e.id, ligado, 99, c))
		gente.add_child(c)
	box.add_child(gente)
	var fim := UIKit.hbox(12)
	fim.add_child(UIKit.button("Começar projeto", _comecar))
	_previsao = UIKit.label("", 14)
	fim.add_child(_previsao)
	box.add_child(fim)
	_prever()
	return box


func _escolher(opcao: String) -> void:
	_rascunho.opcao = opcao
	_rascunho.nome = ""
	_rascunho.recursos = []
	if opcao.begins_with("versao:"):
		_rascunho.recursos = sim.state.find_by_id(sim.state.products, opcao.get_slice(":", 1)).features.duplicate()


func _marcar(lista: Array, id: String, ligado: bool, maximo: int, caixa: CheckBox) -> void:
	if not ligado:
		lista.erase(id)
	elif lista.size() >= maximo:
		caixa.set_pressed_no_signal(false)
	elif not id in lista:
		lista.append(id)
	_prever()


func _descricao(kind: String, alvo: String) -> String:
	if kind == "interno":
		var i := sim.data.get_item("internal_project", alvo)
		return str(i.description) + (" Nível atual: %d de %d." % [ProjectSystem.level(sim, alvo), int(i.max_level)] if int(i.max_level) > 0 else "")
	var t := sim.data.get_item("product_type", alvo if kind == "novo" else str(sim.state.find_by_id(sim.state.products, alvo).type))
	var foco := "" if str(t.focus) == "" else " Prefere modelo com foco em %s." % str(sim.data.get_item("model_focus", t.focus).name).to_lower()
	if kind == "versao":
		return "Renova a qualidade e zera o envelhecimento. Só recurso novo soma trabalho; tirar é grátis.%s" % foco
	return "%s Precisa de modelo com capacidade %d para lançar. Lançar custa %s, e manter, %s por mês.%s" % [t.description, int(t.min_capability),
		UIKit.money_short(t.launch_cost), UIKit.money_short(t.monthly_fixed), foco]


func _comecar() -> void:
	var spec := {"kind": _rascunho.opcao.get_slice(":", 0), "target": _rascunho.opcao.get_slice(":", 1), "name": _rascunho.nome,
		"features": _rascunho.recursos, "pace": _rascunho.ritmo, "people": _rascunho.pessoas}
	# O campo de nome com o foco seguraria a aba no rascunho antigo.
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit and is_ancestor_of(foco):
		foco.release_focus()
	if UIKit.act(sim.start_project(spec)):
		_rascunho.pessoas = []
		_rascunho.opcao = ""


## Prazo e qualidade do rascunho, com a mesma conta do projeto de verdade.
func _prever() -> void:
	if _previsao == null:
		return
	var trabalho := ProjectSystem.work_for(sim, _rascunho.opcao.get_slice(":", 0), _rascunho.opcao.get_slice(":", 1), _rascunho.recursos, _rascunho.ritmo)
	if _rascunho.pessoas.is_empty():
		_previsao.text = "Escolha quem vai fazer para ver o prazo."
		return
	var gente: Array = _rascunho.pessoas.map(func(id): return sim.state.find_by_id(sim.state.employees, id))
	var conta := ProjectSystem.forecast(sim, {"kind": _rascunho.opcao.get_slice(":", 0), "target": _rascunho.opcao.get_slice(":", 1), "pace": _rascunho.ritmo}, trabalho, gente)
	_previsao.text = "Pronto em cerca de %s" % UIKit.days(conta.days)
	if not _rascunho.opcao.begins_with("interno:"):
		_previsao.text += " · qualidade %d" % int(conta.quality)


# --- Produtos ---------------------------------------------------------------------

func _produtos() -> VBoxContainer:
	var box := Glossary.title(UIKit.card("Seus produtos"), "produtos_lab")
	if sim.state.products.is_empty():
		box.add_child(UIKit.wrap("Nenhum ainda. O primeiro que faz sentido é o tradutor, a partir de 2018. Cada produto vira uma assinatura mensal e usa o compute de inferência antes da API."))
	for p in sim.state.products:
		box.add_child(HSeparator.new())
		_produto(box, p)
	return box


func _produto(box: VBoxContainer, p: Dictionary) -> void:
	var t := ProjectSystem.type_of(sim, p)
	var no_ar: bool = p.launched != ""
	var topo := UIKit.hbox(12)
	topo.add_child(UIKit.label("%s %s" % [p.name, "" if int(p.version) == 1 else str(int(p.version))], 16))
	topo.add_child(UIKit.muted("%s · qualidade %d%s" % [t.name, int(p.quality), "" if p.features.is_empty() else " · " + ", ".join(p.features.map(func(f): return str(sim.data.get_item("product_feature", f).name).to_lower()))], 13))
	topo.add_child(UIKit.spacer())
	topo.add_child(UIKit.button("Encerrar", func(): UIKit.confirm("Encerrar %s?" % p.name, "O produto sai do ar de vez. Se já tem usuários, a reputação pública cai.",
		"Encerrar", func(): UIKit.act(sim.retire_product(p.id)))))
	box.add_child(topo)
	var preco := float(p.price)
	var passo := 1.0 if float(t.reference_price) < 20.0 else 5.0
	var linha := UIKit.hbox(8)
	linha.add_child(UIKit.label("$%s/mês" % UIKit.num(preco, 1)))
	linha.add_child(UIKit.button("-$%d" % int(passo), func(): UIKit.act(sim.set_product_price(p.id, maxf(1.0, preco - passo)))))
	linha.add_child(UIKit.button("+$%d" % int(passo), func(): UIKit.act(sim.set_product_price(p.id, preco + passo))))
	linha.add_child(UIKit.muted("referência $%s" % UIKit.num(float(t.reference_price), 0), 13))
	var alvo := ProjectSystem.target_users(sim, p, preco, sim.clock.date)
	if no_ar:
		linha.add_child(UIKit.label("%s usuários (alvo %s) · receita ~%s/mês" % [UIKit.big(float(p.users)), UIKit.big(alvo),
			UIKit.money_short(float(p.users) * ProjectSystem.revenue_per_user(sim, p, preco))], 14))
	else:
		var porque := ProjectSystem.launch_block_reason(sim, p)
		var b := UIKit.button("Lançar (%s)" % UIKit.money_short(t.launch_cost), func(): UIKit.act(sim.launch_product(p.id, preco)), "Depois, custa %s por mês para manter." % UIKit.money(int(t.monthly_fixed)))
		b.disabled = porque != ""
		linha.add_child(b)
		linha.add_child(UIKit.muted(porque if porque != "" else "caminha para %s usuários" % UIKit.big(alvo), 13))
	box.add_child(linha)
	var gap := ProjectSystem.model_gap(sim, p)
	if no_ar and gap != "":
		box.add_child(UIKit.wrap("Perdendo usuários: %s." % gap, 13, UIKit.BAD))
	elif no_ar and float(p.served) < 1.0:
		box.add_child(UIKit.wrap("Só %s dos pedidos atendidos: falta compute de inferência." % UIKit.pct(float(p.served), 0), 13, UIKit.WARN))
	var partes := ProjectSystem.appeal_parts(sim, p, preco).filter(func(x): return absf(x.value) >= 0.05)
	box.add_child(UIKit.wrap("Atração: " + (" · ".join(partes.map(func(x): return "%s %s" % [str(x.text).to_lower(), ("+" if x.value > 0.0 else "") + UIKit.num(x.value, 1)])) if not partes.is_empty() else "neutra"), 13))


# --- Chat e contratos -------------------------------------------------------------

## Chat para consumidor: lançar, preço da assinatura e usuários.
func _chat_card() -> VBoxContainer:
	var s := sim.state
	var c := ProductSystem.cfg(sim)
	var box := UIKit.card("Produto: chat para consumidor")
	box.add_child(UIKit.wrap("Assinatura mensal para o público. Os usuários vêm com capacidade acima dos rivais, holofote e reputação pública, e cada um consome compute de inferência antes da API. Sem compute para todos, parte cancela."))
	var row := UIKit.hbox(12)
	if not s.chat.get("launched", false):
		var why := ProductSystem.chat_block_reason(sim)
		row.add_child(UIKit.button("Lançar chat ($%s/mês)" % UIKit.num(float(c.chat_reference_price), 0),
			func(): UIKit.act(sim.launch_chat(float(c.chat_reference_price))),
			"Custa %s para lançar e %s por mês de operação." % [UIKit.money(int(c.chat_launch_cost)), UIKit.money(int(c.chat_monthly_fixed))]))
		if why != "":
			row.add_child(UIKit.muted(why, 14))
	else:
		var price := float(s.chat.price)
		row.add_child(UIKit.label("Assinatura: $%s/mês" % UIKit.num(price, 1)))
		row.add_child(UIKit.button("-$5", func(): UIKit.act(sim.set_chat_price(maxf(5.0, price - 5.0)))))
		row.add_child(UIKit.button("+$5", func(): UIKit.act(sim.set_chat_price(price + 5.0))))
		box.add_child(row)
		var target := ProductSystem.chat_target(sim, sim.clock.date, price)
		box.add_child(UIKit.wrap("%s usuários (alvo hoje: %s) · atendidos %s · receita ~%s/mês" % [
			UIKit.big(float(s.chat.users)), UIKit.big(target), UIKit.pct(float(s.chat.get("served", 1.0)), 0),
			UIKit.money_short(float(s.chat.users) * price)], 14, UIKit.TEXT))
		return box
	box.add_child(row)
	return box


## Contratos enterprise abertos e ativos, mais o ecossistema de apps da API.
func _enterprise_card() -> VBoxContainer:
	var s := sim.state
	var box := UIKit.card("Produto: contratos enterprise e apps")
	box.add_child(UIKit.wrap("Clientes grandes pagam todo mês, mas exigem capacidade, segurança e às vezes um foco de modelo. Se o modelo na API deixar de cumprir, sair do ar ou faltar compute, o contrato cai com multa e reputação."))
	if s.enterprise_offers.is_empty():
		box.add_child(UIKit.muted("Nenhuma proposta aberta.", 14))
	else:
		var rows := []
		for o in s.enterprise_offers:
			var gap := ProductSystem.requirement_gap(sim, o)
			var after := ProductSystem.served_after(sim, float(o.tokens_m))
			var risk := after < float(ProductSystem.cfg(sim).enterprise_min_served)
			var act: Control = UIKit.button("Aceitar", func(): UIKit.act(sim.accept_enterprise(o.id)),
				"Com este contrato, chat e contratos teriam %s do compute que pedem. Abaixo de %s, contratos caem com multa." % [
				UIKit.pct(after, 0), UIKit.pct(float(ProductSystem.cfg(sim).enterprise_min_served), 0)]) if gap == "" else UIKit.wrap(gap, 13)
			act.custom_minimum_size.x = LARGURA_MOTIVO
			var cliente := UIKit.label(o.name)
			cliente.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cliente.custom_minimum_size.x = LARGURA_CLIENTE
			cliente.tooltip_text = o.name
			cliente.mouse_filter = MOUSE_FILTER_PASS
			rows.append([cliente, "%d / %d" % [int(o.min_capability), int(o.min_safety)], str(sim.data.get_item("model_focus", str(o.get("focus", ""))).get("name", "—")),
				UIKit.money_short(o.monthly_value), "%d meses" % int(o.months), UIKit.money_short(o.penalty),
				UIKit.label("%s · %s" % [UIKit.tokens(float(o.tokens_m)), UIKit.pct(after, 0)], 0, UIKit.BAD if risk else UIKit.TEXT), UIKit.date_br(o.expires), act,
				UIKit.button("Recusar", func(): UIKit.act(sim.decline_enterprise(o.id)))])
		box.add_child(UIKit.table(["Proposta", "Cap. / seg.", "Foco", "Por mês", "Prazo", "Multa", "Consumo · atende", "Vale até", "", ""], rows))
	if not s.enterprise_contracts.is_empty():
		var rows := []
		for k in s.enterprise_contracts:
			var gap := ProductSystem.requirement_gap(sim, k)
			rows.append([k.name, UIKit.money_short(k.monthly_value), "%d meses" % int(k.months_left),
				UIKit.label("em dia" if gap == "" else "em risco: " + gap, 0, UIKit.GOOD if gap == "" else UIKit.BAD)])
		box.add_child(UIKit.table(["Contrato ativo", "Por mês", "Faltam", "Situação"], rows))
	box.add_child(UIKit.muted("Inferência: %s por mês, %s reservados para chat e contratos (atendidos %s)." % [
		UIKit.tokens(MarketSystem.player_capacity(sim, s.active_model())), UIKit.tokens(ProductSystem.reserved_tokens(sim)),
		UIKit.pct(ProductSystem.served_fraction(sim), 0)], 14))
	box.add_child(UIKit.wrap("Apps sobre a sua API: %s (mais share e preço menor atraem desenvolvedores; cada app deixa a API mais atraente)" % UIKit.num(float(s.api_apps), 0), 14, UIKit.TEXT))
	return box
