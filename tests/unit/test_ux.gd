extends TestCase
## Regras de UX da interface: pendências, progresso do treino e preferências.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 7)
	sim.open_jobs()


func after_each() -> void:
	Preferencias.path = Preferencias.PATH


func _textos() -> Array:
	return Pendencias.listar(sim).map(func(p): return p.texto)


func test_sem_rodada_seed_nao_ha_pendencia() -> void:
	assert_eq(Pendencias.listar(sim).size(), 0)


func test_comeco_da_partida_guia_os_primeiros_passos() -> void:
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	assert_true("Contrate a primeira pessoa" in _textos(), str(_textos()))
	assert_eq(sim.hire(sim.state.candidates[0].id, "research"), "")
	assert_true("Nenhuma GPU alugada" in _textos(), str(_textos()))
	assert_true("Escolha uma pesquisa" in _textos(), str(_textos()))
	assert_false("Contrate a primeira pessoa" in _textos(), "some depois de resolver")


func test_urgente_vem_primeiro_e_todo_painel_existe() -> void:
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	sim.state.pending_events.append({"key": "x", "event_id": data.get_all("world_event")[0].id, "created": "2017-01-01"})
	sim.state.cash = -1
	var lista := Pendencias.listar(sim)
	assert_eq(lista[0].nivel, Pendencias.URGENTE)
	assert_eq(lista[1].nivel, Pendencias.ATENCAO)
	var abas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0]) + [Pendencias.CONSTRUIR]
	for p in lista:
		assert_true(p.painel in abas, p.painel)


func test_lista_funciona_ao_longo_de_uma_partida() -> void:
	var bot := AutoPlayer.new("equilibrado")
	bot.act(sim)
	sim.month_closed.connect(bot.on_month_closed.bind(sim))
	var abas: Array = load("res://ui/main.gd").PANELS.map(func(p): return p[0]) + [Pendencias.CONSTRUIR]
	var vistas := 0
	for i in 36:
		sim.advance_months(1)
		for p in Pendencias.listar(sim):
			vistas += 1
			assert_true(p.painel in abas, p.painel)
	sim.month_closed.disconnect(bot.on_month_closed)
	assert_true(vistas > 0)


func test_progresso_do_treino_usa_o_mais_atrasado() -> void:
	var job := {"compute_done": 100.0, "compute_needed": 100.0, "days": 60, "min_days": 240}
	assert_almost_eq(ModelSystem.progress(job), 0.25, 0.001)
	assert_true(ModelSystem.compute_pronto(job))
	job.compute_done = 10.0
	assert_almost_eq(ModelSystem.progress(job), 0.1, 0.001)
	assert_almost_eq(ModelSystem.progress({"compute_done": 5.0, "compute_needed": 10.0}), 0.5, 0.001)


## Um nível sem cor ou símbolo aparece no log como texto comum, sem gravidade.
func test_todo_nivel_usado_na_simulacao_tem_cor_e_simbolo() -> void:
	for level in UIKit.LEVEL_COLORS:
		assert_true(UIKit.LEVEL_SYMBOLS.has(level), level)
	var re := RegEx.create_from_string("sim\\.notify\\(.*\"([a-z]+)\"(, (true|false|gap == \"\"))?\\)\\s*$")
	var usados := {}
	for f in DirAccess.get_files_at("res://sim/systems"):
		if f.ends_with(".gd"):
			for line in FileAccess.get_file_as_string("res://sim/systems/" + f).split("\n"):
				var m := re.search(line)
				if m != null:
					usados[m.get_string(1)] = f
	assert_true(usados.size() >= 4, str(usados))
	for level in usados:
		assert_true(UIKit.LEVEL_COLORS.has(level), "%s em %s" % [level, usados[level]])


func test_escala_invalida_volta_ao_padrao() -> void:
	Preferencias.path = "user://teste_interface.cfg"
	assert_almost_eq(Preferencias.escala(), 1.0, 0.001)
	Preferencias.gravar("escala", 1.25)
	assert_almost_eq(Preferencias.escala(), 1.25, 0.001)
	Preferencias.gravar("escala", 9.0)
	assert_almost_eq(Preferencias.escala(), 1.0, 0.001)
	DirAccess.remove_absolute(Preferencias.path)


func test_sem_tela_a_confirmacao_roda_a_acao() -> void:
	var rodou := [false]
	UIKit.confirmer = Callable()
	UIKit.confirm("t", "x", "a", func(): rodou[0] = true)
	assert_true(rodou[0])


# --- Leitura de números e tabelas ---------------------------------------------------

func test_numero_grande_ganha_ponto_de_milhar_e_perde_as_casas() -> void:
	assert_eq(UIKit.num(16000.0), "16.000")
	assert_eq(UIKit.num(-1990.4), "-1.990")
	assert_eq(UIKit.num(148.26), "148,3")
	assert_eq(UIKit.num(0.58, 2), "0,58")
	assert_eq(UIKit.preco(1.0), "$1,00")


func test_runway_diz_a_unidade_por_extenso() -> void:
	assert_eq(UIKit.runway(-1.0), "sem queima")
	assert_eq(UIKit.runway(5.43), "5,4 meses")
	assert_eq(UIKit.runway(241.7), "242 meses")


func test_o_que_conta_como_numero_na_tabela() -> void:
	for t in ["$1,2 mi", "-$263.600", "40%", "12.300", "104,0 tri tokens", "+3", "$0,64"]:
		assert_true(UIKit.eh_numero(t), t)
	for t in ["01/12/2023", "3/5", "300M", "Kairo AI", "agora", "5 meses", ""]:
		assert_false(UIKit.eh_numero(t), t)


