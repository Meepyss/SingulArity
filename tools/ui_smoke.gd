extends SceneTree
## Teste de fumaça da interface: abre a tela principal, aceita a rodada seed,
## joga alguns meses com o bot e visita todas as abas. Serve para pegar erro de
## script nos painéis sem precisar clicar: qualquer um faz o teste sair com código 1. Com --screenshots=PASTA, salva uma
## imagem de cada aba (precisa de janela: rode com xvfb-run no Linux sem tela).
## Confere também se o campus mostra todo mundo e responde ao clique, se alguma
## aba ficou larga demais, se as barras cabem no maior tamanho de interface e se
## menu e confirmação abrem e fecham.
##
## Uso: godot --headless -s tools/ui_smoke.gd
##      xvfb-run godot -s tools/ui_smoke.gd -- --screenshots=/tmp/telas

## Conta erros de script: sem isso o Godot só imprime o erro e sai com código 0.
class ErrorCounter extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1


## Largura de conteúdo que cabe na janela de uma aba, sem margens e rolagem.
const MAX_CONTENT_WIDTH := 1200
## Igual a PlantaCampus.FUNDADOR. Citar as classes da interface aqui as compilaria
## antes de os autoloads existirem.
const FUNDADOR := "fundador"
## A barra de Construir não pode comer o campus: menos de um quarto da tela.
const MAX_ALTURA_OBRA := 200.0

var _failed := false
var _errors := ErrorCounter.new()
var _frames := 0
var _main: Control
var _shots := ""
var _tab := 0
var _sub := 0
var _cenario := 0
var _final := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	Preferencias.path = "user://smoke_interface.cfg"  # não usa a do jogador
	Colecao.path = "user://smoke_conquistas.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Colecao.path))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_shots = arg.trim_prefix("--screenshots=")
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child.call_deferred(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _errors.count > 0:
		printerr("UI com erro de script: veja acima")
		quit(1)
		return false
	var gs = root.get_node("GameState")
	if _frames == 3:
		_check_menu_inicial(gs)
	if _frames == 4:
		_main._overlay.abrir("")
	if _frames == 6 and not _ver_cenarios(gs):
		_frames = 5  # uma tela a cada dois quadros, até a última
		return false
	if _frames == 6:
		_screenshot("00_menu")
		_main._overlay.abrir("mundo")
	if _frames == 8:
		_screenshot("00_menu_mundo")
		_nova_partida(gs)
	if _frames == 11:
		_screenshot("00_fundador")
	if _frames == 12:
		_criar_fundador(gs.sim)
	if _frames == 14:
		_screenshot("00_rodada_seed")
		_main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.text == "Aceitar")[1].pressed.emit()
	if _frames == 16:
		_screenshot("00_vagas")
		_check_vagas(gs.sim)
	if _frames == 17:
		for id in _main.campus._gente:
			if _main.campus._gente[id].longe:
				_fail("Vagas abertas com o relógio parado e o candidato não saiu de casa")
	if _frames == 19:
		_screenshot("00_primeiros_candidatos")
		for c in gs.sim.state.candidates:
			if _main.campus._gente[c.id].pos.distance_to(_main.campus.planta.pessoas[c.id].lugar) > 0.1:
				_fail("Um candidato não chegou à recepção com o relógio parado")
	if _frames == 20:
		var bot := AutoPlayer.new("equilibrado")
		bot.act(gs.sim)
		gs.sim.month_closed.connect(bot.on_month_closed.bind(gs.sim))
		gs.sim.advance_months(int(OS.get_environment("UI_SMOKE_MONTHS")) if OS.get_environment("UI_SMOKE_MONTHS") != "" else 30)
		gs.sim.month_closed.disconnect(bot.on_month_closed)
		# O mês fecha às 6h, com o escritório vazio: vai para as 11h, em expediente.
		gs.sim.clock._accumulator = gs.sim.clock.fraction_at(11.0) / gs.sim.clock.visible_days * 31.0
		_main.campus.reiniciar()
		_limpar_historias(gs.sim)
		_main._close_overlay()
	if _frames == 23:
		_main._show_menu()
		_check_volume()
	if _frames == 25:
		# A altura dos atalhos depende da largura depois do layout.
		var center: Control = _main._overlay.get_child(0)
		if center.get_combined_minimum_size().y > 900.0 / float(Preferencias.ESCALAS.max()):
			_fail("Menu de pausa não cabe com a interface maior: %s" % center.get_combined_minimum_size())
		_main._on_escape()
	if _frames == 26:
		_abrir_historia(gs.sim)
	if _frames == 28:
		_screenshot("00_historia")
		_check_historia(gs.sim)
	if _frames == 29:
		_screenshot("00_historia_volta")
		_check_volta(gs.sim)
	if _frames == 30:  # antes dos cliques: a janela fechada segura o mouse até o fim do quadro
		_check_pausa(gs.sim)
		_check_chegada(gs.sim)
	if _frames == 32:
		_check_campus(gs.sim)
		_screenshot("00_campus")
		_check_construir(gs.sim)
	if _frames == 35:
		_screenshot("00_construir")
		_main._on_escape()
		_main._on_escape()
	if _frames == 36:
		_abrir_lancamento(gs.sim)
	if _frames == 37:
		_main._overlay.avancar()
		if _main._overlay.pronto or _main._overlay._passos.is_empty():
			_fail("Avançar pulou mais que um ato do lançamento")
		_main._overlay.pular()
	if _frames == 38:
		_check_lancamento(gs.sim)
	if _frames == 40 and root.disable_3d:  # a cena só sai da árvore no fim do quadro
		_fail("O campus continuou desligado depois do lançamento")
	if _frames >= 42 and _frames % 6 == 0:
		var total: int = _main.PANELS.size()
		if _tab < total:
			var nome: String = _main.PANELS[_tab][0]
			if _main._painel_aberto() == nome:
				var aberta: Control = _main._panels[_tab]
				var abas: Array = aberta.subabas()
				_screenshot("%02d_%s%s" % [_tab + 1, nome.to_lower(), "_" + aberta.sub if aberta.sub != "" else ""])
				if nome == "Compute" and _sub == 0:
					_check_compute(gs.sim, aberta)
				_sub += 1
				if _sub < abas.size():
					aberta.trocar_sub(abas[_sub][0])
				else:
					_sub = 0
					_tab += 1
			else:
				_main.abrir(nome)
		else:
			if _final == 0:
				for panel in _main._panels:
					for a in panel.subabas() if not panel.subabas().is_empty() else [[""]]:
						panel.sub = a[0]
						panel.rebuild()
						var width: float = panel.content.get_combined_minimum_size().x
						if width > MAX_CONTENT_WIDTH:
							_fail("Aba %s %s: conteúdo com %d px, máximo %d" % [panel.name, a[0], width, MAX_CONTENT_WIDTH])
				_check_dock()  # antes dos que abrem overlay: ele segura o clique até o fim do quadro
				_check_preco_digitado(gs.sim)
				_check_guias()
				_check_windows()
			if not _check_final(gs.sim):
				return false
			if _failed:
				quit(1)
				return false
			print("UI ok: %d abas visitadas" % total)
			return true
	return false


