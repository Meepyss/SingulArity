class_name Sons
extends RefCounted
## Efeitos sonoros da interface. Os arquivos saem de arte/som/sons.py. O volume é
## preferência do jogador; nenhuma informação chega só pelo som.

const PASTA := "res://assets/sons/"
const GRUPO := "sons"
## Semitons de cada nota vencida em sequência: sobe pela escala pentatônica.
const ESCADA := [0, 2, 4, 7, 9, 12]


static var volume := 0.7


static func tocar(nome: String, tom: float = 1.0) -> void:
	if volume <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(PASTA + nome + ".wav")
	p.pitch_scale = tom
	p.volume_linear = volume
	p.add_to_group(GRUPO)
	p.finished.connect(p.queue_free)
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	p.play()


## Tom da n-ésima nota da escada (0 = a original).
static func degrau(n: int) -> float:
	return pow(2.0, ESCADA[clampi(n, 0, ESCADA.size() - 1)] / 12.0)


static func calar() -> void:
	(Engine.get_main_loop() as SceneTree).call_group(GRUPO, "queue_free")
