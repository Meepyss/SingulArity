---
name: interface-do-jogo
description: >
  Como criar ou refazer uma tela do SingulArity: aba, sub-aba, janela, card ou gaveta. Diz como
  trocar texto por desenho, qual componente usar para cada tipo de decisão, como fazer caber sem
  rolar e como conferir com foto. Use ao criar tela nova, ao pôr informação ou botão numa tela que
  existe, quando o Rodrigo disser que o layout está ruim, confuso ou com texto demais, e ao revisar
  um PR que mexe em `ui/`. Para cor, ícone e arte, junte `direcao-de-arte`; para a API dos nós
  `Control`, `godot-ui-control`; para HUD e fluxo de menus, `game-ui-ux`.
---

# Interface do SingulArity

A tela boa daqui responde a uma pergunta com um desenho, mostra a consequência antes do clique e
cabe na janela. Esta skill diz como chegar lá. O que cada tela já é, com ganhos e custos, está em
`docs/guia-visual.md`; as cores, em `ui/temas/claro.json`.

## Antes de desenhar

1. **Escreva a pergunta da tela numa frase.** "Aguento pagar esta aposta?" "Meu compute basta?"
   Duas perguntas são duas sub-abas ou uma gaveta.
2. **Ache o número que responde** e o que o faz mudar. Ele é o maior desenho da tela.
3. **Liste o que o jogador faz ali.** Uma ação decide; as outras são secundárias.
4. **Veja uma tela parecida que o Rodrigo aprovou:**

   | Tela | O que copiar dela |
   | --- | --- |
   | Compute (`compute_panel.gd`) | Fluxo com largura proporcional e o resto em gavetas |
   | Finanças, Apostas (`finance_apostas.gd`) | Cartões em cima, gráfico do futuro e a conta ao lado |
   | Mercado, Clientes (`market_clientes.gd`) | Cada resposta repete o desenho já com o resultado |

Para uma tela nova ou uma mudança de direção, mostre duas ou três versões com ganha e paga e deixe
o Rodrigo escolher. Para arrumar uma tela que existe, faça e mostre.

## Do texto ao desenho

| O jogador precisa | Use | Em vez de |
| --- | --- | --- |
| Escolher entre 2 a 4 opções diferentes | Cartões lado a lado, com ícone, nome e o número que decide | Lista com parágrafo |
| Escolher entre muitas parecidas | `ListaEscolha`, com o detalhe ao lado | Tabela com um botão por linha |
| Saber o que acontece se clicar | O mesmo desenho da situação atual, já com o resultado | Frase explicando o efeito |
| Ver o futuro do dinheiro | `LineChart`, com e sem a escolha | "Caixa no fim: $X" |
| Ver de quem é cada parte | Barra única em trechos (`BarraClientela`) | Lista de porcentagens |
| Ver quanto falta para a meta | `BarraMetas`, com a meta marcada | "45 de 60" sozinho |
| Saber se um número sobe ou cai | `UIKit.kpi` com `MiniLinha` | Só o número |
| Comparar níveis de uma regra | Os mesmos números, na mesma ordem, em cada opção, com ▲▼ | Adjetivos ("clientes saem rápido") |
| Conferir a conta | `ListaEscolha.par(nome, valor)`, uma linha por parcela | Frase com três valores dentro |
| Consultar muitos valores | `UIKit.table` | Cartões |

- **O número exato fica sempre escrito.** O desenho mostra a proporção; ninguém mede barra a olho.
- **Desenho próprio** é um `Control` com `_draw()` em `ui/widgets/`, sem regra de jogo. A geometria
  vai numa função que o teste chama, como `faixas()` ou `pontos()`.
- **Previsão e conta moram no sistema**, em `sim/` (`BetSystem.forecast`), com teste. A tela só mostra.
- **Diga o que a previsão supõe** no título: "Caixa previsto, no ritmo do último mês".

## Hierarquia

- Em cima, a escolha ou a situação. No meio, o desenho grande e a conta. Embaixo, o histórico, curto.
- **Um só botão em âmbar cheio à vista** (`UIKit.principal`), e o texto dele traz o preço: "Apostar $292,5 mi".
  Se as respostas são equivalentes, como numa investida, nenhum botão é âmbar.
