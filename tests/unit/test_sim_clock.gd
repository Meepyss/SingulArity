extends TestCase

var clock: SimClock
var months: Array = []
var years: int = 0


func before_each() -> void:
	clock = SimClock.new(SimDate.new(2017, 1, 1), [1.0, 3.0, 10.0])
	months = []
	years = 0
	clock.month_passed.connect(func(d: SimDate): months.append(d.previous_month().to_year_month()))
	clock.year_passed.connect(func(_d): years += 1)


func test_comeca_pausado_e_nao_avanca() -> void:
	assert_true(clock.paused)
	assert_eq(clock.update(10.0), 0)
	assert_eq(clock.date.to_iso(), "2017-01-01")


func test_velocidade_controla_dias_por_segundo() -> void:
	clock.set_paused(false)
	assert_eq(clock.update(1.0), 1)
	clock.set_speed(2)
	assert_eq(clock.update(1.0), 10)
	assert_eq(clock.date.to_iso(), "2017-01-12")


func test_acumula_frações_de_segundo() -> void:
	clock.set_paused(false)
	var total := 0
	for i in 10:
		total += clock.update(0.25)
	assert_eq(total, 2)


func test_limite_de_dias_por_frame() -> void:
	clock.set_paused(false)
	clock.set_speed(2)
	assert_eq(clock.update(100.0), clock.max_days_per_update)
	# o excesso é descartado, não "cobrado" no frame seguinte
	assert_eq(clock.update(0.0), 0)


func test_sinais_de_mes_e_ano() -> void:
	for i in 365:
		clock.advance_day()
	assert_eq(months.size(), 12)
	assert_eq(months[0], "2017-01")
	assert_eq(months[11], "2017-12")
	assert_eq(years, 1)
	assert_eq(clock.months_elapsed(), 12)


func test_salvar_e_carregar() -> void:
	clock.set_speed(1)
	for i in 40:
		clock.advance_day()
	var copy := SimClock.from_dict(clock.to_dict(), [1.0, 3.0, 10.0])
	assert_true(copy.date.equals(clock.date))
	assert_true(copy.start_date.equals(clock.start_date))
	assert_eq(copy.speed_index, 1)
	assert_true(copy.paused, "carregar sempre volta pausado")


func after_each() -> void:
	# Quebra o ciclo teste -> relógio -> lambda -> teste, senão o Godot acusa vazamento.
	clock = null
