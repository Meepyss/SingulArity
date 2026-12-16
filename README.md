# SingulArity

Tycoon de laboratório de LLM em Godot 4. O foco é profundidade e liberdade de escolha: toda decisão grande tem pelo menos dois caminhos viáveis, cada um com custo claro.

Este repositório está na **Fase 0 (fundação)**: ainda não há nada jogável, mas a arquitetura que as próximas fases usam já está pronta e testada.

## Como rodar

Requisitos: [Godot 4.6](https://godotengine.org/download) (versão padrão, não a .NET).

```bash
# Abrir no editor
godot -e

# Rodar o jogo (tela de debug da Fase 0)
godot

# Testes, sem janela (na primeira vez rode o --import antes)
godot --headless --import
godot --headless -s tests/run_tests.gd
godot --headless -s tests/run_tests.gd -- --filter=rng

# Simular partidas sem interface e gerar telemetria
godot --headless -s tools/simulate.gd -- --seed-range=1-50 --months=60
godot --headless -s tools/simulate.gd -- --seeds=7 --set=monthly_fixed_costs:300000

# Analisar a telemetria
pip install -r tools/analysis/requirements.txt
python tools/analysis/analisar_telemetria.py telemetry_out
```

## Estrutura

```
sim/                 Simulação (sem dependência de cena)
  core/              SimDate, SimClock, SeededRng, WorldState, Simulation
  data/              DataRegistry: carrega e valida os JSON de data/
  save/              SaveSystem: save em JSON com versão e migrações
  telemetry/         TelemetryWriter: CSV por partida, uma linha por mês
  autoload/          EventBus, GameState, GameClock, Telemetry
ui/                  Telas (hoje só a tela de debug)
data/                Conteúdo do jogo em JSON (tecnologias, rivais, balance)
tests/               Executor de testes headless + testes unitários
tools/               simulate.gd (lotes headless) e scripts de análise em Python
```

## Arquitetura

### Simulação separada da interface

Toda a regra do jogo mora em classes `RefCounted` dentro de `sim/core`. A classe `Simulation` junta relógio, estado, RNG e dados, e não sabe que existe tela ou autoload. Os autoloads são uma casca fina por cima:

| Autoload | Papel |
|---|---|
| `EventBus` | Sinais entre sistemas. Todo sinal global é declarado ali, com comentário. |
| `GameState` | Dono da `Simulation` atual e do `DataRegistry`. Novo jogo, salvar, carregar. |
| `GameClock` | Chama `SimClock.update(delta)` a cada frame. Pausa e velocidades. |
| `Telemetry` | Abre um CSV por partida e grava uma linha por mês fechado. |

**Por que assim:** os testes e o `tools/simulate.gd` criam uma `Simulation` direto, sem abrir janela, e rodam anos de jogo em milissegundos. Isso é o que permite balancear com 100 seeds.
**Custo:** existe uma camada a mais. Uma tela nunca mexe na `Simulation` sem passar pelo `GameState`, e sinais da simulação são repassados para o `EventBus`.

### Tempo

- Calendário gregoriano real, começando em janeiro de 2017. Velocidades em dias de jogo por segundo: 1, 3 e 10 (configurável em `data/config/balance.json`).
- `month_passed` é emitido no dia 1 do mês novo; a `Simulation` então roda o tick mensal e emite `month_closed` com as métricas do mês que acabou.
- Se um frame travar, o relógio avança no máximo 31 dias e descarta o resto, em vez de tentar recuperar o atraso de uma vez.

### Dados em JSON

Cada arquivo em `data/` tem um `type`:

```json
{"type": "tech", "items": [{"id": "attention", "name": "...", "category": "...",
  "research_cost": 100, "unlock_year": 2017, "requires": []}]}

{"type": "config", "id": "balance", "values": {"start_cash": 5000000}}
```

O `DataRegistry` valida campos obrigatórios e tipos (o esquema está em `SCHEMAS`), detecta ids duplicados, pré-requisitos inexistentes e ciclos na árvore de tecnologia. Erros não derrubam o jogo: ficam numa lista e aparecem na tela de debug.

**Por que JSON e não `.tres`:** abre o jogo para mods, dá para gerar e revisar dados em Python e o diff no Git é legível.
**Custo:** não há editor visual no Godot nem checagem de tipo em tempo de edição. A validação no carregamento compensa parte disso.
**Pontos de atenção:**
- No Godot, todo número de JSON chega como `float`. Converta com `int()` ao ler campos inteiros.
- Campos extras são aceitos (compatibilidade para frente). Um erro de digitação num campo opcional passa calado.
- O carregamento com `allow_override = true` já existe para os mods da Fase 3: um id repetido substitui o anterior.

### Aleatoriedade com seed

`SeededRng` tem uma seed por partida (0 a 2^31-1) e um stream independente por sistema: `sim.rng.stream("market").randf()`.

**Por que streams:** com um gerador só, adicionar uma chamada aleatória no sistema de pessoas mudaria todos os sorteios do mercado, e a mesma seed deixaria de reproduzir a mesma partida.
**Regra:** nunca use `randi()`/`randf()` globais na simulação. Sempre um stream nomeado.
**Detalhe técnico:** o estado do RNG é um inteiro de 64 bits e o JSON guarda números como double (53 bits). Por isso o estado vai para o save como texto.

### Save

- JSON com `save_version`, `game_version` e data. Fica em `user://saves/<slot>.json`.
- Gravação atômica: escreve num `.tmp` e só depois troca. O save anterior vira `.bak`.
- Ao mudar o formato, suba `SaveSystem.CURRENT_SAVE_VERSION` e adicione o passo em `_migrate_step()`. Saves de versão mais nova que a suportada são recusados com mensagem clara.
- Um teste garante que salvar no meio e continuar dá exatamente o mesmo resultado que nunca ter salvo.

### Telemetria

Um CSV por partida, uma linha por mês de jogo:

```
run_id,seed,game_version,from_save,month_index,month,cash,monthly_fixed_costs,compute_pflops,market_share,capability_score,safety_score
```

- No jogo, os arquivos vão para `user://telemetry` (Linux: `~/.local/share/godot/app_userdata/SingulArity/telemetry`). O botão "Abrir pasta da telemetria" abre essa pasta.
- `run_id` e `seed` se repetem em toda linha, então dá para juntar centenas de arquivos com `pd.concat` ou `read_csv_auto('pasta/*.csv')` no DuckDB, sem join.
- Separador decimal é ponto. Para abrir no Excel em português, importe indicando o ponto como decimal.
- As colunas são fixadas pela primeira linha. Para adicionar uma métrica, inclua em `WorldState.metrics()`; partidas antigas terão um CSV sem a coluna nova.
- Na Fase 0, `compute_pflops`, `market_share` e os scores ficam em zero: eles já existem para o formato do CSV não mudar quando a Fase 1 os preencher.

### Testes

Executor próprio em `tests/run_tests.gd`, sem dependências. Cada `tests/unit/test_*.gd` estende `TestCase`, e cada método `test_*` vira um teste. Os asserts seguem os nomes do GUT.

**Por que não GUT ou gdUnit4 agora:** o executor tem 60 linhas, roda em CI sem instalar nada e cobre o que a simulação pura precisa.
**Quando trocar:** se precisarmos testar cenas e interface (cliques, timers, mocks), vale instalar o GUT pela AssetLib; os testes atuais migram quase sem mudança.

O GitHub Actions (`.github/workflows/tests.yml`) baixa o Godot 4.6, roda os testes e uma simulação de 3 seeds em todo PR.

## Convenções

- GDScript com tipos estáticos sempre que possível.
- Dinheiro é `int` em dólares inteiros, para não acumular erro de ponto flutuante.
- Comentários e textos em português; identificadores de código em inglês.
- Nomes de empresas são fictícios.
