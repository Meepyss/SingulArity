class_name Centelha
extends Node2D
## Pulso curto no ponto de encaixe ou em volta do emblema. Como Node2D
## não participa do layout e não intercepta os cliques no aviso.

var _award := false
var _progress := 0.0


func _init(award: bool = false) -> void:
	_award = award


func _process(delta: float) -> void:
	_progress += delta / (0.85 if _award else 0.38)
	if _progress >= 1.0:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var t := _progress
	var spread := 1.0 - pow(1.0 - t, 3)
	var radius := 25.0 + 16.0 * spread if _award else 6.0 + 24.0 * spread
	var color := Color(UIKit.ACCENT, 1.0 - t * t)
	if not _award:
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, color, 2.5 - t, true)
	for i in 8:
		var direction := Vector2.from_angle(i * TAU / 8.0 + 0.18)
		var point := direction * (radius + (5 if i % 2 else 0))
		var ray := (6.0 if _award else 4.0) * sin(PI * sqrt(t))
		draw_line(point - direction * ray, point + direction * ray, color, 2.0, true)
		if _award:
			var cross_ray := direction.orthogonal() * ray * 0.65
			draw_line(point - cross_ray, point + cross_ray, color, 2.0, true)
