class_name LaunchSystem
extends RefCounted
## Dia do lançamento: junta num relatório o que um lançamento do jogador causou,
## para a interface contar a história. Só lê o estado: os efeitos são dos outros
## sistemas, e nada daqui entra no save nem gasta sorteio da partida.

const PLAYER := SpotlightSystem.PLAYER
const EIXOS := ["public", "scientific", "government"]
const REACOES_MAX := 3
## Do mais ao menos urgente para o jogador.
const HUMORES := ["antecipa", "passou", "frente"]


## O que precisa ser lembrado de antes do lançamento.
static func antes(sim: Simulation) -> Dictionary:
	var s := sim.state
	var datas := {}
	for r in RivalSystem.active_rivals(sim):
		datas[r.id] = str(s.rivals[r.id].next_release)
	return {
		"melhores": melhores(sim),
		"holofote": SpotlightSystem.value(sim),
		"reputacao": _reputacao(sim),
		"datas": datas,
		"marcos": s.milestones.keys(),
		"manchete": s.press.back() if not s.press.is_empty() else {},
		"lancados": s.models.filter(func(m): return m.launched).size(),
	}


## O melhor modelo publicado de cada lab: lab_id -> entrada do leaderboard.
static func melhores(sim: Simulation) -> Dictionary:
	var out := {}
	for e in sim.state.leaderboard:
		if not out.has(e.lab_id) or float(e.capability) > float(out[e.lab_id].capability):
			out[e.lab_id] = e
	return out


## {modelo, aberto, primeiro, benchmarks: [{nome, nota, rival, rival_id, rival_nome, venceu}],
##  ranking: [{lab_id, lab, nota}] dos rivais, do melhor ao pior,
##  posicao, labs, recorde, recorde_seu, marcos: [def], manchetes: [{tone, text}],
##  reacoes: [{lab_id, lab, humor, texto, data}], holofote, reputacao: {eixo: delta}}
static func relatorio(sim: Simulation, model_id: String, antes_de: Dictionary, aberto: bool) -> Dictionary:
	var s := sim.state
	var m := s.get_model(model_id)
	var capacidade := float(m.capability)
	var rivais: Dictionary = antes_de.melhores.duplicate()
	var seu_anterior: Dictionary = rivais.get(PLAYER, {})
	rivais.erase(PLAYER)
	var na_frente := rivais.values().filter(func(e): return float(e.capability) >= capacidade).size()
	var recorde_seu := seu_anterior.is_empty() or capacidade > float(seu_anterior.capability)
	var rep := _reputacao(sim)
	var deltas := {}
	for eixo in EIXOS:
		deltas[eixo] = rep[eixo] - float(antes_de.reputacao[eixo])
	return {
		"modelo": m.duplicate(),
		"aberto": aberto,
		"primeiro": int(antes_de.lancados) == 0,
		"benchmarks": _benchmarks(sim, model_id),
		"ranking": _ranking(rivais),
		"posicao": na_frente + 1,
		"labs": rivais.size() + 1,
		"recorde": recorde_seu and na_frente == 0 and not rivais.is_empty(),
		"recorde_seu": recorde_seu,
		"marcos": sim.data.get_all("milestone").filter(func(d): return s.milestones.has(d.id) and not d.id in antes_de.marcos),
		"manchetes": _manchetes(sim, antes_de.manchete),
		"reacoes": _reacoes(sim, m, antes_de, rivais, float(seu_anterior.get("capability", 0.0))),
		"holofote": SpotlightSystem.value(sim) - float(antes_de.holofote),
		"reputacao": deltas,
	}


static func _reputacao(sim: Simulation) -> Dictionary:
	var out := {}
	for eixo in EIXOS:
		out[eixo] = ReputationSystem.value(sim, eixo)
	return out


static func _ranking(rivais: Dictionary) -> Array:
	var out := rivais.values().map(func(e): return {"lab_id": e.lab_id, "lab": e.lab_name, "nota": float(e.capability)})
	out.sort_custom(func(a, b): return a.nota > b.nota if a.nota != b.nota else a.lab_id < b.lab_id)
	return out


## Nota do modelo em cada teste do ano, contra a melhor nota de um rival nele.
static func _benchmarks(sim: Simulation, model_id: String) -> Array:
	var seu: Dictionary = sim.state.find_by_id(sim.state.leaderboard, model_id)
	var out := []
	for b in MarketSystem.visible_benchmarks(sim):
		var nota := MarketSystem.benchmark_score(b, seu)
		var melhor := -1.0
		var de := ""
		var de_id := ""
		for e in sim.state.leaderboard:
			if e.lab_id == PLAYER:
				continue
			var v := MarketSystem.benchmark_score(b, e)
			if v > melhor:
				melhor = v
				de = e.lab_name
				de_id = e.lab_id
		out.append({"nome": b.name, "nota": nota, "rival": melhor, "rival_id": de_id, "rival_nome": de, "venceu": nota > melhor})
	return out


## Manchetes que saíram depois da última de antes. O feed tem tamanho fixo, então
## contar não serve: procura a própria manchete, de trás para a frente.
static func _manchetes(sim: Simulation, ultima: Dictionary) -> Array:
	var out := []
	var feed: Array = sim.state.press
	for i in range(feed.size() - 1, -1, -1):
		if is_same(feed[i], ultima):
			break
		out.push_front({"tone": feed[i].tone, "text": feed[i].text})
	return out


## Quem tem algo a dizer: quem apressou o próximo modelo, quem acabou de ser
## passado e quem segue na frente. Rival que já estava atrás fica quieto.
static func _reacoes(sim: Simulation, m: Dictionary, antes_de: Dictionary, rivais: Dictionary, seu_anterior: float) -> Array:
	var out := []
	for r in RivalSystem.active_rivals(sim):
		if not rivais.has(r.id):
			continue
		var dele := float(rivais[r.id].capability)
		var data := str(sim.state.rivals[r.id].next_release)
		var humor := ""
		if data != antes_de.datas[r.id]:
			humor = "antecipa"
		elif dele >= float(m.capability):
			humor = "frente"
		elif dele >= seu_anterior:
			humor = "passou"
		var falas := sim.data.get_all("launch_reaction").filter(func(f): return f.archetype == r.archetype and f.mood == humor)
		if falas.is_empty():
			continue
		# Pelo id, não por sorteio: o relatório não pode mexer na partida.
		var fala: Dictionary = falas[hash([m.id, r.id]) % falas.size()]
		out.append({"lab_id": r.id, "lab": r.name, "humor": humor, "capacidade": dele,
			"texto": str(fala.text).replace("{model}", m.name).replace("{lab}", sim.state.company_name),
			"data": data if humor == "antecipa" else ""})
	out.sort_custom(func(a, b):
		var pa := HUMORES.find(a.humor)
		var pb := HUMORES.find(b.humor)
		return pa < pb if pa != pb else (a.capacidade > b.capacidade if a.capacidade != b.capacidade else a.lab_id < b.lab_id))
	return out.slice(0, REACOES_MAX)
