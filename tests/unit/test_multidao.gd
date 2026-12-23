extends TestCase
## Quem anda desvia de quem está no caminho, e ninguém fica preso por isso.

const QUADRO := 1.0 / 30.0
const VELOCIDADE := 2.0

var caminhos: Caminhos


func before_each() -> void:
	caminhos = Caminhos.de({}, Rect2(0, 0, 20, 20), Vector3(18, 0, 21))


func _pessoa(de: Vector3, ate: Variant = null) -> Dictionary:
	return {"pos": de, "rota": [] if ate == null else [ate], "alvo": {}, "longe": false, "fora": false, "cede": 0.0, "parado": 0.0, "vai": Vector3.ZERO}


## Anda até todos chegarem. Devolve [menor distância entre duas pessoas, segundos].
func _andar(gente: Array, limite: float = 20.0) -> Array:
	var multidao := Multidao.new()
	var todos := {}
	for i in gente.size():
		todos[i] = gente[i]
	var menor := INF
	var t := 0.0
	while t < limite and gente.any(func(g): return not g.rota.is_empty()):
		t += QUADRO
		multidao.situar(todos)
		for g in gente:
			if g.rota.is_empty():
				continue
			g.pos = multidao.passo(g, VELOCIDADE * QUADRO, QUADRO, VELOCIDADE, caminhos)
			if g.pos.is_equal_approx(g.rota[0]):
				g.rota.pop_front()
		for i in gente.size():
			for j in i:
				menor = minf(menor, gente[i].pos.distance_to(gente[j].pos))
	return [menor, t]


func test_sozinho_vai_reto() -> void:
	var r := _andar([_pessoa(Vector3(2, 0, 5), Vector3(8, 0, 5))])
	assert_true(r[1] < 6.0 / VELOCIDADE + 0.1, str(r))


func test_dois_de_frente_se_desviam() -> void:
	var r := _andar([_pessoa(Vector3(2, 0, 5), Vector3(8, 0, 5)), _pessoa(Vector3(8, 0, 5), Vector3(2, 0, 5))])
	assert_true(r[0] >= Multidao.ESPACO - 0.01, "distância %.2f" % r[0])
	assert_true(r[1] < 5.0, "chegaram em %.1f s" % r[1])


func test_da_a_volta_em_quem_esta_parado() -> void:
	var r := _andar([_pessoa(Vector3(5, 0, 5)), _pessoa(Vector3(2, 0, 5), Vector3(8, 0, 5))])
	assert_true(r[0] >= Multidao.ESPACO - 0.01, "distância %.2f" % r[0])
	assert_true(r[1] < 5.0, "chegou em %.1f s" % r[1])


func test_grupos_se_cruzam() -> void:
	var gente := []
	for i in 5:
		gente.append(_pessoa(Vector3(2, 0, 4 + i * 0.7), Vector3(10, 0, 4 + i * 0.7)))
		gente.append(_pessoa(Vector3(10, 0, 4.2 + i * 0.7), Vector3(2, 0, 4.2 + i * 0.7)))
	var r := _andar(gente)
	assert_true(r[0] >= Multidao.ESPACO - 0.01, "distância %.2f" % r[0])
	assert_true(r[1] < 10.0, "chegaram em %.1f s" % r[1])


func test_lugar_ocupado_nao_prende_ninguem() -> void:
	var r := _andar([_pessoa(Vector3(8, 0, 5)), _pessoa(Vector3(2, 0, 5), Vector3(8, 0, 5))])
	assert_true(r[1] < 10.0, "pediu licença em %.1f s" % r[1])


func test_fora_da_rota_nao_entra_no_movel() -> void:
	caminhos = Caminhos.de({"mesa_reuniao": {"onde": [Transform3D(Basis(), Vector3(5, 0.01, 5))]}}, Rect2(0, 0, 20, 20), Vector3(18, 0, 21))
	for cede in [0.0, 2.0]:
		var g := _pessoa(Vector3(5, 0, 2), Vector3(5, 0, 8))
		g.fora = true
		g.cede = cede
		for i in 90:
			g.pos = Multidao.new().passo(g, VELOCIDADE * QUADRO, QUADRO, VELOCIDADE, caminhos)
		assert_false(caminhos.tapado(g.pos), "parou antes da mesa")
		assert_true(g.get("refazer", false), "pediu outro caminho")
