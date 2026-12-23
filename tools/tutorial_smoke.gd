extends SceneTree
## Joga o começo da partida clicando só no que o tutorial contorna, com cliques
## de verdade, até o último passo. Pega alvo que sumiu porque um botão mudou de
## nome, passo que não se cumpre e roteiro que leva à falência.
##
## Uso: godot --headless -s tools/tutorial_smoke.gd
##      xvfb-run godot -s tools/tutorial_smoke.gd -- --screenshots=/tmp/telas --escala=1.25

## O alvo é procurado algumas vezes por segundo. Com janela, cada quadro demora mais.
var _frames_por_acao := 14 if DisplayServer.get_name() == "headless" else 5
const MAX_CLIQUES := 12       # no mesmo passo
const MAX_DIAS := 1200

var _main: Control
var _shots := ""
var _escala := 1.0
var _frames := 0
var _passo := ""
var _cliques := 0
var _dias := 0
var _vistos := []
var _fotos := {}


func _initialize() -> void:
	Preferencias.path = "user://smoke_tutorial.cfg"
	Colecao.path = "user://tutorial_conquistas.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Colecao.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferencias.path))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_shots = arg.trim_prefix("--screenshots=")
		elif arg.begins_with("--escala="):
			_escala = float(arg.trim_prefix("--escala="))
	Preferencias.gravar("escala", _escala)
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child.call_deferred(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5 or _frames % _frames_por_acao != 0:
		return false
	var gs = root.get_node("GameState")
	if _main._overlay != null:
		return _na_janela(gs.sim)
	var sim: Simulation = gs.sim
	var passo := Roteiro.atual(sim)
	if passo.is_empty():
		return _fim(sim)
	if passo.id != _passo:
		_passo = passo.id
		if not _vistos.has(_passo):
			_vistos.append(_passo)
		_cliques = 0
	var alvo: String = _main._tutorial.alvo
	_foto("%02d_%s_%s" % [passo.order, passo.id, alvo.validate_filename()])
	if passo.goal == "":
		_botao(_main._tutorial, ["Entendi", "Concluir"]).pressed.emit()
	elif alvo == "":
		return _falhar("Passo %s sem alvo à vista" % passo.id)
	elif alvo == "barra:tempo" and (sim.clock.paused or sim.clock.speed_index != 2):
		# Quem espera precisa ver, no próprio card, como seguir.
		_cliques += 1
		var seguir: Button = _main._tutorial._seguir
		if _cliques > MAX_CLIQUES or seguir == null or not seguir.is_visible_in_tree():
			return _falhar("Passo %s parado e o card não solta o relógio" % passo.id)
		if sim.clock.paused and not "relógio" in _main._tutorial._andamento.text:
			return _falhar("Passo %s parado sem dizer por quê" % passo.id)
		_foto("%02d_%s_parado_%d" % [passo.order, passo.id, _dias])
		_clicar(seguir.get_global_rect().get_center())
	elif alvo == "barra:tempo":
		# Dia a dia, como o relógio faria, até algo mudar.
		while Roteiro.atual(sim).get("id", "") == _passo and not sim.clock.paused and _dias < MAX_DIAS:
			sim.clock.advance_day()
			_dias += 1
		if _dias >= MAX_DIAS:
			return _falhar("%d dias e o passo %s não se cumpriu" % [_dias, passo.id])
	else:
		_cliques += 1
		if _cliques > MAX_CLIQUES:
			return _falhar("Passo %s não se cumpre clicando no alvo (%s)" % [passo.id, alvo])
		var onde: Rect2 = _main._tutorial._contorno
		if alvo == "painel:Pessoas/Contratar":
			# O contorno pega a equipe e o botão: escolhe uma, clica no outro.
			for o in _main._janelas["Pessoas"].find_children("*", "OptionButton", true, false):
				if onde.has_point(o.get_global_rect().get_center()):
					o.select(range(o.item_count).find_custom(func(i): return o.get_item_metadata(i) == ("training" if passo.id == "treinador" else "research")))
			_clicar(Vector2(onde.end.x - 20.0, onde.get_center().y))
		else:
			_clicar(onde.get_center())
	return false


## Menu inicial, fundador, rodada seed e vagas: o passo vem escrito na janela.
func _na_janela(sim: Simulation) -> bool:
	var janela: Control = _main._overlay
	if "rascunho" in janela:
		if not janela.rascunho.get("tutorial", false):
			return _falhar("A primeira partida deveria vir com o tutorial ligado")
		janela.rascunho.merge({"seed": "7"}, true)
		if janela._tela != "mundo":
			janela.abrir("mundo")
			return false
		_foto("00_menu_mundo")
		janela._avancar.pressed.emit()
		return false
	if "relatorio" in janela:
		_foto("00_dia_do_lancamento")
		janela.avancar()  # pula
		janela.avancar()  # volta ao campus
		return false
	var passo: String = Roteiro.atual(sim).get("id", "")
	if not _vistos.has(passo):
		_vistos.append(passo)
	_foto("00_janela_%s" % passo)
	var card: Control = janela.get_child(0).get_child(0)
	if card.size.y > janela.size.y or not janela.find_children("*", "Label", true, false).any(func(l): return l.text == "Tutorial"):
		return _falhar("Janela do passo %s sem a faixa do tutorial ou alta demais (%s)" % [passo, card.size])
	match passo:
		"fundador":
			var tela: Control = janela.find_children("*", "CriacaoFundador", true, false)[0]
			tela._nome.text = "Teste"
			for i in 2:
				tela._mexer("pesquisa", 1)
			for i in 3:
				tela._mexer("engenharia", 1)
			tela._criar.pressed.emit()
		"rodada":
			_botao(janela, ["Aceitar"]).pressed.emit()
		"vagas":
			_main._on_escape()  # pela aba Pessoas, que é o caminho mais longo
		_:
			return _falhar("Janela inesperada no passo %s" % passo)
	return false


func _fim(sim: Simulation) -> bool:
	var faltou := Roteiro.passos(sim.data).map(func(p): return p.id).filter(func(id): return not id in _vistos)
	if sim.state.is_game_over() or sim.state.cash <= 0 or sim.state.active_model().is_empty():
		return _falhar("O tutorial acabou sem um lab de pé: caixa %d" % sim.state.cash)
	if _ainda_viria():
		return _falhar("Terminar o tutorial não ficou lembrado")
	# Trocar de partida no meio de uma espera não pode deixar o card antigo vivo.
	var resumo := "%d passos, %d dias, caixa %s" % [_vistos.size(), _dias, sim.state.cash]
	_main._tutorial._montar(sim.data.get_item("tutorial_step", "esperar_pesquisa"))
	root.get_node("GameState").new_game(7)
	if _main._tutorial._andamento != null:
		return _falhar("O card de espera sobrou da partida anterior")
	print("Tutorial ok: %s. Pulados por já estarem cumpridos: %s" % [resumo, faltou])
	quit(0)
	return true


## Citar a classe Tutorial aqui a compilaria antes de os autoloads existirem.
func _ainda_viria() -> bool:
	return _main._tutorial.padrao()


func _botao(no: Control, textos: Array) -> Button:
	return no.find_children("*", "Button", true, false).filter(func(b): return b.text in textos and not b.is_queued_for_deletion())[0]


func _clicar(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)


func _falhar(texto: String) -> bool:
	printerr(texto)
	_foto("99_falha")
	quit(1)
	return false


func _foto(nome: String) -> void:
	if _shots == "" or _fotos.has(nome) or DisplayServer.get_name() == "headless":
		return
	_fotos[nome] = true
	DirAccess.make_dir_recursive_absolute(_shots)
	root.get_viewport().get_texture().get_image().save_png(_shots.path_join(nome + ".png"))
