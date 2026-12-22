class_name Equipes
extends RefCounted
## Partes de tela das equipes, usadas na aba Pessoas e no card da pessoa:
## uma ficha por equipe, as relações e o perfil de cada um.

const RELACOES := [[45.0, "grandes parceiros"], [15.0, "se dão bem"], [-15.0, "indiferentes"], [-35.0, "se estranham"]]


## Relação em palavras. O número sozinho não diz se 20 é bom.
static func relacao(valor: float) -> String:
	for r in RELACOES:
		if valor >= r[0]:
			return r[1]
	return "em conflito"


static func cor_relacao(valor: float) -> Color:
	return UIKit.GOOD if valor >= 15.0 else (UIKit.TEXT if valor > -15.0 else (UIKit.WARN if valor > -35.0 else UIKit.BAD))


## As equipes lado a lado.
static func fichas(sim: Simulation) -> Control:
	var linha := UIKit.hbox(12)
	for id in TeamSystem.IDS:
		var ficha := _ficha(sim, id).get_parent()
		ficha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		linha.add_child(ficha)
	return linha


static func _ficha(sim: Simulation, id: String) -> VBoxContainer:
	var gente := PeopleSystem.team(sim, id)
	var funcao: String = PeopleSystem.TEAM_NAMES[id]
	var caixa := UIKit.card("%s · %d" % [funcao, gente.size()])
	var nome := LineEdit.new()
	nome.text = TeamSystem.team_name(sim, id)
	nome.max_length = int(TeamSystem.cfg(sim).name_max_length)
	nome.tooltip_text = "Nome da equipe. Enter confirma."
	var renomear := func():
		if nome.text.strip_edges() != TeamSystem.team_name(sim, id):
			UIKit.act(sim.rename_team(id, nome.text))
	nome.text_submitted.connect(func(_t): nome.release_focus())
	nome.focus_exited.connect(renomear)
	caixa.add_child(nome)

	var lider := TeamSystem.leader_of(sim, id)
	var ordem := gente.duplicate()
	ordem.sort_custom(func(a, b): return int(a.leadership) > int(b.leadership))
	var opcoes := [["Sem líder", ""]]
	opcoes.append_array(ordem.map(func(e): return ["%s (liderança %d)" % [e.name, int(e.leadership)], e.id]))
	var escolhido := 0
	for i in opcoes.size():
		if opcoes[i][1] == lider.get("id", ""):
			escolhido = i
	caixa.add_child(Glossary.label("Líder", "lider_equipe", 13))
	caixa.add_child(_larga(UIKit.option(opcoes, escolhido, func(uid): UIKit.act(sim.set_team_leader(id, uid)))))
	caixa.add_child(UIKit.wrap(_texto_lider(sim, id, lider, gente.size()), 12))

	var focos := TeamSystem.focuses_for(sim, id)
	var foco := TeamSystem.focus_of(sim, id)
	var troca := UIKit.option(focos.map(func(f): return [f.name, f.id]), focos.find(foco), func(f): UIKit.act(sim.set_team_focus(id, f)))
	for i in focos.size():
		troca.set_item_tooltip(i, "Ganha: %s\nPaga: %s" % [focos[i].gains, focos[i].pays])
	troca.set_meta("equipe", id)
	_prazo_do_foco(sim, troca)
	caixa.add_child(Glossary.label("Foco", "foco_equipe", 13))
	caixa.add_child(_larga(troca))
	if foco.get("id", "") != TeamSystem.DEFAULT_FOCUS:
		caixa.add_child(UIKit.wrap("Ganha: %s." % foco.gains, 12, UIKit.GOOD))
		caixa.add_child(UIKit.wrap("Paga: %s." % foco.pays, 12, UIKit.WARN))
	if id == "safety":
		_revisao(sim, caixa)
	elif AutomationSystem.is_visible(sim):
		_autonomia(sim, id, caixa)
	if not gente.is_empty():
		var media: float = gente.reduce(func(soma, e): return soma + float(e.get("teamwork", 1.0)), 0.0) / gente.size()
		caixa.add_child(UIKit.wrap("Trabalho em equipe: %s" % _sinal(media - 1.0), 14, UIKit.GOOD if media >= 1.0 else UIKit.WARN))
	return caixa


