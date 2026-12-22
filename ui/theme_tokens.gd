class_name ThemeTokens
extends RefCounted
## Estilo visual da interface como design tokens: um JSON em ui/temas/ com cores,
## cores dos labs, fontes e formas. Quem aplica os valores é o UIKit.
##
## Por que JSON e não um Theme .tres: os nomes dos tokens são os mesmos que
## viram variáveis no Figma, e trocar uma cor é editar uma linha. Custo: não há
## prévia no editor do Godot; use tools/ui_smoke.gd com --screenshots.
##
## O jogo usa o Campus claro (DEFAULT_ID). O Terminal de Operações, escuro, segue
## na pasta e nos testes; não há seletor no jogo.
##
## Os temas ficam em ui/ e não em data/ porque não são regra de jogo: a
## simulação, o bot e o save não sabem que eles existem.

const DIR := "res://ui/temas"
const DEFAULT_ID := "claro"

## Tokens obrigatórios por seção. O teste confere todos os arquivos.
const REQUIRED := {
	"colors": ["bg", "card", "card_hover", "border", "line", "title", "text", "muted", "accent", "good", "bad", "warn",
		"button", "button_hover", "button_hover_border", "button_pressed", "on_pressed", "button_disabled",
		"text_disabled", "input", "progress", "overlay"],
	"labs": ["player", "helix", "vanta", "meridian", "kairo", "aegis", "sable"],
	"levels": ["info", "success", "warning", "error", "rival"],
	"tech": ["done", "researching", "available", "locked_prereq", "locked_year", "locked_branch", "locked_area",
		"link", "link_done"],
	"cover": ["sky", "star", "light", "off"],
	"fonts": ["body", "heading", "number"],
	"shape": ["radius_card", "radius_control", "chamfer", "block_bars", "scanlines", "uppercase_headings",
		"heading_spacing", "font_scale", "title_rule"],
}
const COLOR_SECTIONS := ["colors", "labs", "levels", "tech", "cover"]


## Ids dos temas, com o padrão primeiro.
static func ids() -> Array:
	var out := []
	for f in ResourceLoader.list_directory(DIR):
		if f.ends_with(".json"):
			out.append(f.get_basename())
	out.sort()
	out.erase(DEFAULT_ID)
	out.push_front(DEFAULT_ID)
	return out


## Lê um tema. Devolve {} se o arquivo não existe ou tem erro.
static func read(id: String) -> Dictionary:
	var path := DIR.path_join(id + ".json")
	if not FileAccess.file_exists(path):
		push_error("Tema \"%s\" não existe" % id)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	var errors := validate(parsed)
	if not errors.is_empty():
		push_error("Tema \"%s\": %s" % [id, "; ".join(errors)])
		return {}
	return parsed


static func validate(theme) -> Array[String]:
	var errors: Array[String] = []
	if not theme is Dictionary:
		errors.append("JSON inválido")
		return errors
	for key in ["id", "name", "description"]:
		if not theme.get(key) is String:
			errors.append("falta %s" % key)
	for section in REQUIRED:
		if not theme.get(section) is Dictionary:
			errors.append("falta a seção %s" % section)
			continue
		for key in REQUIRED[section]:
			if not theme[section].has(key):
				errors.append("falta %s.%s" % [section, key])
			elif section in COLOR_SECTIONS and not Color.html_is_valid(str(theme[section][key])):
				errors.append("cor inválida em %s.%s" % [section, key])
			elif section == "fonts" and theme[section][key] != "" and not ResourceLoader.exists(str(theme[section][key])):
				errors.append("fonte não encontrada em fonts.%s" % key)
	return errors