func _fail(text: String) -> void:
	printerr(text)
	_failed = true


## O bot não abre janela: o que as histórias dele deixaram na fila sai da frente dos testes.
func _limpar_historias(sim: Simulation) -> void:
	sim.state.stories.news.clear()
	sim.state.stories.pending.clear()
	sim.state.stories.later.clear()


## A cena abre sozinha. "bilhete" é a mais alta: três escolhas que voltam depois.
func _abrir_historia(sim: Simulation) -> void:
	var e: Dictionary = sim.state.employees[0]
	StorySystem.start(sim, "bilhete", {"a": {"kind": "person", "id": e.id, "name": e.name}})
	_main._mostrar_historias()
	if _main._overlay == null:
		_fail("A história não abriu sozinha")


func _check_historia(sim: Simulation) -> void:
	var tela: Control = _main._overlay.get_child(0).get_child(0)
	if tela.get_combined_minimum_size().y > 900.0 / float(Preferencias.ESCALAS.max()):
		_fail("História: não cabe com a interface maior: %s" % tela.get_combined_minimum_size())
	_main._on_escape()
	_main._mostrar_historias()
	if _main._overlay != null:
		_fail("História: decidir depois abriu a mesma cena de novo")
	var p: Dictionary = sim.state.stories.pending[0]
	_main._abrir_historia(p.key)
	_main._overlay.get_child(0).get_child(0).escolheu.emit(StorySystem.def_of(sim, "bilhete").choices[0].id)
	if _main._overlay != null or not sim.state.stories.pending.is_empty() or sim.state.stories.later.size() != 1:
		_fail("História: escolher não fechou a cena nem marcou a volta")
		return
	StorySystem._return(sim, sim.state.stories.later.pop_back())
	_main._mostrar_historias()
	if _main._overlay == null:
		_fail("História: a volta não abriu")


func _check_volta(sim: Simulation) -> void:
	_main._on_escape()
	_main._mostrar_historias()
	if _main._overlay != null or not sim.state.stories.news.is_empty():
		_fail("História: a volta fechada continuou na fila")


## O jogo abre no menu, sem barra nem dock, e o Esc não o fecha.
func _check_menu_inicial(gs: Node) -> void:
	if _main._barra.visible or _main._dock.visible or _main._cards.visible:
		_fail("O menu inicial deixou a interface da partida à vista")
	for tela in ["cenario", "mundo", "logo", "carregar", "conquistas", "config"]:
		_main._overlay.abrir(tela)
	_check_volume()
	_main._on_escape()
	if _main._overlay == null or _main._overlay._lado.visible or not gs.sim.clock.paused:
		_fail("Esc no menu inicial deveria só fechar a janela do lado")


## Os ajustes do menu inicial e da pausa precisam comandar os mesmos canais.
func _check_volume() -> void:
	var sliders: Array = _main._overlay.find_children("*", "HSlider", true, false)
	if sliders.size() != 2:
		_fail("O menu precisa dos controles de música e efeitos")
		return
	for i in 2:
		var channel: String = ["musica", "efeitos"][i]
		var player: AudioStreamPlayer = [_main._audio._music, _main._audio._action][i]
		var initial := Preferencias.volume(channel)
		sliders[i].value = 37
		if Preferencias.volume(channel) != 37 or not is_equal_approx(player.volume_linear, 0.37):
			_fail("Volume de %s não foi aplicado e salvo" % channel)
		sliders[i].value = 0
		if not is_zero_approx(player.volume_linear):
			_fail("Volume zero não silenciou %s" % channel)
		sliders[i].value = initial


