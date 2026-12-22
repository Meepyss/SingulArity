class_name SimDate
extends RefCounted
## Data do calendário do jogo (gregoriano, com anos bissextos).
##
## É um objeto de valor: use copy() antes de guardar uma data que você não
## quer ver mudar quando o relógio avança.

enum Rollover { DAY, MONTH, YEAR }

var year: int
var month: int
var day: int


func _init(p_year: int = 2017, p_month: int = 1, p_day: int = 1) -> void:
	year = p_year
	month = p_month
	day = p_day


static func is_leap_year(y: int) -> bool:
	return (y % 4 == 0 and y % 100 != 0) or y % 400 == 0


static func days_in_month(y: int, m: int) -> int:
	match m:
		2:
			return 29 if is_leap_year(y) else 28
		4, 6, 9, 11:
			return 30
		_:
			return 31


## Avança um dia e diz o que virou: só o dia, o mês ou o ano.
func advance_day() -> Rollover:
	day += 1
	if day <= days_in_month(year, month):
		return Rollover.DAY
	day = 1
	month += 1
	if month <= 12:
		return Rollover.MONTH
	month = 1
	year += 1
	return Rollover.YEAR


## Mês anterior a esta data, no dia 1 (útil para "fechar" o mês que acabou).
func previous_month() -> SimDate:
	if month == 1:
		return SimDate.new(year - 1, 12, 1)
	return SimDate.new(year, month - 1, 1)


## Quantos meses separam esta data de `start` (ignora o dia).
func months_since(start: SimDate) -> int:
	return (year - start.year) * 12 + (month - start.month)


func copy() -> SimDate:
	return SimDate.new(year, month, day)


## Dias corridos desde uma data fixa, para subtrair datas.
func to_days() -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": day}) / 86400)


func equals(other: SimDate) -> bool:
	return other != null and year == other.year and month == other.month and day == other.day


func to_iso() -> String:
	return "%04d-%02d-%02d" % [year, month, day]


func to_year_month() -> String:
	return "%04d-%02d" % [year, month]


## Lê "AAAA-MM-DD". Devolve null se o texto for inválido.
static func from_iso(text: String) -> SimDate:
	var parts := text.split("-")
	if parts.size() != 3 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return null
	var y := parts[0].to_int()
	var m := parts[1].to_int()
	var d := parts[2].to_int()
	if m < 1 or m > 12 or d < 1 or d > days_in_month(y, m):
		return null
	return SimDate.new(y, m, d)
