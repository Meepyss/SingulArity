# Backlog do SingulArity

> **Cópia em Markdown para agents.** Origem: [Claude Doc](https://claude.ai/artifact/ECu2xCbzDPMCTaVVChQ4YS), exportado em 2026-12-16 (autor: Rodrigo).
> Esta cópia é um retrato daquela data. Se ela contradizer o código ou o `README.md`, o código vale. Veja `AGENTS.md`.

Tarefas de desenvolvimento em Godot 4, em ordem de prioridade: cada fase só começa quando a anterior gera um jogo jogável. Situação atual: Fases 0 e 1 concluídas, Fase 2 em andamento (identidade, aberto ou fechado, dados e investidores já estão na main; rivais com personalidade em desenvolvimento).

## Pilares de design

O jogo prioriza profundidade e liberdade de escolha: toda decisão grande deve ter pelo menos dois caminhos viáveis, cada um com custo claro. Decisões já tomadas:

- **Motor:** Godot 4 com GDScript, que tem sintaxe parecida com Python.
- **Interface:** gestão por painéis e dashboards, sem construção de escritório em 3D.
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

- [ ] Construir datacenter próprio: investimento alto, custo mensal menor, tempo de obra
- [ ] Energia como custo e limite, com contratos de fornecimento
- [ ] Gerações de GPU que destravam com o tempo

### Segurança e incidentes

- [ ] Fase de red teaming antes do lançamento, com custo de tempo
- [ ] Incidentes pós-lançamento (jailbreak, vazamento, alucinação pública) com chance ligada ao score de segurança

### Produtos

- [ ] Chat para consumidor com assinatura e usuários ativos
- [ ] Contratos enterprise com exigências de qualidade e prazo
- [ ] Modelos especializados (código, multimodal, agentes)
- [ ] Ecossistema de apps sobre a API do jogador

### Investidores

- [x] Rodadas com diluição e valuation
- [x] Board com metas e pressão; desobedecer tem consequências
- [x] IPO como opção, não obrigação

### Pessoas avançado

- [ ] Poaching nos dois sentidos: rivais tentam levar seus talentos e você tenta levar os deles
- [ ] Pesquisadores estrela com traits únicos
- [ ] Cultura da empresa afetada pelas decisões (segurança vs. velocidade)

### Rivais com personalidade

Em desenvolvimento.

- [ ] IA de decisão por arquétipo (big tech, startup agressiva, lab de pesquisa aberto)
- [ ] Rivais com caixa próprio, em vez de lançar por calendário
- [ ] Rivais usam técnicas dos ramos exclusivos de acordo com o arquétipo
- [ ] Rivais surgem e quebram ao longo da partida
- [ ] Rivais reagem aos lançamentos e ao preço do jogador

### Mercado avançado

- [ ] Demanda que o jogador não atende migra para os rivais, em vez de sumir
- [ ] Churn de clientes quando um rival lança modelo melhor

### Eventos do mundo

- [ ] Sistema de eventos orientado a dados, com condições e escolhas
- [ ] Regulação, escassez de chips, processos de direitos autorais
- [ ] Ciclos de hype e de inverno da IA que mexem com investimento e demanda

## Fase 3: longo prazo e acabamento

Esta fase transforma o jogo em algo que se joga várias vezes e dá para lançar.

- [ ] Comprar ações de rivais e adquirir labs
- [ ] Futuro especulativo depois de 2030, com tecnologias fictícias
- [ ] Finais múltiplos: dominância de mercado, AGI segura, código aberto vencedor, falência, intervenção do governo
- [ ] Configuração de partida: ano inicial, dificuldade, seed, número de rivais
- [ ] Cenários com objetivos próprios
- [ ] Tutorial e metas progressivas que destravam sistemas aos poucos
- [ ] Suporte a mods carregando os arquivos de dados de uma pasta externa (o carregamento com override já existe)
- [ ] Rodada de balanceamento guiada pela telemetria, incluindo o caixa das rodadas de investimento, que hoje está alto para a economia
- [ ] Bot de teste mais esperto, que prevê lançamentos rivais e não aluga compute até o limite de queima
- [ ] Passar a interface do código para cenas `.tscn` a partir do layout no Figma
- [ ] Fazer o teste de fumaça da interface falhar com erro de script, não só com crash
- [ ] Arte, áudio e tema visual da interface
- [ ] Localização em português e inglês
- [ ] Build e publicação (itch.io para testes, Steam depois)
