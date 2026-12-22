extends TestCase
## Logo dos labs: as peças do jogador e o sorteio dos rivais.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func test_toda_opcao_vira_imagem() -> void:
	var base := LogoSystem.logo_of(sim, "player").merged({"pattern": "liso", "border": "sem", "symbol": "raio"}, true)
	for key in LogoSystem.KEYS:
		var vistos := {}
		for o in LogoSystem.options(data, key):
			# A cor do padrão só aparece quando há padrão.
			var logo := LogoSystem.change(data, base.merged({"pattern": "pontos"}, true) if key == "detail" else base, key, o.id)
			# Só cor de símbolo ou de padrão pode ser recusada: o fundo não cede.
			if not key in ["ink", "detail"]:
				assert_eq(LogoSystem.error(data, logo), "", "%s %s" % [key, o.id])
			var corpo := LogoLab.svg(data, logo, Color.RED)
			assert_false(vistos.has(corpo), "%s %s desenha igual a outra opção" % [key, o.id])
			vistos[corpo] = true
			var img := Image.new()
			assert_eq(img.load_svg_from_string(corpo), OK, "%s %s" % [key, o.id])
			assert_false(img.is_invisible(), "%s %s" % [key, o.id])


func test_mesma_seed_mesmos_logos_e_seeds_diferentes_variam() -> void:
	var outro := Simulation.create_new(data, 7)
	var terceiro := Simulation.create_new(data, 8)
	for id in sim.state.lab_logos:
		assert_eq(LogoSystem.logo_of(outro, id), LogoSystem.logo_of(sim, id), id)
		assert_ne(LogoSystem.logo_of(terceiro, id), LogoSystem.logo_of(sim, id), id)


func test_labs_nao_repetem_forma_nem_simbolo() -> void:
	for semente in 30:
		var s := Simulation.create_new(data, semente)
		if semente % 2 == 0:
			var meu := LogoSystem.logo_of(Simulation.create_new(data, 900 + semente), "player")
			assert_eq(s.start_with_logo(meu), "")
			assert_eq(LogoSystem.logo_of(s, "player"), meu)
		var formas := {}
		var simbolos := {}
		var total: int = data.get_all("rival").size() + 1  # com os que só abrem depois
		assert_eq(s.state.lab_logos.size(), total)
		for logo in s.state.lab_logos.values():
			formas[logo.shape] = true
			simbolos[logo.symbol] = true
		assert_eq(formas.size(), total)
		assert_eq(simbolos.size(), total)
		assert_eq(LogoSystem.error(data, LogoSystem.logo_of(s, "player")), "")


func test_rival_se_le_em_todo_tema() -> void:
	for tema in ThemeTokens.ids():
		UIKit.apply_tokens(tema)
		for r in data.get_all("rival"):
			var c := LogoSystem.colors(data, {}, UIKit.lab_color(r.id))
			assert_true(LogoSystem.contrast(c.ink, c.color) >= 3.0, "%s %s" % [tema, r.id])
			assert_true(LogoSystem.contrast(c.ink, c.detail) >= 3.0, "%s %s padrão" % [tema, r.id])
	UIKit.apply_tokens(ThemeTokens.DEFAULT_ID)


func test_jogador_troca_o_logo() -> void:
	var logo := LogoSystem.logo_of(sim, "player").merged({"color": "preto", "ink": "branco", "pattern": "liso", "symbol": "coroa"}, true)
	assert_eq(sim.set_lab_logo(logo), "")
	assert_eq(LogoSystem.logo_of(sim, "player"), logo)
	assert_ne(sim.set_lab_logo(logo.merged({"ink": "preto"}, true)), "", "símbolo da cor do fundo")
	assert_ne(sim.set_lab_logo(logo.merged({"shape": "nada"}, true)), "")
	assert_ne(sim.set_lab_logo({}), "")
	assert_eq(LogoSystem.logo_of(sim, "player"), logo, "recusado não muda nada")
	# Trocar o fundo para a cor do símbolo devolve o símbolo ao automático.
	assert_eq(LogoSystem.change(data, logo, "color", "branco").ink, LogoSystem.AUTO)


func test_save_guarda_os_logos_e_save_antigo_ganha() -> void:
	var d := SaveSystem.serialize(sim)
	var volta := SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(volta.ok, volta.error)
	for id in sim.state.lab_logos:
		assert_eq(LogoSystem.logo_of(volta.sim, id), LogoSystem.logo_of(sim, id), id)
	d.save_version = 23
	d.sim.state.erase("lab_logos")
	volta = SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(volta.ok, volta.error)
	for id in sim.state.lab_logos:
		assert_false(LogoSystem.logo_of(volta.sim, id).is_empty(), id)


