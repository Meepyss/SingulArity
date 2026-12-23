extends SceneTree
## Mede o sinal mixado mesmo sem alto-falantes. Uso: godot --headless -s tools/audio_smoke.gd

var _meter := AudioEffectCapture.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		printerr(message)


func _peak() -> float:
	_meter.clear_buffer()
	await create_timer(0.5).timeout
	var frames := _meter.get_frames_available()
	_check(frames > 0, "O servidor de áudio não entregou amostras")
	var peak := 0.0
	for frame in _meter.get_buffer(frames):
		peak = maxf(peak, frame.length())
	return peak


func _run() -> void:
	_meter.buffer_length = 1.0
	AudioServer.add_bus_effect(0, _meter)
	var audio := Sonorizacao.new()
	audio.enabled = true
	root.add_child(audio)
	audio.set_volume("musica", 60)
	audio.set_volume("efeitos", 60)
	_check(Sonorizacao.BASE.loop and Sonorizacao.PULSE.loop, "As duas camadas precisam de loop")
	_check(is_equal_approx(Sonorizacao.BASE.get_length(), Sonorizacao.PULSE.get_length()), "Camadas de durações diferentes")
	_check(await _peak() > 0.01, "Base silenciosa")
	audio._music.seek(Sonorizacao.BASE.get_length() - 0.25)
	await create_timer(0.5).timeout
	_check(audio._music.playing and await _peak() > 0.01, "Música parou no fim do ciclo")
	# Isola a percussão para conferir a pausa e a retomada de verdade.
	audio._mix.set_sync_stream_volume(0, -80.0)
	await create_timer(0.15).timeout
	_check(await _peak() < 0.001, "Percussão audível na pausa")
	audio.set_running(true)
	await create_timer(1.3).timeout
	_check(await _peak() > 0.01, "Percussão não entrou")
	audio.set_running(false)
	await create_timer(1.3).timeout
	_check(await _peak() < 0.001, "Percussão não saiu")
	audio._mix.set_sync_stream_volume(0, 0.0)
	audio.set_volume("musica", 0)
	await create_timer(0.15).timeout
	_check(await _peak() < 0.001, "Música audível com volume zero")
	audio.cue(Sonorizacao.Cue.AWARD)
	audio.cue(Sonorizacao.Cue.SUCCESS)
	_check(await _peak() > 0.01, "Efeito silencioso com música desligada")
	_check(audio._event.stream == Sonorizacao.SOUNDS[Sonorizacao.Cue.AWARD], "Conquista perdeu a prioridade")
	audio.set_volume("efeitos", 0)
	audio.cue(Sonorizacao.Cue.PLACE)
	await create_timer(0.15).timeout
	_check(await _peak() < 0.001, "Efeitos audíveis com volume zero")
	audio.queue_free()
	await create_timer(0.15).timeout
	if not _failed:
		print("Áudio ok: base, pulso, pausa, prioridade e volumes independentes")
	quit(1 if _failed else 0)