## Passa por todos os cenários no menu. O tamanho só existe no quadro seguinte.
func _ver_cenarios(gs: Node) -> bool:
	var menu: Control = _main._overlay
	var todos: Array = gs.data.get_all("scenario")
	var tela := Vector2(1600, 900) / float(Preferencias.ESCALAS.max())
	if _cenario > 0 and _cenario % 2 == 0:
		var n := _cenario / 2 - 1
		var pede: Vector2 = menu._lado.get_combined_minimum_size()
		var nome := "%s de %s" % [["cenario", "mundo"][n % 2], todos[n / 2].id]
		if pede.y > tela.y or pede.x > menu.LARGURA_LADO:
			_fail("Menu: %s não cabe na interface maior: %s" % [nome, pede])
		_screenshot("00_menu_" + nome.replace(" ", "_"))
	if _cenario >= todos.size() * 4:
		menu.rascunho.scenario = ScenarioSystem.FREE
		menu.abrir("")
		return true
	if _cenario % 2 == 0:
		menu.rascunho.scenario = todos[_cenario / 4].id
		menu.abrir(["cenario", "mundo"][_cenario / 2 % 2])
	_cenario += 1
	return false


## Avisos do cenário e tela final, cada um conferido na volta seguinte, já com tamanho.
func _check_final(sim: Simulation) -> bool:
	var tela := Vector2(1600, 900) / float(Preferencias.ESCALAS.max())
	if _final > 0:
		var caixa: Vector2 = _main._overlay.get_child(0).get_combined_minimum_size()
		var nome: String = ["briefing", "objetivo", "final"][_final - 1]
		if caixa.y > tela.y or caixa.x > tela.x:
			_fail("Tela %s não cabe na interface maior: %s" % [nome, caixa])
		_screenshot("90_" + nome)
	_final += 1
	match _final:
		1:
			sim.state.scenario.id = "virada"
			_main._show_scenario()
		2:
			_main._on_scenario_ended(ScenarioSystem.DONE)
		3:
			EndingSystem.finish(sim, "aberto", "Patrimônio de todos", true, "O modelo roda em celular, laboratório e sala de aula, e ninguém precisa pedir licença. O lab virou uma fundação, e o que vocês criaram não tem dono.")
			_main._show_game_over()
		_:
			return true
	return false


## Mundo, ida ao fundador, volta sem perder nada e fundador de novo.
func _nova_partida(gs: Node) -> void:
	var menu: Control = _main._overlay
	var lado: Control = menu._lado
	var tela := Vector2(1600, 900) / float(Preferencias.ESCALAS.max())
	if lado.size.y > tela.y or lado.position.x + lado.size.x + menu.MARGEM > tela.x:
		_fail("Menu: a janela do mundo não cabe na interface maior (%s, até %d)" % [lado.size, lado.position.x + lado.size.x])
	menu.rascunho.logo.pattern = "pontos"  # com a linha da cor do padrão, a tela mais alta
	menu.abrir("logo")
	if lado.get_combined_minimum_size().y > tela.y:
		_fail("Menu: o editor de logo não cabe na interface maior: %s" % lado.get_combined_minimum_size())
	var editor: Node = lado.find_children("*", "HBoxContainer", true, false).filter(func(n): return n.has_method("sortear"))[0]
	for chave in ["shape", "symbol"]:
		editor._desenhar(chave)
		if lado.get_combined_minimum_size().y > tela.y or lado.get_combined_minimum_size().x > menu.LARGURA_LADO:
			_fail("Menu: a grade de vértices não cabe na interface maior: %s" % lado.get_combined_minimum_size())
	# Com desenho próprio nas duas, a lista de peças ganha mais uma em cada linha.
	for chave in ["shape", "symbol"]:
		editor.logo = LogoSystem.with_parts(editor.logo, chave, LogoSystem.parts_of(gs.data, editor.logo, chave))
	editor._desenhar("")
	if lado.get_combined_minimum_size().y > tela.y:
		_fail("Menu: o editor com desenho próprio não cabe na interface maior: %s" % lado.get_combined_minimum_size())
	menu.voltar()
	menu.rascunho.merge({"lab": "Órion", "seed": "7", "days": 4}, true)
	menu._avancar.pressed.emit()
	_main._overlay.find_children("*", "CriacaoFundador", true, false)[0]._nome.text = "Volta"
	_main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.text == "Voltar")[0].pressed.emit()
	if _main._overlay.rascunho.lab != "Órion":
		_fail("Voltar do fundador perdeu as configurações do mundo")
	_main._overlay._avancar.pressed.emit()
	if _main._overlay.find_children("*", "CriacaoFundador", true, false)[0]._nome.text != "Volta":
		_fail("Voltar ao mundo perdeu o rascunho do fundador")
	if gs.sim.state.company_name != "Órion" or gs.sim.rng.master_seed != 7 or int(gs.sim.cfg.clock.visible_days_per_month) != 4:
		_fail("A partida não usou as configurações do mundo")
	if not _main._barra.visible:
		_fail("A interface não voltou depois do menu")


## O lab abre vazio; escolher uma área traz os candidatos.
func _check_vagas(sim: Simulation) -> void:
	if not sim.state.employees.is_empty() or not sim.state.candidates.is_empty():
		_fail("A partida não começou só com o fundador")
	_main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.text == "Qualquer área")[0].pressed.emit()
	if sim.state.candidates.is_empty() or _main._overlay != null:
		_fail("Abrir as vagas não trouxe candidatos")