## Quanto do trabalho a equipe entrega ao modelo da casa.
static func _autonomia(sim: Simulation, id: String, caixa: VBoxContainer) -> void:
	var nivel := AutomationSystem.level_of(sim, id)
	var opcoes := [["Só gente", 0]]
	opcoes.append_array(AutomationSystem.phases(sim).map(func(p): return [p.name, int(p.level)]))
	var troca := UIKit.option(opcoes, nivel, func(n): UIKit.act(sim.set_autonomy(id, n)))
	for i in range(1, opcoes.size()):
		var falta := AutomationSystem.level_block_reason(sim, id, opcoes[i][1])
		troca.set_item_disabled(i, falta != "")
		if falta != "":
			troca.set_item_tooltip(i, falta)
			continue
		var p := AutomationSystem.phase(sim, opcoes[i][1])
		var sozinha: bool = AutomationSystem.uses_stations(sim, opcoes[i][1])
		var previsto := AutomationSystem.forecast(sim, id, opcoes[i][1])
		troca.set_item_tooltip(i, "%s\nGanha: produção %sx.\nPaga: %s PFLOPS de compute interno, %s, e as pessoas aprendem %d%% menos.%s" % [
			p.description, UIKit.num(previsto.mult), UIKit.num(previsto.need), _texto_erro(id, previsto.error), int(roundf(-float(p.learning) * 100.0)),
			"\nSem revisão da equipe de Segurança, o lab deixa de saber o quanto os próprios modelos são seguros." if float(p.gap) > 0.0 else ""]
			+ ("\nCada estação de agentes soma postos à equipe." if sozinha else ""))
	caixa.add_child(Glossary.label("Autonomia", "autonomia", 13))
	caixa.add_child(_larga(troca))
	if nivel == 0:
		var proxima := AutomationSystem.level_block_reason(sim, id, 1)
		if proxima != "":
			caixa.add_child(UIKit.wrap(proxima, 12))
		return
	if AutomationSystem.uses_stations(sim, nivel):
		_estacoes(sim, id, caixa)
	if not AutomationSystem.staffed(sim, id):
		return
	var feito := AutomationSystem.work_of(sim, id)
	caixa.add_child(UIKit.wrap("O modelo faz %s do trabalho: produção %sx." % [UIKit.pct(feito, 0), UIKit.num(AutomationSystem.output_mult(sim, id), 2)], 12, UIKit.GOOD))
	caixa.add_child(UIKit.wrap("Paga: %s." % _texto_erro(id, AutomationSystem.error_points(sim, id)), 12, UIKit.WARN))
	if feito < AutomationSystem.target_work(sim, id) - 0.005:
		caixa.add_child(UIKit.wrap("A equipe ainda está se adaptando: vai até %s." % UIKit.pct(AutomationSystem.target_work(sim, id), 0), 12))


