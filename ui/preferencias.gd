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


static func tela_cheia() -> bool:
	return ler("tela_cheia", false) == true


## Mostrar a cena do dia do lançamento? Sem ela, sai só um aviso na tela.
static func cena_lancamento() -> bool:
	return ler("cena_lancamento", true) != false


static func aplicar_tela() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var modo := DisplayServer.WINDOW_MODE_FULLSCREEN if tela_cheia() else DisplayServer.WINDOW_MODE_WINDOWED
	# Sem isto, sair da tela cheia desfaria uma janela maximizada pelo jogador.
	if (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) != tela_cheia():
		DisplayServer.window_set_mode(modo)


## Preserva o volume antigo dos efeitos e respeita quem já tinha silenciado o jogo.
static func volume(canal: String) -> int:
	var padrao := 45 if canal == "musica" else 70
	var antigo: Variant = ler("volume", 0.7)
	if antigo is float or antigo is int:
		if canal == "efeitos" or antigo <= 0:
			padrao = roundi(clampf(float(antigo), 0.0, 1.0) * 100)
	var v: Variant = ler(canal, padrao)
	return clampi(v, 0, 100) if v is int else padrao