func test_vertices_de_toda_peca_refazem_a_peca() -> void:
	for key in ["shape", "symbol"]:
		for o in LogoSystem.options(data, key):
			assert_eq(LogoSystem.drawing_error(data, key, o.points), "", o.id)
			if o.path == "":
				continue
			var base := LogoSystem.logo_of(sim, "player").merged({"shape": "quadrado", "symbol": "raio", "pattern": "liso", "border": "sem", "size": "medio",
				"color": "preto", "ink": "branco"}, true).merged({key: o.id}, true)
			var livre := LogoSystem.with_parts(base, key, LogoSystem.parts_of(data, base, key))
			assert_eq(LogoSystem.error(data, livre), "", o.id)
			if key == "symbol":  # a forma livre não encolhe o símbolo, então não dá para comparar
				var igual := _parecidos(LogoLab.svg(data, base, Color.RED), LogoLab.svg(data, livre, Color.RED))
				assert_true(igual > 0.97, "%s: %.3f" % [o.id, igual])


## Parte dos pontos em que duas imagens têm quase a mesma cor.
func _parecidos(a: String, b: String) -> float:
	var ia := Image.new()
	var ib := Image.new()
	ia.load_svg_from_string(a)
	ib.load_svg_from_string(b)
	var iguais := 0
	for y in 48:
		for x in 48:
			if absf(ia.get_pixel(x, y).get_luminance() - ib.get_pixel(x, y).get_luminance()) < 0.4:
				iguais += 1
	return iguais / 2304.0


func test_desenho_livre_vale_e_vai_para_o_save() -> void:
	var triangulo := [[[24, 2, 0], [46, 44, 1], [2, 44, 0]]]
	var logo := LogoSystem.with_parts(LogoSystem.logo_of(sim, "player"), "shape", triangulo)
	assert_eq(sim.set_lab_logo(logo), "")
	assert_true("Q46.00 44.00" in LogoLab.svg(data, sim.state.lab_logos.player, Color.RED), "vértice de curva")
	var volta := SaveSystem.load_from_text(SaveSystem.to_text(sim), data)
	assert_true(volta.ok, volta.error)
	assert_eq(volta.sim.state.lab_logos, sim.state.lab_logos)
	# Escolher outra peça não joga o desenho fora.
	assert_eq(sim.set_lab_logo(LogoSystem.change(data, logo, "shape", "circulo")), "")
	assert_true(sim.state.lab_logos.player.has("shape_points"))


func test_desenho_invalido_e_recusado() -> void:
	var base := LogoSystem.logo_of(sim, "player")
	var muitos := range(49).map(func(i): return [24 + 20 * sin(i * TAU / 49), 24 + 20 * cos(i * TAU / 49), 0])
	for ruim in [[], [[]], [[[1, 1, 0], [40, 40, 0]]], [[[1, 1, 0], [2, 1, 0], [1, 2, 0]]], [[[0, 0, 0], [90, 0, 0], [0, 40, 0]]],
			[[[0, 0], [40, 0], [0, 40]]], [[["a", 0, 0], [40, 0, 0], [0, 40, 0]]], [muitos]]:
		assert_ne(sim.set_lab_logo(LogoSystem.with_parts(base, "shape", ruim)), "", str(ruim).left(60))
	assert_ne(sim.set_lab_logo(base.merged({"symbol": "livre"}, true)), "", "livre sem vértices")


func test_editar_vertices_com_o_mouse() -> void:
	var recebido := []
	var logo := LogoSystem.logo_of(sim, "player").merged({"shape": "octogono"}, true)
	var tela := TelaVertices.new(data, logo, "shape", 384)
	tela.mudou.connect(func(novo): recebido.append(novo))
	var antes: Array = tela._partes.duplicate(true)
	# Puxar o + do primeiro lado cria um vértice onde o mouse solta.
	tela._antes = antes
	tela._arrasto = ""
	var meio := tela._meio(tela._partes[0], 0)
	assert_false(tela._achar_ponto(meio))
	var novas := antes.duplicate(true)
	novas[0].insert(1, [40.0, 4.0, 0.0])
	assert_true(tela._mudar(novas))
	tela._escolher(0, 1)
	tela._arrasto = "ponto"
	tela._arrastar(Vector2(800, -50))
	assert_eq(tela._partes[0][1], [48.0, 0.0, 0.0], "preso ao quadro")
	tela._arrasto = ""
	tela.alternar_curva()
	assert_true(tela.em_curva())
	tela.apagar_ponto()
	assert_eq(tela._partes[0].size(), 8)
	while tela.pode("desfazer"):
		tela.desfazer()
	assert_eq(tela._partes, antes)
	assert_eq(recebido.back().shape, LogoSystem.FREE)
	tela.free()
