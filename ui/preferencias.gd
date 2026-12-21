class_name Preferencias
extends RefCounted
## Preferências da interface. Ficam em user://interface.cfg, fora do save da
## partida: valem para o jogador, não para o lab.

const PATH := "user://interface.cfg"
## A tela tem 1600 px de base e uma aba usa até 1240. Acima de 125% não cabe.
const ESCALAS := [1.0, 1.1, 1.25]

static var path := PATH


static func ler(chave: String, padrao: Variant) -> Variant:
	var f := ConfigFile.new()
	if f.load(path) != OK:
		return padrao
	return f.get_value("interface", chave, padrao)


static func gravar(chave: String, valor: Variant) -> void:
	var f := ConfigFile.new()
	f.load(path)
	f.set_value("interface", chave, valor)
	var err := f.save(path)
	if err != OK:
		push_warning("Preferências não salvas: %s" % error_string(err))


## Só devolve escalas da lista, mesmo com o arquivo editado à mão.
static func escala() -> float:
	var v: Variant = ler("escala", 1.0)
	return float(v) if v is float and ESCALAS.has(v) else 1.0
