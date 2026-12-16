# Software Inc como referência para o SingulArity

> **Cópia em Markdown para agents.** Origem: [Claude Doc](https://claude.ai/artifact/Y1YGCo7gkHMjRfKyJcYdko), exportado em 2026-12-16 (autor: Rodrigo).
> Esta cópia é um retrato daquela data. Se ela contradizer o código ou o `README.md`, o código vale. Veja `AGENTS.md`.

## Resumo

O Software Inc é a melhor referência de mecânica para o SingulArity porque já resolve o problema central: simular uma empresa de tecnologia onde o tempo passa, a tecnologia evolui e concorrentes reagem. É um tycoon da Coredumping, em Early Access no Steam desde maio de 2015, em que o jogador constrói o escritório, contrata equipes, desenvolve produtos e disputa um mercado simulado com empresas controladas pela IA ([Steam](https://store.steampowered.com/app/362620/Software_Inc)).

A ideia é copiar a estrutura de sistemas, não o conteúdo. O SingulArity troca "software genérico" por modelos de linguagem, e isso abre mecânicas que o Software Inc não tem: compute como recurso escasso, dados de treino, benchmarks e risco regulatório.

Observação sobre as fontes: a wiki oficial tem pouco detalhe público. Os pontos marcados como *(memória)* vêm do meu conhecimento do jogo e devem ser conferidos jogando ou em guias da comunidade antes de virarem decisão de design.

## Sistemas centrais do Software Inc

O jogo se apoia em sete sistemas que se alimentam entre si. A tabela resume como cada um funciona e de onde veio a informação.

| Sistema | Como funciona | Fonte |
| --- | --- | --- |
| Tempo | Calendário em dias e meses, com pausa e aceleração. A partida começa por padrão em 1980 e o ano inicial é configurável. | (memória) |
| Tecnologia que destrava com o tempo | Features de cada tipo de software destravam por ano (ex.: áudio 8-bit no SO não existe no início), por dependência de outro produto (jogo com 3D exige engine com 3D) ou por evolução, em que a feature nova substitui a antiga. | [Wiki: Software Types](https://softwareinc.coredumping.com/wiki/index.php/Software_Types) |
| Design do produto | O jogador escolhe tipo, categoria e features. Cada feature custa tempo de código e arte e soma em inovação, estabilidade e usabilidade. Uma feature de QA melhora estabilidade e usabilidade, mas custa tempo e inovação. | Wiki + (memória) |
| Desenvolvimento | Fases de design, alpha e beta. A beta caça bugs; lançar cedo economiza tempo mas prejudica reviews. Pesquisar uma feature nova pode gerar patente, que rende royalties quando outros a usam. | (memória) |
| Pessoas e equipes | Funcionários têm habilidades, especializações, personalidade, necessidades e salário. Equipes precisam ser compatíveis; líderes podem receber tarefas delegadas, como ciclos de desenvolvimento e RH. Treinamento melhora habilidades. | [Steam](https://store.steampowered.com/app/362620/Software_Inc), [Beginner's Tips](https://softwareinc.coredumping.com/wiki/index.php/Beginner%27s_Tips) |
| Mercado e marketing | Mercado simulado e randomizado a cada partida. Marketing gera consciência do produto e hype antes do lançamento. Ecossistemas importam: se um SO deixa de vender, os softwares para ele também caem. | Steam + Wiki |
| Concorrência e finanças | Empresas rivais lançam produtos, têm ações negociáveis e podem ser compradas. Há contratos terceirizados, acordos de distribuição e hospedagem, patentes, empréstimos e custos fixos (aluguel, salários, servidores). | Steam + [PC Gamer](https://www.pcgamer.com/uk/running-a-games-company-into-the-ground-in-software-inc) |

O que a comunidade elogia é a complexidade que cresce com o tempo: o jogo começa simples e novas camadas aparecem com os anos ([avaliações no ModDB](https://www.moddb.com/games/software-inc/reviews)). A crítica mais comum é a falta de tutorial e de indicações claras sobre o que fazer.

## Tradução para um tycoon de laboratório de LLM

Cada sistema do Software Inc tem um equivalente natural no SingulArity, e o tema acrescenta dois recursos que não existem lá: compute e dados.

| Software Inc | Equivalente no SingulArity | O que muda com o tema de IA |
| --- | --- | --- |
| Calendário a partir de 1980 | Calendário a partir de um ano como 2017 (era dos transformers), com eventos históricos e depois um futuro especulativo | O ritmo de avanço é muito mais rápido; um mês de jogo pode valer uma geração de modelo |
| Features que destravam por ano | Árvore de pesquisa: atenção, RLHF, MoE, contexto longo, multimodalidade, agentes, raciocínio | Pesquisa vira o centro do jogo, não um extra. Papers publicados pelos rivais podem destravar tecnologia para todos |
| Design do produto (features e scores) | Spec do modelo: tamanho de parâmetros, mix de dados, orçamento de compute, alinhamento. Scores: capacidade, segurança, custo de inferência | Os scores viram benchmarks visíveis em um leaderboard, que é o "review" do mercado |
| Alpha, beta e bugs | Pré-treino, pós-treino e red teaming | Lançar sem red teaming arrisca incidentes (jailbreaks, alucinações em público) que derrubam a reputação |
| Patentes e royalties | Publicar paper (ganha reputação e atrai talento, mas ajuda rivais) ou manter segredo (vantagem, mas menos prestígio) | Dilema aberto vs. fechado, inclusive liberar pesos do modelo |
| Funcionários e equipes | Pesquisadores, engenheiros de infra, equipe de dados, segurança, produto e vendas | Talento de ponta é escasso e é disputado com rivais (poaching em mão dupla) |
| Servidores e hospedagem | Clusters de GPU: comprar, alugar na nuvem, construir datacenter; energia como custo | Compute é o gargalo do jogo inteiro: limita treino e também quantos usuários você atende |
| Mercado, marketing e ecossistema | Produtos: chat para consumidor, API, enterprise, modelos de código. Ecossistema de apps sobre sua API | Preço por token, quotas e churn de clientes quando um rival lança modelo melhor |
| Rivais, ações e aquisições | Labs rivais com personalidades (aberto, focado em segurança, big tech), rodadas de investimento, IPO, aquisições | Investidores e valuation substituem boa parte da receita no início do jogo |
| Eventos do mercado | Regulação, escassez de chips, processos de direitos autorais, ciclos de hype e de inverno da IA | Pressão externa que muda as regras no meio da partida |

O loop principal fica assim, e se repete a cada geração de modelo:

1. Captar dinheiro (investidores, receita de API, contratos).
2. Comprar ou alugar compute e contratar pessoas.
3. Pesquisar técnicas novas na árvore de tecnologia.
4. Especificar e treinar um modelo, escolhendo onde gastar o compute.
5. Avaliar e lançar: benchmarks, red teaming, preço.
6. Ganhar usuários e reputação, enquanto rivais respondem com seus próprios lançamentos.

## Trade-offs e pontos de observação

O maior risco é tentar reproduzir toda a profundidade do Software Inc de uma vez. Ele acumulou mais de dez anos de desenvolvimento em Early Access; o SingulArity precisa de um recorte menor para chegar a algo jogável.

- **Construção de escritório: sim ou não.** No Software Inc, montar o prédio ocupa boa parte do tempo e exige um motor 3D. Deixar o escritório de fora (gestão por painéis e menus, como um dashboard) corta muito escopo e combina com seu perfil de BI. O custo é perder o apelo visual de "ver a empresa crescer".
- **Profundidade vs. clareza.** A complexidade que cresce com o tempo é o que prende o jogador, mas a falta de orientação é a queixa mais citada. Vale destravar sistemas aos poucos (compute primeiro, investidores depois, regulação no meio do jogo) e ter metas visíveis.
- **Simulação de mercado.** Um mercado estatístico (curvas de demanda, participação por qualidade e preço) é barato de rodar e de balancear. Agentes individuais para cada rival são mais ricos, mas mais difíceis de depurar. Para começar, rivais como agentes simples com regras e personalidade, e clientes como estatística, é um bom meio-termo.
- **Tema realista e sensível.** Usar nomes de empresas reais (OpenAI, Anthropic, Google) traz risco de marca e envelhece rápido. Labs fictícios inspirados em arquétipos evitam isso.
- **Balanceamento por dados.** Como você vem de BI, dá para logar cada partida (receita, compute, market share por mês) e analisar em SQL ou pandas para calibrar curvas. É um diferencial real em jogos de simulação.
- **Motor e stack.** Ainda não definido. Python é viável para um protótipo da simulação (lógica separada da interface), mas para distribuir o jogo engines como Godot ou Unity costumam ser mais práticas. Vale decidir isso em uma conversa própria.

## Próximos passos e fontes

- [ ] Jogar algumas horas do Software Inc focando em tempo, mercado e rivais, para conferir os pontos marcados como (memória)
- [ ] Decidir se o jogo terá construção de escritório ou será só por painéis
- [ ] Rascunhar a árvore de pesquisa de IA e os recursos (dinheiro, compute, dados, reputação)
- [ ] Escolher stack e engine

Fontes abertas:

- [Software Inc no Steam](https://store.steampowered.com/app/362620/Software_Inc)
- [Wiki oficial: Software Types](https://softwareinc.coredumping.com/wiki/index.php/Software_Types)
- [Wiki oficial: Beginner's Tips](https://softwareinc.coredumping.com/wiki/index.php/Beginner%27s_Tips)
- [PC Gamer: Running a games company into the ground in Software Inc](https://www.pcgamer.com/uk/running-a-games-company-into-the-ground-in-software-inc)
- [Avaliações no ModDB](https://www.moddb.com/games/software-inc/reviews)
