class_name Laco
extends RefCounted
## Cards do laço de autoaperfeiçoamento e do pacto de ritmo.


## Card da aba Modelos: liga o laço, mostra a geração e pede a decisão dela.
static func cartao(sim: Simulation) -> Control:
	var caixa := Glossary.title(UIKit.card("Laço de autoaperfeiçoamento"), "laco")
	var m := AutomationSystem.model(sim)
	var espera := LoopSystem.waiting(sim)
	if not LoopSystem.is_on(sim):
		var porque := LoopSystem.start_block_reason(sim)
		if not m.is_empty():
			caixa.add_child(UIKit.wrap(_proxima(sim, m), 14, UIKit.TEXT))
		var ligar := UIKit.button("Ligar o laço", func(): UIKit.act(sim.start_loop()), porque if porque != "" else
			"Ganha: gerações melhores em cerca de três meses cada. Paga: a vaga e o compute de treino, e uma lacuna que cresce a cada geração.")
		ligar.disabled = porque != ""
		caixa.add_child(UIKit.no_pe(ligar))
		if porque != "":
			caixa.add_child(UIKit.wrap(porque, 13, UIKit.WARN))
	elif not espera.is_empty():
		_decisao(sim, caixa, m, espera)
	else:
		caixa.add_child(UIKit.wrap("%s treina a próxima geração." % m.name, 14, UIKit.TEXT))
	if LoopSystem.is_on(sim):
		if LoopSystem.blind(sim) > 0:
			caixa.add_child(UIKit.wrap("%d %s sem auditoria. A segurança real pode estar bem abaixo da medida." % [LoopSystem.blind(sim),
				"geração solta" if LoopSystem.blind(sim) == 1 else "gerações soltas"], 14, UIKit.WARN))
		caixa.add_child(UIKit.no_pe(UIKit.button("Desligar o laço", func(): UIKit.confirm("Desligar o laço?",
			"O refino em andamento se perde. O modelo da casa continua trabalhando.", "Desligar", func(): UIKit.act(sim.stop_loop())))))
	_agi(sim, caixa, m)
	return caixa.get_parent()


static func _proxima(sim: Simulation, m: Dictionary) -> String:
	return "Próxima geração de %s: +%s de capacidade · %s PF-dias, no mínimo %s de refino." % [m.name, UIKit.num(LoopSystem.next_gain(sim, m)),
		UIKit.big(LoopSystem.next_compute(sim, m)), UIKit.days(int(LoopSystem.cfg(sim).refine_days))]


static func _decisao(sim: Simulation, caixa: VBoxContainer, atual: Dictionary, nova: Dictionary) -> void:
	caixa.add_child(UIKit.wrap("%s está pronta: capacidade %s (hoje %s), segurança %s." % [nova.name, UIKit.num(nova.capability), UIKit.num(atual.capability),
		Equipes.texto_seguranca(sim, nova)], 15, UIKit.TEXT))
	var espera := LoopSystem.decision_block_reason(sim)
	if espera != "":
		caixa.add_child(UIKit.wrap("%s %s" % [espera, "Faltam %s." % UIKit.days(AuditSystem.audit_days(sim)) if not AuditSystem.current_audit(sim).is_empty() else ""], 14))
		return
	var linha := HFlowContainer.new()
	linha.add_theme_constant_override("h_separation", 6)
	linha.add_theme_constant_override("v_separation", 6)
	if AuditSystem.is_uncertain(nova):
		linha.add_child(botao_auditar(sim, nova))
	var as_cegas := AuditSystem.is_uncertain(nova)
	var soltar := func(): UIKit.act(sim.release_generation())
	linha.add_child(UIKit.button("Soltar sem auditar" if as_cegas else "Soltar", func():
		if not as_cegas:
			soltar.call()
			return
		UIKit.confirm("Soltar %s sem auditar?" % nova.name,
			"Ela vira o modelo da casa e treina a próxima. Se a segurança real for baixa, o modelo pode sair do controle, e essa crise pode encerrar a partida.", "Soltar", soltar),
		"Ganha: capacidade agora. Paga: %s." % ("uma lacuna que passa para as próximas gerações" if as_cegas else "a próxima geração começa a abrir lacuna de novo")))
	linha.add_child(UIKit.button("Descartar", func(): UIKit.act(sim.discard_generation()),
		"Refina de novo a partir de %s. Ganha: não herda a lacuna desta geração. Paga: o tempo e o compute dela." % atual.name))
	caixa.add_child(linha)


static func botao_auditar(sim: Simulation, m: Dictionary) -> Control:
	var porque := AuditSystem.audit_block_reason(sim, m.id)
	var b := UIKit.button("Auditar", func(): UIKit.act(sim.start_audit(m.id)), porque if porque != "" else
		"Cerca de %s da equipe de Segurança. Ganha: a segurança real e a correção de parte dela. Paga: menos revisão enquanto isso, e a nota pública pode cair." % UIKit.days(AuditSystem.audit_days(sim, m)))
	b.disabled = porque != ""
	return Glossary.attach(b, "auditoria")


## Aparece quando há uma geração do laço; antes disso a meta nem existe.
static func _agi(sim: Simulation, caixa: VBoxContainer, m: Dictionary) -> void:
	if LoopSystem.generation_of(m) == 0:
		return
	var porque := LoopSystem.agi_block_reason(sim)
	var segura := LoopSystem.agi_is_safe(sim)
	caixa.add_child(Glossary.label("AGI: capacidade %d de %d" % [int(m.capability), int(LoopSystem.cfg(sim).agi_capability)], "agi", 14))
	caixa.add_child(UIKit.progress(minf(float(m.capability) / float(LoopSystem.cfg(sim).agi_capability), 1.0), 1.0))
	var texto := "A segurança de %s é conhecida e basta. O anúncio encerra a partida com vitória." % m.name
	if not segura:
		texto = "Ninguém garante a segurança de %s (%s; o seguro é %d ou mais, com auditoria). Se der errado, o governo assume o lab. A partida acaba nos dois casos." % [
			m.name, Equipes.texto_seguranca(sim, m), int(LoopSystem.cfg(sim).agi_safety)]
	var b := UIKit.button("Anunciar a AGI", func(): UIKit.confirm("Anunciar a AGI?", texto, "Anunciar", func(): UIKit.act(sim.declare_agi())), porque if porque != "" else texto)
	b.disabled = porque != ""
	caixa.add_child(UIKit.no_pe(b))


## Card da aba Mundo enquanto o pacto vale.
static func pacto(sim: Simulation) -> Control:
	var p := LoopSystem.pact(sim)
	var caixa := Glossary.title(UIKit.card("Pacto de ritmo"), "pacto_ritmo")
	caixa.add_child(UIKit.wrap("Vale até %s. Nenhuma equipe passa de %s." % [UIKit.date_br(p.until), AutomationSystem.phase(sim, int(LoopSystem.cfg(sim).pact_max_level)).name.to_lower()], 14, UIKit.TEXT))
	var livre := bool(p.broken)
	if livre:
		caixa.add_child(UIKit.wrap("Um rival foi pego trapaceando.", 14, UIKit.WARN))
	var texto := "Um rival já descumpriu o pacto: sair não custa reputação." if livre else "Sair antes do prazo derruba a confiança do governo e do público."
	caixa.add_child(UIKit.no_pe(UIKit.button("Sair do pacto", func(): UIKit.confirm("Sair do pacto de ritmo?", texto, "Sair", func(): UIKit.act(sim.leave_pact())), texto)))
	return caixa.get_parent()
