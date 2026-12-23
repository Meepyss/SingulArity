class_name Palco
extends Node3D
## O palco do dia do lançamento: telão com o nome do modelo, emblema do lab,
## lugares da plateia e confete. As peças vêm do Blender; o texto é Label3D, como
## o do letreiro, porque o nome só existe durante a partida. A frente é +Z.

const PULPITO := Vector3(-2.0, 0.43, 0.2)   # atrás do púlpito
const EMBLEMA := Vector3(2.0, 0.43, 0.5)
const TELAO := Vector3(0, 2.3, -1.24)
const TELAO_LARGURA := 4.3
const OLHAR := Vector3(0, 1.3, 1.6)         # para onde a câmera aponta
const ALTURA_VISTA := 11.0
const CHEGADA := Vector3(0, 0, 3.2)         # de onde a plateia vem andando
const PLATEIA_MAX := 70
const FILA_FRENTE := 3.1
const FILA_PASSO := 0.95
const LARGURA_PESSOA := 0.9
const CONFETES := 160
const GRAVIDADE := 2.2
const TINTA := Color("20160a")

var _titulo: Label3D
var _linha: Label3D
var _confete: MultiMeshInstance3D
var _papeis: Array = []  # [{pos, vel, eixo, giro}]


func _init(modelo: String, emblema: String) -> void:
	add_child(Pecas.varias("palco", [Transform3D()]))
	add_child(Pecas.varias(emblema, [Transform3D(Basis(), EMBLEMA)]))
	_titulo = _texto(TELAO + Vector3(0, 0.22, 0), 120)
	_linha = _texto(TELAO + Vector3(0, -0.55, 0), 64)
	escrever(modelo, "")


## Lugar da n-ésima pessoa, da frente para trás, do meio para as pontas. Cada fila
## tem dois lugares a mais que a anterior e fica meio passo desencontrada.
static func lugar_na_plateia(n: int) -> Vector3:
	var fila := 0
	var cabem := 7
	while n >= cabem:
		n -= cabem
		fila += 1
		cabem += 2
	var lado := (n + 1) / 2 * (1 if n % 2 == 1 else -1)
	return Vector3((lado + 0.5 * (fila % 2)) * LARGURA_PESSOA, 0.0, FILA_FRENTE + fila * FILA_PASSO + absf(lado) * -0.06)


func escrever(titulo: String, linha: String) -> void:
	_por_texto(_titulo, titulo, 0.011)
	_por_texto(_linha, linha, 0.008)


func _texto(onde: Vector3, tamanho: int) -> Label3D:
	var l := Label3D.new()
	l.font = UIKit.heading_font
	l.font_size = tamanho
	l.outline_size = 0
	l.modulate = TINTA
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.position = onde
	add_child(l)
	return l


## O nome encolhe para caber no telão.
func _por_texto(l: Label3D, texto: String, maior: float) -> void:
	l.text = texto
	var pixels := UIKit.heading_font.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x
	l.pixel_size = minf(maior, TELAO_LARGURA / maxf(pixels, 1.0))


## Dois jatos, um de cada lado do palco. Só enfeite: sorteio próprio, fora da partida.
func soltar_confete() -> void:
	if _confete != null:
		_confete.queue_free()
	_papeis.clear()
	var rng := RandomNumberGenerator.new()
	var cores := []
	for i in CONFETES:
		var lado := 1.0 if i % 2 == 0 else -1.0
		_papeis.append({
			"pos": Vector3(lado * 3.3, 0.6, 1.4),
			"vel": Vector3(-lado * rng.randf_range(0.2, 3.0), rng.randf_range(3.2, 5.6), rng.randf_range(-0.4, 2.6)),
			"eixo": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0.3).normalized(),
			"giro": rng.randf_range(3.0, 9.0), "tempo": 0.0})
		cores.append(Pecas.variacao([0, 1, 2, 8][i % 4]))
	_confete = Pecas.varias("confete", _papeis.map(func(p): return Transform3D(Basis(), p.pos)), cores)
	_confete.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_confete)


func _process(delta: float) -> void:
	for i in _papeis.size():
		var p: Dictionary = _papeis[i]
		if p.pos.y <= 0.02:
			continue  # já está no chão, e fica lá
		p.tempo += delta
		p.vel.y = maxf(p.vel.y - GRAVIDADE * 2.0 * delta, -GRAVIDADE * 0.5)  # papel cai devagar
		p.vel.x *= 1.0 - 0.6 * delta
		p.vel.z *= 1.0 - 0.6 * delta
		p.pos += p.vel * delta
		p.pos.y = maxf(p.pos.y, 0.02)
		var base := Basis(p.eixo, p.tempo * p.giro) if p.pos.y > 0.02 else Basis(Vector3.RIGHT, -PI / 2.0)
		_confete.multimesh.set_instance_transform(i, Transform3D(base, p.pos))