## Preenche a tela de criação pelos mesmos controles do jogador.
func _criar_fundador(sim: Simulation) -> void:
	var telas: Array = _main._overlay.find_children("*", "CriacaoFundador", true, false)
	if telas.is_empty():
		_fail("A partida nova não abriu a criação do fundador")
		return
	var tela: Control = telas[0]
	if not tela._criar.disabled:
		_fail("Dá para começar sem nome e com pontos sobrando")
	tela._nome.text = "Teste"
	tela._visual.definir({"rosto": "rosto_oval", "pele": 1, "cabelo": "cabelo_rabo", "cor_cabelo": 4, "barba": "", "roupa": "roupa_colete", "cor_roupa": 3, "acessorio": "acess_oculos"})
	for i in 2:
		tela._mexer("pesquisa", 1)
	for i in 3:
		tela._mexer("engenharia", 1)
	if tela._criar.disabled:
		_fail("Rascunho completo e o botão segue travado: %s" % tela._aviso.text)
	tela._criar.pressed.emit()
	if not FounderSystem.exists(sim):
		_fail("O fundador não foi criado")


## O mundo mostra todo mundo, e clicar numa pessoa ou num lugar abre o card ou a
## aba certa.
func _check_campus(sim: Simulation) -> void:
	var campus: Node3D = _main.campus
	var gente := sim.state.employees.size() + sim.state.candidates.size() + 1  # e o fundador
	if campus.planta.pessoas.size() != gente:
		_fail("Campus com %d pessoas, a partida tem %d" % [campus.planta.pessoas.size(), gente])
	# Clique de verdade, pela tela: pega também um painel invisível que roube o mouse.
	var candidato: String = sim.state.candidates[-1].id
	_click(campus.camera.na_tela(campus.planta.pessoas[candidato].lugar + Vector3(0, 0.8, 0)))
	if _main._pessoa_id != candidato or not _main._janelas[_main.PESSOA].visible:
		_fail("Clicar numa pessoa não abriu o card dela (abriu %s)" % [_main._pessoa_id if _main._pessoa_id != "" else _main._painel_aberto()])
	_main._on_escape()
	# Na pausa ele anda pelo escritório e pode parar atrás de uma plaquinha.
	_main._etiquetas.visible = false
	_click(campus.camera.na_tela(campus._gente[FUNDADOR].pos + Vector3(0, 0.8, 0)))
	_main._etiquetas.visible = true
	if _main._pessoa_id != FUNDADOR or not _main._janelas[_main.PESSOA].visible:
		_fail("Clicar no fundador não abriu o card dele (abriu %s)" % _main._pessoa_id)
	_main._on_escape()
	_check_mundo_travado(candidato)
	for zona in campus.planta.zonas:
		campus.clicou.emit("", zona)
		if not _main._janelas[zona.painel].visible:
			_fail("Clicar em %s não abriu %s" % [zona.id, zona.painel])
		_main._on_escape()
	if _main._painel_aberto() != "" or _main._overlay != null:
		_fail("Esc não voltou para o campus")


## Com uma aba aberta, clicar no campus à volta dela não faz nada.
func _check_mundo_travado(candidato: String) -> void:
	var campus: Node3D = _main.campus
	var ponto: Vector2 = campus.camera.na_tela(campus.planta.pessoas[candidato].lugar + Vector3(0, 0.8, 0))
	_main.abrir("Glossário")
	var janela: Control = _main._janelas["Glossário"]
	var onde := janela.position
	janela.position = Vector2(ponto.x + 60.0, onde.y)  # tira a janela de cima do candidato
	if janela.get_global_rect().has_point(ponto) or campus.pessoa_em(ponto) != candidato:
		_fail("O teste do campus travado não achou um candidato à vista")
	_click(ponto)
	if _main._pessoa_id != "" or _main._painel_aberto() != "Glossário":
		_fail("Com uma aba aberta, clicar no campus ainda abriu %s" % (_main._pessoa_id if _main._pessoa_id != "" else _main._painel_aberto()))
	_main._process(0.0)
	if campus.clicavel:
		_fail("Com uma aba aberta, o campus ainda destaca o que está sob o mouse")
	janela.position = onde
	_main._on_escape()
	_main._process(0.0)
	if not campus.clicavel:
		_fail("Fechar a aba não devolveu os cliques ao campus")


## Na pausa ninguém sai do lugar, e Construir para o relógio e o devolve como estava.
func _check_pausa(sim: Simulation) -> void:
	var campus: Node3D = _main.campus
	var clock := sim.clock
	var g: Dictionary = campus._gente[FUNDADOR]
	var antes := g.duplicate()
	clock.set_paused(false)
	g.rota = [g.pos + Vector3(3, 0, 0)]
	campus._mover(g, 0.5)
	var onde: Vector3 = g.pos
	var gesto: float = campus._tempo
	clock.set_paused(true)
	for i in 40:
		campus._process(0.05)
	if g.pos != onde or g.rota.is_empty() or campus._tempo != gesto:
		_fail("Com o jogo pausado, o fundador continuou se mexendo")
	clock.set_paused(false)
	campus._process(0.05)
	if g.pos == onde:
		_fail("Soltar o tempo não fez o fundador seguir caminho")
	g.merge({"pos": antes.pos, "giro": antes.giro, "rota": []}, true)

	clock.set_speed(1)
	_main.abrir(_main.CONSTRUIR)
	if not clock.paused:
		_fail("Construir não pausou o jogo")
	_main._on_escape()
	if clock.paused or clock.speed_index != 1:
		_fail("Sair de Construir não voltou à velocidade de antes")
	_main.abrir(_main.CONSTRUIR)
	clock.toggle_pause()
	clock.toggle_pause()
	_main._on_escape()
	if not clock.paused:
		_fail("Sair de Construir soltou o tempo que o jogador tinha parado")
	_main.abrir(_main.CONSTRUIR)
	_main._on_escape()
	if not clock.paused:
		_fail("Construir com o jogo já parado soltou o tempo ao sair")
	clock.set_paused(false)
	_main.abrir(_main.CONSTRUIR)
	_main._show_menu()
	_main._on_escape()
	if not clock.paused:
		_fail("Fechar o menu soltou o tempo com Construir aberto")
	_main._on_escape()
	clock.set_paused(true)
	clock.set_speed(0)
	clock.set_paused(true)


