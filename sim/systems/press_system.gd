class_name PressSystem
extends RefCounted
## Imprensa: um feed de manchetes (`data/world/manchetes.json`) sobre o que o
## jogador e os rivais fazem. O tom das manchetes sobre o jogador segue a
## reputação pública: acima de `good_from` a imprensa é simpática, abaixo de
## `bad_below` é desconfiada. É só leitura: a imprensa mostra como a decisão
## foi recebida; o efeito em si já está na reputação e no holofote.

const FEED_SIZE := 30


static func cfg(sim: Simulation) -> Dictionary:
	return sim.cfg.press


static func tone(sim: Simulation) -> String:
	var v := ReputationSystem.value(sim, "public")
	if v >= float(cfg(sim).good_from):
		return "good"
	if v < float(cfg(sim).bad_below):
		return "bad"
	return "neutral"


## Publica uma manchete. `kind` sobre o jogador usa o tom da reputação; os
## tipos "rival_*" e os de tom "any" não dependem dela.
static func report(sim: Simulation, kind: String, params: Dictionary, force_tone: String = "") -> void:
	var wanted := force_tone if force_tone != "" else tone(sim)
	var options := sim.data.get_all("headline").filter(func(h): return h.kind == kind and (h.tone == "any" or h.tone == wanted))
	if options.is_empty():
		return
	options.sort_custom(func(a, b): return a.id < b.id)
	var h: Dictionary = options[sim.rng.stream("press").randi_range(0, options.size() - 1)]
	var text: String = h.text
	for k in params:
		text = text.replace("{%s}" % k, str(params[k]))
	var feed: Array = sim.state.press
	feed.append({"date": sim.clock.date.to_iso(), "kind": kind, "tone": h.tone if h.tone != "any" else "neutral", "text": text})
	while feed.size() > FEED_SIZE:
		feed.pop_front()


static func lab_kind(lab_id: String, kind: String) -> String:
	return kind if lab_id == SpotlightSystem.PLAYER else "rival_" + kind
