# Textos para o tutorial

Explicações que saíram das telas para o tutorial guiado. Ficam aqui para não se
perderem: ninguém lê este arquivo no jogo.

`{cfg:caminho}` e `{pct:caminho}` são números do balanceamento, no formato que
`Glossary.resolve` já entende. "Na tela ficou" é o que o jogador ainda lê sem o
tutorial. Apague a entrada quando o tutorial passar a cobrir o assunto.

## Pessoas

**Ritmo de trabalho**

Crunch rende mais agora e derruba a moral. Tranquilo protege a moral e rende menos. A moral baixa reduz a produtividade e faz gente pedir demissão.

**Equipe**

Pesquisa gera pontos para a árvore. Treino acelera e melhora os modelos. Produto melhora a API (atrai clientes e serve mais tokens por GPU).

**Candidatos do mês**

A lista muda todo mês. Estrelas (★) são raras. O salário pedido varia com a personalidade.

**Rivais querendo levar sua gente**

Cobrir iguala o salário à proposta e sobe a moral. Liberar perde a pessoa na hora. Sem resposta até o prazo, ela decide sozinha: quanto maior a proposta e menor a moral, mais chance de ir.

Na tela ficou: Sem resposta até o prazo, a pessoa decide sozinha.

**Cultura da empresa**

Vai de velocidade (0) a segurança (100) e anda com as decisões: red teaming e alinhamento puxam para segurança; crunch, lançar inseguro e minimizar incidentes puxam para velocidade. A filosofia puxa devagar para o lado dela.

**Headhunter**

Traz um candidato de um rival, com boa chance de ser estrela, pedindo mais que o mercado. A taxa sai na hora. O rival atrasa o próximo lançamento e a relação piora.

**Modelo da casa**

Um modelo seu pode trabalhar com as equipes, mesmo antes de ser lançado. Capacidade libera mais autonomia, segurança evita erros e um modelo barato de servir gasta menos compute. Depois, escolha a autonomia de cada equipe.

**Relações na equipe**

Quem divide equipe se aproxima ou se afasta todo mês, conforme personalidade e afinidade. Relação boa sobe a produção e a moral; conflito derruba as duas. Quando um grande parceiro vai embora, quem fica sente.

**Abrir as vagas**

Pedir uma área traz mais gente dela e deixa menos opções nas outras. Chegam {cfg:people.candidate_pool_size} candidatos por mês e nada disso custa dinheiro: você só paga quem contratar.

## Compute

**Divisão do compute**

Treino usa compute para terminar modelos mais rápido. Inferência serve a API: sem ela, um modelo lançado não atende ninguém. A mudança vale na hora.

**Ofertas de nuvem**

Cobrança por dia de uso. Gerações novas destravam com o tempo e custam menos por PFLOPS.

**Datacenter próprio**

Construir custa à vista e leva meses. Pronto, você compra GPUs (preço de {cfg:infra.purchase_months} meses de aluguel) e paga só energia e manutenção. O hardware fica preso à geração comprada e deprecia em {cfg:infra.depreciation_years} anos.

## Pesquisa

**Pesquisa**

Clique numa técnica para colocá-la na fila (os pré-requisitos entram junto). Clicar de novo leva ao topo. Técnicas "global" valem para todo modelo; técnicas "modelo" são escolhidas na spec de cada treino e quase sempre têm um custo.

Na tela ficou: Clique numa técnica para pôr na fila; de novo, ela vai para o topo.

**Áreas de pesquisa**

Cada técnica concluída dá experiência à área dela. Técnicas de nível N pedem a área no nível N-1, então especializar abre técnicas profundas e deixa as outras áreas para trás. Pesquisadores da área rendem mais e aumentam a chance de sucesso; uma estrela da área conta como um nível a mais.

## Modelos

**Spec do próximo modelo**

Cada escolha troca uma coisa por outra: tamanho dá capacidade mas encarece treino e inferência; orçamento maior treina melhor com retorno decrescente; alinhamento desvia compute do pré-treino para segurança.

**Treino em andamento**

Mais compute de treino ou uma equipe maior encurtam o prazo, até o mínimo do pré-treino (preparar dados, rodadas de teste e ajustes). Depois vem a avaliação, que revela a capacidade real.

Na tela ficou: Os números previstos.

**Estimativa**

Antes de lançar, dá para fazer red teaming ou anunciar o modelo. A qualidade dos dados muda capacidade e segurança; compre dados na aba Estratégia.

Na tela ficou: Os números previstos.

## Produtos

**Projetos em andamento**

Quem entra num projeto deixa de produzir na equipe até a entrega. Gente a mais ajuda cada vez menos.

**Seus produtos**

Nenhum ainda. O primeiro que faz sentido é o tradutor, a partir de 2018. Cada produto vira uma assinatura mensal e usa o compute de inferência antes da API.

Na tela ficou: Nenhum produto ainda.

**Chat para consumidor**

Assinatura mensal para o público. Os usuários vêm com capacidade acima dos rivais, holofote e reputação pública, e cada um consome compute de inferência antes da API. Sem compute para todos, parte cancela.

**Contratos enterprise e apps**

Clientes grandes pagam todo mês, mas exigem capacidade, segurança e às vezes um foco de modelo. Se o modelo na API deixar de cumprir, sair do ar ou faltar compute, o contrato cai com multa e reputação.

**Apps sobre a sua API**

Mais share e preço menor atraem desenvolvedores; cada app deixa a API mais atraente.

## Mercado

**Preço da API** (sub-aba `api`)

