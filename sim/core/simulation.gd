class_name Simulation
extends RefCounted
## A partida inteira, sem nenhuma dependência de cena ou de autoload.
##
## Junta relógio, estado, RNG e dados. O jogo usa uma instância dentro do
## autoload GameState; testes e o tools/simulate.gd criam a sua direto. É isso
## que permite rodar 100 partidas headless para balancear.

## Emitido depois de fechar cada mês, com a linha pronta para a telemetria.
signal month_closed(row: Dictionary)

var clock: SimClock
var state: WorldState
var rng: SeededRng
var data: DataRegistry


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Cria uma partida nova a partir do config "balance" e de uma seed.
## `overrides` permite trocar qualquer valor do balance (útil em testes).
static func create_new(p_data: DataRegistry, p_seed: int, overrides: Dictionary = {}) -> Simulation:
	var cfg: Dictionary = p_data.get_config("balance").duplicate()
	cfg.merge(overrides, true)

	var sim := Simulation.new()
	sim.data = p_data
	sim.rng = SeededRng.new(p_seed)
	var start := SimDate.new(int(cfg.get("start_year", 2017)), int(cfg.get("start_month", 1)), 1)
	sim.clock = SimClock.new(start, cfg.get("clock_speeds", []))
	sim.state = WorldState.new()
	sim.state.company_name = str(cfg.get("company_name", "Novo Lab"))
	sim.state.cash = int(cfg.get("start_cash", 0))
	sim.state.monthly_fixed_costs = int(cfg.get("monthly_fixed_costs", 0))
	sim._connect_clock()
	return sim


func _connect_clock() -> void:
	clock.month_passed.connect(_on_month_passed)


func _on_month_passed(date: SimDate) -> void:
	var closed_month := date.previous_month()
	_run_monthly_tick()
	month_closed.emit(build_metrics_row(closed_month))


## Tick mensal. Na Fase 0 só desconta os custos fixos; a Fase 1 pluga aqui
## receita, salários, compute, mercado e decisões dos rivais.
func _run_monthly_tick() -> void:
	state.cash -= state.monthly_fixed_costs


func build_metrics_row(closed_month: SimDate) -> Dictionary:
	var row := {
		"month_index": closed_month.months_since(clock.start_date),
		"month": closed_month.to_year_month(),
	}
	row.merge(state.metrics())
	return row


## Avança `months` meses completos de uma vez (headless, ignora pausa).
func advance_months(months: int) -> void:
	var target := clock.months_elapsed() + months
	while clock.months_elapsed() < target:
		clock.advance_day()


func to_dict() -> Dictionary:
	return {
		"clock": clock.to_dict(),
		"state": state.to_dict(),
		"rng": rng.to_dict(),
	}


static func from_dict(d: Dictionary, p_data: DataRegistry) -> Simulation:
	var speeds: Array = p_data.get_config("balance").get("clock_speeds", [])
	var clock := SimClock.from_dict(d.get("clock", {}), speeds)
	if clock == null:
		return null
	var sim := Simulation.new()
	sim.data = p_data
	sim.clock = clock
	sim.state = WorldState.from_dict(d.get("state", {}))
	sim.rng = SeededRng.from_dict(d.get("rng", {}))
	sim._connect_clock()
	return sim
