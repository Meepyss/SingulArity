extends Node
## Telemetria da partida (autoload "Telemetry").
##
## Abre um CSV novo a cada partida iniciada ou carregada e grava uma linha a
## cada mês fechado. Arquivos ficam em user://telemetry (no Linux:
## ~/.local/share/godot/app_userdata/SingulArity/telemetry). O botão "Abrir pasta
## da telemetria" na tela de debug abre esse caminho.

const TELEMETRY_DIR := "user://telemetry"

## Desligue para builds públicos se não quiser gravar nada no disco do jogador.
var enabled: bool = true

var writer := TelemetryWriter.new()


func _ready() -> void:
	EventBus.game_started.connect(_on_game_started)
	EventBus.month_closed.connect(_on_month_closed)


func _on_game_started(loaded: bool) -> void:
	writer.close()
	if not enabled:
		return
	var seed_value := GameState.sim.rng.master_seed
	var run_id := TelemetryWriter.default_run_id(seed_value)
	if loaded:
		run_id += "_load"
	# Duas partidas no mesmo segundo (ex.: novo jogo e carregar logo depois)
	# não podem sobrescrever o mesmo arquivo.
	var base_id := run_id
	var n := 2
	while FileAccess.file_exists(TELEMETRY_DIR.path_join(run_id + ".csv")):
		run_id = "%s_%d" % [base_id, n]
		n += 1
	var meta := {
		"run_id": run_id,
		"seed": seed_value,
		"game_version": Simulation.game_version(),
		"from_save": loaded,
	}
	var err := writer.open(TELEMETRY_DIR.path_join(run_id + ".csv"), meta)
	if err != OK:
		push_warning("Telemetria desligada: não deu para criar o arquivo (%s)" % error_string(err))


func _on_month_closed(row: Dictionary) -> void:
	writer.write_row(row)


func folder_absolute_path() -> String:
	return ProjectSettings.globalize_path(TELEMETRY_DIR)


func _exit_tree() -> void:
	writer.close()
