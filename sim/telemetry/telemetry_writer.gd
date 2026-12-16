class_name TelemetryWriter
extends RefCounted
## Grava uma linha de CSV por mês de jogo, pronta para pandas, DuckDB ou SQL.
##
## Formato "longo por partida": um arquivo por partida, uma linha por mês, com
## run_id e seed repetidos em toda linha. Isso permite concatenar centenas de
## arquivos com pd.concat (ou um glob no DuckDB) sem nenhum join.
##
## As colunas são fixadas pela primeira linha. Colunas novas que apareçam
## depois são ignoradas com aviso, para o CSV nunca ficar desalinhado.

var path: String = ""
var run_meta: Dictionary = {}
var columns: PackedStringArray = []
var rows_written: int = 0

var _file: FileAccess


func open(p_path: String, p_run_meta: Dictionary) -> Error:
	close()
	path = p_path
	run_meta = p_run_meta
	columns = PackedStringArray()
	rows_written = 0
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return FileAccess.get_open_error()
	return OK


func is_open() -> bool:
	return _file != null


func write_row(metrics: Dictionary) -> void:
	if _file == null:
		return
	var row := run_meta.duplicate()
	row.merge(metrics, true)
	if columns.is_empty():
		columns = PackedStringArray(row.keys())
		_file.store_csv_line(columns)
	else:
		for key in row:
			if not columns.has(str(key)):
				push_warning("Telemetria: coluna \"%s\" ignorada (não estava no cabeçalho)" % key)
	var values := PackedStringArray()
	for col in columns:
		values.append(_format(row.get(col, "")))
	_file.store_csv_line(values)
	# flush a cada linha: se o jogo travar, os meses já jogados ficam no disco.
	_file.flush()
	rows_written += 1


func close() -> void:
	if _file != null:
		_file.close()
		_file = null


## Ponto como separador decimal e sem notação científica para valores comuns.
static func _format(value) -> String:
	match typeof(value):
		TYPE_FLOAT:
			if is_equal_approx(value, roundf(value)) and absf(value) < 1e15:
				return str(int(value))
			return String.num(value, 6)
		_:
			return str(value)


## Nome padrão de arquivo: data/hora real + seed. Ex.: 20261216_011500_seed42.csv
static func default_run_id(seed_value: int) -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d_seed%d" % [t.year, t.month, t.day, t.hour, t.minute, t.second, seed_value]
