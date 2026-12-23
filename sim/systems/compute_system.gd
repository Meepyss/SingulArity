class_name ComputeSystem
extends RefCounted
## Aluguel de GPUs na nuvem e divisão do compute entre treino, inferência e o
## trabalho interno do modelo da casa (ver AutomationSystem).
##
## Na Fase 1 só existe nuvem: sem investimento inicial, custo mensal cobrado por
## dia de uso (cancelar no meio do mês paga só os dias usados). Datacenter
## próprio e energia entram na Fase 2.


## Todas as ofertas, da geração mais antiga para a mais nova.
static func all_offers(sim: Simulation) -> Array:
	var offers := sim.data.get_all("gpu")
	offers.sort_custom(func(a, b): return a.unlock_year < b.unlock_year or (a.unlock_year == b.unlock_year and a.id < b.id))
	return offers


static func available_offers(sim: Simulation) -> Array:
	var year := sim.clock.date.year
	return all_offers(sim).filter(func(g): return int(g.unlock_year) <= year)


static func rent(sim: Simulation, gpu_id: String, qty: int) -> String:
	var g := sim.data.get_item("gpu", gpu_id)
	if g.is_empty():
		return "Oferta de GPU não encontrada."
	if int(g.unlock_year) > sim.clock.date.year:
		return "%s só fica disponível em %d." % [g.name, int(g.unlock_year)]
	if qty <= 0:
		return "Quantidade precisa ser positiva."
	var s := sim.state
	# Contratos da mesma oferta se somam numa linha só.
	for c in s.clusters:
		if c.gpu_id == gpu_id:
			c.qty += qty
			c.monthly_cost = c.qty * int(g.monthly_cost)
			return ""
	s.clusters.append({
		"id": s.new_id("c"),
		"gpu_id": gpu_id,
		"name": g.name,
		"qty": qty,
		"pflops_each": float(g.pflops),
		"monthly_cost": qty * int(g.monthly_cost),
		"since": sim.clock.date.to_iso(),
	})
	return ""


## Devolve `qty` unidades (ou todas, com qty <= 0).
static func release(sim: Simulation, cluster_id: String, qty: int = 0) -> String:
	var s := sim.state
	var c := s.find_by_id(s.clusters, cluster_id)
	if c.is_empty():
		return "Contrato não encontrado."
	if qty <= 0 or qty >= c.qty:
		s.clusters.erase(c)
	else:
		c.qty -= qty
		c.monthly_cost = c.qty * int(sim.data.get_item("gpu", c.gpu_id).monthly_cost)
	return ""


static func set_training_share(sim: Simulation, share: float) -> String:
	sim.state.training_share = clampf(share, 0.0, 1.0)
	return ""


static func total_pflops(sim: Simulation) -> float:
	var total := InfraSystem.owned_pflops(sim)
	for c in sim.state.clusters:
		total += c.qty * c.pflops_each
	return total


static func internal_share(sim: Simulation) -> float:
	return float(sim.state.automation.get("compute_share", 0.0))


static func internal_pflops(sim: Simulation) -> float:
	return total_pflops(sim) * internal_share(sim)


## `training_share` divide o que sobra do trabalho interno. A rede do datacenter
## só muda o que o hardware próprio rende no treino.
static func training_pflops(sim: Simulation) -> float:
	var network := InfraSystem.owned_training_pflops(sim) - InfraSystem.owned_pflops(sim)
	return (total_pflops(sim) + network) * (1.0 - internal_share(sim)) * sim.state.training_share


static func inference_pflops(sim: Simulation) -> float:
	return total_pflops(sim) * (1.0 - internal_share(sim)) * (1.0 - sim.state.training_share)


static func monthly_cost(sim: Simulation) -> int:
	var total := 0
	for c in sim.state.clusters:
		total += int(c.monthly_cost)
	return int(roundf(total * FounderSystem.mult(sim, "compute_cost")))
