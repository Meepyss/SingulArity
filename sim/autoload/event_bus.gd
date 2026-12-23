extends Node
## Barramento de sinais entre sistemas (autoload "EventBus").
##
## Sistemas e telas se conectam aqui em vez de se conhecerem diretamente. O
## custo: fica mais difícil seguir "quem chama quem" só lendo o código. Por isso
## a regra é declarar todo sinal neste arquivo, com comentário do que significa.

## Partida nova criada ou partida carregada. `loaded` é true quando veio de um save.
signal game_started(loaded: bool)

## Tempo (repassados do SimClock pelo GameState).
signal day_passed(date: SimDate)
signal month_passed(date: SimDate)
signal year_passed(date: SimDate)
signal speed_changed(speed_index: int)
signal paused_changed(paused: bool)

## Fechamento do mês, com as métricas que vão para a telemetria.
signal month_closed(row: Dictionary)

## Save e load concluídos (ok=false traz a mensagem de erro).
signal game_saved(path: String, ok: bool, message: String)
signal game_loaded(path: String, ok: bool, message: String)

## Mensagem rápida da interface (ex.: erro de uma ação). level: "info", "warning" ou "error".
## Não fica no histórico da partida.
signal notify(message: String, level: String)

## Notificação da simulação (lançamento de rival, treino concluído, caixa baixo...).
## Fica salva em state.notifications. entry = {date, message, level}.
signal sim_notification(entry: Dictionary)

## O jogador fez uma ação que mudou o estado (a interface redesenha mesmo pausada).
signal sim_changed

## Saiu uma conquista na partida. def = item de data/achievements.
signal achieved(def: Dictionary)

## Um modelo do jogador estreou. report = LaunchSystem.relatorio().
signal launched(report: Dictionary)
## O objetivo do cenário foi cumprido ou o prazo acabou (ScenarioSystem.DONE ou LOST).
signal scenario_ended(result: String)

## Fim de jogo (falência). info = state.game_over.
signal game_over(info: Dictionary)
