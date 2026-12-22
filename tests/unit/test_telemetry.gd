extends TestCase


func _read_lines(path: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(path).strip_edges().split("\n")


func test_csv_tem_cabecalho_e_uma_linha_por_mes() -> void:
	var data := DataRegistry.new()
	data.load_dir("res://data")
	var sim := Simulation.create_new(data, 42, {"start_cash": 1000, "campus.rent_mult": 100.0 / 12000.0})
	var writer := TelemetryWriter.new()
	var path := temp_dir().path_join("run.csv")
	assert_eq(writer.open(path, {"run_id": "teste", "seed": 42}), OK)
	sim.month_closed.connect(writer.write_row)
	sim.advance_months(12)
	writer.close()

	var lines := _read_lines(path)
	assert_eq(lines.size(), 13, "cabeçalho + 12 meses")
	assert_true(lines[0].begins_with("run_id,seed,month_index,month,cash"), lines[0])
	assert_true(lines[1].begins_with("teste,42,0,2017-01,900,"), lines[1])
	assert_true(lines[12].begins_with("teste,42,11,2017-12,-200,"), lines[12])


func test_coluna_nova_nao_desalinha() -> void:
	var writer := TelemetryWriter.new()
	var path := temp_dir().path_join("x.csv")
	writer.open(path, {})
	writer.write_row({"a": 1, "b": 2})
	writer.write_row({"a": 3, "b": 4, "c": 5})
	writer.write_row({"a": 6})
	writer.close()
	assert_eq(_read_lines(path), PackedStringArray(["a,b", "1,2", "3,4", "6,"]))


func test_formato_numerico() -> void:
	assert_eq(TelemetryWriter._format(5000000.0), "5000000")
	assert_eq(TelemetryWriter._format(0.125), "0.125")
	assert_eq(TelemetryWriter._format(12), "12")
	assert_eq(TelemetryWriter._format(true), "true")
