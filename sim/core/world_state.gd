class_name WorldState
extends RefCounted
## Estado da empresa do jogador e do mundo. Só dados: as regras ficam em
## Simulation e nos sistemas da Fase 1.
##
## Dinheiro é int (dólares inteiros) para não acumular erro de ponto flutuante
## mês após mês. Um double representa inteiros exatos até 2^53 (~9 quatrilhões),
## então o JSON do save também guarda esse valor sem perda.

var company_name: String = "Novo Lab"
var cash: int = 0
var monthly_fixed_costs: int = 0

# Campos que a Fase 1 vai preencher. Já existem para a telemetria ter colunas
# estáveis desde o primeiro CSV.
var compute_pflops: float = 0.0
var market_share: float = 0.0
var capability_score: float = 0.0
var safety_score: float = 0.0


func to_dict() -> Dictionary:
	return {
		"company_name": company_name,
		"cash": cash,
		"monthly_fixed_costs": monthly_fixed_costs,
		"compute_pflops": compute_pflops,
		"market_share": market_share,
		"capability_score": capability_score,
		"safety_score": safety_score,
	}


static func from_dict(d: Dictionary) -> WorldState:
	var s := WorldState.new()
	s.company_name = str(d.get("company_name", s.company_name))
	s.cash = int(d.get("cash", 0))
	s.monthly_fixed_costs = int(d.get("monthly_fixed_costs", 0))
	s.compute_pflops = float(d.get("compute_pflops", 0.0))
	s.market_share = float(d.get("market_share", 0.0))
	s.capability_score = float(d.get("capability_score", 0.0))
	s.safety_score = float(d.get("safety_score", 0.0))
	return s


## Métricas de negócio do mês, na ordem das colunas do CSV de telemetria.
func metrics() -> Dictionary:
	return {
		"cash": cash,
		"monthly_fixed_costs": monthly_fixed_costs,
		"compute_pflops": compute_pflops,
		"market_share": market_share,
		"capability_score": capability_score,
		"safety_score": safety_score,
	}
