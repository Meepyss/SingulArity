# Backlog do SingulArity

> **Cópia em Markdown para agents.** Origem: [Claude Doc](https://claude.ai/artifact/ECu2xCbzDPMCTaVVChQ4YS), exportado em 2026-12-16 (autor: Rodrigo) e atualizado aqui em 2026-12-22.
> Se ela contradizer o código ou o `README.md`, o código vale. Veja `AGENTS.md`.

Tarefas de desenvolvimento em Godot 4, por fase. O porquê de cada escolha do Rodrigo, com o que se ganha e o que se paga, está em [`decisoes.md`](decisoes.md).

**Situação em 22/12/2026 (até o PR 49):**

- **Fases 0 e 1:** concluídas, menos ter várias equipes da mesma função.
- **Fase 2:** todos os épicos principais estão no jogo, inclusive os modelos que substituem as equipes. Sobram complementos, marcados com `[ ]`.
- **Fase 3:** começou. Já tem menu inicial, tutorial, glossário e cinco finais.
- **Fase 4:** o campus 3D é a tela do jogo, e o jogador compra prédio e móveis. O escritório tem salas com função, e o datacenter se monta à mão, no campus ou em quatro lugares fora dele. O escritório cresce por aluguel de espaços ou construção em terreno próprio.
- **Em andamento:** acabamento da interface (tipografia e bloco "Situação do lab"), na Fase 3.

## Pilares de design

O jogo prioriza profundidade e liberdade de escolha: toda decisão grande deve ter pelo menos dois caminhos viáveis, cada um com custo claro. Decisões já tomadas:

- **Motor:** Godot 4 com GDScript, que tem sintaxe parecida com Python.
- **Interface:** o campus 3D é a tela do jogo, e as abas abrem em janelas sobre ele. Cada sistema novo expõe leituras prontas na simulação para a interface e o campus usarem.
- **Referência:** sistemas inspirados no Software Inc, com labs, nomes e conteúdo fictícios.
- **Simulação separada da interface:** a lógica roda em scripts sem dependência de cena, o que facilita testar, salvar e balancear.
- **Orientado a dados:** tecnologias, eventos, rivais e produtos ficam em arquivos de dados, não no código. Isso abre espaço para mods e acelera o balanceamento.

Trade-off principal: profundidade exige muitos sistemas conversando entre si. Para não travar, cada sistema entra primeiro numa versão simples (Fase 1) e ganha camadas depois (Fase 2).

## Fase 0: fundação

Essa fase não tem nada jogável, mas define a arquitetura que todas as outras usam. Pular etapas aqui costuma virar retrabalho na Fase 2.

- [x] Criar o projeto Godot 4, a estrutura de pastas (`sim/`, `ui/`, `data/`, `tests/`) e o repositório Git com `.gitignore` de Godot
- [x] Criar os autoloads centrais: `GameClock` (tempo), `GameState` (estado da empresa e do mundo) e `EventBus` (sinais entre sistemas)
- [x] Definir o formato dos dados: JSON com validação de esquema, ids duplicados, pré-requisitos e ciclos
- [x] Implementar salvar e carregar em JSON, com número de versão do save, gravação atômica e `.bak`
- [x] Gerador de números aleatórios com seed por partida e streams independentes por sistema
- [x] Telemetria: exportar um CSV por mês de jogo para análise em pandas
- [x] Testes automatizados da simulação (executor próprio) e CI no GitHub Actions

## Fase 1: MVP do loop principal

Ao fim desta fase dá para jogar uma partida completa: captar dinheiro, contratar, pesquisar, treinar um modelo, lançar e disputar mercado com rivais simples. A partida começa em 2017.

### Tempo

- [x] Relógio diário com pausa e três velocidades
- [x] Tick mensal que dispara custos, receita, relatórios e decisões dos rivais
- [x] Calendário visível na interface, com data atual e próximos marcos

### Economia

- [x] Caixa, custos fixos mensais (salários, compute) e receita
- [x] Relatório mensal simples, no formato de um DRE
- [x] Rodada de investimento seed para começar a partida
- [x] Condição de falência e tela de fim de jogo

### Pessoas

- [x] Gerador de candidatos com atributos (pesquisa, engenharia, dados, segurança), salário e personalidade
- [x] Contratar e demitir
- [x] Moral básica, afetada por salário e carga de trabalho
- [x] Alocar pessoas em equipes de pesquisa, treino ou produto
- [x] Equipes com nome, líder e foco; relações, desejos, histórias e aprendizado das pessoas
- [x] Projetos em paralelo: grupos tirados das equipes para criar produtos, versões novas ou melhorias do lab
- [ ] Várias equipes da mesma função, cada uma com líder e foco próprios

### Compute

- [x] Alugar GPUs na nuvem com custo mensal e capacidade em FLOPs
- [x] Dividir o compute entre treino e inferência

### Pesquisa

- [x] Árvore de tecnologia carregada de arquivo de dados (20 técnicas de 2017 a 2024)
- [x] Pontos de pesquisa gerados pela equipe de pesquisa
- [x] Tela da árvore com pré-requisitos e progresso

### Modelos

- [x] Tela de spec do modelo: tamanho, orçamento de compute, técnicas aplicadas
- [x] Treino com duração calculada a partir de compute e tamanho
- [x] Scores do modelo: capacidade, segurança e custo de inferência
- [x] Benchmarks e leaderboard com os modelos de todos os labs

### Mercado

- [x] Produto de API com preço por token definido pelo jogador
- [x] Demanda estatística que divide clientes por qualidade e preço
- [x] Market share por mês

### Rivais

- [x] Três labs fictícios com regras simples de pesquisa e lançamento
- [x] Rivais lançam modelos periodicamente e aparecem no leaderboard

### Interface

- [x] Dashboard principal com caixa, compute, modelo atual e market share
- [x] Notificações de eventos (lançamento de rival, treino concluído, caixa baixo)
- [x] Gráficos de linha para séries mensais

## Fase 2: profundidade e escolhas

Aqui entram os dilemas que dão liberdade ao jogador. Cada épico deve oferecer caminhos diferentes, sem uma resposta certa única.

### Identidade do lab

- [x] Escolher uma filosofia no início ou no meio da partida (foco em segurança, ciência aberta, comercial agressivo), com bônus e restrições próprios
- [x] Ramos exclusivos na árvore de pesquisa: escolher um caminho fecha ou atrasa outro
- [x] Reputação em três eixos (público, comunidade científica, governo)

### Aberto ou fechado

- [x] Publicar paper: ganha reputação e atrai talento, mas rivais destravam a técnica mais rápido
- [x] Liberar pesos do modelo: cria ecossistema e comunidade, mas reduz receita direta

### Dados de treino

- [x] Dados como recurso, com quantidade e qualidade
- [x] Fontes com trade-offs: pública, web (barata, com risco de processo a partir de 2020), licenciada e sintética

### Compute avançado

- [x] Construir datacenter próprio: investimento alto, custo mensal menor (só a regra na simulação; a construção física em 3D é da Fase 4)
- [x] Energia como custo e limite, com contratos de fornecimento
- [x] Gerações de GPU que destravam com o tempo (já existiam como ofertas da nuvem por ano; agora o hardware comprado fica preso à geração e deprecia)
- [x] Construção física do datacenter no mundo 3D (Fase 4)
- [ ] Escassez de GPUs da geração nova (fila de entrega) e eventos de preço de energia

### Fornecedoras e contratos

- [x] Cinco fornecedoras de compute, armazenamento e processamento de dados
- [x] Contratos avulsos, de 12 e 36 meses, com multa, exclusividade e crises de oferta
- [x] Compute em seis abas, com a conta do contrato antes de assinar
- [x] Compute como fluxo de origem e destino, com gavetas no lugar das seis abas
- [x] Logo e história de cada fornecedora, com o arquivo editável no Figma
- [x] Tecnologia das fornecedoras evolui, com datas e desempenho próprios por partida
- [x] Relacionamento com níveis, benefícios e ações
- [ ] Comprar hardware escolhendo o fabricante (depende do datacenter montado à mão)

### Segurança e incidentes

- [x] Fase de red teaming antes do lançamento, com custo de tempo
- [x] Incidentes pós-lançamento (jailbreak, vazamento, alucinação pública) com chance ligada ao score de segurança
- [x] Uso malicioso de pesos abertos
- [x] Resposta ao incidente com prazo: corrigir, tirar do ar, minimizar (com chance), ou a resposta padrão
- [x] Rivais também sofrem incidentes (manchete e histórico)
- [ ] Incidentes que mexem na demanda dos rivais e nos ciclos de hype
- [x] Equipe de Segurança dedicada: revisa o trabalho dos modelos, o que reduz incidentes internos e a lacuna que aumenta os demais

### Produtos

- [x] Chat para consumidor com assinatura e usuários ativos
- [x] Contratos enterprise com exigências de qualidade e prazo
- [x] Modelos especializados (código, multimodal, agentes)
- [x] Ecossistema de apps sobre a API do jogador
- [ ] Rivais com chat e contratos próprios (hoje só o jogador tem produtos além da API)
- [ ] Renegociar ou pedir prazo num contrato em risco, em vez de só pagar a multa

### Investidores

- [x] Rodadas com diluição e valuation
- [x] Board com metas e pressão; desobedecer tem consequências
- [x] IPO como opção, não obrigação

### Pessoas avançado

- [x] Poaching nos dois sentidos: rivais tentam levar seus talentos e você tenta levar os deles
- [x] Pesquisadores estrela com traits únicos
- [x] Cultura da empresa afetada pelas decisões (segurança vs. velocidade)
- [ ] Rivais com equipe nomeada (hoje quem sai do seu lab some no rival, sem efeito na força dele)
- [ ] Eventos de cultura (manifesto interno, saída em grupo de pesquisadores de segurança)

### Modelos que substituem as equipes

Decisão de 21/12/2026: a automação vai até o fim, com risco de perder o controle. Cinco fases, cada uma opcional.

- [x] Copiloto e Estagiário: autonomia por equipe, modelo da casa, compute interno e erros que passam pela revisão
- [x] Fim de jogo que se sustenta até 2030: GPUs novas, mercado que desacelera, metas do board proporcionais e bot que não paga compute parado
- [x] Equipe mista, com a equipe de Segurança que audita os modelos, lacuna de segurança, incidentes internos e rivais que automatizam
- [x] Equipe autônoma, visível no campus: estações de agentes, equipe sem ninguém e mesa de supervisão
- [x] Laço de autoaperfeiçoamento e finais: lançar sem auditar pode encerrar a partida

### Fundador

- [x] Criação do fundador: nome, aparência e origem, com peças modeladas no Blender
- [x] Cinco habilidades com efeito na partida, foco único e experiência por ação
- [x] Especializações que se excluem nos níveis 4 e 8
- [x] Fundador no campus, com mesa própria, e aba Fundador
- [ ] Eventos do mundo que mudam conforme a origem e as especializações
- [ ] Vida do fundador: cansaço, sucessão e saída forçada pelo board

### Rivais com personalidade

- [x] IA de decisão por arquétipo (big tech, startup agressiva, lab de pesquisa aberto, lab de segurança)
- [x] Rivais com caixa próprio, em vez de lançar por calendário
- [x] Rivais usam técnicas dos ramos exclusivos de acordo com o arquétipo
- [x] Rivais surgem e quebram ao longo da partida
- [x] Rivais reagem aos lançamentos e ao preço do jogador

### Mercado que amadurece e holofote

Princípio de design: no começo a IA é assunto de laboratório, quase ninguém paga por ela e o prejuízo é normal. Sobrevive quem consegue mais atenção, porque atenção vira bolsa, contrato de pesquisa e rodada. A cada marco histórico, mercado, mídia e investidores passam a ver a IA como produto. Detalhes e trade-offs em [`plano-ritmo-fase2.md`](plano-ritmo-fase2.md).

- [x] Maturidade do mercado (0 a 100) que sobe por era e salta em marcos históricos; quem bate o marco primeiro puxa a maturidade
- [x] Holofote como recurso separado da reputação, que decai todo mês (papers, lançamentos, recordes de capacidade, pesos abertos, ser o primeiro num marco)
- [x] Demo pública na feira de tecnologia como fonte de holofote (com o calendário do mundo)
- [ ] Entrevistas como fonte de holofote para labs fechados
- [x] Holofote vira bolsas e contratos de pesquisa, rodadas (por holofote ou receita), valuation e candidatos melhores; com a maturidade alta o peso passa para a receita
- [x] Prejuízo aceitável no início: cobrança do board atrelada à maturidade
- [x] Rivais disputam o mesmo holofote (e recebem bolsas pela fatia de atenção)
- [ ] Rivais novos entram no mercado conforme a maturidade, não por data fixa

### Ritmo base

Etapa 3 do [plano de ritmo](plano-ritmo-fase2.md): desacelerar pelo conteúdo, não pelo relógio.

- [x] Pré-treino com prazo mínimo que cresce com o tamanho (compute a mais não encurta)
- [x] Fundamentos de pesquisa exigidos antes do primeiro treino
- [x] Avaliação depois do pré-treino, que revela a capacidade real (com margem de erro)
- [x] Red teaming opcional antes do lançamento, com retorno decrescente
- [x] Anúncio opcional: holofote agora, cobrança se o lançamento atrasar
- [x] Pausa automática quando algo pede decisão (desligável)
- [x] Custos de pesquisa maiores, junto com a árvore nova (etapa de pesquisa em profundidade)
- [ ] Vazar uma prévia do modelo (holofote e risco), com o calendário do mundo

### Pesquisa em profundidade

Etapa 4 do [plano de ritmo](plano-ritmo-fase2.md).

- [x] Áreas de pesquisa (arquitetura, treino, dados, alinhamento, eficiência, produto) com nível 0 a 5 pela experiência
- [x] Técnicas com nível (tier) que pedem a área no nível anterior
- [x] Projetos com incerteza: chance de sucesso, falha que guarda metade do progresso e descoberta com holofote
- [x] Pesquisadores com área de interesse (rendem mais nela); estrela da área conta como um nível a mais
- [x] Árvore com 61 técnicas até 2030 e custos 2,5x
- [x] Técnicas profundas chegam aos rivais mais tarde
- [ ] Projetos paralelos (mais de uma pesquisa ao mesmo tempo, dividindo a equipe)
- [ ] Pesquisadores alocados a uma área específica, em vez da fila decidir

### Calendário do mundo e eras

Etapa 5 do [plano de ritmo](plano-ritmo-fase2.md).

- [x] Quatro eras (Transformers, Escala, Assistentes, Agentes) com metas opcionais, recompensa por meta e relatório no fim
- [x] Calendário anual: conferência de pesquisa (paper com chance), feira de tecnologia (demo ao vivo com risco), audiência de regulação e cúpula de segurança
- [x] Decisão com prazo: sem escolha até o fechamento do mês seguinte, vale a padrão
- [x] Ciclos fixos de hype e inverno que mexem na demanda e no valuation
- [x] Aba Mundo: era, metas, decisões, clima do mercado, calendário de 12 meses e histórico
- [ ] Eras que destravam sistemas aos poucos (tutorial progressivo, Fase 3)
- [ ] Ciclos de hype que respondem ao que acontece no jogo (marcos, incidentes), não só à data

### Reputação com memória, limiares e imprensa

Etapa 6 do [plano de ritmo](plano-ritmo-fase2.md).

- [x] Memória: cada mudança de reputação guarda a causa, e a aba Estratégia mostra as mais recentes por eixo
- [x] Assimetria: ganho vale menos perto do topo; perda grande deixa cicatriz que baixa o teto do eixo e cura devagar
- [x] Limiares que destravam: contratos com o governo, convite da conferência, parceria com editoras, investidores de primeira linha
- [x] Imprensa: feed de manchetes do jogador e dos rivais, com tom pela reputação pública
- [ ] Limiares que pedem dois eixos ao mesmo tempo, ou que dependem da era
- [ ] Gerenciar crise: decisão de resposta quando uma cicatriz acontece (pedir desculpas, ficar quieto, contra-atacar)

### Inteligência e relações com rivais

Etapa 7 do [plano de ritmo](plano-ritmo-fase2.md).

- [x] Inteligência por rival (0 a 100) que vem de reputação científica, ex-funcionários, analistas e parcerias, e revela caixa, pesquisa e próximo lançamento
- [x] Aviso antes do lançamento do rival quando a inteligência é alta
- [x] Candidatos que vêm de rivais (salário maior, irritam o rival)
- [x] Relação por rival (hostil, neutra, cordial) que muda a reação de preço
- [x] Parceria de pesquisa: pesquisa mais rápida, mas o parceiro usa as suas técnicas
- [x] Histórico de cada rival (lançamentos, rodadas, cortes de preço, parcerias, falência)
- [ ] Acordos de compute com big techs (ficou de fora do épico de compute avançado)
- [x] Rivais tentam levar seus talentos (feito em pessoas avançado)
- [ ] Bot que usa analistas e parcerias

### Mercado avançado

- [x] Demanda que o jogador não atende migra para os rivais, em vez de sumir
- [x] Churn de clientes quando um rival lança modelo melhor

### Eventos do mundo

- [x] Sistema de eventos orientado a dados, com condições e escolhas (calendário anual; eventos aleatórios ainda não)
- [ ] Regulação, escassez de chips, processos de direitos autorais (processos por dados e audiência de regulação já existem)
- [x] Ciclos de hype e de inverno da IA que mexem com investimento e demanda (por data, na etapa do calendário do mundo)

## Fase 3: longo prazo e acabamento

Esta fase transforma o jogo em algo que se joga várias vezes e dá para lançar.

- [ ] Comprar ações de rivais e adquirir labs
- [ ] Futuro especulativo depois de 2030, com tecnologias fictícias
- [x] Finais: AGI segura, AGI na corrida, intervenção do governo, falência e afastamento pelo board
- [x] Finais que faltavam: dominância de mercado e código aberto vencedor
- [x] Menu inicial e configuração de partida: dificuldade, seed, número de rivais, dias por mês
- [x] Ano inicial diferente de 2017, dentro de um cenário: os anos anteriores são simulados com a mesma seed
- [x] Cenários com objetivos próprios: 5, além da partida livre
- [ ] Cenário que castigue crescer rápido: hoje o bot agressivo cumpre quatro dos cinco objetivos
- [x] Glossário no jogo: termos em JSON, tooltips com "?" nas abas e aba Glossário com busca e fórmulas
- [ ] "Por que esse número?": decomposição das fórmulas nos painéis (capacidade, demanda, valuation, runway)
- [x] Tutorial guiado até o primeiro modelo lançado, e guia de cada aba no "?" do título
- [ ] Metas progressivas que destravam sistemas aos poucos
- [ ] Suporte a mods carregando os arquivos de dados de uma pasta externa (o carregamento com override já existe)
- [x] Rodada de balanceamento guiada pela telemetria, incluindo o caixa das rodadas de investimento (feita com o item 2 de "Emoção")
- [x] Bot de teste que aluga só o compute que usa e troca GPU velha
- [ ] Bot de teste que prevê lançamentos rivais
- [ ] Rever a dificuldade do fim de jogo: auditar todas as gerações parece fácil demais (8 de 12 partidas do bot equilibrado terminaram em AGI segura)
- [ ] Passar a interface do código para cenas `.tscn` a partir do layout no Figma
- [x] Fazer o teste de fumaça da interface falhar com erro de script, não só com crash
- [x] Tema visual da interface: Terminal de Operações; trocado pelo Campus claro em 21/12/2026 ([`guia-visual.md`](guia-visual.md))
- [x] UX da interface: lista "Precisa de você", marcas nas abas, confirmação do que não tem volta, menu, tamanho da interface, log com filtro e leitura de valores nos gráficos
- [x] Mercado e Estratégia em sub-abas, com o essencial primeiro, barras de meta e tendência
- [x] Telas sem parágrafo de explicação: os textos foram para o tutorial e o "?" de cada janela
- [x] Pesquisa desenhada como rede neural
- [ ] Tipografia Painel condensado (Barlow) e linhas novas em toda a interface (em andamento)
- [ ] Refazer o bloco "Situação do lab" do Painel (em andamento)
- [x] Dock em quatro grupos de abas, com resumo de cada um e as abas do grupo em cima da janela (pedido do Rodrigo, 22/12/2026)
- [x] Conquistas: lista ampliada para 48 (56 com os cenários e finais), aviso na tela, aba própria e coleção entre partidas (pedido do Rodrigo, 22/12/2026)
- [ ] Dispensar sugestões e escolher o que pausa o jogo, por tipo de aviso
- [ ] Teste de usabilidade com 3 a 5 pessoas que nunca viram o jogo, nos primeiros 20 minutos
- [x] Ícones da interface
- [x] Áudio: efeitos e música
- [ ] Localização em português e inglês
- [ ] Build e publicação (itch.io para testes, Steam depois)

### Emoção: perigo, surpresa e recompensa

Pedido do Rodrigo em 22/12/2026, a partir da análise do que falta para o jogo prender mais. Medido com o bot em 18 partidas até 2030: nenhum mês no vermelho, 42 decisões de calendário vindas de só 5 eventos, e lançar um modelo era só um botão. A ordem abaixo é a de entrega.

- [x] **1. Dia do lançamento:** cena animada na interface, com benchmarks em corrida, subida no ranking, reação da imprensa e dos rivais, balanço do que mudou e os primeiros sons do jogo. Curta e pulável, porque são uns 15 lançamentos por partida
- [x] **2. Dinheiro que aperta:** quatro apostas grandes pagas em parcelas, custo de atendimento e investidas de rivais sobre os clientes. Medido com o bot antes e depois; as metas de dois cenários e do final de dominância foram refeitas. O teste com 3 a 5 pessoas não foi feito antes e continua na Fase 3
- [x] **3. Histórias inesperadas:** 45 histórias com pessoas, rivais e modelos da partida. Cada escolha mostra a chance e do que ela depende, e a volta, meses depois, mostra a escolha que a causou
- [ ] **4. Rival pessoal:** um lab que provoca, copia e disputa os marcos com o jogador, com limite de aparições para não cansar
- [x] **5. Cenários e final melhor:** cinco começos com objetivo e prazo, linha do tempo da partida na tela final e os finais de dominância de mercado e código aberto. O Rodrigo adiantou este item em 23/12/2026, antes do 2 e do 4. As metas foram medidas de novo com o item 2
- [ ] Marco menor antes do primeiro modelo: hoje ele sai depois de cerca de 1 hora em 1x
- [ ] Criação de produtos em fases (protótipo, beta, lançamento), depois do item 2

## Fase 4: mundo em 3D, escritório e datacenter

O 3D entra como uma camada visual e de construção por cima da mesma simulação. A ideia inicial era começar só depois da Fase 3, mas ela foi antecipada em 21/12/2026: o campus virou a tela do jogo, e o jogador já constrói nele. Ponto de atenção: desde então, mudança de regra que aparece no campus custa mais, porque mexe também no 3D.

Trade-offs principais:

- **Custo:** é a fase mais cara do projeto. Exige arte 3D, câmera, animação, pathfinding e otimização. É provável que custe mais do que as Fases 1 e 2 somadas.
- **Arquitetura:** a regra "simulação separada da interface" fica ainda mais importante. O mundo 3D só lê o estado e envia ações, como a `ui/` faz hoje. Se a regra do jogo for para dentro das cenas 3D, os testes headless, o bot e a telemetria deixam de funcionar.
- **Renderer e export:** o jogo usa o renderer Compatibility, que mantém o build web para o itch.io e foi o mais rápido no notebook do Rodrigo. O preço é uma iluminação mais simples que a do Forward+.
- **Save e balanceamento:** o layout do escritório e do datacenter entra no save (nova versão com migração). Se os itens tiverem efeito na simulação (moral, produtividade, eficiência de treino), eles precisam de balanceamento como qualquer outro sistema. Se forem só cosméticos, a construção perde sentido.
- **Liberdade de escolha:** construir deve ser uma opção com ganho e custo, não uma obrigação. Quem prefere jogar só por painéis continua com um escritório e um datacenter "automáticos", com eficiência um pouco menor.

### Decisões antes de começar

Protótipo, medições e propostas de decisão em [`fase4-prototipo.md`](fase4-prototipo.md). O que já foi decidido está em [`decisoes.md`](decisoes.md).

- [x] Protótipo descartável: uma sala, posicionar mesas, colaboradores andando até a mesa, com o custo medido
- [x] Definir o estilo de arte: Campus diurno, isométrico de cantos arredondados ([`guia-visual.md`](guia-visual.md))
- [x] Definir o pipeline dos modelos: todo objeto 3D é modelado no Blender e exportado em glTF, sem kits prontos ([`guia-visual.md`](guia-visual.md))
- [x] Primeiras 20 peças definitivas (mesa, cadeira, rack, avatares, paredes, pisos, plantas e avisos) em `assets/modelos/`
- [ ] Medir as peças definitivas com 200 avatares e 2.000 racks numa GPU real e ajustar os limites de triângulos
- [ ] Confirmar o renderer: o Compatibility está em uso e venceu a medição, mas falta o ok do Rodrigo
- [x] Definir o modo automático para quem não quer construir e quanto ele rende a menos

### Referências visuais (Software Inc)

Só links para fontes oficiais; nenhuma imagem do jogo entra no repositório, porque a arte tem direitos autorais. Os pontos marcados com (memória) vêm do conhecimento do jogo e precisam ser conferidos nas imagens.

Fontes:

- [Página do Software Inc no Steam](https://store.steampowered.com/app/362620/Software_Inc): screenshots e imagens da seção "About This Game"
- Imagens oficiais da página do Steam: [1](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/362620/extras/911f24a3de539eaf964976d85609146a.avif), [2](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/362620/extras/e9d2a8e292e0894862566f94639d1cbf.avif), [3](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/362620/extras/ec77ca492eeb11fc6916d63aad44644a.avif), [4](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/362620/extras/64403df9471c5737ed9c873ad8280afc.avif), [5](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/362620/extras/71f0f2d15d1c70715183265433743051.avif), [6](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/362620/extras/60e4b55c4ce190c9dabc38d9a0c3c046.avif)
- [Site oficial e "About"](https://softwareinc.coredumping.com/about/)
- [Canal da Coredumping no YouTube](https://www.youtube.com/@Coredumping): devlogs e vídeos de gameplay

O que vale como referência de mecânica e leitura visual:

- Câmera livre sobre o prédio, com visão de um andar por vez e paredes que abaixam para mostrar o interior (memória)
- Construção de salas arrastando no grid, com mobília que encaixa no grid e custo mostrado durante a colocação (memória)
- Leitura rápida de estado: ícones e balões sobre os funcionários e camadas de visualização do ambiente, como temperatura, ruído e iluminação (memória)
- Servidores como objetos posicionados e ligados entre si, com energia e refrigeração limitando a quantidade (memória)
- Estilo low-poly simples e legível, que continua claro com muitos funcionários na tela

O que evitar, para não virar cópia:

- Reaproveitar ou imitar de perto modelos 3D, paleta, ícones, avatares, layout dos menus e da HUD
- Usar screenshots do jogo como textura, placeholder ou material de divulgação
- Ter o Software Inc como única referência: o moodboard mistura vários jogos de construção e gestão e fotos reais de escritórios de pesquisa e datacenters
- Datacenter dentro do escritório como no Software Inc: no SingulArity ele é um prédio próprio, em escala industrial, que é o diferencial do tema

- [ ] Montar moodboard próprio no Figma com as referências acima, outros jogos do gênero e fotos reais de laboratórios e datacenters
- [x] Aprovar o guia visual do SingulArity (paleta, forma dos móveis, estilo dos avatares) antes de produzir qualquer asset. Direção Campus diurno em [`guia-visual.md`](guia-visual.md)

### Arquitetura

- [x] Camada `mundo3d/` que só lê a `Simulation` via `GameState` e envia ações, sem regra de jogo
- [x] Modelo de layout no `WorldState` (terrenos, prédios, grid, salas, objetos) com save versionado e migração
- [x] Catálogo de itens em JSON (`data/items/`): preço, manutenção, consumo de energia, espaço ocupado e efeitos
- [x] Testes headless do layout: validação de posicionamento, custos e efeitos, sem abrir cena

### Escritório

- [x] Comprar ou alugar terreno ou andar, com tamanho e preço por era
- [x] Construção em grid: paredes, portas e salas com função (pesquisa, treino, produto, segurança, reunião e copa), com ruído e alcance dos móveis
- [x] Escritório alugado por espaços ou construído em terreno próprio, com construção instantânea (no lugar da ampliação por alas)
- [x] Mudança de prédio com foto e aluguel de cada um, recomeço vazio e inventário de móveis
- [x] Falhas, queda de energia, gerador e manutenção no datacenter
- [x] Terrenos fora do campus para datacenters, com lugar, preço e energia próprios
- [x] Itens: mesas, cadeiras, computadores, monitores, quadros, plantas, climatização
- [ ] Gerações de computador que destravam por ano, como as GPUs
- [x] Cada colaborador precisa de uma mesa; sem mesa, rende menos
- [x] Efeitos simulados: conforto afeta a moral; mesa melhor aumenta a produção de quem a usa
- [x] Marca do lab: nome, cor, emblema, letreiro, piso e parede
- [x] Primeiras 7 conquistas, que viram objetos do escritório
- [ ] Móveis e jardim do lado de fora
- [ ] Desgaste e quebra de itens, com equipe de manutenção

### Colaboradores no mundo

- [x] Avatares com animações básicas: andar, sentar, digitar, comer
- [x] Pessoas com rosto, corpo e cabelos próprios
- [ ] Reuniões de equipe no campus
- [x] Pessoas andando entre mesa, copa, sofá, sala de reunião e rua (com `AStarGrid2D`, que se refaz de graça a cada móvel; não precisou de `NavigationServer3D`)
- [x] Ciclo de dia e noite, com jornada de trabalho e número de dias do campus por mês configurável
- [x] Indicador visual de estado sobre o avatar (moral baixa e sem equipe)
- [x] Balões de pensamento com o que ajuda ou atrapalha cada pessoa: salário, ritmo, ruído, conforto, relações e outros
- [x] Chegada e saída a pé em qualquer velocidade, com mochila, aceno na porta, café levado para a mesa e almoço na mesa
- [x] Clicar no avatar abre o card do colaborador

### Datacenter próprio

Depende do épico "Compute avançado" da Fase 2: o custo e a energia ficam na simulação. Aqui entra a construção física e as escolhas de engenharia.

- [x] Comprar terreno para datacenter, com preço de energia, clima e risco regulatório por local
- [x] Montar à mão os racks de GPU por geração, com consumo e calor
- [x] Taxa de falha dos racks e manutenção
- [ ] Rede elétrica: subestação, contrato de energia, geradores de backup e energia renovável (custo maior, reputação melhor)
- [x] Refrigeração a ar ou líquida, que limita a densidade de racks e o custo
- [x] Rede interna (switches) que afeta a eficiência do treino distribuído
- [ ] Expansão do datacenter por módulos (a construção é instantânea, sem etapas de obra)

### Câmera e interface

- [x] Câmera isométrica com zoom, giro e enquadramento do campus inteiro
- [x] Modo construção com prévia do item, rotação, custo ao vivo e desfazer
- [x] Logo do laboratório montada pelo jogador, com a dos rivais sorteada a cada partida
- [x] Desenho da logo por vértices: mover, criar, apagar, curvar, partes e furos
- [x] Levar a logo do laboratório para o letreiro e a escultura
- [x] Definir o layout da interface sobre o mundo: janelas flutuantes, descritas em [`guia-visual.md`](guia-visual.md)
- [x] Interface dentro do mundo 3D substituindo os painéis atuais, sem perder nenhuma função (lê o mesmo estado da simulação)

### Performance e qualidade

- [x] Racks, móveis e pessoas desenhados em `MultiMesh`
- [ ] Meta de desempenho (por exemplo, 60 fps com 200 colaboradores e 2.000 GPUs) medida no jogo real, numa GPU de verdade
- [x] Teste de fumaça da cena 3D na CI (`ui_smoke.gd` clica no campus)
