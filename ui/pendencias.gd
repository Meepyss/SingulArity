class_name Pendencias
extends RefCounted
## O que pede uma decisão agora, lido do estado da partida. Alimenta a lista
## "Precisa de você" e as marcas nas abas.
##
## Regras da lista:
## - só entra o que o jogador resolve com uma ação, e some quando ele resolve;
## - fato consumado (rival lançou, pesquisa terminou) fica no log;
## - nada fica guardado: a lista é recalculada, então não vai para o save.

## Do mais grave para o menos. O nome também é o nível de cor e símbolo do UIKit.
const URGENTE := "error"
const ATENCAO := "warning"
const SUGESTAO := "info"
## Não é aba: é o card do modo construção.
const CONSTRUIR := "Construir"
## Meses de prazo do cenário que já pedem atenção.
const PRAZO_CURTO := 6
const ORDEM := [URGENTE, ATENCAO, SUGESTAO]


## [{nivel, painel, texto, detalhe, sub}], do mais grave para o menos. `painel` é
## o nome da aba onde se resolve e `sub`, a sub-aba ("" = a que estiver aberta).
static func listar(sim: Simulation) -> Array:
	var out := []
	if sim == null or not sim.state.is_funded() or sim.state.is_game_over():
		return out
	if _sem_ninguem_ainda(sim):
		_primeira_contratacao(sim, out)
		if not FounderSystem.exists(sim):
			_fundador(sim, out)
		return out
	_dinheiro(sim, out)
	_respostas(sim, out)
	_equipe_e_pesquisa(sim, out)
	_modelos(sim, out)
	_fornecedoras(sim, out)
	_fundador(sim, out)
	_campus(sim, out)
	_equipes(sim, out)
	_projetos(sim, out)
	_automacao(sim, out)
	_laco(sim, out)
	_objetivos(sim, out)
	_aposta(sim, out)
	var ordenada := []
	for nivel in ORDEM:
		ordenada.append_array(out.filter(func(p): return p.nivel == nivel))
	return ordenada


static func _add(out: Array, nivel: String, painel: String, texto: String, detalhe: String = "", sub: String = "") -> void:
	out.append({"nivel": nivel, "painel": painel, "texto": texto, "detalhe": detalhe, "sub": sub})


## Autonomia sem compute só faz parte do trabalho.
static func _automacao(sim: Simulation, out: Array) -> void:
	if AutomationSystem.coverage(sim) < 0.95:
		_add(out, ATENCAO, "Compute", "Modelo da casa sem compute", "Ele só faz %s do que as equipes pediram. Reserve mais compute interno ou baixe a autonomia." % UIKit.pct(AutomationSystem.coverage(sim), 0))
	if AuditSystem.at_risk(sim) and AuditSystem.coverage(sim) < 1.0:
		_add(out, ATENCAO, "Pessoas", "Modelos trabalhando sem revisão", "A Segurança confere %s do que eles fazem. Reforce a equipe ou baixe a autonomia." % UIKit.pct(AuditSystem.coverage(sim), 0))


## Geração pronta: o laço espera a decisão.
static func _laco(sim: Simulation, out: Array) -> void:
	var nova := LoopSystem.waiting(sim)
	if not nova.is_empty() and LoopSystem.decision_block_reason(sim) == "":
		_add(out, ATENCAO, "Modelos", "%s espera decisão" % nova.name, "Audite, solte ou descarte. O laço fica parado até lá.")
	if LoopSystem.agi_block_reason(sim) == "":
		_add(out, SUGESTAO, "Modelos", "Você pode anunciar a AGI", "O anúncio encerra a partida.")


## Prazo do cenário no fim e finais que já podem ser escolhidos.
static func _objetivos(sim: Simulation, out: Array) -> void:
	if ScenarioSystem.in_progress(sim) and ScenarioSystem.months_left(sim) <= PRAZO_CURTO:
		var n := ScenarioSystem.months_left(sim)
		_add(out, ATENCAO, "Estratégia", "Prazo do cenário acabando", "%s para o objetivo de %s." % ["Falta 1 mês" if n == 1 else "Faltam %d meses" % n, ScenarioSystem.def_of(sim).name], "finais")
	for def in EndingSystem.list(sim):
		if EndingSystem.block_reason(sim, def.id) == "":
			_add(out, SUGESTAO, "Estratégia", "Final aberto: %s" % def.name, "Você pode encerrar a partida assim quando quiser.", "finais")


