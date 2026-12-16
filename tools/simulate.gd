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
##   --set=chave:valor    sobrescreve um valor do balance (pode repetir)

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
		sim.advance_months(opts.months)
		writer.close()
		print("seed %d: %d meses, caixa final %d -> %s" % [seed_value, opts.months, sim.state.cash, writer.path])
	quit(0)


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var opts := {"seeds": [], "months": 60, "out": "telemetry_out", "overrides": {}}
	for arg in args:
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
			"set":
				var pair := kv[1].split(":", true, 1)
				opts.overrides[pair[0]] = JSON.parse_string(pair[1]) if pair.size() == 2 else null
	if opts.seeds.is_empty():
		opts.seeds = [1]
	return opts
