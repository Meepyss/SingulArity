extends Node
## Telemetria da partida (autoload "Telemetry").
##
## Grava uma linha a cada mês fechado. O CSV nasce no primeiro mês: abrir o menu
## inicial, que mostra o último save ao fundo, não pode deixar arquivo vazio. Arquivos ficam em user://telemetry (no Linux:
## ~/.local/share/godot/app_userdata/SingulArity/telemetry). O botão "Abrir pasta
## da telemetria" na tela de debug abre esse caminho.

const TELEMETRY_DIR := "user://telemetry"

## Desligue para builds públicos se não quiser gravar nada no disco do jogador.
var enabled: bool = true

var writer := TelemetryWriter.new()
var _from_save := false
var _failed := false


func _ready() -> void:
	EventBus.game_started.connect(_on_game_started)
	EventBus.month_closed.connect(_on_month_closed)


func _on_game_started(loaded: bool) -> void:
	writer.close()
	_from_save = loaded
	_failed = false


func _open() -> void:
	var seed_value := GameState.sim.rng.master_seed
	var run_id := TelemetryWriter.default_run_id(seed_value)
	if _from_save:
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
		"from_save": _from_save,
	}
	var err := writer.open(TELEMETRY_DIR.path_join(run_id + ".csv"), meta)
	_failed = err != OK
	if _failed:
		push_warning("Telemetria desligada: não deu para criar o arquivo (%s)" % error_string(err))


func _on_month_closed(row: Dictionary) -> void:
	if not enabled or _failed:
		return
	if not writer.is_open():
		_open()
	writer.write_row(row)


func folder_absolute_path() -> String:
	return ProjectSettings.globalize_path(TELEMETRY_DIR)


func _exit_tree() -> void:
	writer.close()
