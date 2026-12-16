extends TestCase

const TECH_OK := """{"type":"tech","items":[
	{"id":"a","name":"A","category":"x","research_cost":10,"unlock_year":2017,"requires":[]},
	{"id":"b","name":"B","category":"x","research_cost":20,"unlock_year":2018,"requires":["a"]}
]}"""


func test_dados_do_jogo_carregam_sem_erro() -> void:
	var reg := DataRegistry.new()
	reg.load_dir("res://data")
	reg.validate_references()
	assert_eq(reg.errors, [] as Array[String], "\n".join(reg.errors))
	assert_true(reg.count("tech") > 0)
	assert_true(reg.count("rival") >= 3)
	assert_eq(int(reg.get_config("balance").get("start_year")), 2017)


func test_carrega_e_ordena_por_id() -> void:
	var reg := DataRegistry.new()
	reg.load_text(TECH_OK)
	assert_false(reg.has_errors())
	assert_eq(reg.get_all("tech").map(func(t): return t.id), ["a", "b"])
	assert_eq(reg.get_item("tech", "b").name, "B")


func test_campo_ausente_e_tipo_errado() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"tech","items":[{"id":"a","name":3,"category":"x","research_cost":1,"unlock_year":2017}]}""", "t.json")
	assert_eq(reg.errors.size(), 2, "\n".join(reg.errors))
	assert_eq(reg.count("tech"), 0)


func test_json_invalido_e_tipo_desconhecido() -> void:
	var reg := DataRegistry.new()
	reg.load_text("{ quebrado", "q.json")
	reg.load_text("""{"type":"dragao","items":[]}""", "d.json")
	assert_eq(reg.errors.size(), 2)


func test_id_duplicado_e_override_de_mod() -> void:
	var reg := DataRegistry.new()
	reg.load_text(TECH_OK, "base.json")
	reg.load_text(TECH_OK, "base2.json")
	assert_eq(reg.errors.size(), 2, "duplicados sem override viram erro")
	var mod := DataRegistry.new()
	mod.load_text(TECH_OK, "base.json")
	mod.load_text(TECH_OK.replace("\"name\":\"B\"", "\"name\":\"B do mod\""), "mod.json", true)
	assert_false(mod.has_errors())
	assert_eq(mod.get_item("tech", "b").name, "B do mod")
	assert_eq(mod.warnings.size(), 2)


func test_prerequisito_inexistente_e_ciclo() -> void:
	var reg := DataRegistry.new()
	reg.load_text("""{"type":"tech","items":[
		{"id":"a","name":"A","category":"x","research_cost":1,"unlock_year":2017,"requires":["c"]},
		{"id":"c","name":"C","category":"x","research_cost":1,"unlock_year":2017,"requires":["a"]},
		{"id":"d","name":"D","category":"x","research_cost":1,"unlock_year":2017,"requires":["zzz"]}
	]}""")
	reg.validate_references()
	var text := "\n".join(reg.errors)
	assert_true(text.contains("zzz"), text)
	assert_true(text.contains("ciclo"), text)
