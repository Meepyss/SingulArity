extends Node
## Dono da partida em andamento (autoload "GameState").
##
## Guarda o DataRegistry e a Simulation atual, cria partidas, salva, carrega e
## repassa os sinais da simulação para o EventBus. A lógica em si está nas
## classes de sim/core, que não dependem deste autoload.

const DATA_ROOT := "res://data"

var data: DataRegistry
var sim: Simulation


func _ready() -> void:
	data = DataRegistry.new()
	data.load_dir(DATA_ROOT)
	data.validate_references()
	for e in data.errors:
		push_error("Dados: " + e)
	for w in data.warnings:
		push_warning("Dados: " + w)


func has_game() -> bool:
	return sim != null


## Começa uma partida. seed -1 = sortear.
func new_game(seed_value: int = -1, overrides: Dictionary = {}) -> void:
	if seed_value < 0:
		seed_value = SeededRng.random_seed()
	_set_sim(Simulation.create_new(data, seed_value, overrides))
	EventBus.game_started.emit(false)


## O mesmo, sem travar a tela: um cenário que começa anos depois simula tudo o que
## veio antes, e isso leva alguns segundos.
func new_game_in_background(seed_value: int = -1, overrides: Dictionary = {}) -> void:
	if seed_value < 0:
		seed_value = SeededRng.random_seed()
	var thread := Thread.new()
	thread.start(func(): return Simulation.create_new(data, seed_value, overrides))
	while thread.is_alive():
		await get_tree().process_frame
	_set_sim(thread.wait_to_finish())
	EventBus.game_started.emit(false)


func save_game(slot: String = "autosave") -> Error:
	if sim == null:
		return ERR_UNCONFIGURED
	var path := SaveSystem.slot_path(slot)
	var err := SaveSystem.save_to_file(sim, path)
	EventBus.game_saved.emit(path, err == OK, "" if err == OK else error_string(err))
	return err


func load_game(slot: String = "autosave") -> bool:
	var path := SaveSystem.slot_path(slot)
	var result := SaveSystem.load_from_file(path, data)
	if result.ok:
		_set_sim(result.sim)
		EventBus.game_started.emit(true)
	EventBus.game_loaded.emit(path, result.ok, result.error)
	return result.ok


func _set_sim(new_sim: Simulation) -> void:
	if sim != null:
		sim.clock.set_paused(true)
	sim = new_sim
	var c := sim.clock
	c.day_passed.connect(EventBus.day_passed.emit)
	c.month_passed.connect(EventBus.month_passed.emit)
	c.year_passed.connect(EventBus.year_passed.emit)
	c.speed_changed.connect(EventBus.speed_changed.emit)
	c.paused_changed.connect(EventBus.paused_changed.emit)
	sim.month_closed.connect(EventBus.month_closed.emit)
	sim.notified.connect(EventBus.sim_notification.emit)
	sim.changed.connect(EventBus.sim_changed.emit)
	sim.achieved.connect(EventBus.achieved.emit)
	sim.launched.connect(EventBus.launched.emit)
	sim.scenario_ended.connect(EventBus.scenario_ended.emit)
	sim.game_over.connect(EventBus.game_over.emit)
