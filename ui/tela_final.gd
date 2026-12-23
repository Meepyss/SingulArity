class_name TelaFinal
extends VBoxContainer
## Fim da partida: como acabou, a linha do tempo do que aconteceu e os finais que
## o jogador já viu em qualquer partida.

signal nova_partida
signal ver_partida

const MOMENTOS := 12
const COLUNAS := 3
const LADO_FINAL := 44.0


## `novas`: nomes das conquistas que entraram na coleção nesta partida.
func _init(sim: Simulation, novas: Array) -> void:
	add_theme_constant_override("separation", 10)
	var fim := sim.state.game_over
	var momentos := TimelineSystem.moments(sim, MOMENTOS)
	add_child(_cabecalho(sim, fim))
	add_child(_numeros(sim))
	add_child(_grafico(sim, momentos))
	add_child(_lista(momentos))
	add_child(HSeparator.new())
	add_child(_pe(sim, novas))


## A conquista de cada final guarda o desenho dele.
static func conquista_do_final(data: DataRegistry, motivo: String) -> String:
	for d in data.get_all("achievement"):
		if d.conditions.any(func(c): return c.metric == "end_reason" and c.get("is", "") == motivo):
			return d.id
	return "secreta"


func _cabecalho(sim: Simulation, fim: Dictionary) -> Control:
	var h := UIKit.hbox(14)
	h.add_child(Conquistas.emblema(conquista_do_final(sim.data, str(fim.get("reason", ""))), true))
	var textos := UIKit.vbox(2)
	textos.size_flags_horizontal = SIZE_EXPAND_FILL
	textos.add_child(UIKit.heading(fim.get("title", "Fim de jogo"), 26, UIKit.GOOD if fim.get("won", false) else UIKit.BAD))
	textos.add_child(UIKit.wrap(fim.get("message", ""), 14, UIKit.TEXT))
	h.add_child(textos)
	return h


func _numeros(sim: Simulation) -> Control:
	var s := sim.state
	var melhor := {}
	for m in s.models:
		if melhor.is_empty() or m.capability > melhor.capability:
			melhor = m
	var pico: float = _serie(sim).reduce(func(acc, v): return maxf(acc, float(v)), 0.0)
	var receita: int = s.statements.reduce(func(acc, r): return acc + int(r.revenue), 0)
	var meses := ScenarioSystem.months_played(sim)
	var h := UIKit.hbox(24)
	for k in [
		["Duração", "%d anos e %d meses" % [meses / 12, meses % 12] if meses >= 24 else "%d meses" % meses],
		["Melhor modelo", "%s (%s)" % [melhor.name, UIKit.num(melhor.capability, 0)] if not melhor.is_empty() else "nenhum"],
		["Maior fatia", UIKit.pct(pico, 0)],
		["Receita somada", UIKit.money_short(receita)],
		["Técnicas", str(s.researched.size())],
		["Conquistas", str(s.achievements.size())],
	]:
		var v := UIKit.vbox(0)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.add_child(UIKit.muted(k[0], 12))
		var valor := UIKit.label(k[1], 16)
		valor.add_theme_font_override("font", UIKit.number_font)
		v.add_child(valor)
		h.add_child(v)
	return h


static func _primeiro_mes(sim: Simulation) -> int:
	return SimDate.from_iso(ScenarioSystem.start_date(sim)).months_since(sim.clock.start_date)


## Fatia do lab em cada mês desde que o jogador assumiu.
static func _serie(sim: Simulation) -> Array:
	return sim.state.share_history.get(TimelineSystem.PLAYER, []).slice(_primeiro_mes(sim))


func _grafico(sim: Simulation, momentos: Array) -> Control:
	var meu := _serie(sim)
	var de := _primeiro_mes(sim)
	var meses := range(meu.size()).map(func(i): return TimelineSystem.month_iso(sim, de + i).left(7))
	var rival := []
	for i in meu.size():
		var maior := 0.0
		for lab in sim.state.share_history:
			var h: Array = sim.state.share_history[lab]
			if lab != TimelineSystem.PLAYER and de + i < h.size():
				maior = maxf(maior, float(h[de + i]))
		rival.append(maior)
	var v := UIKit.vbox(4)
	var legenda := UIKit.hbox(16)
	legenda.add_child(UIKit.heading("Linha do tempo", 16))
	legenda.add_child(UIKit.spacer())
	legenda.add_child(UIKit.muted("Fatia do mercado:", 13))
	legenda.add_child(UIKit.label("━ %s" % sim.state.company_name, 13, UIKit.ACCENT))
	legenda.add_child(UIKit.label("━ maior rival do mês", 13, UIKit.MUTED))
	v.add_child(legenda)
	v.add_child(LinhaDoTempo.new(meses, meu, rival, momentos, sim.state.company_name))
	return v


## Lida de cima para baixo, coluna por coluna.
func _lista(momentos: Array) -> Control:
	var h := UIKit.hbox(18)
	var por_coluna := ceili(momentos.size() / float(COLUNAS))
	for c in COLUNAS:
		var v := UIKit.vbox(5)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.size_flags_stretch_ratio = 1.0
		for i in range(c * por_coluna, mini((c + 1) * por_coluna, momentos.size())):
			var m: Dictionary = momentos[i]
			var l := UIKit.hbox(8)
			l.add_child(LinhaDoTempo.Pino.new(i + 1, LinhaDoTempo.cor(m)))
			var data := UIKit.muted(UIKit.month_br(str(m.date).left(7)), 13)
			data.custom_minimum_size.x = 48
			l.add_child(data)
			var t := UIKit.label(m.text, 13)
			t.clip_text = true
			t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			t.tooltip_text = m.text
			t.mouse_filter = Control.MOUSE_FILTER_PASS
			t.size_flags_horizontal = SIZE_EXPAND_FILL
			l.add_child(t)
			v.add_child(l)
		h.add_child(v)
	return h


func _pe(sim: Simulation, novas: Array) -> Control:
	var h := UIKit.hbox(12)
	var colecao := Colecao.ler()
	var finais := Conquistas.da_categoria(sim.data, "finais")
	var vistos := finais.filter(func(d): return colecao.has(d.id) or AchievementSystem.has(sim, d.id))
	var textos := UIKit.vbox(0)
	textos.size_flags_vertical = SIZE_SHRINK_CENTER
	textos.add_child(UIKit.label("Finais vistos: %d de %d" % [vistos.size(), finais.size()], 14))
	if not novas.is_empty():
		var n := UIKit.label("%d %s na coleção" % [novas.size(), "conquista nova" if novas.size() == 1 else "conquistas novas"], 13, UIKit.GOOD)
		n.tooltip_text = ", ".join(novas)
		n.mouse_filter = Control.MOUSE_FILTER_PASS
		textos.add_child(n)
	h.add_child(textos)
	for d in finais:
		var visto: bool = d in vistos
		var icone := Conquistas.emblema(str(d.id) if visto or not d.get("secret", false) else "secreta", visto)
		icone.custom_minimum_size = Vector2(LADO_FINAL, LADO_FINAL)
		icone.size_flags_vertical = SIZE_SHRINK_CENTER
		icone.mouse_filter = Control.MOUSE_FILTER_PASS
		icone.tooltip_text = str(d.name) if visto or not d.get("secret", false) else "Final secreto"
		h.add_child(icone)
	h.add_child(UIKit.spacer())
	h.add_child(UIKit.button("Ver a partida", ver_partida.emit, "Fecha esta janela; a partida fica parada"))
	h.add_child(UIKit.button("Nova partida", nova_partida.emit))
	return h
