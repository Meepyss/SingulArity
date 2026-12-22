extends GamePanel
## Fundador: visual, habilidades, foco e especializações.

var _cartao: Control  # card do visual, reaproveitado para o retrato não piscar
var _aparencia: VisualFundador


func rebuild() -> void:
	if _cartao != null and _cartao.get_parent() != null:
		_cartao.get_parent().remove_child(_cartao)
	UIKit.clear(content)
	if sim == null:
		return
	if not FounderSystem.exists(sim):
		var vazio := UIKit.card("Fundador")
		vazio.add_child(UIKit.wrap("Esta partida começou antes de o fundador existir. Crie o seu: ele entra com as habilidades da origem, sem mexer no caixa nem na reputação.", 15, UIKit.TEXT))
		vazio.add_child(UIKit.button("Criar fundador", func(): CriacaoFundador.abridor.call()))
		content.add_child(vazio.get_parent())
		return
	var f := sim.state.founder
	var linha := UIKit.hbox(12)
	if _cartao == null or _aparencia.look != f.look or _cartao.name != str(f.name).validate_node_name():
		if _cartao != null:
			_cartao.queue_free()
		_cartao = _visual(f).get_parent()
		_cartao.name = str(f.name).validate_node_name()
	linha.add_child(_cartao)
	var lado := UIKit.vbox(12)
	lado.size_flags_horizontal = SIZE_EXPAND_FILL
	lado.add_child(_habilidades(f).get_parent())
	lado.add_child(_historia(f).get_parent())
	linha.add_child(lado)
	content.add_child(linha)
	content.add_child(_especializacoes(f).get_parent())


func _visual(f: Dictionary) -> VBoxContainer:
	var origem := sim.data.get_item("founder_origin", f.origin)
	var box := UIKit.card(str(f.name))
	box.add_child(UIKit.muted("Origem: %s" % origem.get("name", "")))
	_aparencia = VisualFundador.new(sim.data.get_config("founder_look"), f.look, Vector2(190, 380))
	# Troca livre e na hora; o campus acompanha.
	_aparencia.mudou.connect(func(look): UIKit.act(sim.set_founder_look(look)))
	box.add_child(_aparencia)
	return box


## Fora da árvore o card não sai junto com a aba.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_cartao) and _cartao.get_parent() == null:
		_cartao.free()


func _habilidades(f: Dictionary) -> VBoxContainer:
	var box := Glossary.title(UIKit.card("Habilidades"), "fundador")
	var espera := FounderSystem.focus_wait(sim)
	box.add_child(UIKit.wrap("A habilidade em foco vale inteira e ganha experiência todo mês. As outras valem %s." % UIKit.pct(float(FounderSystem.cfg(sim).off_focus_share), 0)))
	var linhas := []
	for s in sim.data.get_all("founder_skill"):
		var id: String = s.id
		var nivel := int(f.skills[id])
		var em_foco: bool = f.focus == id
		var nome := UIKit.label(s.name, 0, UIKit.ACCENT if em_foco else UIKit.TEXT)
		var barra := UIKit.progress(100.0 if FounderSystem.at_max(sim, id) else 100.0 * int(f.xp[id]) / FounderSystem.xp_needed(sim, nivel))
		barra.custom_minimum_size.x = 90
		barra.size_flags_vertical = SIZE_SHRINK_CENTER
		barra.tooltip_text = "Nível máximo" if FounderSystem.at_max(sim, id) else "%d de %d de experiência" % [int(f.xp[id]), FounderSystem.xp_needed(sim, nivel)]
		var efeito := ""
		for k in s.effects:
			efeito = FounderSystem.effect_text(k, float(s.effects[k]) * nivel * FounderSystem.weight(sim, id))
		var b := UIKit.button("Em foco" if em_foco else str(s.agenda), func(): UIKit.act(sim.set_founder_focus(id)),
			"A agenda só muda de novo em %d meses" % espera if espera > 0 and not em_foco else "Passar o dia aqui. Depois de mudar, a agenda fica presa por %d meses" % int(FounderSystem.cfg(sim).focus_cooldown_months))
		b.disabled = em_foco or espera > 0
		linhas.append([nome, UIKit.label(str(nivel), 16), barra, UIKit.label(efeito, 13, UIKit.TEXT if em_foco else UIKit.MUTED), b])
	box.add_child(UIKit.table(["Habilidade", "Nível", "Próximo", "Efeito agora", Glossary.label("Foco", "foco_fundador", 13)], linhas))
	return box


func _historia(f: Dictionary) -> VBoxContainer:
	var box := UIKit.card("História")
	var ultimos: Array = f.log.slice(-4)
	ultimos.reverse()
	for e in ultimos:
		box.add_child(UIKit.wrap("%s  %s" % [UIKit.date_br(e.date), e.text], 13, UIKit.TEXT))
	return box


## Uma linha por habilidade, uma coluna por nível, dois caminhos em cada.
func _especializacoes(f: Dictionary) -> VBoxContainer:
	var box := Glossary.title(UIKit.card("Especializações"), "especializacao_fundador")
	box.add_child(UIKit.wrap("Cada nível abre dois caminhos, e escolher um fecha o outro para sempre. Valem com qualquer foco."))
	var grade := GridContainer.new()
	grade.columns = 5
	grade.add_theme_constant_override("h_separation", 8)
	grade.add_theme_constant_override("v_separation", 8)
	var niveis: Array = FounderSystem.cfg(sim).perk_levels
	grade.add_child(UIKit.muted("", 13))
	for n in niveis:
		grade.add_child(UIKit.muted("Nível %d" % int(n), 13))
		grade.add_child(UIKit.muted("", 13))
	for s in sim.data.get_all("founder_skill"):
		var nome := UIKit.label(s.name, 14)
		nome.custom_minimum_size.x = 104
		grade.add_child(nome)
		for n in niveis:
			for p in sim.data.get_all("founder_perk"):
				if p.skill == s.id and int(p.level) == int(n):
					grade.add_child(_caminho(p, p.id in f.perks))
	box.add_child(grade)
	return box


func _caminho(p: Dictionary, escolhido: bool) -> Control:
	var erro := FounderSystem.perk_error(sim, p.id)
	var fechado := not escolhido and FounderSystem.perk_closed(sim, p)
	var quadro := PanelContainer.new()
	quadro.add_theme_stylebox_override("panel", UIKit.control_box(UIKit.CARD_HOVER if escolhido else UIKit.CARD, UIKit.ACCENT if escolhido or erro == "" else UIKit.BORDER, 8))
	quadro.size_flags_horizontal = SIZE_EXPAND_FILL
	quadro.custom_minimum_size.x = 200
	quadro.tooltip_text = p.description
	var box := UIKit.vbox(2)
	quadro.add_child(box)
	box.add_child(UIKit.wrap(("✓ " if escolhido else "") + str(p.name), 14, UIKit.MUTED if fechado else UIKit.TEXT))
	for k in p.effects:
		var v := float(p.effects[k])
		var cor := UIKit.GOOD if FounderSystem.is_gain(k, v) else UIKit.BAD
		box.add_child(UIKit.wrap(FounderSystem.effect_text(k, v), 12, UIKit.MUTED if fechado else cor))
	if fechado:
		box.add_child(UIKit.muted("Fechado", 12))
	elif erro == "":
		var id: String = p.id
		box.add_child(UIKit.button("Escolher", func(): UIKit.confirm("Escolher %s?" % p.name,
			"O outro caminho deste nível fecha para sempre.", "Escolher", func(): UIKit.act(sim.choose_founder_perk(id)))))
	return quadro