## Um dia inteiro em cada velocidade: todo mundo entra e sai a pé, sem surgir na
## mesa. Confere também que os pensamentos aparecem e somem com o motivo.
func _check_chegada(sim: Simulation) -> void:
	var campus: Node3D = _main.campus
	var clock := sim.clock
	var quadro := 1.0 / 20.0
	var dia := clock.date
	var fracao: float = clock._accumulator
	var pensou := false
	for v in clock.speeds.size():
		clock.set_speed(v)
		clock._accumulator = 0.0
		campus.reiniciar()
		var sentou := {}
		var antes := {}
		var passos := 0
		var esbarros := 0
		for i in int(clock.day_seconds / clock.speeds[v] / quadro):
			# Só a hora anda: a partida fica como está para as outras conferências.
			clock._accumulator += quadro * clock.calendar_days_per_second()
			clock.paused = false
			campus._process(quadro)
			pensou = pensou or not campus.pensamentos._ativos.is_empty()
			for id in campus._gente:
				var g: Dictionary = campus._gente[id]
				var passo: float = campus._velocidade() * campus.PRESSA[v] * quadro
				if antes.has(id) and g.pos.distance_to(antes[id]) > passo + 0.01 and not g.longe:
					_fail("Em %dx, %s saltou de %s para %s às %.1fh" % [v + 1, id, antes[id], g.pos, clock.hour()])
					return
				antes[id] = g.pos
				if g.rota.is_empty() and not g.longe and g.fazer == "trabalho":
					sentou[id] = true
			var andando: Array = campus._gente.values().filter(func(g): return not g.longe and not g.rota.is_empty())
			passos += andando.size()
			for g in andando:
				esbarros += int(andando.any(func(o): return o != g and o.pos.distance_to(g.pos) < 0.25))
		if esbarros > passos * 0.02:
			_fail("Em %dx, gente andando por dentro de gente em %d de %d passos" % [v + 1, esbarros, passos])
		if sentou.size() < campus._gente.size():
			_fail("Em %dx, só %d de %d pessoas chegaram ao posto" % [v + 1, sentou.size(), campus._gente.size()])
	if not pensou:
		_fail("Ninguém pensou em nada o dia inteiro")
	clock.date = dia
	clock._accumulator = fracao
	clock.set_speed(0)
	clock.set_paused(true)
	campus.reiniciar()


## Compra um móvel com cliques de verdade, desfaz e visita todo o card Construir.
func _check_construir(sim: Simulation) -> void:
	var campus: Node3D = _main.campus
	var card: Control = _main._construir  # sem o tipo: ele puxaria os autoloads cedo demais
	var antes: int = sim.state.campus.items.size()
	_main.abrir(_main.CONSTRUIR)
	_main._etiquetas.visible = false  # no jogo some no quadro seguinte; aqui o clique sai no mesmo
	# Editar o nome do lab não pode prender o card na aba Marca.
	card._trocar_aba("marca")
	card.find_children("*", "LineEdit", true, false)[0].grab_focus()
	card._trocar_aba("mesa")
	if not card.find_children("*", "LineEdit", true, false).filter(func(n): return not n.is_queued_for_deletion()).is_empty():
		_fail("Construir: a aba Marca continuou aberta com o nome em edição")
	for a in card.ABAS:
		card._trocar_aba(a[0])
		_main._arrumar()
		var j: Control = _main._janelas[_main.CONSTRUIR]
		if not Rect2(Vector2.ZERO, _main.size).encloses(Rect2(j.position, j.size)) or j.size.y > MAX_ALTURA_OBRA:
			_fail("A barra de Construir não cabe na tela na aba %s: %s" % [a[1], j.size])
		if j.get_combined_minimum_size().x > 1600 / float(Preferencias.ESCALAS.max()) - 24:
			_fail("A barra de Construir não cabe na interface maior, na aba %s: %s" % [a[1], j.get_combined_minimum_size()])
	if _main._dock.visible:
		_fail("O dock continuou à vista atrás da barra de Construir")
	card.pegar("planta")
	var onde := CampusSystem.find_spot(sim, "planta")
	_click(campus.camera.na_tela(Vector3(onde.x + 0.5, 0, onde.z + 0.5)))
	if sim.state.campus.items.size() != antes + 1:
		_fail("Clicar com um móvel na mão não comprou: %s" % campus.previa())
	card.desfazer()
	if sim.state.campus.items.size() != antes:
		_fail("Desfazer não devolveu a compra")
	if card._foto(sim, sim.data.get_item("campus_item", "copa")) == card._foto_da_funcao(sim, sim.data.get_item("room_kind", "copa")):
		_fail("A sala Copa mostra a foto do móvel Copa no catálogo")
	_check_mover(sim)
	_check_salas(sim)
	_check_datacenter(sim)
	_check_mudanca(sim)
	_main._on_escape()
	if campus.construindo():
		_fail("Esc não soltou o móvel")
	_main._on_campus_clicou_movel(sim.state.campus.items[0].id)
	card.refazer()
	card._movel = ""
	card._aba = "convivio"
	card.pegar("aquario")
	# Por último: a janela fechada ainda segura o clique até o fim do quadro.
	_main._show_logo_editor()
	var editor: Node = _main._overlay.find_children("*", "HBoxContainer", true, false).filter(func(n): return n.has_method("sortear"))[0]
	editor.sortear()
	_main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.text == "Usar esta logo")[0].pressed.emit()
	if sim.state.lab_logos.player != editor.logo or _main._overlay != null:
		_fail("O editor não gravou a logo do lab")


