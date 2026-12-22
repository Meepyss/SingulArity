# Documentos de planejamento

Cópias em Markdown dos documentos de design do SingulArity, para leitura por agents e por quem está no código. O guia de entrada para agents é o [`AGENTS.md`](../AGENTS.md) na raiz.

| Arquivo | Conteúdo | Origem (Claude Doc) | Exportado em |
| --- | --- | --- | --- |
| [`backlog.md`](backlog.md) | Pilares de design e tarefas por fase (0 a 4), com o que já está feito | [Backlog do SingulArity](https://claude.ai/artifact/ECu2xCbzDPMCTaVVChQ4YS) | 2026-12-16, atualizado aqui em 2026-12-22 |
| [`decisoes.md`](decisoes.md) | Registro das decisões do Rodrigo: o que vale, o que foi trocado e o que está em aberto | Escrito direto no repositório | 2026-12-22 |
| [`plano-ritmo-fase2.md`](plano-ritmo-fase2.md) | Diagnóstico do ritmo atual, proposta de eras, calendário, pesquisa com áreas, reputação, concorrência e ordem dos próximos PRs | [Plano de ritmo e profundidade da Fase 2](https://claude.ai/artifact/2MwP39SedHiziQxJC9qacX) | 2026-12-16 |
| [`guia-visual.md`](guia-visual.md) | Estilo Campus claro: regras da interface e proposta de paleta, formas e luz do mundo 3D | Escrito direto no repositório | 2026-12-21 |
| [`fase4-prototipo.md`](fase4-prototipo.md) | Protótipo descartável do mundo 3D: medições, aprendizados e decisões propostas (arte, renderer, modo automático) | Escrito direto no repositório | 2026-12-16 |
| [`referencia-software-inc.md`](referencia-software-inc.md) | Sistemas do Software Inc e o equivalente de cada um no tema de laboratório de IA | [Software Inc como referência](https://claude.ai/artifact/Y1YGCo7gkHMjRfKyJcYdko) | 2026-12-16 |

## Como manter

- **Fonte da verdade:** a partir desta cópia, o backlog no repositório é o que os agents atualizam (marcando `- [x]` no PR que entrega o item). Mudanças de planejamento feitas no Claude Doc precisam ser exportadas de novo para cá; caso contrário os agents não as veem.
- **Decisão nova do Rodrigo** entra em `decisoes.md`, no mesmo PR que a aplica. Se ela troca outra, a antiga vai para "Decisões trocadas" em vez de ser apagada.
- **Para reexportar:** no Claude Doc, menu ⋯ > Exportar > Markdown. Substitua o arquivo, mantenha o bloco de citação do topo e atualize a data nesta tabela.
- **Contexto histórico:** a referência do Software Inc é anterior a decisões já tomadas (motor Godot 4, campus 3D como tela do jogo). O que está decidido está em `decisoes.md`, nos "Pilares de design" do backlog e no `README.md`.
