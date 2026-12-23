extends TestCase
## Caminhos da equipe dentro do escritório: ninguém atravessa móvel nem parede.

const FOLGA := 0.09  # raio que nunca encosta numa peça

var sim: Simulation


func before_each() -> void:
	var data := DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	sim.state.cash = 100000000
	sim.state.campus.office = "andar"
	SpaceSystem.open_all(sim)


## Peça em que alguém encosta neste ponto; "" se nenhuma.
func _bate(p: Dictionary, onde: Vector3) -> String:
	for nome in p.pecas:
		if nome.begins_with("piso_") or nome.begins_with("chao_"):
			continue
		for t: Transform3D in p.pecas[nome].onde:
			if t.origin.y > Caminhos.ALTURA[0] or Vector2(t.origin.x - onde.x, t.origin.z - onde.z).length() > 2.2:
				continue
			var v := t.affine_inverse() * onde
			if Caminhos._sombra(nome).any(func(s): return s.distance_to(Vector2(v.x, v.z)) < FOLGA):
				return nome
	return ""


func _conferir(p: Dictionary, de: Vector3, ate: Vector3) -> void:
	var a := de
	var fim: Vector3 = p.caminhos.acesso(ate, de)
	for b in p.caminhos.rota(de, ate):
		if b == ate and fim != ate:
			assert_true(a.distance_to(ate) < 1.0, "senta de perto: %s" % ate)
			return  # daqui em diante é o próprio assento
		for i in 21:
			var onde: Vector3 = a.lerp(b, i / 20.0)
			var peca := _bate(p, onde)
			if peca != "":
				assert_eq(peca, "", "de %s a %s, em %s" % [de, ate, onde])
				return
		a = b


func test_ninguem_atravessa_movel_nem_parede() -> void:
	for id in ["mesa_simples", "mesa_simples", "mesa_simples", "mesa_simples", "mesa_simples", "mesa_simples", "mesa_reuniao", "copa", "sofa", "quadro", "pebolim", "aquario", "estante", "planta"]:
		var onde := CampusSystem.find_spot(sim, id)
		assert_eq(sim.buy_item(id, onde.x, onde.z, onde.rot), "", id)
	var p := PlantaCampus.montar(sim)
	# Cadeira encostada na parede não tem por onde chegar, e a equipe não a usa.
	var lugares: Array = p.vagas.map(func(v): return v.lugar).filter(p.caminhos.chega)
	for it in CampusSystem.desks(sim):
		lugares.append(Vector3(int(it.x) + 1.0, 0.01, int(it.z) + 1.0 + PlantaCampus.ASSENTO_Z))
	assert_true(lugares.size() > 15, "%d lugares" % lugares.size())
	for lugar in lugares:
		assert_true(p.caminhos.chega(lugar), "chega a %s" % lugar)
		_conferir(p, p.porta, lugar)


func test_entra_na_sala_pela_porta() -> void:
	assert_eq(sim.build_room("simples", 0, 0, 4, 4), "")
	var p := PlantaCampus.montar(sim)
	assert_true(p.caminhos.chega(Vector3(1.5, 0.01, 1.5)))
	_conferir(p, p.porta, Vector3(1.5, 0.01, 1.5))


func test_passagem_fechada_nao_prende_ninguem() -> void:
	for x in 14:
		sim.state.campus.items.append({"id": "e%d" % x, "item_id": "copa", "x": x, "z": 5, "rot": 0, "paid": 0, "bought": "", "person": "", "team": ""})
	var p := PlantaCampus.montar(sim)
	var longe := Vector3(3.5, 0.01, 2.5)
	assert_false(p.caminhos.chega(longe))
	assert_eq(p.caminhos.rota(p.porta, longe)[-1], longe)


func test_lugar_sugerido_nao_fecha_a_passagem() -> void:
	var def := sim.data.get_item("campus_item", "planta")
	for i in 30:
		var onde := CampusSystem.find_spot(sim, "planta")
		assert_false(RoomSystem.closes_passage(sim, def, onde.x, onde.z, onde.rot), str(onde))
		sim.buy_item("planta", onde.x, onde.z, onde.rot)
