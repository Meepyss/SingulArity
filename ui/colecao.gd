class_name Colecao
extends RefCounted
## Conquistas que o jogador já ganhou em qualquer partida. Ficam em
## user://conquistas.cfg, fora do save: começar outra partida não apaga nada.
##
## Cada conquista guarda a primeira vez: {lab, date (do jogo), when (do relógio)}.

const PATH := "user://conquistas.cfg"

static var path := PATH


static func ler() -> Dictionary:
	var f := ConfigFile.new()
	if f.load(path) != OK:
		return {}
	var out := {}
	for id in f.get_sections():
		out[id] = {"lab": str(f.get_value(id, "lab", "")), "date": str(f.get_value(id, "date", "")), "when": str(f.get_value(id, "when", ""))}
	return out


## Junta as conquistas de uma partida (id -> data). Devolve os ids novos.
static func juntar(ganhas: Dictionary, lab: String) -> Array:
	var f := ConfigFile.new()
	var err := f.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		# Arquivo ilegível: melhor não gravar do que apagar a coleção.
		push_warning("Coleção de conquistas não abriu: %s" % error_string(err))
		return []
	var novas := ganhas.keys().filter(func(id): return not f.has_section(id))
	if novas.is_empty():
		return []
	for id in novas:
		f.set_value(id, "lab", lab)
		f.set_value(id, "date", str(ganhas[id]))
		f.set_value(id, "when", Time.get_date_string_from_system())
	err = f.save(path)
	if err != OK:
		push_warning("Coleção de conquistas não salva: %s" % error_string(err))
	return novas
