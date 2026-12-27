extends SceneTree
## Fotografa uma aba com a partida cheia, sem tutorial nem avisos por cima, e diz
## se ela cabe sem rolar. Para ver todas de uma vez, use o ui_smoke.
##
## Uso: xvfb-run -a godot -s tools/foto_aba.gd -- --aba=Mercado/clientes
##   --meses=78           quanto o bot joga antes da foto
##   --bot=equilibrado    estilo do bot
##   --seed=1
##   --escala=1.25        tamanho da interface (1.0, 1.1 ou 1.25)
##   --saida=/tmp/aba.png

var _opts := {"aba": "", "meses": "78", "bot": "equilibrado", "seed": "1", "escala": "1.0", "saida": "/tmp/aba.png"}
var _main: Control
var _painel: ScrollContainer
var _quadros := 0


func _initialize() -> void:
	Preferencias.path = "user://foto_interface.cfg"  # não usa a do jogador
	Colecao.path = "user://foto_conquistas.cfg"
	for arg in OS.get_cmdline_user_args():
		var par := arg.trim_prefix("--").split("=", true, 1)
		if par.size() == 2 and _opts.has(par[0]):
			_opts[par[0]] = par[1]
	Preferencias.gravar("escala", float(_opts.escala))
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child.call_deferred(_main)


func _process(_delta: float) -> bool:
	_quadros += 1
	match _quadros:
		4:
			_jogar()
		8:
			return not _abrir()
		30:
			_fotografar()
			return true
	return false


func _jogar() -> void:
	var gs := root.get_node("GameState")
	gs.new_game(int(_opts.seed), {})
	var sim: Simulation = gs.sim
	var bot := AutoPlayer.new(_opts.bot)
	bot.act(sim)
	sim.month_closed.connect(bot.on_month_closed.bind(sim))
	sim.advance_months(int(_opts.meses))
	sim.state.stories.news.clear()
	sim.state.stories.pending.clear()
	_main._close_overlay()


func _abrir() -> bool:
	var partes: PackedStringArray = _opts.aba.split("/")
	var i: int = _main.PANELS.find_custom(func(p): return p[0] == partes[0])
	if i < 0:
		printerr("Aba desconhecida: \"%s\". Existem: %s" % [partes[0], ", ".join(_main.PANELS.map(func(p): return p[0]))])
		quit(1)
		return false
	_main._close_overlay()
	_main.abrir(partes[0])
	_painel = _main._panels[i]
	if partes.size() > 1:
		if not _painel.subabas().any(func(a): return a[0] == partes[1]):
			printerr("Sub-aba desconhecida: \"%s\". Existem: %s" % [partes[1], ", ".join(_painel.subabas().map(func(a): return a[0]))])
			quit(1)
			return false
		_painel.trocar_sub(partes[1])
	return true


func _fotografar() -> void:
	_main._aviso.visible = false
	_main._toast.visible = false
	RenderingServer.force_draw()
	var sobra: float = (_painel.get_child(0) as Control).size.y - _painel.size.y
	print("%s, escala %s: %s" % [_opts.aba, _opts.escala, "cabe sem rolar" if sobra <= 0.5 else "rola %d px" % ceili(sobra)])
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png(_opts.saida)
		print("Foto em ", _opts.saida)
