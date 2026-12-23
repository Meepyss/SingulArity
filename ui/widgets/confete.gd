class_name Confete
extends Control
## Papel picado que sai dos dois cantos de baixo da tela. Só enfeite: sorteio
## próprio, fora da partida.

const PAPEIS := 220
const GRAVIDADE := 400.0
const ARRASTO := 1.3

var _papeis: Array = []  # [{pos, vel, giro, rapidez, cor, lado}]


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)


func soltar() -> void:
	var rng := RandomNumberGenerator.new()
	var cores := [UIKit.lab_color("player"), UIKit.PRESSED, UIKit.CARD, UIKit.TECH_COLORS.link_done, UIKit.TITLE]
	for i in PAPEIS:
		var esquerda := i % 2 == 0
		var angulo := deg_to_rad(rng.randf_range(48, 84))
		var vel := Vector2.from_angle(-angulo if esquerda else angulo - PI) * rng.randf_range(0.8, 2.1) * size.y
		_papeis.append({"pos": Vector2(0.0 if esquerda else size.x, size.y), "vel": vel, "giro": rng.randf() * TAU,
			"rapidez": rng.randf_range(4, 11), "cor": cores[i % cores.size()], "lado": Vector2(rng.randf_range(7, 13), rng.randf_range(5, 8))})
	set_process(true)


func _process(delta: float) -> void:
	for p in _papeis:
		p.vel.y += GRAVIDADE * delta
		p.vel -= p.vel * minf(1.0, ARRASTO * delta)
		p.pos += p.vel * delta
		p.giro += p.rapidez * delta
	_papeis = _papeis.filter(func(p): return p.pos.y < size.y + 30.0)
	set_process(not _papeis.is_empty())
	queue_redraw()


func _draw() -> void:
	for p in _papeis:
		# O papel vira de lado enquanto cai: a altura encolhe e volta.
		draw_set_transform(p.pos, p.giro * 0.5, Vector2(1.0, sin(p.giro)))
		draw_rect(Rect2(-p.lado / 2.0, p.lado), p.cor)
	draw_set_transform(Vector2.ZERO)
