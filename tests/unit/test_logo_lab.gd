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