func test_tabela_alinha_so_colunas_de_numero() -> void:
	var g := UIKit.table(["Lab", "Preço", "Data", "Nota"], [["Kairo", "$0,64", "01/12/2023", "?"], ["Vanta", "—", "01/12/2023", "?"]])
	var lado := func(i: int): return (g.get_child(i) as Label).horizontal_alignment
	assert_eq(lado.call(1), HORIZONTAL_ALIGNMENT_RIGHT, "cabeçalho acompanha")
	assert_eq(lado.call(5), HORIZONTAL_ALIGNMENT_RIGHT)
	assert_eq(lado.call(9), HORIZONTAL_ALIGNMENT_RIGHT, "o traço também")
	for i in [0, 2, 3, 6, 7]:
		assert_eq(lado.call(i), HORIZONTAL_ALIGNMENT_LEFT, str(i))
	g.free()


func test_eixo_do_grafico_cabe_o_maior_valor() -> void:
	var largura := UIKit._body_font.get_string_size("-$652,9 mi", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.font_size(12)).x
	assert_true(largura <= LineChart.PAD_LEFT - 12, "%.0f px" % largura)


func test_nome_da_tecnica_cabe_no_neuronio() -> void:
	for t in data.get_all("tech"):
		var linhas := Neuronio.quebrar(t.name)
		assert_eq(" ".join(linhas), t.name)
		for linha in linhas:
			assert_true(Neuronio.largura(linha) <= Neuronio.CELULA.x + 2.0, "%s: %.0f px" % [linha, Neuronio.largura(linha)])


func test_toda_area_tem_icone_na_rede() -> void:
	for a in data.get_all("research_area"):
		assert_true(Icones.TRACOS.has("area_" + str(a.id)), a.id)


func test_pre_requisito_fica_em_camada_anterior() -> void:
	var camada := TechTreeView.camadas(data.get_all("tech"))
	for t in data.get_all("tech"):
		for r in t.requires:
			assert_true(camada[r] < camada[t.id], "%s -> %s" % [r, t.id])


func test_neuronios_nao_se_sobrepoem_e_cabem_na_rede() -> void:
	var rede := TechTreeView.new()
	rede.build(sim)
	var caixas := rede._buttons.values().map(func(n): return Rect2(n.position, Neuronio.CELULA))
	assert_eq(caixas.size(), data.get_all("tech").size())
	for i in caixas.size():
		assert_true(Rect2(Vector2.ZERO, rede.custom_minimum_size).encloses(caixas[i]), str(caixas[i]))
		for j in i:
			assert_true(not caixas[i].grow(-1.0).intersects(caixas[j]), "%s e %s" % [caixas[i], caixas[j]])
	rede.free()


func test_conexao_acende_com_o_pre_requisito() -> void:
	sim.accept_funding(data.get_all("funding_offer")[0].id)
	sim.state.researched.append("attention")
	sim.enqueue_research("stable_normalization")
	var rede := TechTreeView.new()
	rede.build(sim)
	for x in rede._conexoes:
		assert_eq(x.acesa, x.de == "attention", "%s -> %s" % [x.de, x.para])
	# A rede acompanha a pesquisa sem a aba se refazer.
	sim.state.researched.append("subword_tokens")
	rede.atualizar(sim)
	assert_eq(rede._buttons["subword_tokens"].situacao, ResearchSystem.Status.DONE)
	rede.free()


func test_caminho_junta_o_que_a_tecnica_pede_e_o_que_ela_abre() -> void:
	var rede := TechTreeView.new()
	rede.build(sim)
	var ids := rede.caminho("completion_api").keys()
	ids.sort()
	assert_eq(ids, ["attention", "chat_interface", "completion_api", "generative_pretraining", "subword_tokens"])
	rede.free()


func test_mini_linha_sobe_quando_a_serie_sobe() -> void:
	var m := MiniLinha.new([1.0, 2.0, 5.0])
	var p := m.pontos(Vector2(100, 20))
	assert_eq(p[0], Vector2(0, 20))
	assert_eq(p[2], Vector2(100, 0))
	m.valores = [3.0, 3.0]
	assert_eq(m.pontos(Vector2(100, 20))[1], Vector2(100, 10), "série parada fica no meio")
	m.valores = [50.0, 50.5]
	m.faixa_minima = 20.0
	assert_almost_eq(m.pontos(Vector2(100, 20))[1].y, 9.75, 0.001, "meio ponto não vira salto")
	m.valores = [3.0]
	assert_true(m.pontos(Vector2(100, 20)).is_empty(), "um mês só não tem tendência")
	m.free()


func test_volume_persistente_com_limites_e_padrao() -> void:
	Preferencias.path = temp_dir().path_join("interface.cfg")
	assert_eq(Preferencias.volume("musica"), 45)
	assert_eq(Preferencias.volume("efeitos"), 70)
	Preferencias.gravar("musica", 0)
	Preferencias.gravar("efeitos", 120)
	assert_eq(Preferencias.volume("musica"), 0)
	assert_eq(Preferencias.volume("efeitos"), 100)
	Preferencias.gravar("musica", -1)
	Preferencias.gravar("efeitos", "invalido")
	assert_eq(Preferencias.volume("musica"), 0)
	assert_eq(Preferencias.volume("efeitos"), 70)


func test_audio_preserva_volume_antigo_e_silencio() -> void:
	Preferencias.path = temp_dir().path_join("interface.cfg")
	Preferencias.gravar("volume", 0.3)
	assert_eq(Preferencias.volume("efeitos"), 30)
	Preferencias.gravar("volume", 0.0)
	assert_eq(Preferencias.volume("musica"), 0)
	assert_eq(Preferencias.volume("efeitos"), 0)
	Preferencias.gravar("musica", 40)
	assert_eq(Preferencias.volume("musica"), 40)
