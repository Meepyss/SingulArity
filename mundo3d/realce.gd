class_name Realce
extends Node3D
## Contorno de um móvel no campus: em cima do que está sob o cursor, escolhido ou
## na mão. Usa a própria malha das peças, então serve para qualquer uma. Aparece
## também através do que estiver na frente.

const VOLTAS := 12                 # cópias que formam o contorno
const MIOLO := preload("res://mundo3d/realce_miolo.gdshader")
const BORDA := preload("res://mundo3d/realce_borda.gdshader")

var _miolo := ShaderMaterial.new()
var _borda := ShaderMaterial.new()


func _init() -> void:
	_miolo.shader = MIOLO
	_borda.shader = BORDA
	# O miolo antes: é ele que diz onde o contorno não entra.
	_miolo.render_priority = 10
	_borda.render_priority = 11


## `pecas` é uma lista de [nome da peça, Transform3D].
func vestir(pecas: Array) -> void:
	despir()
	for peca in pecas:
		_por(peca[0], peca[1], [0.0], _miolo)
		_por(peca[0], peca[1], range(VOLTAS).map(func(i): return TAU * i / VOLTAS), _borda)


func despir() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()


## `forca` é quanto o tom cobre a peça, de 0 a 1.
func pintar(cor: Color, forca: float = 0.0, grossura: float = 3.0) -> void:
	_borda.set_shader_parameter("cor", cor)
	_borda.set_shader_parameter("grossura", grossura)
	_miolo.set_shader_parameter("tom", Color(cor, forca))


func _por(peca: String, onde: Transform3D, angulos: Array, material: ShaderMaterial) -> void:
	var no := Pecas.varias(peca, angulos.map(func(_a): return onde), angulos.map(func(a): return Color(a, 0, 0, 0)))
	no.material_override = material
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(no)