## Postos de agentes da equipe autônoma e quem os acompanha.
static func _estacoes(sim: Simulation, id: String, caixa: VBoxContainer) -> void:
	var gente := PeopleSystem.team(sim, id).size()
	var postos := AutomationSystem.posts(sim, id)
	var sozinhos := AutomationSystem.alone(sim, id, AutomationSystem.level_of(sim, id))
	caixa.add_child(Glossary.label("Estações de agentes", "estacao_agentes", 13))
	var texto := "Nenhum posto ainda."
	if postos > 0 and gente == 0:
		texto = "%d postos, e ninguém por perto." % postos
	elif postos > 0:
		texto = "%d postos: %d acompanhados e %d sozinhos." % [postos, postos - sozinhos, sozinhos]
	caixa.add_child(UIKit.wrap(texto, 12, UIKit.WARN if sozinhos > 0 else UIKit.MUTED))
	if sozinhos > 0:
		caixa.add_child(UIKit.wrap("Posto sozinho rende mais, gasta %dx o compute, erra mais e abre mais lacuna de segurança." % int(AutomationSystem.cfg(sim).alone_tokens), 12, UIKit.WARN))
	var porque := CampusSystem.station_block_reason(sim)
	var def := sim.data.get_item("campus_item", CampusSystem.STATION)
	var b := UIKit.button("Mais uma (%s)" % UIKit.money_short(int(def.price)), func(): UIKit.act(sim.add_station(id)),
		porque if porque != "" else "Soma %d postos à equipe e vai para o primeiro lugar livre do escritório. Cada pessoa acompanha até %d postos. Para vender ou trocar de equipe, clique nela no campus." % [int(def.agents), int(AutomationSystem.cfg(sim).span)])
	b.disabled = porque != ""
	b.clip_text = true
	caixa.add_child(b)


## O que a equipe de Segurança dá conta de revisar e a auditoria em andamento.
static func _revisao(sim: Simulation, caixa: VBoxContainer) -> void:
	caixa.add_child(Glossary.label("Revisão", "revisao", 13))
	var pedido := AuditSystem.need(sim)
	if PeopleSystem.available(sim, "safety").is_empty():
		caixa.add_child(UIKit.wrap("Ninguém confere o trabalho dos modelos." if pedido > 0.0 else "Confere o trabalho dos modelos, audita e melhora o red teaming.", 12, UIKit.WARN if pedido > 0.0 else UIKit.MUTED))
		return
	if pedido > 0.0:
		var cobre := AuditSystem.coverage(sim)
		caixa.add_child(UIKit.wrap("Confere %s do trabalho dos modelos." % UIKit.pct(cobre, 0), 12, UIKit.GOOD if cobre >= 1.0 else UIKit.WARN))
		if AuditSystem.at_risk(sim):
			var muda := AuditSystem.gap_change(sim)
			caixa.add_child(UIKit.wrap("A lacuna de segurança do lab está crescendo." if muda > 0.0 else "A lacuna de segurança do lab não cresce.", 12, UIKit.WARN if muda > 0.0 else UIKit.GOOD))
	else:
		caixa.add_child(UIKit.wrap("Nenhum trabalho de modelo para conferir.", 12))
	caixa.add_child(UIKit.wrap("Red teaming rende %s a mais." % UIKit.pct(AuditSystem.red_team_mult(sim) - 1.0, 0), 12, UIKit.GOOD))
	var a := AuditSystem.current_audit(sim)
	if not a.is_empty():
		caixa.add_child(UIKit.wrap("Audita %s: faltam %s." % [sim.state.get_model(str(a.model_id)).get("name", "um modelo"), UIKit.days(AuditSystem.audit_days(sim))], 12))


## Segurança como o jogador a conhece: um número, ou uma faixa se há trabalho
## de modelos que ninguém conferiu.
static func texto_seguranca(sim: Simulation, m: Dictionary, casas: int = 1) -> String:
	var faixa := AuditSystem.safety_range(sim, m)
	return UIKit.num(faixa[1], casas) if faixa[0] == faixa[1] else "%s a %s" % [UIKit.num(faixa[0], 0), UIKit.num(faixa[1], 0)]


static func _texto_erro(id: String, pontos: float) -> String:
	var onde: String = {"research": "de chance de a pesquisa dar certo", "training": "de segurança nos modelos novos", "product": "de aptidão nos projetos"}[id]
	return "%s pontos a menos %s" % [UIKit.num(pontos), onde]


