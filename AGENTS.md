# AGENTS.md

Guia para agents (Claude Code, Codex, Cursor e afins) que trabalham neste repositório. Leia este arquivo e o `README.md` antes de mudar código.

## O projeto

SingulArity é um tycoon de laboratório de LLM em Godot 4.6 (GDScript). A partida começa em janeiro de 2017; o jogador capta dinheiro, contrata, aluga compute, pesquisa, treina e lança modelos e disputa mercado com labs rivais fictícios. O pilar de design é **profundidade e liberdade de escolha**: toda decisão grande tem pelo menos dois caminhos viáveis, cada um com custo claro.

Textos do jogo, comentários, nomes de arquivos de dados, commits e PRs são em **português do Brasil**.

## Onde está cada coisa

| Preciso de | Leia |
| --- | --- |
| Como rodar, estrutura de pastas, arquitetura, fórmulas, save e telemetria | [`README.md`](README.md) |
| O que já foi feito e o que falta, por fase e épico | [`docs/backlog.md`](docs/backlog.md) |
| O que o Rodrigo decidiu, com o que se ganha e se paga, e o que está em aberto | [`docs/decisoes.md`](docs/decisoes.md) |
| Proposta de ritmo da Fase 2 (eras, calendário, pesquisa com áreas, ordem dos próximos PRs) | [`docs/plano-ritmo-fase2.md`](docs/plano-ritmo-fase2.md) |
| Referência de design (Software Inc) e a tradução de cada sistema para o tema de IA | [`docs/referencia-software-inc.md`](docs/referencia-software-inc.md) |
| Estilo visual: cores, fontes, componentes, janelas e mundo 3D | [`docs/guia-visual.md`](docs/guia-visual.md) |
| Skills de direção de arte, interface e sensação de jogo, com a origem de cada uma | [`.claude/skills/README.md`](.claude/skills/README.md) |
| Índice e regras de manutenção dos documentos | [`docs/README.md`](docs/README.md) |

Ordem de autoridade quando houver conflito: **código e testes > `README.md` > `docs/`**. Os arquivos em `docs/` são cópias de documentos de planejamento e podem estar atrasados em relação ao código.

## Regras de arquitetura (não quebre)

- **Simulação separada da interface.** Regra de jogo mora em `sim/` (classes `RefCounted`, sem cena nem autoload). A interface (`ui/`) só chama ações pela `Simulation` via `GameState`. O mundo 3D (`mundo3d/`) só lê o estado e avisa onde o jogador clicou; quem age é a interface.
- **Sistemas com funções estáticas** que recebem a `Simulation` (ex.: `PeopleSystem.hire(sim, id)`). Não guarde referência à `Simulation` dentro de um sistema: cria ciclo de `RefCounted`.
- **Orientado a dados.** Números de balanceamento ficam em `data/config/balance.json`; conteúdo (técnicas, rivais, fontes de dados, investidores...) em `data/**.json`, validado pelo `DataRegistry`. Não coloque números mágicos no código.
- **Números de JSON chegam como `float`** no Godot. Use `int()` ao ler campos inteiros.
- **Aleatoriedade só por stream nomeado:** `sim.rng.stream("nome").randf()`. Nunca `randi()`/`randf()` globais na simulação, senão a mesma seed deixa de reproduzir a partida.
- **Save versionado.** Mudou o formato do estado? Suba `SaveSystem.CURRENT_SAVE_VERSION` e adicione o passo em `_migrate_step()`.
- **Móvel ou prédio novo é dado** (`data/campus/`), mais a peça no Blender. O tamanho no grid do JSON precisa conter a peça: `test_campus.gd` confere nas quatro rotações.
- **Objetos 3D sempre modelados no Blender** e exportados em glTF (`.glb`), nunca montados com primitivas do Godot nem tirados de kits prontos. A fonte é `arte/blender/pecas.py`; o resultado vai para `assets/modelos/`. Primitivas só valem em protótipo descartável. Detalhes em [`docs/guia-visual.md`](docs/guia-visual.md).
- **Explicação não fica na tela.** Vai para o guia da aba (`data/tutorial/guias.json`) ou para o Glossário. Mudou o rótulo de um botão que o tutorial aponta? Ajuste `data/tutorial/passos.json`.
- **Telemetria.** Métrica nova entra em `WorldState.metrics()`. Se ela depende de regra de um sistema, entre pelo `state.summary`, que a `Simulation` preenche em `_update_summary()`.

## Como validar uma mudança

```bash
godot --headless --import                       # primeira vez
godot --headless -s tests/run_tests.gd          # testes unitários
godot --headless -s tools/simulate.gd -- --seeds=1,2,3 --months=24 --out=telemetry_out
godot --headless -s tools/ui_smoke.gd           # abre todas as abas
godot --headless -s tools/tutorial_smoke.gd     # joga o tutorial pelos alvos que ele aponta
```

São os mesmos passos da CI (`.github/workflows/tests.yml`). Mudança de balanceamento deve vir com números do bot (`tools/simulate.gd`) antes e depois.

## Como trabalhar

- **Toda feature nova é entregue com prints ou uma gravação.** O Rodrigo precisa ver o resultado sem abrir o jogo; sem isso, a feature não está pronta.
  - Mostre o jogo rodando com a feature em uso, não um mockup nem só o render do Blender. Print basta para tela parada; se o que importa é movimento (animação, transição, pessoas andando), grave um vídeo curto.
  - Anexe os arquivos na conversa, junto com o aviso de que a feature ficou pronta, e diga em uma linha o que cada um mostra. Citar só o caminho do arquivo não conta.
  - Abra e confira cada imagem ou vídeo antes de enviar. Se não der para capturar, diga o motivo em vez de omitir.
  - Para prints das abas: `xvfb-run godot -s tools/ui_smoke.gd -- --screenshots=/tmp/telas`; para uma só, sem tutorial por cima, `tools/foto_aba.gd`. Não commite as capturas, a não ser as que ilustram o `README.md`, em `docs/img/`.
- Um PR por épico ou item do plano, na ordem de [`docs/plano-ritmo-fase2.md`](docs/plano-ritmo-fase2.md) (seção "Trade-offs e ordem de entrega").
- Toda decisão nova para o jogador deve ter um "ganha" e um "paga" explícitos, como na tabela "Como se joga (Fase 2)" do `README.md`.
- Ao concluir um item do backlog, marque o `- [x]` correspondente em `docs/backlog.md` no mesmo PR.
- Decisão nova do Rodrigo entra em `docs/decisoes.md` no mesmo PR que a aplica.
- Não use nomes de empresas, pessoas ou produtos reais para labs e modelos; use arquétipos fictícios.
- Explique no PR os trade-offs e pontos de atenção da mudança.