## Aposta no fim e com a meta ainda longe.
static func _aposta(sim: Simulation, out: Array) -> void:
	var b := BetSystem.active(sim)
	if b.is_empty() or int(b.months_left) > int(BetSystem.cfg(sim).warn_months) or BetSystem.def_of(sim, b.bet_id).kind == "research":
		return
	var p := BetSystem.progress(sim)
	if not p.done:
		_add(out, ATENCAO, "Finanças", "%s perto do fim" % BetSystem.def_of(sim, b.bet_id).name, "%s. %s." % [p.text, "Falta 1 mês" if int(b.months_left) == 1 else "Faltam %d meses" % int(b.months_left)], "apostas")


## Projeto sem gente não anda; produto pronto não rende nada até sair.
static func _projetos(sim: Simulation, out: Array) -> void:
	for p in sim.state.projects:
		if ProjectSystem.squad(sim, p.id).is_empty():
			_add(out, ATENCAO, "Produtos", "%s sem ninguém" % p.name, "Coloque alguém no projeto ou cancele.")
	for p in sim.state.products:
		if p.launched == "":
			if ProjectSystem.launch_block_reason(sim, p) == "":
				_add(out, ATENCAO, "Produtos", "%s pronto para lançar" % p.name, "Escolha o preço e lance.")
		elif ProjectSystem.model_gap(sim, p) != "":
			_add(out, ATENCAO, "Produtos", "%s perdendo usuários" % p.name, "O produto %s." % ProjectSystem.model_gap(sim, p))
		elif ProjectSystem.staleness(sim, p) > 0.0 and not sim.state.projects.any(func(x): return x.kind == "versao" and x.target == p.id):
			_add(out, SUGESTAO, "Produtos", "%s está envelhecendo" % p.name, "Um projeto de versão nova traz os usuários de volta.")


## Conflito rende menos todo mês; equipe grande sem líder também.
static func _equipes(sim: Simulation, out: Array) -> void:
	for p in TeamSystem.conflicts(sim):
		_add(out, ATENCAO, "Pessoas", "%s e %s em conflito" % [p.a.name, p.b.name], "Faça uma mediação ou troque um dos dois de equipe.")
	for id in TeamSystem.IDS:
		if TeamSystem.span_term(sim, id, PeopleSystem.team(sim, id).size()) < 0.0:
			_add(out, SUGESTAO, "Pessoas", "%s precisa de líder" % TeamSystem.team_name(sim, id), "Com tanta gente e ninguém liderando, a equipe rende menos.")


## Mesa faltando rende menos todo dia; conquista guardada é só um lembrete.
static func _campus(sim: Simulation, out: Array) -> void:
	var sem := CampusSystem.without_desk(sim).size()
	if sem > 0:
		_add(out, ATENCAO, CONSTRUIR, "1 pessoa sem mesa" if sem == 1 else "%d pessoas sem mesa" % sem, "Rende menos e perde moral. Em Construir, ponha uma mesa no chão. Mudou de prédio? As suas estão no Inventário. Falta lugar? Veja a aba Prédio.")
	var terreno := SpaceSystem.plot(sim)
	if SpaceSystem.has_deed(sim) and terreno.blocks.is_empty():
		_add(out, SUGESTAO, CONSTRUIR, "Terreno parado", "A escritura já saiu. Em Construir, aba Prédio, construa ou venda.")
	for r in RoomSystem.rooms(sim):
		var falta := RoomSystem.missing(sim, r)
		if falta != "":
			_add(out, SUGESTAO, CONSTRUIR, "%s sem os móveis" % RoomSystem.kind_of(sim, r).name, "A função só vale com tudo no lugar. Falta: %s." % falta)
	for dc in sim.state.datacenters:
		if FaultSystem.in_blackout(dc) and dc.items.any(func(it): return it.lot != "" and not it.on):
			_add(out, ATENCAO, CONSTRUIR, "Datacenter sem energia", "A rede volta em %s. Gerador e baterias seguram a próxima queda." % UIKit.date_br(dc.blackout.until))
		var quebradas := FaultSystem.broken(dc).size()
		if quebradas > 0:
			_add(out, SUGESTAO, CONSTRUIR, "1 peça quebrada" if quebradas == 1 else "%d peças quebradas" % quebradas, "Voltam sozinhas no prazo do plano. O conserto expresso traz hoje.")
		var quentes := RackSystem.hot_racks(sim, dc)
		if quentes > 0:
			_add(out, ATENCAO, CONSTRUIR, "1 rack quente" if quentes == 1 else "%d racks quentes" % quentes, "Rendem menos. Ponha refrigeração perto deles ou use Montar por mim na aba Datacenter.")
	for id in sim.state.achievements:
		var item := str(sim.data.get_item("achievement", id).get("item", ""))
		if item != "" and CampusSystem.block_reason(sim, item) == "":
			_add(out, SUGESTAO, CONSTRUIR, "Conquista guardada: %s" % sim.data.get_item("campus_item", item).name, "Escolha um lugar para ela no escritório.")


