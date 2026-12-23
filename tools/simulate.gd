extends SceneTree
## Roda partidas sem interface e grava a telemetria em CSV. Serve para
## balancear: rode dezenas de seeds e analise em pandas ou SQL.
##
## Uso (na raiz do projeto):
##   godot --headless -s tools/simulate.gd -- --seeds=1,2,3 --months=60 --out=telemetry_out
##   godot --headless -s tools/simulate.gd -- --seed-range=1-100 --months=120
##
## Opções:
##   --seeds=1,2,3        lista de seeds
##   --seed-range=1-100   intervalo de seeds (inclusivo)
##   --months=N           meses por partida (padrão 60)
##   --out=PASTA          pasta de saída (padrão telemetry_out/, relativa ao projeto)
##   --set=chave:valor    sobrescreve um valor do balance (pode repetir).
##                        Chaves aninhadas com ponto: --set=market.growth_per_year:3
##   --leaderboard        imprime o leaderboard no fim de cada partida
##   --fundador=ORIGEM    troca a origem do fundador do bot (mesmos pontos em cada
##                        habilidade que couberem); "nenhum" joga sem fundador
##   --cenario=ID         começa por um cenário de data/scenarios; --months conta
##                        a partir do dia em que o jogador assume
##   --bot=ESTILO         quem joga: cauteloso, equilibrado (padrão), agressivo, aberto
##                        ou nenhum (ninguém toma decisões; útil para testar custos)

func _initialize() -> void:
	var opts := _parse_args(OS.get_cmdline_user_args())
	var data := DataRegistry.new()
	data.load_dir("res://data")
	data.validate_references()
	if data.has_errors():
		printerr("Erros nos dados:\n" + "\n".join(data.errors))
		quit(1)
		return

	var out_dir: String = opts.out
	if not out_dir.is_absolute_path():
		out_dir = ProjectSettings.globalize_path("res://").path_join(out_dir)
	var batch_id := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")

	if opts.cenario != "":
		var draft := WorldSetup.default_draft(data)
		draft.scenario = opts.cenario
		var chosen := WorldSetup.overrides(data, draft)
		chosen.merge(opts.overrides, true)
		opts.overrides = chosen
	for seed_value in opts.seeds:
		var sim := Simulation.create_new(data, seed_value, opts.overrides)
		var writer := TelemetryWriter.new()
		var run_id := "%s_seed%d" % [batch_id, seed_value]
		var err := writer.open(out_dir.path_join(run_id + ".csv"), {
			"run_id": run_id,
			"seed": seed_value,
			"game_version": Simulation.game_version(),
			"from_save": false,
		})
		if err != OK:
			printerr("Não deu para criar %s: %s" % [writer.path, error_string(err)])
			quit(1)
			return
		sim.month_closed.connect(writer.write_row)
		var bot: AutoPlayer = null
		if opts.bot != "nenhum":
			bot = AutoPlayer.new(opts.bot)
			if opts.fundador == "nenhum":
				bot.founder = {}
			elif opts.fundador != "":
				bot.founder = _founder_from(sim, opts.fundador)
			bot.act(sim)
			sim.month_closed.connect(bot.on_month_closed.bind(sim))
		sim.advance_months(opts.months)
		# O bot pode encerrar a partida logo depois do fechamento: a última linha guarda o desfecho.
		if sim.state.is_game_over() and not sim.state.history.back().game_over:
			writer.write_row(sim.build_metrics_row(sim.clock.date))
		writer.close()
		if bot != null:
			sim.month_closed.disconnect(bot.on_month_closed)
		if opts.leaderboard:
			for m in sim.state.leaderboard:
				print("   %s  %-22s %-12s %-5s cap %5.1f  seg %5.1f  inf %7.2f  $%.2f" % [m.date, m.lab_name, m.name, m.size_name, m.capability, m.safety, m.inference_cost, m.price])
		var s := sim.state
		var fim := "%s em %s" % [str(s.game_over.get("title", "Fim")).to_upper(), s.game_over.date] if s.is_game_over() else "ativo"
		if not ScenarioSystem.is_free(sim):
			fim += ", objetivo %s %s" % [ScenarioSystem.result(sim) if ScenarioSystem.result(sim) != "" else "em aberto", s.scenario.result_date]
		print("seed %d (%s): %d meses, caixa %s, share %.1f%%, %d modelos, %d técnicas, %s -> %s" % [
			seed_value, opts.bot, ScenarioSystem.months_played(sim), FinanceSystem.format_money(s.cash),
			100.0 * s.market_share, s.models.size(), s.researched.size(), fim, writer.path])
	quit(0)


## Fundador que aposta no ponto forte da origem: sobe as habilidades maiores até
## o teto inicial e foca nelas em ordem.
static func _founder_from(sim: Simulation, origin_id: String) -> Dictionary:
	var origin := sim.data.get_item("founder_origin", origin_id)
	var order: Array = sim.data.get_all("founder_skill").map(func(s): return s.id)
	order.sort_custom(func(a, b): return float(origin.skills[a]) > float(origin.skills[b]))
	var left := FounderSystem.points_for(sim, origin_id)
	var points := {}
	for id in order:
		points[id] = mini(left, int(sim.cfg.founder.start_max) - int(origin.skills[id]))
		left -= points[id]
	return {"origin": origin_id, "points": points, "focus": order, "perks": []}


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var opts := {"seeds": [], "months": 60, "out": "telemetry_out", "overrides": {}, "bot": "equilibrado", "fundador": "", "cenario": "", "leaderboard": false}
	for arg in args:
		if arg == "--leaderboard":
			arg = "--leaderboard=true"
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"seeds":
				for s in kv[1].split(","):
					opts.seeds.append(s.to_int())
			"seed-range":
				var r := kv[1].split("-")
				for s in range(r[0].to_int(), r[1].to_int() + 1):
					opts.seeds.append(s)
			"months":
				opts.months = kv[1].to_int()
			"out":
				opts.out = kv[1]
			"bot":
				opts.bot = kv[1]
			"fundador":
				opts.fundador = kv[1]
			"cenario":
				opts.cenario = kv[1]
			"leaderboard":
				opts.leaderboard = kv[1] != "false"
			"set":
				var pair := kv[1].split(":", true, 1)
				opts.overrides[pair[0]] = JSON.parse_string(pair[1]) if pair.size() == 2 else null
	if opts.seeds.is_empty():
		opts.seeds = [1]
	return opts
