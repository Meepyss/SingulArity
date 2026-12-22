extends TestCase
## Temas da interface: arquivos completos e texto legível em todos eles.


func after_each() -> void:
	UIKit.apply_tokens(ThemeTokens.DEFAULT_ID)


func test_todos_os_temas_sao_validos() -> void:
	assert_eq(ThemeTokens.ids()[0], ThemeTokens.DEFAULT_ID)
	for id in ThemeTokens.ids():
		var t = JSON.parse_string(FileAccess.get_file_as_string(ThemeTokens.DIR.path_join(id + ".json")))
		assert_eq("; ".join(ThemeTokens.validate(t)), "", id)
		assert_eq(t.id, id)


func test_validacao_aponta_token_faltando_e_cor_invalida() -> void:
	var t := ThemeTokens.read(ThemeTokens.DEFAULT_ID)
	t.colors.erase("accent")
	t.labs.helix = "roxo"
	assert_eq(ThemeTokens.validate(t).size(), 2, str(ThemeTokens.validate(t)))


func test_todo_rival_tem_cor() -> void:
	var reg := DataRegistry.new()
	reg.load_dir("res://data")
	for id in ThemeTokens.ids():
		UIKit.apply_tokens(id)
		for r in reg.get_all("rival"):
			assert_true(UIKit.LAB_COLORS.has(r.id), "%s sem cor em %s" % [r.id, id])


func test_tokens_chegam_ao_theme_do_godot() -> void:
	assert_true(UIKit.apply_tokens(ThemeTokens.DEFAULT_ID))
	assert_eq(UIKit.build_theme().get_color("font_color", "Label"), UIKit.TEXT)


## WCAG: 4,5:1 para texto e 3:1 para linha de gráfico.
func test_contraste_minimo() -> void:
	for id in ThemeTokens.ids():
		UIKit.apply_tokens(id)
		var c := UIKit._colors
		for key in ["text", "title", "muted", "accent", "good", "bad", "warn"]:
			_check(id, key, c[key], c.card, 4.5)
		_check(id, "aba", c.muted, c.bg, 4.5)
		_check(id, "botão", c.text, c.button, 4.5)
		_check(id, "botão hover", c.text, c.button_hover, 4.5)
		_check(id, "botão apertado", c.on_pressed, c.button_pressed, 4.5)
		for key in UIKit.LEVEL_COLORS:
			_check(id, "nível " + key, UIKit.LEVEL_COLORS[key], c.card, 4.5)
		for key in UIKit.LAB_COLORS:
			_check(id, "lab " + key, UIKit.LAB_COLORS[key], c.card, 3.0)
		for key in ["done", "researching", "available", "locked_prereq", "locked_area"]:
			_check(id, "técnica " + key, c.text, UIKit.TECH_COLORS[key], 4.5)
		for key in ["locked_year", "locked_branch"]:
			_check(id, "técnica " + key, c.muted, UIKit.TECH_COLORS[key], 4.5)


func _check(id: String, what: String, fg: Color, bg: Color, minimum: float) -> void:
	var a := _luminance(fg)
	var b := _luminance(bg)
	var ratio := (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)
	assert_true(ratio >= minimum, "%s, %s: contraste %.2f, mínimo %.1f" % [id, what, ratio, minimum])


func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


## Degraus de texto do guia visual. Tamanho fora da lista vira mais um "quase
## igual", que é o que deixava a interface sem hierarquia.
func test_texto_usa_a_escala() -> void:
	const ESCALA := ["12", "13", "14", "16", "20", "26", "44"]
	var re := RegEx.create_from_string("(?:UIKit|Glossary)\\.(?:label|muted|wrap|heading|nome|lab_tag|font_size)\\((?:.*?, )?(\\d\\d)(?=[,)])")
	for pasta in ["res://ui", "res://ui/panels", "res://ui/widgets"]:
		for f in DirAccess.get_files_at(pasta):
			if not f.ends_with(".gd"):
				continue
			for m in re.search_all(FileAccess.get_file_as_string(pasta.path_join(f))):
				assert_true(m.get_string(1) in ESCALA, "%s: %s" % [f, m.get_string(0)])


## Coluna de número só se compara de relance se os algarismos se alinham.
func test_algarismos_tem_a_mesma_largura() -> void:
	for id in ThemeTokens.ids():
		UIKit.apply_tokens(id)
		for fonte in [UIKit._body_font, UIKit.number_font]:
			assert_eq(fonte.get_string_size("1111").x, fonte.get_string_size("8888").x, id)
