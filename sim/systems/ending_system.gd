class_name EndingSystem
extends RefCounted
## Finais que o jogador escolhe (`data/endings/`). Cumprir as condições só abre a
## opção: quem quiser seguir jogando é só não encerrar.
##
## - **Dominância de mercado:** a confiança (média da reputação com o público e o
##   governo) decide se o antitruste deixa. Com `safe` ou mais, é certo; abaixo, a
##   chance é confiança / safe. Esperar para subir a confiança custa manter a fatia.
## - **Código aberto vencedor:** sem sorteio. O preço vem antes: receita menor com
##   pesos abertos e a maioria da empresa na mão do fundador.
## - **AGI:** aparece na lista, mas quem encerra é o LoopSystem, na aba Modelos.


static func list(sim: Simulation) -> Array:
	var out := sim.data.get_all("ending")
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


static func goals(sim: Simulation, id: String) -> Array:
	return GoalSystem.all(sim, sim.data.get_item("ending", id).conditions)


## Por que ainda não dá para encerrar assim ("" = dá).
static func block_reason(sim: Simulation, id: String) -> String:
	var def := sim.data.get_item("ending", id)
	if def.is_empty() or not def.has("win"):
		return "Este final não se declara aqui."
	var missing := goals(sim, id).filter(func(st): return not st.done).size()
	if missing > 0:
		return "Falta cumprir 1 condição." if missing == 1 else "Falta cumprir %d condições." % missing
	return ""


## Confiança do público e do governo, de 0 a 100 (100 em finais sem sorteio).
static func trust(sim: Simulation, id: String) -> float:
	var t: Dictionary = sim.data.get_item("ending", id).get("trust", {})
	if t.is_empty():
		return 100.0
	return t.axes.reduce(func(acc, a): return acc + ReputationSystem.value(sim, a), 0.0) / t.axes.size()


## Chance de o final sair bom, de 0 a 1.
static func chance(sim: Simulation, id: String) -> float:
	var t: Dictionary = sim.data.get_item("ending", id).get("trust", {})
	return 1.0 if t.is_empty() else clampf(trust(sim, id) / float(t.safe), 0.0, 1.0)


static func claim(sim: Simulation, id: String) -> String:
	var why := block_reason(sim, id)
	if why != "":
		return why
	var def := sim.data.get_item("ending", id)
	var won := chance(sim, id) >= 1.0 or sim.rng.stream("endings").randf() < chance(sim, id)
	var end: Dictionary = def.win if won else def.lose
	finish(sim, end.reason, end.title, won, end.message.format({"lab": sim.state.company_name, "model": _best_model(sim)}))
	return ""


## Encerra a partida. Todo final escolhido passa por aqui.
static func finish(sim: Simulation, reason: String, title: String, won: bool, message: String) -> void:
	sim.state.game_over = {"reason": reason, "title": title, "message": message, "won": won, "date": sim.clock.date.to_iso()}
	sim.notify("%s: %s" % [title, message], "success" if won else "error")


## O modelo que o final cita: o que está na API.
static func _best_model(sim: Simulation) -> String:
	return str(sim.state.active_model().get("name", "O seu modelo"))
