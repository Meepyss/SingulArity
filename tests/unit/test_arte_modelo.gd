extends TestCase
## Artes dos LLMs: saem só dos dados do modelo e não entregam o que é segredo.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)


func _modelo(extra: Dictionary = {}) -> Dictionary:
	var m := {"id": "m_1", "lab_id": "player", "name": "Teste-1", "size_name": "10B", "techs": [], "launched": false,
		"stage": "pronto", "safety": 50.0, "gap": 0.0}
	m.merge(extra, true)
	return m


func _svg(m: Dictionary) -> String:
	return ArteModelo.svg(ArteModelo.do_modelo(sim, m), true)


func test_estado_segue_o_modelo() -> void:
	assert_eq(ArteModelo.do_modelo(sim, _modelo({"stage": "avaliacao"})).estado, ArteModelo.AVALIACAO)
	assert_eq(ArteModelo.do_modelo(sim, _modelo()).estado, ArteModelo.PRONTO)
	assert_eq(ArteModelo.do_modelo(sim, _modelo({"launched": true})).estado, ArteModelo.FORA)
	sim.state.active_model_id = "m_1"
	assert_eq(ArteModelo.do_modelo(sim, _modelo({"launched": true})).estado, ArteModelo.NA_API)


func test_tamanho_arquitetura_e_estado_mudam_o_desenho() -> void:
	var base := _svg(_modelo())
	assert_eq(_svg(_modelo()), base, "o mesmo modelo dá a mesma arte")
	assert_true(_svg(_modelo({"size_name": "1T"})) != base, "tamanho")
	assert_true(_svg(_modelo({"techs": [ArteModelo.TEC_MOE]})) != base, "MoE")
	assert_true(_svg(_modelo({"launched": true})) != base, "estado")


func test_capa_nao_entrega_a_seguranca_real() -> void:
	assert_eq(_svg(_modelo({"safety": 5.0, "gap": 40.0})), _svg(_modelo()))
	assert_eq(ArteModelo.descricao(ArteModelo.do_modelo(sim, _modelo({"gap": 40.0}))), ArteModelo.descricao(ArteModelo.do_modelo(sim, _modelo())))


func test_arquitetura_do_rival_depende_da_inteligencia() -> void:
	var entrada := {"id": "helix_9", "lab_id": "helix", "name": "Helix 9", "size_name": "300B", "date": "2026-01-01"}
	var d := ArteModelo.do_ranking(sim, entrada)
	assert_false(d.sabe_moe)
	assert_false(d.moe)
	assert_true("desconhecida" in ArteModelo.descricao(d))
	IntelSystem._st(sim, "helix").intel = 100.0
	assert_true(ArteModelo.do_ranking(sim, entrada).moe, "em 2026 o MoE já é conhecimento comum")
	entrada.date = "2018-01-01"
	assert_false(ArteModelo.do_ranking(sim, entrada).moe, "em 2018 ainda não existia")


func test_numero_da_faixa() -> void:
	assert_eq(ArteModelo.numero("Órion-10"), "10")
	assert_eq(ArteModelo.numero("Helix 9"), "9")
	assert_eq(ArteModelo.numero("atlas"), "A")
	assert_eq(ArteModelo.numero(""), "")


func test_cada_lab_tem_relevo_proprio() -> void:
	var vistos := {}
	for lab in UIKit.LAB_COLORS:
		vistos[ArteModelo._superficie(lab, 20, 20, 10, Color.WHITE, Color.BLACK)] = lab
	assert_eq(vistos.size(), UIKit.LAB_COLORS.size())


func test_svg_vira_imagem() -> void:
	for lab in UIKit.LAB_COLORS:
		for estado in ArteModelo.NOMES:
			for moe in [false, true]:
				var d := ArteModelo._dados(sim, lab, "Teste-1", "100B", moe, estado, 0.5)
				assert_eq(ArteModelo.textura(d, true, 96).get_height(), 192, lab)
				assert_eq(ArteModelo.textura(d, false, 32).get_height(), 64, lab)
