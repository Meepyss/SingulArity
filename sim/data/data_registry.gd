class_name DataRegistry
extends RefCounted
## Carrega o conteúdo do jogo (tecnologias, rivais, configs) de arquivos JSON.
##
## Formato de cada arquivo:
##   Coleção: {"type": "tech", "items": [ {"id": "...", ...}, ... ]}
##   Config:  {"type": "config", "id": "balance", "values": { ... }}
##
## Erros não derrubam o jogo: ficam em `errors`, com o arquivo de origem, para
## a interface (ou o teste) mostrar. Campos extras são aceitos, o que deixa um
## arquivo novo funcionar numa versão antiga do jogo.

## Campos obrigatórios e tipos por tipo de conteúdo. Números do JSON chegam
## sempre como float no Godot, por isso os campos numéricos são TYPE_FLOAT.
const SCHEMAS := {
	"tech": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"category": TYPE_STRING,
		"research_cost": TYPE_FLOAT,
		"unlock_year": TYPE_FLOAT,
		"requires": TYPE_ARRAY,
	},
	"rival": {
		"id": TYPE_STRING,
		"name": TYPE_STRING,
		"archetype": TYPE_STRING,
		"start_cash": TYPE_FLOAT,
	},
}

var errors: Array[String] = []
var warnings: Array[String] = []

var _items: Dictionary = {}    # type -> { id -> Dictionary }
var _sources: Dictionary = {}  # "type:id" -> caminho do arquivo
var _configs: Dictionary = {}  # id -> Dictionary


## Carrega todos os .json de `root` e subpastas, em ordem alfabética (a ordem do
## DirAccess muda entre sistemas operacionais, e isso mudaria a ordem dos itens).
## `allow_override`: um id repetido substitui o anterior. É o que um mod vai usar.
func load_dir(root: String, allow_override: bool = false) -> void:
	for path in _list_json_files(root):
		load_file(path, allow_override)


func load_file(path: String, allow_override: bool = false) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty() and FileAccess.get_open_error() != OK:
		errors.append("%s: não foi possível abrir (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	load_text(text, path, allow_override)


func load_text(text: String, source: String = "<texto>", allow_override: bool = false) -> void:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s:%d: JSON inválido: %s" % [source, json.get_error_line(), json.get_error_message()])
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		errors.append("%s: o arquivo deve ser um objeto JSON" % source)
		return
	var doc: Dictionary = json.data
	var type := str(doc.get("type", ""))
	if type == "config":
		_register_config(doc, source, allow_override)
	elif SCHEMAS.has(type):
		var items = doc.get("items")
		if typeof(items) != TYPE_ARRAY:
			errors.append("%s: falta a lista \"items\"" % source)
			return
		for i in items.size():
			_register_item(type, items[i], "%s[%d]" % [source, i], allow_override)
	else:
		errors.append("%s: tipo desconhecido \"%s\"" % [source, type])


func _register_config(doc: Dictionary, source: String, allow_override: bool) -> void:
	var id := str(doc.get("id", ""))
	if id.is_empty() or typeof(doc.get("values")) != TYPE_DICTIONARY:
		errors.append("%s: config precisa de \"id\" e \"values\"" % source)
		return
	if _configs.has(id) and not allow_override:
		errors.append("%s: config \"%s\" duplicado" % [source, id])
		return
	_configs[id] = doc["values"]


func _register_item(type: String, item, source: String, allow_override: bool) -> void:
	if typeof(item) != TYPE_DICTIONARY:
		errors.append("%s: item deve ser um objeto" % source)
		return
	var schema: Dictionary = SCHEMAS[type]
	var ok := true
	for field in schema:
		if not item.has(field):
			errors.append("%s: campo obrigatório \"%s\" ausente" % [source, field])
			ok = false
		elif typeof(item[field]) != schema[field]:
			errors.append("%s: campo \"%s\" deveria ser %s" % [source, field, type_string(schema[field])])
			ok = false
	if not ok:
		return
	var id: String = item["id"]
	var bucket: Dictionary = _items.get_or_add(type, {})
	var key := "%s:%s" % [type, id]
	if bucket.has(id):
		if not allow_override:
			errors.append("%s: id \"%s\" duplicado (já definido em %s)" % [source, id, _sources[key]])
			return
		warnings.append("%s: \"%s\" substitui a versão de %s" % [source, id, _sources[key]])
	bucket[id] = item
	_sources[key] = source


## Checa referências entre itens depois de tudo carregado: pré-requisitos de
## tecnologia que não existem e ciclos na árvore (A exige B que exige A).
func validate_references() -> void:
	var techs: Dictionary = _items.get("tech", {})
	for id in techs:
		for req in techs[id]["requires"]:
			if not techs.has(req):
				errors.append("tech \"%s\": pré-requisito \"%s\" não existe" % [id, req])
	var state := {}  # id -> 1 visitando, 2 concluído
	for id in techs:
		_find_cycle(id, techs, state, [])


func _find_cycle(id: String, techs: Dictionary, state: Dictionary, path: Array) -> void:
	if state.get(id, 0) == 2 or not techs.has(id):
		return
	if state.get(id, 0) == 1:
		errors.append("ciclo na árvore de tecnologia: %s" % " -> ".join(path + [id]))
		return
	state[id] = 1
	for req in techs[id]["requires"]:
		_find_cycle(str(req), techs, state, path + [id])
	state[id] = 2


func has_errors() -> bool:
	return not errors.is_empty()


func get_item(type: String, id: String) -> Dictionary:
	return _items.get(type, {}).get(id, {})


## Itens de um tipo, ordenados por id para a ordem ser sempre a mesma.
func get_all(type: String) -> Array:
	var bucket: Dictionary = _items.get(type, {})
	var ids := bucket.keys()
	ids.sort()
	var out := []
	for id in ids:
		out.append(bucket[id])
	return out


func count(type: String) -> int:
	return _items.get(type, {}).size()


func get_config(id: String) -> Dictionary:
	return _configs.get(id, {})


static func _list_json_files(root: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	var files := Array(dir.get_files())
	files.sort()
	for f in files:
		if f.ends_with(".json"):
			out.append(root.path_join(f))
	var subdirs := Array(dir.get_directories())
	subdirs.sort()
	for sub in subdirs:
		out.append_array(_list_json_files(root.path_join(sub)))
	return out
