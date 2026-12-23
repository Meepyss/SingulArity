class_name GradeCampus
extends AStarGrid2D
## Grade de caminhos do escritório que conhece as paredes entre células. O
## AStarGrid2D só sabe tapar células inteiras; aqui a parede encarece o passo que
## a atravessa. Assim todos usam a porta, e ninguém fica preso se um móvel fechar
## a passagem.

const ATRAVESSAR := 1000.0

## Vector3i(x, z, eixo) -> true (parede) ou false (porta), como em RoomSystem.walls.
var paredes := {}


func _compute_cost(de: Vector2i, ate: Vector2i) -> float:
	return Vector2(de).distance_to(ate) + (ATRAVESSAR if separa(de, ate) else 0.0)


## Tem parede entre duas células vizinhas? Na diagonal, basta uma parede ou porta
## na quina para a pessoa ter de dar a volta.
func separa(a: Vector2i, b: Vector2i) -> bool:
	if paredes.is_empty() or a == b:
		return false
	var canto := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	if a.y == b.y:
		return paredes.get(Vector3i(canto.x, canto.y, 0), false)
	if a.x == b.x:
		return paredes.get(Vector3i(canto.x, canto.y, 1), false)
	return [Vector3i(canto.x, canto.y - 1, 0), Vector3i(canto.x, canto.y, 0), Vector3i(canto.x - 1, canto.y, 1), Vector3i(canto.x, canto.y, 1)].any(
		func(e): return paredes.has(e))