## Pega um móvel com um clique, devolve com Esc, leva outro arrastando, gira e vende.
func _check_mover(sim: Simulation) -> void:
	var campus: Node3D = _main.campus
	var card: Control = _main._construir
	card._trocar_aba("convivio")
	var vaga := CampusSystem.find_spot(sim, "planta")
	if vaga.is_empty() or sim.buy_item("planta", vaga.x, vaga.z) != "":
		return
	campus.atualizar()
	campus._surgindo.clear()
	var it: Dictionary = sim.state.campus.items[-1]
	# No alto da planta: o pé dela pode estar atrás de uma mesa.
	var de: Vector2 = campus.camera.na_tela(Vector3(vaga.x + 0.5, 0.8, vaga.z + 0.5))
	if campus.movel_em(de) != it.id:
		_fail("O móvel sob o cursor não é a planta: %s" % campus.movel_em(de))
	campus.cursor = de
	campus.clicavel = true
	campus._apontar()
	campus._realcar()
	if campus.movel_apontado == it.id and campus._realces.apontado.get_child_count() == 0:
		_fail("Passar o mouse num móvel não o destacou")
	_click(de)
	if campus._previa.get("movendo", "") != it.id or campus._mao == null or card._movel != it.id:
		_fail("Clicar num móvel não o pôs na mão: %s" % campus._previa)
	_main._on_escape()
	if campus.construindo() or Vector2i(it.x, it.z) != Vector2i(vaga.x, vaga.z) or not card.tem_escolha():
		_fail("Esc não devolveu o móvel ao lugar, ainda escolhido")
	var outra := CampusSystem.find_spot(sim, "planta")
	if not outra.is_empty():
		var camera: Vector3 = campus.camera.position
		_drag(de, campus.camera.na_tela(Vector3(outra.x + 0.5, 0.8, outra.z + 0.5)))
		if Vector2i(it.x, it.z) != Vector2i(outra.x, outra.z) or campus.construindo():
			_fail("Arrastar não levou o móvel: está em %s, %s" % [it.x, it.z])
		if campus.camera.position != camera:
			_fail("Arrastar um móvel moveu a câmera")
	card.girar_escolhido()
	if int(it.rot) != 1:
		_fail("R não girou o móvel escolhido")
	var antes: int = sim.state.campus.items.size()
	card.pegar_movel(it.id)
	card.vender_escolhido()
	campus.atualizar()
	card.refazer()
	if sim.state.campus.items.size() != antes - 1 or campus.construindo() or card.tem_escolha():
		_fail("Vender com o móvel na mão deixou algo para trás")


## Marca uma sala arrastando o mouse, abre a ficha dela clicando no chão e desfaz.
func _check_salas(sim: Simulation) -> void:
	var campus: Node3D = _main.campus
	var card: Control = _main._construir
	card._trocar_aba("salas")
	card.marcar("simples")
	var area := CampusSystem.build_area(sim)
	var livre := Rect2i()
	for x in range(area.end.x - 3, -1, -1):
		for z in area.size.y - 2:
			var r := Rect2i(x, z, 3, 3)
			var a: Vector2 = campus.camera.na_tela(Vector3(x + 0.5, 0, z + 0.5))
			if livre.size == Vector2i.ZERO and RoomSystem.build_error(sim, "simples", r) == "" and _main._area().has_point(a):
				livre = r
	if livre.size == Vector2i.ZERO:
		campus.soltar()
		return
	var antes: int = RoomSystem.rooms(sim).size()
	var de: Vector2 = campus.camera.na_tela(Vector3(livre.position.x + 0.5, 0, livre.position.y + 0.5))
	var ate: Vector2 = campus.camera.na_tela(Vector3(livre.end.x - 0.5, 0, livre.end.y - 0.5))
	var camera: Vector3 = campus.camera.position
	_drag(de, ate)
	if RoomSystem.rooms(sim).size() != antes + 1:
		_fail("Arrastar no chão não construiu a sala: %s" % campus.previa())
		return
	if RoomSystem.rect_of(RoomSystem.rooms(sim)[-1]) != livre:
		_fail("A sala saiu com outro tamanho: %s em vez de %s" % [RoomSystem.rooms(sim)[-1], livre])
	if campus.camera.position != camera:
		_fail("Marcar a sala moveu a câmera")
	campus.soltar()
	_main._on_campus_clicou_sala(RoomSystem.rooms(sim)[-1].id)
	card.refazer()
	card.desfazer()
	if RoomSystem.rooms(sim).size() != antes:
		_fail("Desfazer não derrubou a sala")
	card.refazer()