static func _dinheiro(sim: Simulation, out: Array) -> void:
	var s := sim.state
	if s.cash < 0:
		_add(out, URGENTE, "Finanças", "Caixa negativo", "Volte ao azul em até %d fechamentos de mês ou o lab vai à falência." % maxi(1, int(sim.cfg.bankruptcy.grace_months) - s.months_negative + 1))
		return
	var meses := FinanceSystem.runway_months(sim)
	if meses >= 0.0 and meses < float(sim.cfg.bankruptcy.low_runway_months):
		_add(out, ATENCAO, "Finanças", "Caixa para %s meses" % UIKit.num(meses), "Corte custos, aumente a receita ou abra uma rodada em Investidores.")


## Perguntas com prazo: sem resposta, o jogo decide sozinho.
static func _respostas(sim: Simulation, out: Array) -> void:
	var s := sim.state
	for p in s.pending_incidents:
		_add(out, URGENTE, "Mundo", "Incidente: %s" % sim.data.get_item("incident", p.incident_id).get("name", p.incident_id), "Escolha a resposta até o fim do mês.")
	for p in s.stories.pending:
		_add(out, ATENCAO, "Mundo", "História: %s" % StorySystem.def_of(sim, p.story_id).name, "Decida até %s." % UIKit.date_br(p.deadline))
	for o in s.poach_offers:
		_add(out, URGENTE, "Pessoas", "%s quer levar %s" % [o.rival_name, o.name], "Cubra ou libere até %s." % UIKit.date_br(o.deadline))
	for r in s.customers.raids:
		_add(out, URGENTE, "Mercado", "%s quer os seus clientes" % sim.data.get_item("rival", r.rival_id).name, "%s deles têm proposta na mão. Responda até %s." % [UIKit.pct(float(r.slice), 0), UIKit.date_br(r.deadline)], "clientes")
	for p in s.pending_events:
		_add(out, ATENCAO, "Mundo", sim.data.get_item("world_event", p.event_id).get("name", p.event_id), "Decisão do calendário em aberto.")
	if not s.round_offers.is_empty():
		_add(out, ATENCAO, "Investidores", "Propostas de investimento: %d" % s.round_offers.size(), "Válidas até %s." % UIKit.date_br(s.round_offers[0].expires))
	for o in s.enterprise_offers:
		# Contrato que o modelo de hoje não atende não é decisão, é meta futura.
		if ProductSystem.requirement_gap(sim, o) == "":
			_add(out, ATENCAO, "Produtos", "Contrato: %s" % o.name, "%s por mês. Responda até %s." % [UIKit.money_short(o.monthly_value), UIKit.date_br(o.expires)])


static func _fundador(sim: Simulation, out: Array) -> void:
	if not FounderSystem.exists(sim):
		_add(out, SUGESTAO, "Fundador", "Crie seu fundador", "Esta partida ainda não tem um.")
	elif not FounderSystem.open_perks(sim).is_empty():
		_add(out, ATENCAO, "Fundador", "%s pode se especializar" % sim.state.founder.name, "Escolher um caminho fecha o outro.")
	elif FounderSystem.at_max(sim, sim.state.founder.focus) and FounderSystem.focus_wait(sim) == 0 \
			and sim.state.founder.skills.keys().any(func(id): return not FounderSystem.at_max(sim, id)):
		_add(out, SUGESTAO, "Fundador", "Foco no nível máximo", "Outro foco volta a render experiência.")


