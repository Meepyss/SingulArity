extends Node
## Liga o relógio da simulação ao tempo real (autoload "GameClock").
##
## Só existe para o jogo com janela: chama SimClock.update(delta) a cada frame.
## Testes e o simulador headless avançam o SimClock direto, sem este nó.

func _process(delta: float) -> void:
	if GameState.has_game():
		GameState.sim.clock.update(delta)


func is_paused() -> bool:
	return not GameState.has_game() or GameState.sim.clock.paused


func toggle_pause() -> void:
	if GameState.has_game():
		GameState.sim.clock.toggle_pause()


func set_paused(value: bool) -> void:
	if GameState.has_game():
		GameState.sim.clock.set_paused(value)


## Escolher uma velocidade também despausa, como na maioria dos tycoons.
func set_speed(index: int) -> void:
	if GameState.has_game():
		GameState.sim.clock.set_speed(index)
		GameState.sim.clock.set_paused(false)


func current_date() -> SimDate:
	return GameState.sim.clock.date if GameState.has_game() else null
