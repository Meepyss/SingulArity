extends SceneTree
## Fumaça das janelas flutuantes: joga alguns meses com o bot, abre cada painel e
## confere se o conteúdo cabe na largura da janela, se arrastar respeita a área
## livre e se o Esc fecha a janela da frente. Mede também o custo de refazer cada
## painel e quanto da tela fica livre.
##
## Uso: godot --headless -s prototipos/janelas/fumaca.gd
##      xvfb-run godot -s prototipos/janelas/fumaca.gd -- --screenshots=/tmp/janelas

var _cena: Control
var _frames := 0
var _fotos := ""
var _i := 0
var _falhas := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_fotos = arg.trim_prefix("--screenshots=")
	_cena = load("res://prototipos/janelas/janelas.tscn").instantiate()
	root.add_child.call_deferred(_cena)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 6:
		_foto("00_menu")
		var gs = root.get_node("GameState")
		gs.new_game(7)
		var bot := AutoPlayer.new("equilibrado")
		bot.act(gs.sim)
		gs.sim.month_closed.connect(bot.on_month_closed.bind(gs.sim))
		gs.sim.advance_months(30)
		# Para num dia com treino em curso, para o widget ter o que mostrar.
		for k in 24:
			if not gs.sim.state.training.is_empty():
				break
			gs.sim.advance_months(1)
		gs.sim.month_closed.disconnect(bot.on_month_closed)
		_cena.mostrar_menu(false)
		for nome in ["Alertas", "Seleção", "Construir"]:
			_cena.abrir(nome)
	if _frames == 12:
		_cena._arrumar()
	if _frames == 16:
		_foto("01_widgets")
		print("Tela livre só com os widgets: %d%%" % roundi(_livre() * 100.0))
		_cena.janelas["Construir"].fechar()
	if _frames < 26 or _frames % 6 != 0:
		return false
	var nomes: Array = _cena.paineis.keys()
	if _frames % 12 != 0:
		if _i < nomes.size():
			_cena.abrir(nomes[_i])
			return false
		_conferir_janela()
		print("Janelas: %d painéis, %d falhas" % [nomes.size(), _falhas])
		quit(1 if _falhas > 0 else 0)
		return false
	var nome: String = nomes[_i]
	var painel = _cena.paineis[nome]
	var inicio := Time.get_ticks_usec()
	painel.rebuild()
	var ms := (Time.get_ticks_usec() - inicio) / 1000.0
	var precisa: float = painel.content.get_parent().get_combined_minimum_size().x
	print("%-13s precisa de %4d px, tem %4d; refazer: %.1f ms" % [nome, precisa, painel.size.x, ms])
	_exigir(precisa <= painel.size.x, "%s não cabe na janela" % nome)
	_foto("%02d_%s" % [_i + 2, nome.to_lower()])
	if _i == 0:
		print("Tela livre com um painel aberto: %d%%" % roundi(_livre() * 100.0))
	_i += 1
	return false


func _conferir_janela() -> void:
	_exigir(not _cena.janelas["Alertas"].visible, "widget ficou atrás do painel")
	_cena._voltar()
	_exigir(_cena.janelas["Alertas"].visible, "widget não voltou ao fechar o painel")
	var j = _cena.janelas["Seleção"]
	_cena.abrir("Seleção")
	j.position = Vector2(-500, 5000)
	j.encaixar()
	_exigir(j.area.encloses(Rect2(j.position, j.size)), "janela saiu da área livre")
	_cena._voltar()
	_exigir(not j.visible, "Esc não fechou a janela da frente")


## Parte da tela que não está sob barra nem janela, por amostragem.
func _livre() -> float:
	var caixas: Array[Rect2] = []
	for c in _cena._hud.get_children() + _cena._camada.get_children():
		if c is PanelContainer and c.visible:
			caixas.append(c.get_global_rect())
	var livres := 0
	for x in 80:
		for y in 45:
			var ponto := Vector2(x + 0.5, y + 0.5) * 20.0
			livres += int(not caixas.any(func(r): return r.has_point(ponto)))
	return livres / 3600.0


func _exigir(ok: bool, texto: String) -> void:
	if not ok:
		_falhas += 1
		printerr("FALHA: " + texto)


func _foto(nome: String) -> void:
	if _fotos == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_fotos)
	root.get_viewport().get_texture().get_image().save_png(_fotos.path_join(nome + ".png"))
