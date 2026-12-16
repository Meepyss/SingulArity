extends TestCase
## Glossário: validação dos dados, troca de {cfg:...} e conferência de que todo
## termo citado na interface existe no JSON.

const TERM_OK := """{"type":"glossary_term","items":[
	{"id":"a","term":"A","category":"basico","short":"curto","related":["b"]},
	{"id":"b","term":"B","category":"mercado","short":"curto"}
]}"""


func _registry() -> DataRegistry:
	var reg := DataRegistry.new()
	reg.load_dir("res://data")
	reg.validate_references()
	return reg


func test_categoria_invalida_e_relacionado_inexistente() -> void:
	var reg := DataRegistry.new()
	reg.load_text(TERM_OK)
	reg.validate_references()
	assert_false(reg.has_errors(), "\n".join(reg.errors))
	var bad := DataRegistry.new()
	bad.load_text("""{"type":"glossary_term","items":[
		{"id":"a","term":"A","category":"dragao","short":"x"},
		{"id":"b","term":"B","category":"basico","short":"x","related":["zzz"],"tech":"nao_existe"}]}""")
	bad.validate_references()
	assert_eq(bad.errors.size(), 3, "\n".join(bad.errors))


func test_resolve_troca_numeros_do_config() -> void:
	var cfg := {"market": {"price_elasticity": 1.2, "tokens": 1300000}, "x": {"share": 0.5}}
	assert_eq(Glossary.resolve("e = {cfg:market.price_elasticity}", cfg), "e = 1,2")
	assert_eq(Glossary.resolve("{cfg:market.tokens} tokens", cfg), "1.300.000 tokens")
	assert_eq(Glossary.resolve("{pct:x.share} do caminho", cfg), "50% do caminho")
	assert_eq(Glossary.resolve("{cfg:nao.existe}", cfg), "?")
	assert_eq(Glossary.resolve("sem chaves", cfg), "sem chaves")


func test_todo_texto_do_glossario_resolve() -> void:
	var reg := _registry()
	var cfg := Simulation.build_config(reg, {})
	assert_true(reg.count("glossary_term") >= 40)
	for t in reg.get_all("glossary_term"):
		for key in ["short", "long", "formula", "gains", "pays"]:
			var text := Glossary.resolve(str(t.get(key, "")), cfg)
			assert_false(text.contains("?") and not str(t.get(key, "")).contains("?"), "%s.%s tem caminho de config inválido: %s" % [t.id, key, text])
			assert_false(text.contains("{"), "%s.%s tem chave não trocada: %s" % [t.id, key, text])


func test_termos_usados_na_interface_existem() -> void:
	var reg := _registry()
	# Três formas de citar um termo: último argumento de label/title/kpi/attach
	# (o id vem depois do texto ou do controle), chamada direta com o id, e as
	# listas "for term_id in [...]" que montam fileiras de botões "?".
	var by_arg := RegEx.create_from_string(", \"([a-z_]+)\"(?:, \\d+)?(?:, UIKit\\.[A-Z]+)?\\)")
	var direct := RegEx.create_from_string("Glossary\\.(?:help_button|tooltip|get_term|open)\\(\"([a-z_]+)\"\\)")
	var lists := RegEx.create_from_string("for term_id in \\[([^\\]]*)\\]")
	var literal := RegEx.create_from_string("\"([a-z_]+)\"")
	var used := {}
	for path in _gd_files("res://ui"):
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if "Glossary.label(" in line or "Glossary.title(" in line or "Glossary.kpi(" in line or "Glossary.attach(" in line:
				for m in by_arg.search_all(line):
					used[m.get_string(1)] = path
			for m in direct.search_all(line):
				used[m.get_string(1)] = path
			for m in lists.search_all(line):
				for l in literal.search_all(m.get_string(1)):
					used[l.get_string(1)] = path
	assert_true(used.size() >= 30, "poucos termos encontrados: %s" % str(used.keys()))
	for id in used:
		assert_false(reg.get_item("glossary_term", id).is_empty(), "termo \"%s\" usado em %s não existe no glossário" % [id, used[id]])


func test_busca_ignora_acento_e_caixa() -> void:
	assert_eq(Glossary.normalize("Diluição"), "diluicao")


func _gd_files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out += _gd_files(dir.path_join(d))
	return out