- **Escolhido** leva contorno âmbar, nunca âmbar cheio. Em botão, `UIKit.opcao`; em cartão, borda
  `UIKit.ACCENT` de 2 px.
- **Ganha e paga:** `UIKit.ganho` e `UIKit.preco_a_pagar`. Se o desenho já mostra os dois, não repita.
- **Multa** é vermelha e vai no argumento `custo` de `UIKit.confirm`.
- **Botão travado diz o motivo** ao lado, com o texto que a simulação devolveu.
- **O que é urgente manda na tela.** Com uma investida aberta, ela vem primeiro e o histórico sai.
- **Cartão dentro de cartão, não.** `LineChart` já desenha a própria moldura.

## Texto

- Rótulo de duas ou três palavras. Passou de uma linha, tente virar número ou desenho.
- **A tela mostra; quem explica é o "?".** Regra do jogo vai para `data/tutorial/guias.json` (toda aba e
  sub-aba precisa de um guia) e termo novo para `data/glossary/glossario.json`.
- Escala de tamanhos: 12, 13, 14, 16, 20, 26 e 44. Outro número quebra o teste.
- Texto que pode ter mais de uma linha usa `UIKit.wrap`; `UIKit.label` não quebra e alarga a aba.
- Dinheiro, porcentagem e data só pelos formatadores do `UIKit` (`money_short`, `pct`, `month_br`).
- Trate o singular: "Falta 1 parcela", "Faltam 3 parcelas".

## Caber sem rolar

A aba tem cerca de 1200 x 570 px úteis com a interface em 100%. Tela de decisão cabe inteira;
tabela longa pode rolar. Quando não cabe, nesta ordem:

1. Corte o que outro desenho da tela já diz.
2. Esconda o que não importa naquele estado.
3. Passe o secundário para uma sub-aba ou gaveta.
4. Só então aperte o espaço entre os itens (`separation`), sem descer de 6.

Em 110% e 125% rolar na vertical é aceitável. Na horizontal, nunca.

## Armadilhas já vistas

- Dentro de `UIKit`, `wrap(...)` chama a função do Godot, não a nossa. Escreva `UIKit.wrap(...)`.
- Cartão clicável: os filhos precisam de `MOUSE_FILTER_IGNORE`, senão seguram o clique.
- Desenho que passa da borda, como listras: `clip_contents = true`.
- A aba se refaz no fechamento do mês. Guarde a escolha numa variável do painel, não no nó.
- Botão que muda de nome pode quebrar um passo de `data/tutorial/passos.json`.

## Conferir

Teste verde não prova que ficou bom. Fotografe a tela com a partida cheia e olhe:

```bash
xvfb-run -a godot -s tools/foto_aba.gd -- --aba=Mercado/clientes --saida=/tmp/clientes.png
xvfb-run -a godot -s tools/foto_aba.gd -- --aba=Mercado/clientes --escala=1.25 --saida=/tmp/clientes125.png
```

O script também diz se a aba cabe sem rolar. Repita para cada estado: vazio, normal, urgente e
bloqueado. Um estado raro pede jogar mais (`--meses`) ou outra `--seed`. Depois rode a validação do
`AGENTS.md`, com o `ui_smoke` em 30 e em 84 meses.

- [ ] Em três segundos dá para responder à pergunta da tela?
- [ ] A consequência aparece antes do clique?
- [ ] Sobrou parágrafo que podia ser número ou desenho?
- [ ] Um só botão em âmbar cheio?
- [ ] Sem cor, ainda se entende (símbolo, listra, legenda)?
- [ ] Cabe em 100% sem rolar e em 125% sem cortar para o lado?
- [ ] O estado vazio diz algo útil?
- [ ] Guia do "?", glossário e `docs/guia-visual.md` atualizados, com ganha e paga?

Entregue com as fotos anexadas na conversa, uma linha para cada, e diga o que se perdeu com o
desenho novo.
