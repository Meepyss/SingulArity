class_name ComputeSystem
extends RefCounted
## Aluguel de GPUs na nuvem e divisão do compute entre treino, inferência e o
## trabalho interno do modelo da casa (ver AutomationSystem).
##
## Custo mensal cobrado por dia de uso (cancelar um avulso no meio do mês paga só
## os dias usados). Quem fornece, os contratos com prazo e as multas ficam no
## SupplierSystem; datacenter próprio e energia, no InfraSystem.


## Todas as ofertas, da geração mais antiga para a mais nova.
static func all_offers(sim: Simulation) -> Array:
	var offers := sim.data.get_all("gpu")
	offers.sort_custom(func(a, b): return a.unlock_year < b.unlock_year or (a.unlock_year == b.unlock_year and a.id < b.id))
	return offers


static func available_offers(sim: Simulation) -> Array:
	var year := sim.clock.date.year
	return all_offers(sim).filter(func(g): return int(g.unlock_year) <= year)


## `supplier_id` vazio aluga da fornecedora de referência. Contratos com prazo,
## desconto e multa ficam no SupplierSystem.
static func rent(sim: Simulation, gpu_id: String, qty: int, supplier_id: String = "") -> String:
	var g := sim.data.get_item("gpu", gpu_id)
	if g.is_empty():
		return "Oferta de GPU não encontrada."
	if supplier_id == "":
		if int(g.unlock_year) > sim.clock.date.year:
			return "%s só fica disponível em %d." % [g.name, int(g.unlock_year)]
		supplier_id = SupplierSystem.reference_id(sim)
	return SupplierSystem.sign(sim, supplier_id, SupplierSystem.COMPUTE, gpu_id, qty)


## Devolve `qty` unidades (ou todas, com qty <= 0).
static func release(sim: Simulation, cluster_id: String, qty: int = 0, accept_fee: bool = false) -> String:
	return SupplierSystem.release(sim, cluster_id, qty, accept_fee)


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


## Para onde o compute iria com outra fatia de treino e com `extra` PFLOPS a mais.
## É a conta que a tela mostra antes de o jogador soltar a divisão ou assinar.
static func split(sim: Simulation, share: float, extra: float = 0.0) -> Dictionary:
	var total := total_pflops(sim) + extra
	var network := InfraSystem.owned_training_pflops(sim) - InfraSystem.owned_pflops(sim)
	var free := 1.0 - internal_share(sim)
	return {"total": total, "internal": total * internal_share(sim), "network": network * free * share,
		"training": (total + network) * free * share, "inference": total * free * (1.0 - share)}


static func monthly_cost(sim: Simulation) -> int:
	var total := 0
	for c in sim.state.clusters:
		total += int(c.monthly_cost)
	return int(roundf(total * FounderSystem.mult(sim, "compute_cost")))
