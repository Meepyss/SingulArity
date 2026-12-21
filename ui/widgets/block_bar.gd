class_name BlockBar
extends ProgressBar
## Barra de progresso em blocos. O preenchimento é o do tema; por cima vão os
## vãos entre blocos, na cor do fundo da barra.

const STEP := 10.0
const GAP := 2.0


func _draw() -> void:
	var x := STEP - GAP
	while x < size.x - 1.0:
		draw_rect(Rect2(x, 1.0, GAP, size.y - 2.0), UIKit.INPUT)
		x += STEP
