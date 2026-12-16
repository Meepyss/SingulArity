extends TestCase


func test_anos_bissextos() -> void:
	assert_true(SimDate.is_leap_year(2020))
	assert_true(SimDate.is_leap_year(2000))
	assert_false(SimDate.is_leap_year(1900))
	assert_false(SimDate.is_leap_year(2017))
	assert_eq(SimDate.days_in_month(2024, 2), 29)
	assert_eq(SimDate.days_in_month(2023, 2), 28)


func test_virada_de_mes_e_ano() -> void:
	var d := SimDate.new(2017, 1, 31)
	assert_eq(d.advance_day(), SimDate.Rollover.MONTH)
	assert_eq(d.to_iso(), "2017-02-01")
	d = SimDate.new(2017, 12, 31)
	assert_eq(d.advance_day(), SimDate.Rollover.YEAR)
	assert_eq(d.to_iso(), "2018-01-01")


func test_um_ano_tem_365_dias() -> void:
	var d := SimDate.new(2017, 1, 1)
	for i in 365:
		d.advance_day()
	assert_eq(d.to_iso(), "2018-01-01")


func test_iso_ida_e_volta() -> void:
	var d := SimDate.from_iso("2019-07-15")
	assert_not_null(d)
	assert_eq(d.to_iso(), "2019-07-15")
	assert_null(SimDate.from_iso("2019-02-30"))
	assert_null(SimDate.from_iso("lixo"))


func test_mes_anterior_e_meses_desde() -> void:
	assert_eq(SimDate.new(2018, 1, 1).previous_month().to_year_month(), "2017-12")
	assert_eq(SimDate.new(2019, 3, 10).months_since(SimDate.new(2017, 1, 1)), 26)
