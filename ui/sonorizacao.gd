class_name Sonorizacao
extends Node
## A música segue em tempo real. O relógio do jogo só abre e fecha a camada
## rítmica, sem reiniciar o compasso quando o jogador pausa ou muda de aba.

const BASE := preload("res://assets/audio/expediente.ogg")
const PULSE := preload("res://assets/audio/pulso.ogg")
# Em ordem de prioridade: se vários sinais chegam juntos, só toca o mais importante.
enum Cue { TAP, CLOSE, OPEN, PLACE, SUCCESS, ALERT, AWARD, END }
const SOUNDS := [
	preload("res://assets/audio/toque.wav"),
	preload("res://assets/audio/fechar.wav"),
	preload("res://assets/audio/abrir.wav"),
	preload("res://assets/audio/encaixe.wav"),
	preload("res://assets/audio/pronto.wav"),
	preload("res://assets/audio/alerta.wav"),
	preload("res://assets/audio/conquista.wav"),
	preload("res://assets/audio/fim.wav"),
]

## O driver sem saída dos testes de interface dispensa a decodificação.
## O teste de áudio ativa a reprodução para medir o próprio sinal.
var enabled := AudioServer.get_driver_name() != "Dummy"

var _mix := AudioStreamSynchronized.new()
var _music := AudioStreamPlayer.new()
var _action := AudioStreamPlayer.new()
var _event := AudioStreamPlayer.new()
var _pulse := 0.0
var _running := false
var _pending := -1
var _next_event := 0
var _next_action := 0


func _ready() -> void:
	for player in [_music, _action, _event]:
		add_child(player)
	_mix.stream_count = 2
	_mix.set_sync_stream(0, BASE)
	_mix.set_sync_stream(1, PULSE)
	_mix.set_sync_stream_volume(1, -80.0)
	_music.stream = _mix
	set_volume("musica", Preferencias.volume("musica"))
	set_volume("efeitos", Preferencias.volume("efeitos"))
	if enabled:
		_music.play()


func set_volume(channel: String, percent: int) -> void:
	var gain := clampf(percent / 100.0, 0.0, 1.0)
	if channel == "musica":
		_music.volume_linear = gain
	else:
		Sons.volume = gain  # inclui a cena de lançamento
		_action.volume_linear = gain
		_event.volume_linear = gain
		if gain == 0:
			_pending = -1
			_action.stop()
			_event.stop()


func set_running(running: bool) -> void:
	_running = running


func _process(delta: float) -> void:
	var target := 1.0 if _running else 0.0
	if _pulse != target:
		_pulse = move_toward(_pulse, target, delta / 1.2)
		_mix.set_sync_stream_volume(1, linear_to_db(maxf(0.0001, _pulse)))


func cue(id: Cue) -> void:
	if not enabled or _action.volume_linear <= 0.0:
		return
	if _pending == -1:
		_play_pending.call_deferred()
	_pending = maxi(_pending, id)


func _play_pending() -> void:
	var id := _pending
	_pending = -1
	if id < 0:
		return
	# Em alta velocidade podem fechar vários eventos seguidos. Os cliques
	# continuam respondendo mesmo durante a cauda de uma conquista.
	var now := Time.get_ticks_msec()
	var player := _action
	if id >= Cue.SUCCESS:
		if id < Cue.AWARD and now < _next_event and not (id == Cue.ALERT and _event.stream == SOUNDS[Cue.SUCCESS]):
			return
		_next_event = now + (1800 if id >= Cue.AWARD else 950)
		player = _event
	else:
		if now < _next_action:
			return
		_next_action = now + 65
	player.stream = SOUNDS[id]
	player.play()


func _exit_tree() -> void:
	for player in [_music, _action, _event]:
		player.stop()
		player.stream = null
