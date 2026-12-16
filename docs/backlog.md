# Backlog: ritmo e profundidade (Fase 2)

Direção escolhida: **desacelerar pelo conteúdo, não pelo relógio**. Cada ano tem
menos coisas terminando e mais decisões no caminho. Plano completo, com
diagnóstico e trade-offs:
[Plano de ritmo e profundidade da Fase 2](https://claude.ai/artifact/2MwP39SedHiziQxJC9qacX).

Meta de ritmo: primeiro modelo no fim de 2017 ou em 2018, um modelo grande por
ano e a árvore inteira só perto de 2030.

## Princípio de design: da academia ao mercado

No começo a IA é assunto de laboratório. Quase ninguém paga por ela e o
prejuízo é normal. Quem sobrevive é quem consegue mais **holofote**, porque
atenção vira bolsa, contrato de pesquisa e rodada. A cada marco histórico,
mercado, mídia e investidores passam a ver a IA como produto, e a receita de
clientes cresce aos poucos.

- **Maturidade do mercado** (0 a 100): quanto o mercado paga por IA. Sobe por
  era e salta em marcos (modelo que conversa bem, primeiro assistente popular,
  primeiro agente útil). Quem bate o marco primeiro puxa a maturidade.
- **Holofote**: recurso separado da reputação. Reputação muda devagar; holofote
  decai todo mês. Vem de paper aceito, recorde de benchmark, demo, pesos
  abertos, entrevista e ser o primeiro num marco.
- **O que o holofote compra**: bolsas, contratos de pesquisa, anjos, rodadas
  maiores e candidatos melhores. Com a maturidade alta, o peso passa para a
  receita.
- **Prejuízo aceitável no início**: burn baixo, cobrança do board atrelada à
  maturidade. Falir cedo continua possível, por falta de atenção.

Trade-offs principais: risco de bola de neve (mitigado por decaimento e retorno
decrescente), viés para o modelo aberto (labs fechados precisam de demos e
benchmarks como fonte de holofote), mais um número na tela (precisa mostrar de
onde veio e quanto cai) e rebalanceamento da economia do começo.

## Ordem de entrega (um PR por item)

1. [em andamento] Rivais com personalidade: arquétipos, caixa, rodadas,
   falência, novos labs, reação a preço e a lançamento, ramos e papers.
2. Mercado que amadurece e holofote.
3. Ritmo base: custos e prazos maiores, ciclo de vida do modelo (spec,
   pré-treino, avaliação, red teaming, anúncio, lançamento) e pausa automática
   nos marcos.
4. Pesquisa em profundidade: áreas com nível 1 a 5, projetos com incerteza,
   árvore com cerca de 60 técnicas até 2030, pesquisadores por área.
5. Calendário do mundo e eras: conferência anual, regulação, hype e inverno,
   metas por era.
6. Reputação com memória, assimetria, limiares e feed de imprensa.
7. Inteligência sobre rivais, relações e histórico.
8. Depois: segurança e incidentes, compute avançado, produtos, pessoas avançado.
