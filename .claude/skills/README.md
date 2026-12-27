# Skills do projeto

Instruções que o Claude Code carrega sozinho quando o assunto combina com a `description` de cada uma. Também dá para chamar pelo nome, como `/direcao-de-arte`.

| Skill | Para quê | Origem |
| --- | --- | --- |
| [`direcao-de-arte`](direcao-de-arte/SKILL.md) | Estilo Campus diurno, paleta e peças no Blender | Escrita aqui |
| [`interface-do-jogo`](interface-do-jogo/SKILL.md) | Criar ou refazer uma tela: o que desenhar, qual componente usar e como conferir | Escrita aqui |
| [`game-ui-ux`](game-ui-ux/SKILL.md) | HUD, menus, escala e acessibilidade | [gamedev-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills), commit `2edd54a` |
| [`godot-ui-control`](godot-ui-control/SKILL.md) | Nós `Control`, containers e temas no Godot | Idem |
| [`game-feel`](game-feel/SKILL.md) | Animação e resposta às ações | Idem |

As três de fora são Apache 2.0, com licença e aviso em [`licencas/gamedev-skills/`](licencas/gamedev-skills/). Cada uma tem no topo um bloco "Neste projeto", a única mudança em relação ao original, que diz o que não vale aqui.

## Como manter

- **Estilo mudou:** atualize `docs/guia-visual.md` e, se mudou princípio ou processo, `direcao-de-arte`. Ela aponta para as cores em vez de repeti-las, para não envelhecer.
- **Tela nova aprovada pelo Rodrigo:** se ela trouxe um jeito novo de mostrar algo, acrescente a linha na tabela de `interface-do-jogo`. O retrato da tela vai no guia, não na skill.
- **Atualizar uma skill de fora:** leia o diff inteiro antes de copiar, mantenha o bloco "Neste projeto" e troque o commit aqui e no bloco. Skill é instrução que o agent segue, então merece a mesma revisão que código.
- **Subiu a versão do Godot:** revise os blocos, que hoje descontam recursos da 4.7 e da 4.8.
