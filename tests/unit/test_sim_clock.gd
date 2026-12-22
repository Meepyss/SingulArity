extends TestCase

var clock: SimClock
var months: Array = []
var years: int = 0


func before_each() -> void:
	clock = SimClock.new(SimDate.new(2017, 1, 1), [1.0, 3.0, 10.0])
	# Em janeiro, um dia do calendário por segundo na velocidade 1x.
	clock.visible_days = 1
	clock.day_seconds = 31.0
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


func test_dias_visiveis_fecham_o_mes_e_duram_o_mesmo() -> void:
	for dias in [1, 3, 10]:
		var c := SimClock.new(SimDate.new(2017, 1, 1), [1.0])
		c.configure({"visible_days_per_month": dias, "day_seconds": 120})
		c.set_paused(false)
		var vistos := {}
		var segundos := 0
		# Janeiro (31 dias) e fevereiro (28) demoram o mesmo.
		while c.months_elapsed() < 2:
			vistos["%d-%d" % [c.date.month, c.visible_day()]] = true
			c.update(1.0)
			segundos += 1
		assert_eq(vistos.size(), dias * 2)
		assert_true(absi(segundos - dias * 240) <= 2, "%d dias: %d s" % [dias, segundos])


func test_dias_por_mes_fora_do_limite_sao_ajustados() -> void:
	for par in [[0, 1], [3, 3], [99, 10]]:
		clock.configure({"visible_days_per_month": par[0], "visible_days_min": 1, "visible_days_max": 10})
		assert_eq(clock.visible_days, par[1])


func test_hora_vai_da_manha_a_madrugada() -> void:
	assert_eq(clock.hour(), 8.0)
	var antes := 0.0
	for i in 100:
		var h := clock.hour_at(i / 100.0)
		assert_true(h > antes and h < 32.0)
		assert_true(is_equal_approx(clock.fraction_at(h), i / 100.0))
		antes = h
	# A noite passa mais depressa que o dia.
	assert_true(clock.seconds_between(20.0, 32.0) < clock.seconds_between(8.0, 20.0))


func test_carregar_volta_ao_comeco_do_dia_do_calendario() -> void:
	clock.set_paused(false)
	clock.update(5.0)
	var hora := clock.hour()
	clock.update(0.5)
	var copy := SimClock.from_dict(clock.to_dict(), [1.0, 3.0, 10.0])
	copy.visible_days = 1
	assert_true(copy.date.equals(clock.date))
	assert_true(is_equal_approx(copy.hour(), hora))


func after_each() -> void:
	# Quebra o ciclo teste -> relógio -> lambda -> teste, senão o Godot acusa vazamento.
	clock = null
