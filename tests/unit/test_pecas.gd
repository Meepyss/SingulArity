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


func test_membros_marcados_para_o_shader() -> void:
	# UV2.x diz o membro e UV2.y a dobra do cotovelo ou joelho (ver pecas.py). O
	# shader gira por essas marcas: sem elas a pessoa anda dura.
	var pernas := [0.125, 0.25]
	var bracos := [0.375, 0.5]
	var esperado := {"avatar_em_pe": pernas + bracos, "avatar_sentado": bracos, "caneca": [0.375]}
	for nome in esperado:
		var dados := Pecas.malha(nome).surface_get_arrays(0)
		var marcas := {}
		for i in dados[Mesh.ARRAY_TEX_UV2].size():
			var uv: Vector2 = dados[Mesh.ARRAY_TEX_UV2][i]
			var u := snappedf(uv.x, 0.125)
			assert_almost_eq(uv.x, u, 0.001, nome)
			if u > 0.0:
				marcas[u] = true
				# Lado esquerdo do Blender (x negativo) é o primeiro de cada par.
				assert_eq(dados[Mesh.ARRAY_VERTEX][i].x < 0.0, u in [0.125, 0.375], nome)
			if nome == "avatar_em_pe" and u > 0.0:
				var junta := 0.27 if u in pernas else 0.745
				var y: float = dados[Mesh.ARRAY_VERTEX][i].y
				assert_true(absf(y - junta) < 0.05 or (uv.y > 0.5) == (y < junta), "%s: dobra %s na altura %s" % [nome, uv.y, y])
		var achadas := marcas.keys()
		achadas.sort()
		assert_eq(achadas, esperado[nome], nome)


func test_equipe_tem_rosto_e_cabelo_variados() -> void:
	var vistos := {}
	for i in 200:
		var camadas := Pecas.da_equipe("pessoa_%d" % i)
		assert_eq(camadas, Pecas.da_equipe("pessoa_%d" % i), "a mesma pessoa tem sempre a mesma cara")
		for peca in camadas:
			assert_true(Pecas.LIMITES.has(peca), peca)
			vistos[peca] = true
	assert_eq(vistos.size(), Pecas.ROSTOS.size() + Pecas.CABELOS.size() + 1)


func test_quem_chega_junto_nao_sai_igual() -> void:
	# Ids vizinhos, como os dos candidatos de um mesmo mês.
	var peles := {}
	var rostos := {}
	for i in 12:
		peles[Pecas.cor_da_equipe("c%d" % i, "").g] = true
		rostos[Pecas.da_equipe("c%d" % i)[0]] = true
	assert_true(peles.size() >= 3 and rostos.size() >= 3, "%d peles, %d rostos" % [peles.size(), rostos.size()])
