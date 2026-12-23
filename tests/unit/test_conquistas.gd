extends TestCase
## Conquistas: condições, entrega, objetos, save antigo e coleção do jogador.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	sim = Simulation.create_new(data, 7)
	sim.open_jobs()
	sim.accept_funding("fundo_vc")


func after_each() -> void:
	Colecao.path = Colecao.PATH


func _def(conditions: Array, extra: Dictionary = {}) -> Dictionary:
	return {"id": "x", "conditions": conditions}.merged(extra)


func _meses(chave: String, valores: Array) -> void:
	sim.state.history = valores.map(func(v): return {chave: v})


func test_dados_validos_e_metricas_existem() -> void:
	assert_eq(data.errors, [] as Array[String])
	var row := sim.build_metrics_row(sim.clock.date)
	for def in data.get_all("achievement"):
		for c in def.conditions:
			assert_true(row.has(c.metric), "%s: %s" % [def.id, c.metric])
			assert_eq(row.get(c.metric) is String, c.has("is"), "%s: tipo de %s" % [def.id, c.metric])


## Texto comparado com "is" que ninguém gera seria uma conquista impossível.
func test_textos_comparados_existem() -> void:
	var validos := {
		"office": data.get_all("office").map(func(o): return o.id),
		"philosophy": data.get_all("philosophy").map(func(p): return p.id),
		"end_reason": ["agi_segura", "agi_corrida", "government", "board", "bankruptcy", "dominio", "antitruste", "aberto"],
		"scenario": data.get_all("scenario").map(func(s): return s.id),
	}
	for def in data.get_all("achievement"):
		for c in def.conditions:
			if c.has("is"):
				assert_true(c.is in validos.get(c.metric, []), "%s: %s" % [def.id, c.is])


func test_partida_nova_nao_ganha_nada() -> void:
	assert_eq(sim.state.achievements, {})


func test_acao_entrega_na_hora_uma_vez_so() -> void:
	var saiu := []
	sim.achieved.connect(func(def): saiu.append(def.id))
	sim.state.cash = 100000000
	for i in 10:
		if sim.state.candidates.is_empty():
			PeopleSystem.refresh_candidates(sim)
		assert_false("dez_pessoas" in saiu)
		sim.hire(sim.state.candidates[0].id, "research")
	assert_true("dez_pessoas" in saiu, "sem esperar o mês fechar")
	assert_eq(sim.state.achievements.dez_pessoas, sim.clock.date.to_iso())
	assert_true(sim.state.notifications[-1].message.begins_with("Conquista: "))
	sim.advance_months(1)
	assert_eq(saiu.count("dez_pessoas"), 1)
	assert_eq(sim.state.history[-1].achievements, sim.state.achievements.size(), "telemetria")


func test_condicoes() -> void:
	var row := {"receita": 10.0, "gente": 5, "predio": "garagem"}
	assert_true(AchievementSystem.is_met(sim, _def([{"metric": "receita", "min": 10.0}, {"metric": "gente", "max": 5.0}]), row))
	assert_false(AchievementSystem.is_met(sim, _def([{"metric": "receita", "min": 10.0}, {"metric": "gente", "max": 4.0}]), row))
	assert_true(AchievementSystem.is_met(sim, _def([{"metric": "predio", "is": "garagem"}]), row))
	assert_false(AchievementSystem.is_met(sim, _def([{"metric": "nao_existe", "max": 4.0}]), row))


func test_meses_seguidos_e_passado() -> void:
	var seguidos := _def([{"metric": "lucro", "min": 1.0}], {"streak": 3.0})
	_meses("lucro", [5, 5, -1, 5, 5])
	assert_false(AchievementSystem.is_met(sim, seguidos, {}))
	assert_eq(AchievementSystem.progress(sim, seguidos, {}).value, 2)
	_meses("lucro", [-1, 5, 5, 5])
	assert_true(AchievementSystem.is_met(sim, seguidos, {}))
	var volta := _def([{"metric": "caixa", "max": -1.0, "past": true}, {"metric": "caixa", "min": 10.0}])
	_meses("caixa", [5, 3])
	assert_false(AchievementSystem.is_met(sim, volta, {"caixa": 20}))
	_meses("caixa", [5, -3, 4])
	assert_true(AchievementSystem.is_met(sim, volta, {"caixa": 20}))