## Abre a janela de mudança, muda pelo botão e põe a mudança no chão pelo inventário.
func _check_mudanca(sim: Simulation) -> void:
	var card: Control = _main._construir
	var destino := CampusSystem.next_office(sim)
	if destino.is_empty():
		return
	var caixa := sim.state.cash
	sim.state.cash = 100000000
	card._trocar_aba("predio")
	for id in ["", str(destino.id)]:
		_main._show_mudanca(id)
		var janela: Control = _main._overlay.get_child(0).get_child(0)
		if janela.get_combined_minimum_size().x > 1600 / float(Preferencias.ESCALAS.max()) or janela.get_combined_minimum_size().y > 900 / float(Preferencias.ESCALAS.max()):
			_fail("A janela de mudança não cabe na interface maior: %s" % janela.get_combined_minimum_size())
	var moveis: int = sim.state.campus.items.size()
	_main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Mudar por"))[0].pressed.emit()
	if sim.state.campus.office == destino.id:
		_fail("Mudar de prédio não pediu confirmação")
	_main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.text == "Mudar e perder a obra")[0].pressed.emit()
	if sim.state.campus.office != destino.id or _main._overlay != null or CampusSystem.stored(sim).size() != moveis:
		_fail("Mudar de prédio não levou os móveis para o inventário")
	_main.campus.atualizar()
	card.refazer()
	if card._aba != card.INVENTARIO:
		_fail("Depois da mudança, a barra não abriu o inventário")
	var it: Dictionary = CampusSystem.stored(sim)[0]
	_main.campus.segurar_guardado(it)
	var onde := CampusSystem.find_spot(sim, it.item_id)
	var def := CampusSystem.def_of(sim, it)
	var ponto: Vector3 = Vector3(onde.x + def.width / 2.0, 0, onde.z + def.depth / 2.0)
	_main.campus.camera.mexida = false
	_main._arrumar()
	# A janela que acabou de fechar ainda segura o mouse até o fim do quadro.
	_main.campus.cursor = _main.campus.camera.na_tela(ponto)
	_main._colocar(_main.campus.cursor)
	if not it in sim.state.campus.items:
		_fail("Clicar com um móvel do inventário na mão não o pôs no chão: %s" % _main.campus.previa())
	_main.campus.soltar()
	card._arrumar()
	if sim.state.campus.items.size() < moveis:
		_fail("Arrumar por mim deixou %d no inventário" % CampusSystem.stored(sim).size())
	sim.state.cash = caixa
	_main.campus.atualizar()
	card.refazer()


## Compra e move uma peça do datacenter com o mouse, quando já há prédio pronto.
func _check_datacenter(sim: Simulation) -> void:
	var prontos := sim.state.datacenters
	if prontos.is_empty():
		return
	var campus: Node3D = _main.campus
	var card: Control = _main._construir
	card._trocar_aba("datacenter")
	card.pegar("switch")
	var dc: Dictionary = prontos[0]
	var antes: int = dc.items.size()
	var origem: Vector2 = campus.planta.predios[0].area.position
	var livres := []
	for x in int(RackSystem.tier_of(sim, dc).width):
		for z in int(RackSystem.tier_of(sim, dc).depth):
			if RackSystem.placement_error(sim, dc, "switch", x, z, 0) == "":
				livres.append(Vector2(x, z) + origem + Vector2(0.5, 0.5))
	livres = livres.filter(func(p): return _main._area().has_point(campus.camera.na_tela(Vector3(p.x, 0, p.y))))
	if livres.size() < 2 or int(sim.data.get_item("dc_item", "switch").price) > sim.state.cash:
		return
	_click(campus.camera.na_tela(Vector3(livres[-1].x, 0, livres[-1].y)))
	if dc.items.size() != antes + 1:
		_fail("Clicar com uma peça de datacenter na mão não comprou: %s" % campus.previa())
		return
	_main._on_campus_clicou_movel(dc.items[-1].id)
	card.refazer()
	card.desfazer()
	if dc.items.size() != antes:
		_fail("Desfazer não devolveu a peça do datacenter")
	campus.soltar()


## Lança um modelo com a aba Modelos aberta e o relógio parado.
func _abrir_lancamento(sim: Simulation) -> void:
	sim.state.models.append({"id": "smoke_model", "name": "Aurora", "lab_id": "player", "size_name": "1B", "techs": [],
		"inference_cost": 1.0, "trained": "2017-01-01", "capability": 60.0, "safety": 50.0, "launched": false,
		"launch_date": "", "stage": "pronto"})
	_main.abrir("Modelos")
	var erro := sim.launch_model("smoke_model")
	if erro != "":
		_fail("O modelo de teste não foi lançado: %s" % erro)
	if _main._overlay == null or _main._barra.visible:
		_fail("Lançar um modelo não abriu o dia do lançamento")


## Pular mostra o balanço inteiro, que cabe na interface maior; fechar devolve tudo.
func _check_lancamento(sim: Simulation) -> void:
	_screenshot("00_lancamento")
	var cena: Control = _main._overlay
	if not cena.pronto:
		_fail("Pular o dia do lançamento não chegou ao balanço")
	if cena._fundo.abertura < 1.0 or cena._fundo.raios > 0.0:
		_fail("Pular o lançamento deixou a animação do fundo pela metade")
	var area: Vector2 = cena._palco.size
	if area.x > 1600 / float(Preferencias.ESCALAS.max()) or area.y > 900 / float(Preferencias.ESCALAS.max()):
		_fail("O dia do lançamento não cabe na interface maior: %s" % area)
	for no in cena._pagina.get_children():
		if not no.is_queued_for_deletion() and not Rect2(Vector2.ZERO, area).grow(4.0).encloses(Rect2(no.position, no.size)):
			_fail("Balanço do lançamento: %s sai da página (%s, %s)" % [no, no.position, no.size])
	cena.avancar()
	if _main._overlay != null or not _main._barra.visible:
		_fail("Fechar o dia do lançamento não devolveu o campus")
	if _main._painel_aberto() != "":
		_fail("Voltar ao campus deixou a aba %s aberta" % _main._painel_aberto())
	if not sim.clock.paused:
		_fail("O relógio estava parado e andou depois do lançamento")


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)


