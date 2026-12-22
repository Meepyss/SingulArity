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


## As três equipes lado a lado.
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
	if not gente.is_empty():
		var media: float = gente.reduce(func(soma, e): return soma + float(e.get("teamwork", 1.0)), 0.0) / gente.size()
		caixa.add_child(UIKit.label("Trabalho em equipe: %s" % _sinal(media - 1.0), 14, UIKit.GOOD if media >= 1.0 else UIKit.WARN))
	return caixa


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
