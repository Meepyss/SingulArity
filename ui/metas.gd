class_name Metas
extends RefCounted
## Peças de interface de cenários e finais: condição com barra, ganha e paga.
## Usadas no menu inicial, na aba Finais e nos avisos do cenário.

const LARGURA_BARRA := 180.0
const LARGURA_VALOR := 210.0


## Uma condição de GoalSystem.status numa linha: nome, barra e o quanto falta.
static func linha(st: Dictionary) -> Control:
	var h := UIKit.hbox(12)
	var nome := UIKit.label(("✓ " if st.done else "") + str(st.label), 14, UIKit.GOOD if st.done else UIKit.TEXT)
	nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nome.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(nome)
	var barra := BarraMetas.new(float(st.share), 1.0)
	barra.custom_minimum_size.x = LARGURA_BARRA
	barra.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	h.add_child(barra)
	var quanto := UIKit.muted(texto(st), 13)
	quanto.custom_minimum_size.x = LARGURA_VALOR
	quanto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quanto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(quanto)
	return h


static func texto(st: Dictionary) -> String:
	var agora := valor(st, st.now)
	if int(st.months) > 0:
		return "%s · %d de %d meses" % [agora, st.streak, st.months]
	if st.format == "flag":
		return agora
	if st.at_most:
		return "%s, máximo %s" % [agora, valor(st, st.goal)]
	return ("%s, mínimo %s" if st.done else "%s de %s") % [agora, valor(st, st.goal)]


static func valor(st: Dictionary, v) -> String:
	match str(st.format):
		"pct":
			return UIKit.pct(float(v), 0)
		"money":
			return UIKit.money_short(v)
		"flag":
			return "Não" if st.done else "Sim"
	return UIKit.num(float(v), 0)


## Condições sem partida, para o menu: só o que pedem.
static func pedidos(condicoes: Array) -> Array:
	return condicoes.map(func(c): return str(c.label) + (", %d meses seguidos" % int(c.months) if c.has("months") else ""))


static func trocas(def: Dictionary) -> Control:
	var v := UIKit.vbox(6)
	v.add_child(UIKit.wrap("+ %s" % def.gains, 14, UIKit.GOOD))
	v.add_child(UIKit.wrap("− %s" % def.pays, 14, UIKit.BAD))
	return v


## "dez/25"
static func prazo(def: Dictionary) -> String:
	return UIKit.month_br(str(def.until))