## Demitir depois de um mês bom não vale: a meta é um mês fechado assim.
func test_equipe_enxuta_precisa_do_mes_inteiro() -> void:
	var def := data.get_item("achievement", "equipe_enxuta")
	sim.state.history = [{"revenue": 20000000, "headcount": 11}]
	assert_false(AchievementSystem.is_met(sim, def, {"revenue": 20000000, "headcount": 10}))
	assert_eq(AchievementSystem.progress(sim, def, {}).value, 1)
	sim.state.history.append({"revenue": 20000000, "headcount": 10})
	assert_true(AchievementSystem.is_met(sim, def, {}))


func test_fim_de_jogo_entrega_o_final() -> void:
	sim.state.cash = -999000000
	sim.advance_months(12)
	assert_true(sim.state.is_game_over())
	assert_true(AchievementSystem.has(sim, "fim_falencia"))
	assert_false(AchievementSystem.has(sim, "fim_board"))


func test_quase_la_nao_mostra_ganha_nem_secreta() -> void:
	sim.state.achievements = {"dez_pessoas": "2017-01-01"}
	var perto := AchievementSystem.nearest(sim, 99)
	for def in perto:
		assert_false(def.id == "dez_pessoas" or def.get("secret", false), def.id)


func test_save_guarda_e_save_antigo_ganha_em_silencio() -> void:
	sim.state.achievements = {"primeiro_modelo": "2018-02-03"}
	var r := SaveSystem.load_from_text(SaveSystem.to_text(sim), data)
	assert_eq(r.sim.state.achievements, sim.state.achievements)

	var d := SaveSystem.serialize(sim)
	d.save_version = 24
	d.sim.state.erase("achievements")
	d.sim.state.campus["awards"] = {"trofeu_modelo": "2018-02-03"}
	d.sim.state.cash = 5
	d.sim.state.area_xp = {}
	d.sim.state.researched = data.get_all("tech").slice(0, 12).map(func(t): return t.id)
	var avisos: int = sim.state.notifications.size()
	r = SaveSystem.load_from_text(JSON.stringify(d), data)
	assert_true(r.ok, r.error)
	assert_eq(r.sim.state.achievements.primeiro_modelo, "2018-02-03", "mantém a data")
	assert_eq(r.sim.state.achievements.dez_tecnicas, sim.clock.date.to_iso())
	assert_false(r.sim.state.campus.has("awards"))
	assert_eq(r.sim.state.notifications.size(), avisos)


func test_colecao_soma_partidas_e_guarda_a_primeira() -> void:
	Colecao.path = temp_dir().path_join("conquistas.cfg")
	assert_eq(Colecao.ler(), {})
	assert_eq(Colecao.juntar({"a": "2018-01-01"}, "Aurora"), ["a"])
	assert_eq(Colecao.juntar({"a": "2020-01-01", "b": "2020-01-01"}, "Boreal"), ["b"])
	assert_eq(Colecao.ler().a.lab, "Aurora")
	assert_eq(Colecao.ler().size(), 2)


func test_colecao_ilegivel_nao_e_sobrescrita() -> void:
	Colecao.path = temp_dir().path_join("quebrada.cfg")
	var f := FileAccess.open(Colecao.path, FileAccess.WRITE)
	f.store_string("[a\nlixo")
	f.close()
	Colecao.juntar({"b": "2020-01-01"}, "Boreal")
	assert_eq(FileAccess.get_file_as_string(Colecao.path), "[a\nlixo")


func test_toda_categoria_tem_nome_e_icone() -> void:
	for cat in DataRegistry.ACHIEVEMENT_CATEGORIES:
		assert_true(Icones.TRACOS.has(Conquistas.CATEGORIAS[cat][1]), cat)


## Cada conquista tem o seu desenho, só com as três cores que o tema troca.
func test_toda_conquista_tem_icone_proprio() -> void:
	const PASTA := "res://assets/conquistas"
	var ids: Array = data.get_all("achievement").map(func(d): return d.id) + ["secreta"]
	var vistos := {}
	var cor := RegEx.create_from_string("#[0-9A-Fa-f]{6}")
	for id in ids:
		var svg := FileAccess.get_file_as_string(PASTA.path_join(id + ".svg"))
		assert_true(svg != "", "%s sem ícone" % id)
		assert_false(vistos.has(svg), "%s repete o ícone de %s" % [id, vistos.get(svg, "")])
		vistos[svg] = id
		for m in cor.search_all(svg):
			assert_true(m.get_string().to_upper() in [Icones.CONQUISTA_TRACO, Icones.CONQUISTA_CHEIO, Icones.CONQUISTA_PAPEL], "%s: %s" % [id, m.get_string()])
		assert_true(Icones.conquista(id, true).get_width() > 0, id)
	for f in DirAccess.get_files_at(PASTA):
		if f.ends_with(".svg"):
			assert_true(f.get_basename() in ids, "%s não é de nenhuma conquista" % f)
