class_name SimClock
extends RefCounted
## Relógio da simulação. Não depende de cena: quem chama update(delta) é o
## autoload GameClock (no jogo) ou um script headless (em testes e lotes).

signal day_passed(date: SimDate)
## Emitido no primeiro dia do mês novo. O mês que acabou é date.previous_month().
signal month_passed(date: SimDate)
signal year_passed(date: SimDate)
signal speed_changed(speed_index: int)
signal paused_changed(paused: bool)

## Dias de jogo por segundo real em cada velocidade.
const DEFAULT_SPEEDS: Array[float] = [1.0, 3.0, 10.0]

var date: SimDate
var start_date: SimDate
var speeds: Array[float] = []
var speed_index: int = 0
var paused: bool = true
## Limite de dias por update(). Se um frame travar (ex.: janela minimizada),
## o relógio não tenta "recuperar" centenas de dias de uma vez.
var max_days_per_update: int = 31

var _accumulator: float = 0.0


func _init(p_start: SimDate = null, p_speeds: Array = []) -> void:
	start_date = p_start.copy() if p_start != null else SimDate.new()
	date = start_date.copy()
	if p_speeds.is_empty():
		speeds = DEFAULT_SPEEDS.duplicate()
	else:
		for s in p_speeds:
			speeds.append(float(s))


func set_speed(index: int) -> void:
	index = clampi(index, 0, speeds.size() - 1)
	if index == speed_index:
		return
	speed_index = index
	speed_changed.emit(speed_index)


func set_paused(value: bool) -> void:
	if value == paused:
		return
	paused = value
	paused_changed.emit(paused)


func toggle_pause() -> void:
	set_paused(not paused)


## Avança o tempo real `delta` (segundos). Devolve quantos dias de jogo passaram.
func update(delta: float) -> int:
	if paused:
		return 0
	_accumulator += delta * speeds[speed_index]
	var days := 0
	# Rechecar `paused` a cada dia: um evento do dia (pausa automática) pode
	# parar o relógio no meio de um frame com vários dias acumulados.
	while _accumulator >= 1.0 and days < max_days_per_update and not paused:
		_accumulator -= 1.0
		advance_day()
		days += 1
	if days >= max_days_per_update or paused:
		_accumulator = 0.0
	return days


## Avança exatamente um dia e emite os sinais na ordem dia, mês, ano.
func advance_day() -> void:
	var rollover := date.advance_day()
	day_passed.emit(date)
	if rollover != SimDate.Rollover.DAY:
		month_passed.emit(date)
	if rollover == SimDate.Rollover.YEAR:
		year_passed.emit(date)


func months_elapsed() -> int:
	return date.months_since(start_date)


func to_dict() -> Dictionary:
	return {
		"date": date.to_iso(),
		"start_date": start_date.to_iso(),
		"speed_index": speed_index,
	}


## O relógio carregado sempre começa pausado: o jogador decide quando seguir.
static func from_dict(d: Dictionary, p_speeds: Array = []) -> SimClock:
	var start := SimDate.from_iso(str(d.get("start_date", "")))
	var current := SimDate.from_iso(str(d.get("date", "")))
	if start == null or current == null:
		return null
	var clock := SimClock.new(start, p_speeds)
	clock.date = current
	clock.speed_index = clampi(int(d.get("speed_index", 0)), 0, clock.speeds.size() - 1)
	return clock
