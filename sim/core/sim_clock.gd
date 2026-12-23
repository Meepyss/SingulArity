class_name SimClock
extends RefCounted
## Relógio da simulação. Não depende de cena: quem chama update(delta) é o
## autoload GameClock (no jogo) ou um script headless (em testes e lotes).
##
## São dois tempos. O calendário (`date`) é o único que a simulação enxerga: um
## sinal day_passed por dia do mês. O dia visível, com manhã, tarde e noite, é o
## que o jogador vê no campus: cada mês tem `visible_days` deles, e a hora sai da
## fração do mês que já passou. Por isso mudar `visible_days` muda quanto o mês
## demora, e não o que acontece nele.

signal day_passed(date: SimDate)
## Emitido no primeiro dia do mês novo. O mês que acabou é date.previous_month().
signal month_passed(date: SimDate)
signal year_passed(date: SimDate)
signal speed_changed(speed_index: int)
signal paused_changed(paused: bool)

## Quantas vezes cada velocidade é mais rápida que a duração normal do dia.
const DEFAULT_SPEEDS: Array[float] = [1.0, 4.0, 20.0]
const HOURS := 24.0

var date: SimDate
var start_date: SimDate
var speeds: Array[float] = []
var speed_index: int = 0
var paused: bool = true
## Limite de dias por update(). Se um frame travar (ex.: janela minimizada),
## o relógio não tenta "recuperar" centenas de dias de uma vez.
var max_days_per_update: int = 31

## Dias visíveis que fecham um mês, e segundos reais de cada um na velocidade 1x.
var visible_days: int = 3
var day_seconds: float = 120.0
## O dia visível vai de day_start até day_start + 24. A noite passa mais
## depressa: ocupa só `night_share` da duração do dia.
var day_start: float = 6.0
var night_start: float = 20.0
var night_share: float = 0.25

var _accumulator: float = 0.0


func _init(p_start: SimDate = null, p_speeds: Array = []) -> void:
	start_date = p_start.copy() if p_start != null else SimDate.new()
	date = start_date.copy()
	if p_speeds.is_empty():
		speeds = DEFAULT_SPEEDS.duplicate()
	else:
		for s in p_speeds:
			speeds.append(float(s))


## Lê o bloco "clock" do balance. Valor fora dos limites é ajustado.
func configure(c: Dictionary) -> void:
	visible_days = clampi(int(c.get("visible_days_per_month", visible_days)), int(c.get("visible_days_min", 1)), int(c.get("visible_days_max", 10)))
	day_seconds = maxf(1.0, float(c.get("day_seconds", day_seconds)))
	day_start = float(c.get("day_start_hour", day_start))
	night_start = float(c.get("night_start_hour", night_start))
	night_share = clampf(float(c.get("night_share", night_share)), 0.01, 0.99)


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
	_accumulator += delta * calendar_days_per_second()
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


## Dias do calendário por segundo real, na velocidade atual. Varia um pouco com
## o tamanho do mês, para o dia visível durar sempre o mesmo.
func calendar_days_per_second() -> float:
	return SimDate.days_in_month(date.year, date.month) / (visible_days * day_seconds) * speeds[speed_index]


## Dias visíveis desde o começo da partida, com a fração do dia de agora.
func visible_time() -> float:
	var month := (date.day - 1 + _accumulator) / SimDate.days_in_month(date.year, date.month)
	return (months_elapsed() + minf(month, 0.999999)) * visible_days


## Dia visível dentro do mês, de 1 a visible_days.
func visible_day() -> int:
	return int(visible_time()) % visible_days + 1


## Hora do campus, de day_start até day_start + 24: depois da meia-noite segue
## em 25, 26... porque ainda é a noite do mesmo dia.
func hour() -> float:
	return hour_at(fposmod(visible_time(), 1.0))


## Fração do dia visível (0 a 1) -> hora.
func hour_at(fraction: float) -> float:
	var day_share := 1.0 - night_share
	if fraction < day_share:
		return lerpf(day_start, night_start, fraction / day_share)
	return lerpf(night_start, day_start + HOURS, (fraction - day_share) / night_share)


## Hora -> fração do dia visível. Inverso de hour_at.
func fraction_at(p_hour: float) -> float:
	var day_share := 1.0 - night_share
	if p_hour < night_start:
		return maxf(0.0, inverse_lerp(day_start, night_start, p_hour)) * day_share
	return day_share + minf(1.0, inverse_lerp(night_start, day_start + HOURS, p_hour)) * night_share


## Segundos reais entre duas horas do mesmo dia, na velocidade atual.
func seconds_between(from_hour: float, to_hour: float) -> float:
	return (fraction_at(to_hour) - fraction_at(from_hour)) * day_seconds / speeds[speed_index]


func months_elapsed() -> int:
	return date.months_since(start_date)


func to_dict() -> Dictionary:
	return {
		"date": date.to_iso(),
		"start_date": start_date.to_iso(),
		"speed_index": speed_index,
	}


## O relógio carregado sempre começa pausado: o jogador decide quando seguir.
## A fração do dia do calendário não vai para o save: a hora do campus volta ao
## começo daquele dia. Com 3 dias por mês, recua até cerca de 1h30 (5h à noite).
static func from_dict(d: Dictionary, p_speeds: Array = []) -> SimClock:
	var start := SimDate.from_iso(str(d.get("start_date", "")))
	var current := SimDate.from_iso(str(d.get("date", "")))
	if start == null or current == null:
		return null
	var clock := SimClock.new(start, p_speeds)
	clock.date = current
	clock.speed_index = clampi(int(d.get("speed_index", 0)), 0, clock.speeds.size() - 1)
	return clock
