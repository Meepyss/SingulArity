extends TestCase
## Dia do lançamento: o relatório conta o que o lançamento causou e não muda a partida.

var data: DataRegistry
var sim: Simulation
var saiu: Array


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 5)
	saiu = []
	sim.launched.connect(func(r): saiu.append(r))


func _model(capability: float) -> Dictionary:
	var m := {"id": sim.state.new_id("m"), "lab_id": "player", "name": "Teste %d" % sim.state.models.size(), "size_name": "1B",
		"capability": capability, "safety": 60.0, "inference_cost": 1.0, "techs": [], "trained": sim.clock.date.to_iso(),
		"launched": false, "launch_date": ""}
	sim.state.models.append(m)
	return m


func test_falas_existem_para_todo_arquetipo_e_humor() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	for a in data.get_all("rival_archetype"):
		for humor in LaunchSystem.HUMORES:
			assert_true(data.get_all("launch_reaction").any(func(f): return f.archetype == a.id and f.mood == humor), "%s %s" % [a.id, humor])


func test_primeiro_lancamento_antes_dos_rivais() -> void:
	sim.state.leaderboard.clear()
	assert_eq(sim.launch_model(_model(40.0).id), "")
	assert_eq(saiu.size(), 1)
	var r: Dictionary = saiu[0]
	assert_true(r.primeiro)
	assert_false(r.recorde, "sem rival não há quem passar")
	assert_eq(r.posicao, 1)
	assert_eq(r.benchmarks.size(), MarketSystem.visible_benchmarks(sim).size())
	assert_true(r.benchmarks[0].rival < 0.0)
	assert_true(r.reacoes.is_empty())
	assert_false(r.manchetes.is_empty())
	assert_true(r.holofote > 0.0)


func test_recorde_marco_e_rivais() -> void:
	sim.advance_months(30)
	sim.launch_model(_model(400.0).id)
	var r: Dictionary = saiu[0]
	assert_true(r.recorde)
	assert_eq(r.posicao, 1)
	assert_true(r.benchmarks.all(func(b): return b.venceu))
	assert_eq(r.ranking.size(), r.labs - 1)
	assert_false(r.ranking.any(func(l): return l.lab_id == "player"))
	for i in range(1, r.ranking.size()):
		assert_true(r.ranking[i - 1].nota >= r.ranking[i].nota, "ranking fora de ordem")
	assert_true(r.marcos.any(func(m): return m.id == "conversa_util"), str(r.marcos))
	assert_false(r.reacoes.is_empty())
	assert_true(r.reacoes.size() <= LaunchSystem.REACOES_MAX)
	for x in r.reacoes:
		assert_true(x.humor in ["antecipa", "passou"], x.humor)
		assert_false(x.texto.contains("{"), x.texto)
		assert_eq(x.data != "", x.humor == "antecipa")


func test_recorde_exige_passar_tambem_o_proprio_lab() -> void:
	sim.advance_months(30)
	sim.launch_model(_model(400.0).id)
	sim.launch_model(_model(390.0).id)
	var r: Dictionary = saiu[1]
	assert_false(r.recorde)
	assert_false(r.recorde_seu)
	assert_eq(r.posicao, 1)
	assert_true(DiaLancamento.frase_do_veredito(r)[0].begins_with("1º"))


func test_modelo_fraco_fica_atras() -> void:
	sim.advance_months(30)
	sim.launch_model(_model(1.0).id)
	var r: Dictionary = saiu[0]
	assert_false(r.recorde)
	assert_eq(r.posicao, r.labs)
	assert_true(r.reacoes.all(func(x): return x.humor == "frente"))


func test_so_a_estreia_conta() -> void:
	var a := _model(40.0)
	var b := _model(50.0)
	sim.launch_model(a.id)
	sim.launch_model(b.id)
	sim.launch_model(a.id)  # só volta para a API
	assert_eq(saiu.size(), 2)
	assert_ne(sim.launch_model("nao_existe"), "")
	assert_eq(saiu.size(), 2)


func test_manchetes_so_as_novas_com_o_feed_cheio() -> void:
	for i in PressSystem.FEED_SIZE:
		PressSystem.report(sim, "paper", {"lab": "X", "tech": "Y"})
	sim.launch_model(_model(40.0).id)
	assert_true(saiu[0].manchetes.size() in [1, 2], str(saiu[0].manchetes))


## O relatório é só leitura: montar um a mais não muda estado nem sorteios.
func test_relatorio_nao_muda_a_partida() -> void:
	sim.advance_months(30)
	var m := _model(400.0)
	var antes := LaunchSystem.antes(sim)
	sim.launch_model(m.id)
	var estado := JSON.stringify(sim.to_dict())
	LaunchSystem.relatorio(sim, m.id, antes, false)
	assert_eq(JSON.stringify(sim.to_dict()), estado)
