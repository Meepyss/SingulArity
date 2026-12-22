extends TestCase
## A logo em 3D: qualquer desenho do editor vira um objeto fechado e leve.

## Bem acima do Blender, mas só há duas cópias por campus.
const MAX_TRIANGULOS := 16000

var data: DataRegistry
var base: Dictionary


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	base = {"shape": "circulo", "color": "marinho", "pattern": "liso", "detail": "petroleo", "symbol": "raio",
		"size": "medio", "turn": "0", "ink": "amarelo", "border": "fina"}


func _conferir(logo: Dictionary, nome: String) -> int:
	var m := Logo3D.montar(data, logo, "Ã")
	var d := m.surface_get_arrays(0)
	var tri: int = d[Mesh.ARRAY_VERTEX].size() / 3
	assert_true(tri > 20 and tri <= MAX_TRIANGULOS, "%s com %d triângulos" % [nome, tri])
	assert_true(AABB(Vector3(-0.56, -0.001, -0.15), Vector3(1.12, 1.12, 0.3)).encloses(m.get_aabb()), "%s mede %s" % [nome, m.get_aabb()])
	assert_true(m.surface_get_material(0) is ShaderMaterial, nome)
	var tortas := 0
	for n in d[Mesh.ARRAY_NORMAL]:
		if not is_equal_approx(n.length(), 1.0):
			tortas += 1
	assert_eq(tortas, 0, "%s com normal torta" % nome)
	return tri


func test_toda_peca_vira_objeto() -> void:
	for key in ["shape", "symbol", "pattern", "border", "size", "turn"]:
		for o in LogoSystem.options(data, key):
			_conferir(base.merged({key: o.id}, true), "%s %s" % [key, o.id])


func test_mais_detalhe_junto_cabe_no_limite() -> void:
	_conferir(base.merged({"shape": "flor", "pattern": "pontos", "symbol": "engrenagem", "border": "dupla"}, true), "a mais pesada")


func test_linhas_cruzadas_dao_a_mesma_area_do_desenho() -> void:
	# Estrela de cinco pontas num traço só: o miolo é furo, como no 2D.
	var estrela := PackedVector2Array()
	for i in 5:
		estrela.append(Vector2(24, 24) + Vector2.from_angle(i * TAU * 2.0 / 5.0) * 20.0)
	var voltas := Logo3D.contornos([estrela])
	assert_eq(voltas.size(), 5, "uma volta por ponta")
	# Quadrado com furo: contornos com lados opostos.
	var com_furo := Logo3D.contornos([
		PackedVector2Array([Vector2(4, 4), Vector2(44, 4), Vector2(44, 44), Vector2(4, 44)]),
		PackedVector2Array([Vector2(14, 14), Vector2(34, 14), Vector2(34, 34), Vector2(14, 34)])])
	assert_eq(com_furo.size(), 2)
	assert_almost_eq(absf(Logo3D._area(com_furo[0]) + Logo3D._area(com_furo[1])), 1200.0, 0.1)


func test_desenho_livre_no_limite_do_editor() -> void:
	# O pior que o editor aceita: 16 partes de 48 vértices, umas sobre as outras.
	var partes := []
	for k in 16:
		var parte := []
		for i in 48:
			var p := Vector2.from_angle(i * TAU / 48.0) * (4.0 + (i % 2) * 2.0) + Vector2.from_angle(k * TAU / 16.0) * 4.0
			parte.append([p.x, p.y, 0])
		partes.append(parte)
	var logo := LogoSystem.with_parts(base, "symbol", partes)
	assert_eq(LogoSystem.error(data, logo), "")
	var t := Time.get_ticks_msec()
	var m := Logo3D.montar(data, logo, "A")
	assert_true(Time.get_ticks_msec() - t < 4000, "levou %d ms" % (Time.get_ticks_msec() - t))
	assert_true(m.get_faces().size() > 0)


func test_nome_sem_letra_nao_quebra() -> void:
	for letra in ["", "猫", "1", "&"]:
		assert_true(Logo3D.montar(data, base.merged({"symbol": "inicial"}, true), letra).get_faces().size() > 0, letra)