## Escolha do modelo que trabalha no lab e o compute reservado a ele.
static func modelo_da_casa(sim: Simulation) -> VBoxContainer:
	var caixa := Glossary.title(UIKit.card("Modelo da casa"), "modelo_da_casa")
	caixa.add_child(UIKit.wrap("Um modelo seu pode trabalhar com as equipes, mesmo antes de ser lançado. Capacidade libera mais autonomia, segurança evita erros e um modelo barato de servir gasta menos compute. Depois, escolha a autonomia de cada equipe."))
	var modelos := AutomationSystem.usable_models(sim)
	modelos.sort_custom(func(a, b): return a.capability > b.capability)
	var atual := AutomationSystem.model(sim)
	var opcoes := [["Nenhum", ""]]
	opcoes.append_array(modelos.map(func(m): return ["%s%s · capacidade %d · segurança %s · custo de inferência %s" % [
		m.name, "" if m.launched else " (não lançado)", int(m.capability), texto_seguranca(sim, m, 0), UIKit.num(float(m.inference_cost))], m.id]))
	caixa.add_child(UIKit.option(opcoes, modelos.find(atual) + 1 if not atual.is_empty() else 0, func(id): UIKit.act(sim.set_house_model(id))))
	var pedido := AutomationSystem.compute_need(sim)
	if pedido <= 0.0:
		return caixa
	var linha := UIKit.hbox(12)
	var cobre := AutomationSystem.coverage(sim)
	linha.add_child(UIKit.label("Compute interno: %s de %s PFLOPS pedidos (%s)" % [UIKit.num(ComputeSystem.internal_pflops(sim)), UIKit.num(pedido), UIKit.pct(cobre, 0)], 14,
		UIKit.GOOD if cobre >= 1.0 else UIKit.WARN))
	linha.add_child(botao_reserva(sim))
	caixa.add_child(linha)
	return caixa


## Ajusta a fatia interna ao que as equipes pedem.
static func botao_reserva(sim: Simulation) -> Button:
	var fatia := AutomationSystem.share_needed(sim)
	var b := UIKit.button("Reservar %s do compute" % UIKit.pct(fatia, 0), func(): UIKit.act(sim.set_internal_share(fatia)),
		"Sai do treino e da inferência, na proporção em que estão divididos hoje.")
	b.disabled = is_equal_approx(fatia, ComputeSystem.internal_share(sim))
	return b


## Todo dia: o prazo do foco anda sem refazer a aba, que apagaria um nome sendo
## digitado.
static func atualizar_prazos(sim: Simulation, fichas_no: Node) -> void:
	for o in fichas_no.find_children("*", "OptionButton", true, false):
		if o.has_meta("equipe"):
			_prazo_do_foco(sim, o)


static func _prazo_do_foco(sim: Simulation, troca: OptionButton) -> void:
	var espera := TeamSystem.focus_wait(sim, troca.get_meta("equipe"))
	troca.disabled = espera > 0
	troca.tooltip_text = "Dá para trocar de novo em %s." % UIKit.days(espera) if espera > 0 else "Depois de trocar, o foco fica preso por %s." % UIKit.days(int(TeamSystem.cfg(sim).focus_lock_days))


static func _larga(o: OptionButton) -> OptionButton:
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return o


static func _sinal(parte: float) -> String:
	return "%+d%% de produção" % int(roundf(parte * 100.0))


static func _texto_lider(sim: Simulation, id: String, lider: Dictionary, pessoas: int) -> String:
	var c := TeamSystem.cfg(sim)
	if not lider.is_empty():
		return "Os outros produzem %d%% a mais; quem lidera, %d%% a menos." % [
			int(roundf(float(c.leader_boost_max) * float(lider.leadership))), int(roundf(-float(c.leader_own_output) * 100.0))]
	var falta := TeamSystem.span_term(sim, id, pessoas)
	if falta < 0.0:
		return "Gente demais para trabalhar sem líder: %s." % _sinal(falta)
	return "Até %d pessoas, a equipe se vira sem líder." % int(c.span)