static func _modelos(sim: Simulation, out: Array) -> void:
	var s := sim.state
	var no_ar := s.active_model()
	var em_etapa := false
	for m in s.models:
		if m.launched:
			continue
		if ModelSystem.stage(m) != "pronto":
			em_etapa = true
		elif float(m.capability) > float(no_ar.get("capability", 0.0)) and m.id != LoopSystem.waiting(sim).get("id", ""):
			# Modelo pronto que não supera o que está no ar pode ficar guardado.
			_add(out, ATENCAO, "Modelos", "%s pronto para lançar" % m.name, "Lance agora ou faça red teaming antes.")
	var mercado := s.last_market
	if not no_ar.is_empty() and float(mercado.get("player_demand", 0.0)) > float(mercado.get("player_capacity", 0.0)) and not IncidentSystem.is_offline(sim):
		_add(out, ATENCAO, "Compute", "API sem capacidade", "Pedidos ficaram sem resposta no último mês. Aumente a inferência ou suba o preço.", "geral")
	if ComputeSystem.total_pflops(sim) <= 0.0:
		_add(out, SUGESTAO, "Compute", "Nenhuma GPU alugada", "Sem compute não há treino nem API.", "gpus")
	elif not s.training.is_empty():
		if not AutomationSystem.staffed(sim, "training") or ComputeSystem.training_pflops(sim) <= 0.0:
			_add(out, ATENCAO, "Pessoas" if not AutomationSystem.staffed(sim, "training") else "Compute", "Treino parado", "Falta gente na equipe de treino ou compute para treino.")
		elif ModelSystem.compute_pronto(s.training):
			_add(out, SUGESTAO, "Compute", "Compute de treino ocioso", "%s já usou todo o compute que precisa. Falta só o prazo mínimo." % s.training.name)
	elif not em_etapa and not LoopSystem.is_on(sim) and _pode_treinar(sim):
		_add(out, SUGESTAO, "Modelos", "Nenhum modelo em treino", "O compute de treino está parado.")


## Contrato perto do fim e volume pago sem uso.
static func _fornecedoras(sim: Simulation, out: Array) -> void:
	for c in sim.state.supply_contracts:
		if c.service == SupplierSystem.PROCESSING and SupplierSystem.processable(sim, c.supplier_id) <= 0.0:
			_add(out, SUGESTAO, "Compute", "Processamento sem uso", "A %s já tratou tudo o que consegue. Encerre o contrato ou compre mais dados." % SupplierSystem.get_def(sim, c.supplier_id).name, "contratos")
	var fora := SupplierSystem.storage_overflow(sim)
	if fora > float(SupplierSystem.cfg(sim).free_storage_btokens):
		_add(out, SUGESTAO, "Compute", "%s bi de dados sem contrato" % UIKit.num(fora, 0), "Um contrato de armazenamento guarda o mesmo por menos.", "dados")


## Lab recém-aberto. Quem perdeu a equipe no meio da partida vê a lista normal.
static func _sem_ninguem_ainda(sim: Simulation) -> bool:
	var s := sim.state
	return s.employees.is_empty() and s.clusters.is_empty() and s.models.is_empty() and s.researched.is_empty() \
			and s.month_acc.severance == 0 and s.cash >= 0


## Montar a equipe é o primeiro trabalho: o resto da lista espera por ele.
static func _primeira_contratacao(sim: Simulation, out: Array) -> void:
	if PeopleSystem.jobs_open(sim):
		_add(out, ATENCAO, "Pessoas", "Contrate a primeira pessoa", "Os candidatos estão na recepção. Clique num deles, ou compare todos em Pessoas. Comece pela Pesquisa.")
	else:
		_add(out, ATENCAO, "Pessoas", "Abra as vagas do lab", "Ainda é só você. Diga quem procura e os candidatos aparecem.")


static func _pode_treinar(sim: Simulation) -> bool:
	return Array(sim.cfg.training.get("required_techs", [])).all(func(id): return id in sim.state.researched)


static func _equipe_e_pesquisa(sim: Simulation, out: Array) -> void:
	if sim.state.employees.is_empty() and not AutomationSystem.TEAMS.any(func(t): return AutomationSystem.staffed(sim, t)):
		_add(out, ATENCAO, "Pessoas", "Lab sem equipe", "Contrate alguém: sem gente, nada anda.")
	elif not AutomationSystem.staffed(sim, "research"):
		_add(out, SUGESTAO, "Pessoas", "Ninguém na pesquisa", "Mova ou contrate alguém para a equipe de Pesquisa.")
	elif not AutomationSystem.staffed(sim, "training") and sim.state.training.is_empty() and _pode_treinar(sim):
		_add(out, SUGESTAO, "Pessoas", "Ninguém no treino", "Sem equipe de treino, nenhum modelo começa.")
	if ResearchSystem.current_target(sim) == "":
		var parada := AutomationSystem.staffed(sim, "research")
		_add(out, ATENCAO if parada else SUGESTAO, "Pesquisa", "Escolha uma pesquisa", "A equipe de pesquisa está parada." if parada else "")
