extends TestCase
## Peças 3D do Blender: todas importam, cabem no limite de triângulos e no grid
## e usam o material comum. Sem isso o agrupamento em MultiMesh deixa de valer.


func test_toda_peca_tem_limite_e_arquivo() -> void:
	var arquivos := []
	for f in ResourceLoader.list_directory(Pecas.PASTA):
		if f.ends_with(".glb"):
			arquivos.append(f.trim_suffix(".glb"))
	arquivos.sort()
	var nomes := Pecas.LIMITES.keys()
	nomes.sort()
	assert_eq(arquivos, nomes)


func test_pecas_cabem_no_limite_e_tem_uma_superficie() -> void:
	for nome in Pecas.LIMITES:
		var m := Pecas.malha(nome)
		assert_eq(m.get_surface_count(), 1, nome)
		assert_true(m.surface_get_material(0) is ShaderMaterial, nome)
		var tri: int = m.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		assert_true(tri <= Pecas.LIMITES[nome], "%s com %d triângulos" % [nome, tri])


func test_tamanho_no_grid() -> void:
	# [largura, profundidade] máximas em metros.
	var grid := {"mesa": [2.0, 1.0], "rack": [1.0, 1.0], "cadeira": [1.0, 1.0], "parede": [1.0, 0.2], "piso_escritorio": [1.0, 1.0]}
	for nome in grid:
		var caixa := Pecas.malha(nome).get_aabb()
		assert_true(caixa.size.x <= grid[nome][0] + 0.001 and caixa.size.z <= grid[nome][1] + 0.001, "%s mede %s" % [nome, caixa.size])
		assert_true(caixa.position.y > -0.01, "%s afunda no chão" % nome)