## Conflitos, com a mediação à mão, e as melhores parcerias.
static func relacoes(sim: Simulation) -> VBoxContainer:
	var caixa := Glossary.title(UIKit.card("Relações na equipe"), "relacoes")
	caixa.add_child(UIKit.wrap("Quem divide equipe se aproxima ou se afasta todo mês, conforme personalidade e afinidade. Relação boa sobe a produção e a moral; conflito derruba as duas. Quando um grande parceiro vai embora, quem fica sente."))
	var conflitos := TeamSystem.conflicts(sim)
	var parcerias := TeamSystem.partners(sim)
	if conflitos.is_empty() and parcerias.is_empty():
		caixa.add_child(UIKit.muted("Ninguém se destaca ainda, nem para o bem nem para o mal."))
	var linhas := []
	for p in conflitos:
		var porque := TeamSystem.mediate_block_reason(sim, p.a.id, p.b.id)
		var b := UIKit.button("Mediar (%s)" % UIKit.money_short(TeamSystem.mediate_cost(sim, p.a, p.b)), func(): UIKit.act(sim.mediate(p.a.id, p.b.id)),
			porque if porque != "" else "Melhora a relação agora e a afinidade entre eles. Trocar um deles de equipe também resolve, de graça.")
		b.disabled = porque != ""
		linhas.append(_par(sim, p) + [b])
	parcerias.reverse()
	for p in parcerias.slice(0, 5):
		linhas.append(_par(sim, p) + [Control.new()])
	if not linhas.is_empty():
		caixa.add_child(UIKit.table(["Pessoas", "Equipe", "Relação", ""], linhas))
	return caixa


static func _par(sim: Simulation, p: Dictionary) -> Array:
	return ["%s e %s" % [p.a.name, p.b.name], TeamSystem.team_name(sim, p.a.team),
		UIKit.label("%s (%+d)" % [relacao(p.value), int(p.value)], 0, cor_relacao(p.value))]


static func desejo(sim: Simulation, e: Dictionary) -> String:
	return str(sim.data.get_item("wish", str(e.get("wish", ""))).get("name", ""))


## Quem é a pessoa: história, desejo, liderança, relações e o que mexe na moral.
static func perfil(caixa: VBoxContainer, sim: Simulation, e: Dictionary, candidato: bool) -> void:
	if str(e.get("story", "")) != "":
		caixa.add_child(UIKit.wrap(e.story, 13))
	caixa.add_child(UIKit.muted("Liderança %d" % int(e.get("leadership", 0)), 13))
	if desejo(sim, e) != "":
		var feito := str(e.get("wish_done", "")) != ""
		var tarde := not candidato and TeamSystem.wish_late(sim, e)
		caixa.add_child(UIKit.wrap("%s: %s" % ["Desejo realizado" if feito else ("Cansou de esperar" if tarde else "Quer"), desejo(sim, e).to_lower() if not feito else desejo(sim, e)], 13,
			UIKit.GOOD if feito else (UIKit.WARN if tarde else UIKit.TEXT)))
	if candidato:
		return
	var lista := TeamSystem.bonds_of(sim, e)
	var destaque := lista.slice(0, 1)
	if lista.size() > 1:
		destaque.append(lista[-1])
	for r in destaque:
		if absf(r.value) >= 15.0:
			caixa.add_child(UIKit.wrap("Com %s: %s" % [r.person.name, relacao(r.value)], 13, cor_relacao(r.value)))
	var partes := TeamSystem.morale_parts(sim, e).map(func(x): return "%s %+d" % [x.text.to_lower(), int(roundf(x.value))] if absf(x.value) >= 0.5 else "").filter(func(t): return t != "")
	if not partes.is_empty():
		caixa.add_child(UIKit.muted("Na moral: " + ", ".join(partes), 12))