## Arrasta com o botão esquerdo de um ponto a outro.
func _drag(de: Vector2, ate: Vector2) -> void:
	for passo in [[de, true], [de.lerp(ate, 0.5), null], [ate, null], [ate, false]]:
		var e: InputEventMouse = InputEventMouseMotion.new() if passo[1] == null else InputEventMouseButton.new()
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = passo[1]
		else:
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
			e.relative = (ate - de) * 0.5
		e.position = passo[0]
		e.global_position = passo[0]
		root.push_input(e, true)


## O preço digitado sobrevive ao fechamento do mês e some depois de aplicado.
func _check_preco_digitado(sim: Simulation) -> void:
	var mercado: Control = _main._panels.filter(func(p): return p.name == "Mercado")[0]
	mercado.trocar_sub("api")
	mercado._price_edit.value = 7.77
	mercado.trocar_sub("rivais")
	mercado.trocar_sub("api")
	if not is_equal_approx(mercado._price_edit.value, 7.77):
		_fail("Mercado: refazer a aba perdeu o preço digitado")
	mercado._apply_price()
	mercado.rebuild()
	if not is_equal_approx(sim.state.api_price, 7.77) or not is_nan(mercado._price_draft):
		_fail("Mercado: aplicar o preço não valeu ou deixou rascunho")


## Arrastar a coluna do fluxo muda a divisão da partida.
func _check_compute(sim: Simulation, aba: Control) -> void:
	var coluna: Control = aba.fluxo._coluna
	var topo := coluna.global_position + Vector2(coluna.size.x / 2.0, 0)
	_drag(topo + Vector2(0, coluna.size.y * 0.6), topo + Vector2(0, coluna.size.y * 0.2 * (1.0 - ComputeSystem.internal_share(sim))))
	if not is_equal_approx(sim.state.training_share, 0.2):
		_fail("Compute: arrastar a coluna deixou o treino em %s, esperado 0,2" % sim.state.training_share)


## Toda aba e sub-aba tem um guia próprio no "?" da barra de título.
func _check_guias() -> void:
	for panel in _main._panels:
		for a in panel.subabas() if not panel.subabas().is_empty() else [[""]]:
			panel.sub = a[0]
			var id := str(panel.name) if a[0] == "" else "%s/%s" % [panel.name, a[0]]
			if root.get_node("GameState").data.get_item("tab_guide", id).is_empty():
				_fail("Falta o guia %s em data/tutorial/guias.json" % id)
			_main._show_guide(str(panel.name))
			_main._on_escape()
			if _main._overlay != null:
				_fail("Esc não fechou o guia %s" % id)


## Grupos do dock, com cliques de verdade: abre na última aba usada, troca pela
## tira, a janela arrastada não pula e clicar de novo fecha.
func _check_dock() -> void:
	var dock: Control = _main._dock
	if _main._painel_aberto() != "":
		_main._janelas[_main._painel_aberto()].fechar()
	dock.esquecer()
	_main._aviso.limpar()  # o aviso de conquista do lançamento fica sobre as abas e pega o clique
	for g in dock.GRUPOS:
		var botao: Control = dock._grupos[g[0]].botao
		_click(botao.get_global_rect().get_center())
		if _main._painel_aberto() != g[2][0]:
			_fail("Dock: o grupo %s abriu %s, e não %s" % [g[0], _main._painel_aberto(), g[2][0]])
			return
		var janela: Control = _main._janelas[g[2][0]]
		janela.position += Vector2(20, 14)
		janela.movida = true
		var onde := janela.position
		for aba in g[2]:
			_click(dock._da_tira[aba].get_global_rect().get_center())
			if _main._painel_aberto() != aba or _main._janelas[aba].position != onde:
				_fail("Dock: a aba %s não abriu no lugar da janela do grupo" % aba)
			if not is_equal_approx(dock.tira.position.y + dock.tira.size.y, onde.y):
				_fail("Dock: as abas de %s não encostam na janela (%s + %s, janela em %s)" % [g[0], dock.tira.position, dock.tira.size, onde])
		if dock.tira.size.x > janela.size.x:
			_fail("Dock: as abas de %s passam da janela" % g[0])
		_click(botao.get_global_rect().get_center())
		if _main._painel_aberto() != "" or dock.tira.visible:
			_fail("Dock: clicar no grupo aberto não fechou a janela")
		_click(botao.get_global_rect().get_center())
		if _main._painel_aberto() != g[2][-1]:
			_fail("Dock: o grupo %s não lembrou a última aba" % g[0])
		_main._on_escape()


## Menu, confirmação e o maior tamanho de interface.
func _check_windows() -> void:
	_main._show_menu()
	var ran := [false]
	_main._show_confirm("Teste?", "Texto.", "Fazer", func(): ran[0] = true)
	_main._on_escape()
	if _main._overlay != null or ran[0]:
		_fail("Esc não fechou a confirmação sem agir")
	var biggest: float = Preferencias.ESCALAS.max()
	for faixa in [_main._barra, _main._dock]:
		var width: float = faixa.get_combined_minimum_size().x
		if width > 1600.0 / biggest - 2 * _main.MARGEM:
			_fail("Barra com %d px não cabe na interface em %d%%" % [width, roundi(biggest * 100)])


func _screenshot(name: String) -> void:
	if _shots == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shots)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_shots.path_join(name + ".png"))