Clientes escolhem entre os modelos no ar pesando capacidade, segurança e preço. Preço baixo traz volume, mas só vende o que o compute de inferência consegue servir. Eles migram aos poucos: metade da mudança acontece a cada mês. A previsão usa o mercado de hoje.

**Ranking** (sub-aba `ranking`)

Benchmarks saturam: os fáceis chegam perto de 100 e testes novos aparecem com o tempo.

**Holofote** (sub-aba `holofote`)

No começo quase ninguém paga por IA: quem sobrevive é quem chama atenção, porque atenção vira bolsa de pesquisa, rodada e talento. A cada marco histórico o mercado amadurece e a receita de clientes passa a mandar. O holofote cai {pct:strategy.spotlight.decay} por mês; papers, lançamentos, recordes, pesos abertos e marcos fazem ele subir.

**Labs rivais** (sub-aba `rivais`)

Cada lab tem um perfil. Startups vivem de rodadas, cortam preço quando você ganha mercado e podem quebrar. Big techs têm a matriz por trás. Labs abertos publicam papers, que barateiam a sua pesquisa.

**Inteligência e relações** (sub-aba `rivais`)

Quanto você sabe de cada rival vem da reputação científica, de quem veio de lá para a sua equipe, de analistas ({cfg:strategy.intel.analysts_cost}/mês por lab) e de parcerias. Com {cfg:strategy.intel.levels.cash} você vê o caixa estimado, com {cfg:strategy.intel.levels.research} a pesquisa, com {cfg:strategy.intel.levels.launch} o próximo lançamento e recebe um aviso antes.

## Estratégia

**Identidade do lab** (sub-aba `identidade`)

A descrição de cada filosofia está em `data/strategy/filosofias.json` (`description`) e aparece na dica do card.

**Reputação** (sub-aba `reputacao`)

Todo mês cada eixo anda um pouco em direção a 50. Ganhar fica mais difícil perto do topo, e perdas grandes deixam cicatriz: o fim escuro da barra é o que o teto não deixa alcançar, e ele cura devagar.

**Ramos exclusivos** (sub-aba `identidade`)

O primeiro ponto de pesquisa numa técnica de um ramo escolhe o ramo. O rival fica mais caro ou fechado de vez.

**Papers e pesos** (sub-aba `abertura`)

Publicar dá reputação científica e atrai talento, mas os rivais passam a usar a técnica em {cfg:strategy.openness.paper_rival_lag_months} meses. Liberar pesos cria ecossistema e reputação, mas a receita da API daquele modelo cai para {pct:strategy.openness.weights_revenue_mult}.

**Escolher a filosofia** (sub-aba `identidade`)

O lab ainda não tem filosofia: nenhum bônus e nenhuma restrição. Escolher agora é de graça; trocar depois custa reputação nos três eixos e moral da equipe.

Na tela ficou: Sem filosofia ainda. Escolher agora é de graça; trocar depois custa reputação e moral.

## Finanças

**DRE**

Regime de competência simplificado: salários e compute são cobrados por dia de uso; o escritório é fixo. Aportes não são receita: aparecem abaixo do resultado, porque mexem no caixa e não no lucro. Créditos de nuvem reduzem a linha de compute.

**Capital**

Rodadas, board e IPO ficam na aba Investidores.

## Investidores

**Rodadas**

Dinheiro agora em troca de parte da empresa, metas e, às vezes, vetos. Recusar é sempre uma opção: crescer só com receita mantém o controle.

**Board**

Meta cumprida alivia a pressão; prazo perdido aumenta. Ignorar um veto também.

Na tela ficou: Em X de pressão o board entra em crise; em Y, sem maioria, você é afastado.

**IPO**

Opcional. Vende uma parte da empresa na bolsa e levanta caixa grande, mas o mercado passa a cobrar crescimento todo trimestre.

Na tela ficou: Vende X% da empresa na bolsa. (O custo continua na confirmação.)

## Fundador

**Habilidades**

A habilidade em foco vale inteira e ganha experiência todo mês. As outras valem {pct:founder.off_focus_share}.

**Especializações**

Cada nível abre dois caminhos, e escolher um fecha o outro para sempre. Valem com qualquer foco.

Na tela ficou: Escolher um caminho fecha o outro para sempre.

## Mundo

**Decisões do calendário**

Nenhuma decisão em aberto. Os eventos do ano aparecem aqui no mês deles; quem não decide até o fechamento do mês seguinte fica com a escolha padrão.

Na tela ficou: Nenhuma decisão em aberto.

**Clima do mercado**

Sem hype nem inverno agora: demanda e valuations seguem só a maturidade do mercado.

Na tela ficou: Sem hype nem inverno agora.

**Imprensa**

Nada na imprensa ainda. Lançamentos, papers, marcos e eventos viram manchete.

Na tela ficou: Nada na imprensa ainda.

## Construir

**Prédio**

Mudar custa à vista e o aluguel sobe para sempre: não dá para voltar a um lugar menor. Os móveis vão junto.

Na tela ficou: Não dá para voltar a um lugar menor.

**Mesas**

Cada pessoa com equipe usa uma mesa. As melhores aumentam o que ela produz.

**Convívio**

Conforto sobe a moral. Cada tipo atende um número de pessoas: variar vale mais do que repetir.

**Trabalho**

Ajudam a equipe toda a render mais, até o número de pessoas que atendem.

**Conquistas**

Não se compram. O lab ganha quando chega lá.

## Glossário

**Glossário**

Todo termo com um ? ao lado, em qualquer aba, abre aqui. Os números das fórmulas vêm do balanceamento atual da partida.
