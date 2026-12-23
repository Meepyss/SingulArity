class_name Roteiro
extends RefCounted
## Tutorial guiado, a parte sem tela: que passo mostrar e quando ele está
## cumprido. Os passos moram em data/tutorial/passos.json; quem desenha é o
## Tutorial.
##
## Regras do roteiro:
## - passo com meta se cumpre pelo estado da partida, não por clique: quem já fez
##   pula, e quem faz por outro caminho avança igual;
## - passo sem meta é só leitura e espera o botão;
## - `needs` lista passos de que este depende: se um deles se desfaz (a pessoa
##   saiu, a fila esvaziou), o tutorial volta a mostrá-lo.

## Metas que um passo pode ter. O DataRegistry não conhece as regras; o teste
## confere que todo passo usa uma destas.
const METAS := ["", "fundador", "rodada", "vagas", "pesquisadores", "fila", "relogio", "tecnicas", "treinador",
	"mesas", "compute", "treino", "modelo_pronto", "lancado"]
const PESQUISADORES := 2


static func passos(data: DataRegistry) -> Array:
	var out := data.get_all("tutorial_step")
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


static func ligado(sim: Simulation) -> bool:
	return sim != null and sim.state.tutorial != "" and not sim.state.is_game_over()


## O passo a mostrar agora; {} com o tutorial desligado.
static func atual(sim: Simulation) -> Dictionary:
	if not ligado(sim):
		return {}
	var passo := sim.data.get_item("tutorial_step", sim.state.tutorial)
	for id in passo.get("needs", []):
		var antes := sim.data.get_item("tutorial_step", id)
		if not cumprida(sim, antes.goal):
			return antes
	return passo


## Passa por todos os passos já cumpridos. Devolve se saiu do lugar.
static func avancar(sim: Simulation) -> bool:
	var mudou := false
	while ligado(sim):
		var meta := str(sim.data.get_item("tutorial_step", sim.state.tutorial).get("goal", ""))
		if meta == "" or not cumprida(sim, meta):
			break
		_proximo(sim)
		mudou = true
	return mudou


static func comecar(sim: Simulation) -> void:
	sim.set_tutorial(passos(sim.data)[0].id)
	avancar(sim)


## Botão dos passos de leitura.
static func entendi(sim: Simulation) -> void:
	_proximo(sim)
	avancar(sim)


static func parar(sim: Simulation) -> void:
	sim.set_tutorial("")


static func _proximo(sim: Simulation) -> void:
	var lista := passos(sim.data)
	var i := lista.find_custom(func(p): return p.id == sim.state.tutorial) + 1
	sim.set_tutorial(lista[i].id if i > 0 and i < lista.size() else "")


## [posição, total] do passo na lista.
static func posicao(sim: Simulation, passo: Dictionary) -> Array:
	var lista := passos(sim.data)
	return [lista.find_custom(func(p): return p.id == passo.id) + 1, lista.size()]


static func cumprida(sim: Simulation, meta: String) -> bool:
	var s := sim.state
	match meta:
		"fundador":
			return FounderSystem.exists(sim) or s.is_funded()
		"rodada":
			return s.is_funded()
		"vagas":
			return PeopleSystem.jobs_open(sim)
		"pesquisadores":
			return PeopleSystem.team(sim, "research").size() >= PESQUISADORES
		"fila":
			return tecnica_que_falta(sim) == ""
		"relogio":
			return not sim.clock.paused
		"tecnicas":
			return _tecnicas(sim).all(func(id): return id in s.researched)
		"treinador":
			return not PeopleSystem.team(sim, "training").is_empty()
		"mesas":
			return CampusSystem.without_desk(sim).is_empty()
		"compute":
			return ComputeSystem.total_pflops(sim) > 0.0
		"treino":
			return not s.training.is_empty() or not s.models.is_empty()
		"modelo_pronto":
			return s.models.any(func(m): return m.launched or ModelSystem.stage(m) == "pronto")
		"lancado":
			return s.models.any(func(m): return m.launched)
	return false


static func _tecnicas(sim: Simulation) -> Array:
	return Array(sim.cfg.training.get("required_techs", []))


## Primeira técnica obrigatória que não está pronta nem na fila; "" = nenhuma.
static func tecnica_que_falta(sim: Simulation) -> String:
	for id in _tecnicas(sim):
		if not id in sim.state.researched and not id in sim.state.research_queue:
			return id
	return ""


## Passo em que só resta deixar o tempo correr.
static func espera(passo: Dictionary) -> bool:
	return "barra:tempo" in passo.get("targets", [])


## Numa espera: por que o relógio parou, se parou, e quanto falta.
static func andamento(sim: Simulation, passo: Dictionary) -> String:
	var linhas := PackedStringArray()
	if sim.clock.paused:
		var motivo := "O relógio está parado."
		var avisos: Array = sim.state.notifications.filter(func(n): return n.get("pause", false) and n.date == sim.clock.date.to_iso())
		if sim.state.auto_pause and not avisos.is_empty():
			motivo = "O relógio parou: %s" % avisos[-1].message
		linhas.append(motivo)
	var falta := ""
	var dias := -1
	if passo.goal == "tecnicas":
		falta = str(sim.data.get_item("tech", ResearchSystem.current_target(sim)).get("name", ""))
		dias = ResearchSystem.eta_days(sim)
	elif not sim.state.training.is_empty():
		falta = "treino de %s" % sim.state.training.name
		dias = ModelSystem.eta_days(sim)
	else:
		for m in sim.state.models:
			if int(m.get("stage_days_left", 0)) > 0:
				falta = "avaliação de %s" % m.name
				dias = int(m.stage_days_left)
	if falta != "":
		linhas.append("Agora: %s, %s." % [falta, ("%d dia" if dias == 1 else "%d dias") % dias if dias >= 0 else "parado"])
	return "\n".join(linhas)


static func texto(sim: Simulation, passo: Dictionary) -> String:
	var nomes := _tecnicas(sim).map(func(id): return str(sim.data.get_item("tech", id).name))
	return str(passo.text).replace("{tecnicas}", " e ".join(nomes))
