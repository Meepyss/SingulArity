# Plano de ritmo e profundidade da Fase 2

> **Cópia em Markdown para agents.** Origem: [Claude Doc](https://claude.ai/artifact/2MwP39SedHiziQxJC9qacX), exportado em 2026-12-16 (autor: Rodrigo).
> Esta cópia é um retrato daquela data. Se ela contradizer o código ou o `README.md`, o código vale. Veja `AGENTS.md`.

## Diagnóstico: por que o jogo avança rápido hoje

O jogo não é rápido por causa do relógio: a 1x, um ano leva 6 minutos. Ele é rápido porque cada coisa termina cedo demais e há poucos momentos de parada. Números do bot equilibrado em 4 seeds:

| Medida | Hoje |
| --- | --- |
| Primeiro modelo lançado | março ou abril de 2017 (3 a 4 meses de jogo) |
| Modelos lançados por ano | 2 a 3 (um a cada 4 ou 5 meses) |
| Técnicas pesquisadas até o fim de 2018 | 6 de 20 |
| Custo somado da árvore inteira | 12.860 pontos, cerca de 3 anos de uma equipe média |
| Eventos que pedem decisão | quase nenhum: o jogador só reage a notificações |

Três causas:

- **Pesquisa rasa.** Cada técnica é um único passo: pontos entram, técnica sai. Não há risco, nem área de especialidade, nem descoberta inesperada.
- **Treino curto e sem etapas.** Um modelo vai da spec ao mercado sem avaliação, red teaming ou anúncio, então lançar vira rotina.
- **Pouca coisa no calendário.** O mundo só marca virada de ano e lançamento de rival. Não há conferência, regulação, ciclo de hype nem metas de era para mirar.

## Proposta: desacelerar pelo conteúdo, não pelo relógio

A ideia é que cada ano tenha menos coisas terminando e mais decisões no caminho. O relógio continua igual; o que muda é quanto tempo cada etapa leva e quantos marcos aparecem entre elas. Meta de ritmo: primeiro modelo no fim de 2017 ou em 2018, um modelo grande por ano e a árvore inteira só perto de 2030.

### Ritmo e marcos

- **Eras.** A partida passa por eras (Transformers 2017-19, Escala 2020-22, Assistentes 2023-25, Agentes 2026+). Cada era tem 3 a 5 metas opcionais, um relatório de fechamento e destrava sistemas aos poucos.
- **Calendário do mundo.** Conferência anual de pesquisa (dezembro), audiências de regulação, feiras de produto e ciclos de hype e inverno. Cada um pede uma decisão: submeter paper, depor ou se calar, anunciar ou segurar.
- **Ciclo de vida do modelo.** Spec, pré-treino, avaliação, red teaming, anúncio e lançamento. Treinos de 3 a 9 meses no começo e mais longos depois, com o jogador decidindo em cada etapa (lançar já, segurar para mais segurança, vazar uma prévia).
- **Pausa automática nos marcos.** O jogo para quando algo pede decisão, então dá para jogar em velocidade alta sem perder nada.

### Pesquisa

- **Áreas com nível.** Arquitetura, treino, dados, alinhamento, eficiência e produto, cada uma do nível 1 ao 5. Técnicas pedem nível de área, não só pré-requisito, então especializar tem custo de oportunidade.
- **Projetos com incerteza.** Um projeto tem custo estimado, chance de dar certo e chance de descoberta extra. Pode falhar ou sair melhor que o esperado; a equipe certa melhora as chances.
- **Árvore maior.** De 28 para cerca de 60 técnicas até 2030, com 2 ou 3 caminhos por era, e custos cerca de 3x maiores.
- **Pesquisadores por área.** Cada pessoa rende mais na área da especialidade dela; uma estrela pode abrir uma área.

### Reputação

- **Memória.** Cada eixo guarda a lista de causas ("processo em 2021", "paper aceito em 2019") e o jogador vê de onde veio cada ponto.
- **Assimetria.** Perder é rápido, ganhar é lento; incidentes graves deixam uma marca que só some com o tempo.
- **Limiares que destravam coisas.** Contratos com governo, convite para conferência, parcerias com editoras e acesso a investidores pedem um nível mínimo em um eixo.
- **Imprensa.** Um feed de manchetes mostra como cada decisão foi recebida, inclusive as dos rivais.

### Concorrência

- **Rivais com personalidade** (já em andamento): caixa próprio, rodadas, falência, entrada de labs novos, corte de preço quando você ganha mercado, lançamento antecipado quando você passa à frente, ramos exclusivos e papers.
- **Inteligência sobre rivais.** O que você sabe de cada rival depende de reputação e de contratar gente de lá: pesquisa em andamento, próximo lançamento, caixa.
- **Relações.** Parcerias, acordos de compute, disputa por talento e aquisições (estas na Fase 3).
- **Histórico.** Linha do tempo de cada rival, com lançamentos, rodadas e crises.

## Da academia ao mercado: o holofote como recurso

No começo da partida a IA é assunto de laboratório: quase não há cliente pagando, e o prejuízo é normal. Sobrevive quem consegue mais atenção, porque atenção vira bolsa, contrato de pesquisa e rodada. Com cada marco histórico, mercado, mídia e investidores passam a enxergar a IA como produto, e a receita de verdade aparece aos poucos.

### Como entra na mecânica

- **Maturidade do mercado.** Uma variável do mundo, de 0 a 100, define quanto o mercado paga por IA. Em 2017 quase não há receita de API; ela cresce por era e salta em marcos históricos (um modelo que conversa bem, o primeiro assistente popular, o primeiro agente útil). Quem bate um marco primeiro, você ou um rival, puxa a maturidade para frente.
- **Holofote.** Um recurso novo, separado da reputação. Reputação é o que pensam de você e muda devagar; holofote é quanto estão olhando para você agora e some rápido se você não alimentar. Ganha-se com paper aceito em conferência, recorde de benchmark, demo pública, pesos abertos, entrevista e ser o primeiro em um marco.
- **O que o holofote compra.** No início ele substitui a receita: bolsas e prêmios de pesquisa, contratos com universidades e governo, investidores anjo e rodadas maiores, e candidatos melhores. Com a maturidade subindo, o peso passa para a receita de clientes.
- **Disputa por atenção.** Rivais disputam o mesmo holofote. A participação na atenção funciona como a participação de mercado, só que vale mais no começo e menos depois.
- **Prejuízo aceitável no início.** Caixa inicial maior, burn baixo e cobrança do board que só aperta quando a maturidade sobe. Falir em 2018 continua possível, mas por falta de atenção, não por falta de clientes.
- **Marcos históricos.** Cada marco traz uma onda de mídia e de investidores, com uma decisão: aparecer (holofote, mas expõe falhas) ou ficar quieto (protege a reputação, perde a onda).

### Trade-offs e pontos de atenção

| Escolha | Ganha | Paga |
| --- | --- | --- |
| Maturidade híbrida: calendário mais marcos (recomendada) | Ritmo previsível e o jogador ainda pode acelerar a história | Mais dados para balancear |
| Maturidade só pelo calendário | Simples e fácil de ler | Parece roteiro; a decisão do jogador muda pouco |
| Maturidade só por marcos | Muita liberdade | Partidas muito diferentes entre si e difíceis de balancear |

- **Bola de neve.** Quem ganha atenção cedo ganha dinheiro e mais atenção. Mitigação: o holofote decai todo mês, tem retorno decrescente e a mídia gosta de azarão.
- **Viés para o aberto.** Papers e pesos abertos dão muito holofote. Labs fechados precisam de caminhos próprios (demos, benchmarks, parcerias), senão a escolha aberto ou fechado perde sentido no início.
- **Mais um número na tela.** O holofote precisa de leitura clara, com de onde veio e quanto vai cair no mês seguinte, para não se confundir com a reputação.
- **Rebalanceamento.** Muda a economia inteira do começo: bot, rivais e rodadas precisam de nova calibragem. Isso ajuda a PR de rivais, que hoje faz jogador e rivais quebrarem disputando uma receita que, pela lógica nova, nem deveria existir antes de 2020.

## Trade-offs e ordem de entrega

O custo principal de desacelerar é que cada minuto mais lento precisa ter uma decisão, senão o jogo fica só mais longo, não mais profundo. Por isso a proposta junta ritmo e conteúdo, em vez de só multiplicar custos.

| Opção | Ganha | Paga |
| --- | --- | --- |
| Desacelerar pelo conteúdo (recomendada) | Mais marcos e decisões por ano; pesquisa e concorrência com camadas | Mais trabalho de dados e balanceamento; partidas mais longas |
| Só multiplicar custos e prazos | Rápido de fazer (um PR pequeno) | Tempo vazio entre decisões; o jogo fica arrastado, não profundo |
| Só deixar o relógio mais lento | Trivial | Mesmo conteúdo, só esperando mais; o jogador acelera de volta |

Pontos de atenção:

- **Balanceamento refeito.** Custos 3x maiores e treinos mais longos mexem em caixa, rodadas e rivais. O bot e a telemetria seguem sendo a régua.
- **Saves antigos.** Mudar a árvore para áreas com nível exige migração de save; o mais simples é aceitar que saves de antes não carregam.
- **Escopo.** É mais trabalho do que os épicos originais; alguns deles (produtos, compute avançado) passam a vir depois.

Ordem proposta, um PR por item:

1. Rivais com personalidade (em andamento, já conversa com concorrência).
2. Mercado que amadurece e holofote: maturidade por era e por marco, holofote como recurso, financiamento por atenção no início.
3. Ritmo base: custos e prazos maiores, ciclo de vida do modelo e pausa automática nos marcos.
4. Pesquisa em profundidade: áreas com nível, projetos com incerteza e árvore até 2030.
5. Calendário do mundo e eras: conferência, regulação, hype e inverno, metas por era.
6. Reputação com memória, limiares e imprensa.
7. Inteligência sobre rivais e relações.
8. Depois: segurança e incidentes, compute avançado, produtos e pessoas avançado.
