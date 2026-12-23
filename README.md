# SingulArity

Tycoon de laboratório de LLM em Godot 4. O foco é profundidade e liberdade de escolha: toda decisão grande tem pelo menos dois caminhos viáveis, cada um com custo claro.

Estado: **Fase 1 (MVP do loop principal)**. Dá para jogar uma partida completa a partir de janeiro de 2017: captar a rodada seed, contratar, alugar GPUs, pesquisar, treinar um modelo, lançar na API e disputar mercado com três labs rivais, até a falência ou enquanto o caixa aguentar.

**Fase 2 (em andamento): profundidade e escolhas.** Já entraram identidade do lab (filosofia e ramos exclusivos de pesquisa), reputação em três eixos, aberto ou fechado (papers e pesos), dados de treino como recurso e investidores (rodadas, board, vetos e IPO). Os outros épicos da Fase 2 (compute avançado, incidentes, produtos, pessoas avançado, rivais com personalidade e eventos) vêm em PRs separados.

## Como rodar

Requisitos: [Godot 4.6](https://godotengine.org/download) (versão padrão, não a .NET).

```bash
# Abrir no editor
godot -e

# Jogar
godot

# Testes, sem janela (na primeira vez rode o --import antes)
godot --headless --import
godot --headless -s tests/run_tests.gd
godot --headless -s tests/run_tests.gd -- --filter=rng

# Simular partidas sem interface (um bot joga) e gerar telemetria
godot --headless -s tools/simulate.gd -- --seed-range=1-50 --months=96
godot --headless -s tools/simulate.gd -- --seeds=7 --bot=agressivo --leaderboard
godot --headless -s tools/simulate.gd -- --seeds=7 --set=market.growth_per_year:3
godot --headless -s tools/simulate.gd -- --seed-range=1-8 --months=96 --fundador=startups
godot --headless -s tools/simulate.gd -- --seeds=1,2 --months=36 --cenario=virada --bot=agressivo

# Fumaça da interface (abre todas as abas); com janela, salva screenshots
godot --headless -s tools/ui_smoke.gd
xvfb-run godot -s tools/ui_smoke.gd -- --screenshots=/tmp/telas

# Áudio sem alto-falantes (mede a mistura dos canais)
godot --headless -s tools/audio_smoke.gd

# Tutorial jogado do começo ao fim, clicando só no que ele aponta
godot --headless -s tools/tutorial_smoke.gd

# Analisar a telemetria
pip install -r tools/analysis/requirements.txt
python tools/analysis/analisar_telemetria.py telemetry_out
```

## Música e efeitos

A faixa original **Depois do expediente** dura 2 min 40 s e se repete em ciclo. No menu e na pausa, ficam o piano elétrico e os sintetizadores. Quando o relógio avança, a percussão entra no mesmo compasso. A velocidade da simulação não muda o andamento da música.

Em **Configurações** ou no menu de pausa (**Esc**), ajuste **Música** e **Efeitos sonoros** separadamente. Zero silencia o canal. Os volumes ficam em `user://interface.cfg` e valem para todas as partidas.

Os dois arquivos Ogg e os oito efeitos WAV de `assets/audio/` já vêm prontos. Para editar a composição, altere `arte/audio/compor.py` e rode `python arte/audio/compor.py` com NumPy, SciPy e FFmpeg com libvorbis. A síntese usa uma seed fixa e dispensa amostras externas. Reimporte com `godot --headless --import` e rode o teste de áudio.

## Estrutura

```
sim/                 Simulação (sem dependência de cena)
  core/              SimDate, SimClock, SeededRng, WorldState, WorldSetup, Simulation
  systems/           Regras: pessoas, compute, pesquisa, modelos, mercado, rivais,
                     finanças, campus construído, fundador... (funções estáticas)
  ai/                AutoPlayer: bot que joga pelas mesmas ações da interface
  data/              DataRegistry: carrega e valida os JSON de data/
  save/              SaveSystem: save em JSON com versão e migrações
  telemetry/         TelemetryWriter: CSV por partida, uma linha por mês
  autoload/          EventBus, GameState, GameClock, Telemetry
arte/blender/          Fonte das peças 3D (script do Blender)
arte/som/              Fonte dos efeitos sonoros (sons.py, com numpy)
assets/sons/          Efeitos em WAV
assets/modelos/       Peças 3D em glTF, paleta, shader e catálogo (Pecas)
mundo3d/             O campus 3D, que é a tela do jogo (só lê a simulação)
  planta_campus.gd   O que fica onde, calculado do estado; testável sem cena
  campus.gd          Desenha a planta, move as pessoas e resolve cliques
  rotina.gd          Agenda de cada pessoa: chegada, pausas, refeição e saída
  pensamentos.gd     Balões de pensamento: quem pensa, quando e o desenho em 3D
  ceu.gd             Sol, lua e luz ambiente conforme a hora
  camera_campus.gd   Câmera: andar, aproximar, girar e enquadrar
ui/                  Interface por cima do campus, montada em código
  menu_inicial.gd    Menu de abertura: continuar, nova partida (mundo), carregar, configurações
  roteiro.gd         Tutorial guiado: que passo mostrar e quando ele está cumprido
  tutorial.gd        Card e contorno do tutorial por cima da tela
  vagas.gd           Escolha da área que o lab procura
  dock.gd            Barra de baixo: grupos de abas, resumo de cada um e a tira em cima da janela
  main.gd            Barra do topo, janelas, pendências, log, menu, rodada seed, fim de jogo
  historia.gd        História aberta: a cena com as escolhas e a volta meses depois
  dia_lancamento.gd  Cena do lançamento de um modelo; sons.gd toca os efeitos
  etiquetas.gd       Plaquinhas presas aos lugares do campus
  editor_logo.gd    Editor da logo do lab, na nova partida e na barra Construir
  construir.gd       Barra do modo construção, no lugar do dock: catálogo, prédio, inventário e móvel escolhido
  mudanca.gd         Vitrine de prédios e terrenos, e a conta da mudança
  miniatura.gd       Foto 3D de um móvel para o catálogo
  criacao_fundador.gd  Tela de criação do fundador
  visual_fundador.gd   Escolhas de aparência com retrato 3D
  cartoes.gd         Cards da pessoa clicada e do placar dos labs
  janela.gd          Janela flutuante; icones.gd tem os ícones
  pendencias.gd      O que pede decisão agora, lido do estado
  colecao.gd         Conquistas do jogador em todas as partidas, em user://conquistas.cfg (fora do save)
  conquistas.gd      Cartões de conquista da aba e do menu; aviso_conquista.gd é o aviso na tela
  sonorizacao.gd     Trilha em duas camadas e sinais de ações, alertas e conquistas
  preferencias.gd    Tamanho da interface, tela cheia, volumes e cena do lançamento, em user://interface.cfg (fora do save)
  panels/            Uma aba por arquivo, aberta em janela (Painel, Pessoas, Compute, Pesquisa...)
  widgets/           Peças do lançamento (FundoLancamento, PistaTeste, LetreiroAnimado, Jornal, Confete), LineChart (gráfico de linhas), TechTreeView (rede de técnicas), Neuronio, TelaVertices (desenho da logo por vértices), LogoLab (logo dos labs) e BlockBar
  temas/             Tokens do estilo visual em JSON (cores, fontes, formas)
  fontes/            Barlow e IBM Plex Mono (licença OFL)
  theme_tokens.gd    Lê e valida os tokens
  ui_kit.gd          Aplica os tokens: cards, tabelas e formatação pt-BR
  glossary.gd        Tooltips e botões "?" ligados ao glossário
data/                Conteúdo do jogo em JSON
  config/            balance.json (todos os números de balanceamento) e nomes
  techs/             Árvore de tecnologia (20 técnicas, 2017 a 2024)
  automation/        Fases de autonomia das equipes (copiloto, estagiário, equipe mista)
  founder/           Origens, habilidades, especializações e aparência do fundador
  stories/           Histórias inesperadas: cena, escolhas e voltas
  achievements/      Conquistas: condições sobre as métricas da telemetria e o objeto que dão
  campus/            Prédios, móveis, objetos de conquista e opções de marca do lab
  compute/           Gerações de GPU, com o preço de referência
  suppliers/         Fornecedoras, modalidades de contrato e crises de oferta
  models/            Tamanhos de modelo (100M a 1T)
  market/            Benchmarks
  people/            Personalidades, nomes, desejos e pensamentos
  rivals/            Labs rivais e os parâmetros de cada arquétipo
  funding/           Propostas da rodada seed
  strategy/          Fase 2: filosofias, ramos exclusivos, fontes de dados,
                     investidores, metas do board e o config "strategy"
  glossary/          Termos explicados na interface (tooltips e aba Glossário)
tests/               Executor de testes headless + testes unitários
tools/               simulate.gd, ui_smoke.gd, tutorial_smoke.gd e análise em Python
```

## Como se joga (Fase 1)

O jogo abre no menu inicial. **Nova partida** pede as configurações do mundo e depois o fundador (ver "Menu inicial e começo da partida").

1. **Rodada seed.** Três propostas, nenhuma dominante: anjos (pouco dinheiro, pouca diluição), aceleradora (créditos de nuvem) e fundo de VC (muito dinheiro, 25% da empresa).
2. **Pessoas.** O lab começa só com o fundador, e montar a equipe é o primeiro trabalho: abra as vagas para os candidatos aparecerem. Candidatos com quatro habilidades (pesquisa, engenharia, dados, segurança), salário e personalidade. Cada pessoa vai para uma equipe: pesquisa (gera pontos), treino (acelera e melhora modelos) ou produto (atrai clientes e serve mais tokens por GPU). Moral depende de salário comparado ao mercado, ritmo de trabalho e personalidade; moral baixa reduz produtividade e faz gente pedir demissão.
3. **Compute.** GPUs alugadas de cinco fornecedoras, no avulso ou em contrato, cobradas por dia de uso. Um controle divide o compute entre treino e inferência.
4. **Pesquisa.** Fila de prioridades na rede de técnicas, desenhada como uma rede neural. Técnicas "global" valem para todo modelo; técnicas "modelo" são escolhidas na spec e quase sempre têm custo (ex.: mistura de especialistas encarece o treino; contexto longo encarece a inferência).
5. **Modelos.** Spec com tamanho, orçamento de compute (0,5x a 4x), fração de alinhamento (0 a 30%) e técnicas. A tela mostra a previsão de capacidade, segurança, custo de inferência e prazo antes de começar.
6. **Mercado.** Lançar publica o modelo no leaderboard (com benchmarks) e coloca na API. O jogador define o preço por milhão de tokens e vê a previsão de demanda e receita.
7. **Produtos.** Tire gente das equipes para criar produtos com nome, recursos e preço próprios, ou melhorias para o lab. Até quatro projetos correm em paralelo.
8. **Fim de jogo.** Caixa negativo por mais de 2 meses seguidos (configurável) é falência.

O jogo acontece no campus 3D, que o jogador constrói (ver "Construir o campus"). Os candidatos esperam na recepção, a antena mostra a nuvem alugada e os datacenters aparecem vazios e se enchem de racks. Clique numa pessoa para contratar, trocar de equipe ou dar aumento; clique num lugar ou na plaquinha dele para abrir a aba correspondente.

### Menu inicial e começo da partida

| Configuração do mundo | Ganha | Paga |
|---|---|---|
| Dificuldade Leve | $1,5 mi no começo, mercado 50% maior, 4 meses de tolerância no vermelho | Errar custa pouco, as escolhas pesam menos |
| Dificuldade Dura | Cada contratação e cada modelo contam | $250 mil no começo, mercado 55% menor, salários maiores, 1 mês de tolerância |
| Menos labs rivais (2 a 6) | Mais mercado para você | Menos papers que barateiam a pesquisa e menos gente para o headhunter buscar |
| Mais dias por mês (1 a 10, padrão 3) | Mais tempo para decidir | Partida mais longa; custos e prazos não mudam |

Também dá para escolher o nome do lab, a seed e em qual dos três espaços a partida salva. As escolhas viram `overrides` do balance (`WorldSetup`), que já vão no save. As opções ficam em `data/config/mundo.json`.

| Vagas | Ganha | Paga |
|---|---|---|
| Qualquer área | Lista variada | Nenhuma área em destaque |
| Uma área só | Cerca de metade dos candidatos é dela (contra um quarto) | Menos opções nas outras |

Na abertura das vagas os candidatos chegam na hora, mesmo com o relógio parado. Depois, trocar de área só vale para a lista do mês seguinte: se valesse na hora, daria para sortear até vir uma estrela.

Medido com o bot, 24 seeds e 60 meses (sobreviventes e caixa mediano, cauteloso / equilibrado / agressivo):

| | Sobreviventes | Caixa mediano |
|---|---|---|
| Antes, com candidatos na abertura | 24 / 24 / 24 | $88 mi / $118 mi / $297 mi |
| Normal, com o bot abrindo as vagas | 24 / 24 / 24 | $80 mi / $125 mi / $291 mi |
| Leve | 24 / 24 / 24 | $113 mi / $126 mi / $480 mi |
| Dura | 24 / 24 / 24 | $37 mi / $84 mi / $130 mi |

Pontos de atenção:

- O bot abre as vagas no primeiro dia, então os números não medem o jogador que demora a contratar.
- Desde o ajuste de fim de jogo o bot não quebra nem na Dura. Ela aperta o caixa (fica com 45% a 67% do Normal, conforme o estilo), mas falta uma partida de verdade para dizer se está difícil.
- Começar depois de 2017 é assunto dos cenários (seção "Cenários, objetivos e linha do tempo"): os anos anteriores são simulados, não inventados.

**Save versão 19:** saves antigos abrem com as vagas já abertas para qualquer área.

### Tutorial guiado e guia das abas

Toda partida nova pergunta se quer o tutorial, que vem ligado para quem nunca o terminou nem pulou. São 18 passos curtos, da criação do fundador ao primeiro modelo vendido: um card diz o que fazer e um contorno mostra onde clicar. Dá para recolher, pular, e ligar ou desligar pelo Menu a qualquer momento.

- **Os passos se cumprem pelo estado da partida, não pelo clique.** Quem faz por outro caminho avança igual, e quem liga no meio da partida pula o que já fez. Se algo se desfaz (a pessoa pediu demissão), o passo volta.
- **Nada fica travado.** O jogador pode ignorar o tutorial e mexer em outra coisa. O custo é que ele também pode se perder no caminho.
- **O relógio para** quando a espera acaba e há algo a fazer. Nos passos de espera, o card diz quanto falta e por que o relógio parou, e tem o botão que o solta em 3x.
- **Guia das abas.** O "?" no título de cada janela abre a explicação dela, por sub-aba quando há divisão. É onde moram os textos que saíram das telas.

Textos em `data/tutorial/`: `passos.json` (ordem, meta, alvos) e `guias.json`. As metas possíveis estão em `Roteiro.METAS` e os tipos de alvo no topo de `ui/tutorial.gd`. Os alvos acham o botão pelo começo do texto dele: mudou o rótulo, mude o passo. `tools/tutorial_smoke.gd` roda na CI e quebra se um alvo sumir.

**Save versão 22:** guarda o passo atual. Saves antigos abrem com o tutorial desligado.

### Construir o campus

O lab começa numa garagem com duas mesas. A tecla B entra no modo **Construir**: a barra de baixo vira um catálogo de fotos, uma categoria por vez, no jeito do modo construção de The Sims. Passar o mouse mostra nome e efeito. Escolha um móvel, clique no chão, R gira. O jogo pausa enquanto o modo está aberto e, ao sair, volta à velocidade de antes. Se já estava pausado, continua pausado. Espaço solta o tempo sem sair da obra.

**Mexer no que já está no campus**, dentro do modo:

| Gesto | O que acontece | O que se vê |
|---|---|---|
| Passar o mouse | Nada muda | Contorno claro e o nome do móvel |
| Clicar, ou apertar e arrastar | O móvel vai para a mão | Ele flutua, uma moldura âmbar marca de onde saiu e a barra mostra a ficha dele |
| Levar pelo chão | Desliza pelo grid | Contorno verde se cabe; vermelho, com X no chão e o motivo escrito, se não cabe. A seta mostra a frente |
| Clicar ou soltar o botão | Muda de lugar | O móvel assenta e continua escolhido, com contorno âmbar. Onde não cabe, ele sacode |
| R, Del, Esc | Gira, vende, devolve ao lugar | R e Del valem também com o móvel só escolhido |

Fora do modo, clicar num móvel entra em Construir com ele escolhido, sem tirá-lo do chão. Dentro, as pessoas não respondem ao clique, para não tapar as mesas.

![Mesa na mão, com o lugar de origem marcado](docs/img/construir-mover.png)

| Decisão | Ganha | Paga |
|---|---|---|
| Alugar mais um espaço do prédio | Lugar para mesas em poucos dias | Luvas na entrada e aluguel maior |
| Mudar para um prédio maior (andar, prédio, sede, campus) | Já abre maior que o antigo inteiro, com mais espaços para alugar | A mudança, aluguel maior e tudo o que foi construído no antigo |
| Comprar terreno e construir | Planta livre e custo mensal bem menor | Dinheiro preso e espera pela escritura |
| Mesa melhor | +4% ou +8% de produção de quem senta nela | 5 ou 20 vezes o preço da mesa simples |
| Móveis de convívio | Conforto, que sobe o alvo de moral de todos | Dinheiro e espaço que seriam de mesas |
| Móveis de trabalho | +1% ou +2% de produção da equipe | O mesmo |
| Deixar alguém sem mesa | Contrata já, sem gastar | -15% de produção e -6 no alvo de moral da pessoa |
| Guardar um móvel no inventário | Libera o chão sem perder dinheiro | Guardado, não faz efeito |
| "Mobiliar por mim" | Não precisa arrumar nada | Usa as mesas guardadas e só compra mesa simples |

- **Cada tipo de móvel atende um número de pessoas, e só quem senta a até 12 m dele.** Repetir um móvel ajuda quem está longe do primeiro ou quando a equipe cresce; de resto, variar rende mais.
- **A equipe espera mais conforto conforme o lab cresce** (4 no começo, até 10). Conforto abaixo do esperado derruba a moral.
- **Conquistas** dão objetos que não se compram (ver "Conquistas").
- **Marca:** nome do lab, logo, cor, emblema, piso e parede são de graça e sem efeito na partida. O emblema "Sua logo" leva a logo, em 3D, para o letreiro e a escultura.
- **Dinheiro:** compra é investimento, como a de GPU: sai do caixa no fechamento e fica fora da DRE. A barra do topo já desconta o comprometido, e "Bens" soma o que o lab comprou. Vender devolve metade; no mesmo dia da compra, tudo.

![Barra Construir, com um móvel apontado no campus](docs/img/construir.png)

#### Alugar ou comprar

![Prédio alugado com metade dos espaços apagada](docs/img/espacos-aluguel.png)

**Alugar:** cinco prédios prontos, divididos em espaços. O que não foi alugado fica apagado, atrás de uma divisória, e não aceita móvel. Cada espaço cobra luvas e aluguel, abre na hora e pode ser devolvido vazio. O limite do lab é o tamanho do prédio: para passar dele, só mudando para um maior ou construindo.

| Prédio | Espaços | Luvas de cada um | Aluguel de cada um |
|---|---|---|---|
| Garagem | 2 | $2 mil | $4 mil |
| Andar comercial | 4 | $22,5 mil | $6 mil |
| Prédio comercial | 8 | $112,5 mil | $9,5 mil |
| Sede corporativa | 8 | $675 mil | $27 mil |
| Campus de pesquisa | 8 | $3,4 mi | $90 mil |

**Comprar:** três terrenos. Pagar o pedido passa a escritura em 1 mês; negociar tira 15% e leva 3 meses. Depois o jogador constrói os blocos que quiser e se muda quando achar que dá. Até lá, o lab segue no prédio alugado.

![Terreno próprio com parte dos blocos construída](docs/img/espacos-terreno.png)

| Terreno | Preço | Blocos | Cada bloco | Custo mensal do bloco |
|---|---|---|---|---|
| No bairro | $900 mil | 8 | $260 mil | $3 mil |
| Na avenida | $5 mi | 12 | $900 mil | $7 mil |
| No parque tecnológico | $18 mi | 12 | $3,2 mi | $22 mil |

- **Construir é instantâneo:** bloco, espaço, sala, datacenter e peça ficam prontos ao pagar. Só esperam a escritura do terreno e a entrega de GPUs, porque dependem de outra empresa.
- **Vender o terreno** devolve 80% da terra e metade da construção.

As regras estão em `SpaceSystem` (`sim/systems/space_system.gd`), os prédios e terrenos em `data/campus/predios.json` e os números no bloco `land` de `balance.json`.

**Mudar de prédio:** em Construir, aba Prédio, "Mudar de prédio" abre a vitrine, com a foto de cada endereço, o tamanho e o aluguel.

![Vitrine de prédios, com foto e aluguel](docs/img/mudar-vitrine.png)

| O quê | O que acontece na mudança |
|---|---|
| Móveis, objetos de conquista e emblema | Vão para o inventário e voltam ao chão de graça |
| Salas, espaços abertos e luvas | Ficam para trás |
| Terreno e blocos próprios | O terreno volta por 80%; os blocos ficam para trás |
| Datacenters | Não mudam |

Antes de mudar, o jogo avisa que a obra se perde, diz quanto já foi pago nela e pede confirmação.

O prédio novo abre com os primeiros espaços já alugados, sempre mais área que o antigo inteiro. Entre alugados, só se muda para um maior. Quem fica sem mesa rende menos, então a barra já abre no Inventário, e "Arrumar por mim" põe tudo no chão.

![Prédio novo vazio, com o inventário na barra](docs/img/mudar-inventario.png)

**Save versão 29:** quem já tinha um prédio continua com todos os espaços dele alugados, pelo aluguel novo. Datacenter que estava em obra abre ao carregar.

**Save versão 31:** saves antigos abrem com o inventário vazio.

#### Salas do escritório

Na aba **Salas**, o jogador escolhe uma função e arrasta no chão. R muda a porta de lugar, e a etiqueta do cursor mostra tamanho e preço (ou o que impede a obra).

![Salas com função, cada uma com sua placa na porta](docs/img/salas.png)

| Decisão | Ganha | Paga |
|---|---|---|
| Fechar uma sala | A parede deixa passar só 15% do barulho, nos dois sentidos | $1,5 mil por metro de parede, $1 mil a porta, espaço de corredor, e colegas se aproximam a 70% do ritmo |
| Deixar em salão aberto | Barato, e as relações andam no ritmo cheio | Uma equipe atrapalha a outra |
| Separar colegas da mesma equipe | Usa o espaço que sobra | A relação deles anda a 50% do ritmo |
| Sala de equipe (Pesquisa, Treino, Produto, Segurança) | +6% de produção para quem é da equipe | 12 m², duas mesas e um móvel de trabalho dentro; quem é de outra equipe não ganha nada |
| Sala de Reunião, Copa e descanso | Os móveis de dentro rendem +50% | 12 m² e os móveis que a função pede |
| Trocar a função | A mesma sala serve a outra equipe | $500 por m² |

- **Ruído** vem de móvel barulhento (copa, pebolim, mesa de reunião, estação de agentes) e de gente de outra equipe, até 5 m. Tira até 12% da produção de quem ouve. Com a aba aberta, o chão das mesas marca quem é incomodado (amarelo, uma onda) e quem é muito atrapalhado (vermelho, duas). Enquanto o jogador arrasta, as marcas já mostram como ficaria.
- **Sentar por equipe** junta cada equipe em mesas vizinhas, de graça. Quem chega já senta perto dos colegas.
- **A parede fica na linha entre duas células** e não gasta chão. Salas vizinhas dividem a mesma, e encostar no prédio economiza.
- **Ninguém fica preso:** a obra é recusada se cortar um móvel ou fechar a passagem até a recepção, e móvel não tapa porta. `Caminhos` faz as pessoas usarem a porta e desviarem dos móveis. Se os móveis fecharem tudo, elas passam pelo trecho mais fino em vez de ficar presas. O lugar que o jogo sugere (Mobiliar, conquistas) evita fechar a passagem.
- **O jogador automático não constrói salas,** só senta por equipe quando o ruído pesa. Planta boa é vantagem de quem joga à mão.

As regras das salas estão em `sim/systems/room_system.gd` e as funções em `data/campus/salas.json`. O resultado fica gravado em cada pessoa (`workplace`, `comfort`, `noise`) e só é refeito quando a planta ou a equipe muda.

As regras do resto estão em `sim/systems/campus_system.gd` e os números em `balance.json`, bloco `campus`. Save de antes desta versão ganha de graça o prédio em que a equipe cabe e uma mesa simples por pessoa.

Atalhos: B constrói, Ctrl+Z desfaz a última compra do dia, espaço pausa, 1/2/3 mudam a velocidade, F1 a F12 abrem as abas (menos o Glossário), L abre o log, Esc fecha a janela aberta ou chama o menu. Câmera: arrastar ou WASD, roda do mouse, Q/E giram e C mostra o campus inteiro.

### Conquistas

São 56, em oito categorias e três níveis de dificuldade. Cada uma avisa na tela quando sai e aparece na aba **Conquistas** (o troféu do dock), com o progresso das que faltam e as três mais próximas em destaque. Treze dão um objeto para o escritório.

![Aba Conquistas](docs/img/conquistas.png)

- **Partida e coleção.** `state.achievements` vai no save e começa vazio a cada partida. A coleção do jogador soma todas as partidas, fica em `user://conquistas.cfg` e aparece no menu inicial.
- **Não mudam as regras.** Nenhuma dá dinheiro nem bônus de produção. Os sete objetos antigos mantêm o +0,5 de conforto; os seis novos são só decoração. O que se ganha é não empurrar todo mundo para o mesmo caminho; o que se paga é que quem não liga para coleção tem pouco motivo para persegui-las.
- **Desafios opostos.** Alguns pedem filosofias diferentes, ou crescer sem crescer a equipe, então nenhuma partida leva todas. Os finais ruins são secretos.
- **Nova conquista é dado e um desenho.** O ícone vai em `assets/conquistas/<id>.svg` (regras no [guia visual](docs/guia-visual.md)). A condição é uma linha em `data/achievements/conquistas.json` com condições sobre as métricas de `WorldState.metrics()` (`min`, `max`, `is`), `past` para o que já aconteceu e `streak` para meses seguidos. A regra está em `AchievementSystem`, conferida depois de cada ação e no fechamento do mês.

Medido com o bot, 3 seeds por estilo e 132 meses: o cauteloso termina com 16 a 17, o equilibrado com 15 a 18 e o agressivo com 24 a 26. O bot não publica papers, não libera pesos, não usa Ciência aberta e não liga o laço, então 16 conquistas nunca saíram para ele: a dificuldade delas é estimativa.

**Save versão 25:** saves antigos recebem em silêncio as conquistas que já cumprem.

## Como se joga (Fase 2)

Duas abas novas, **Estratégia** e **Investidores**. Cada decisão tem pelo menos dois caminhos viáveis e nenhuma é de graça:

| Decisão | Ganha | Paga |
|---|---|---|
| Filosofia **Segurança em primeiro lugar** | Governo e público confiam mais, +8 de segurança, mais talento de alinhamento | Pesquisa 10% mais lenta, só lança modelo com segurança 45+, board mais impaciente |
| Filosofia **Ciência aberta** | Talento +30%, papers e ecossistema rendem mais | Receita da API −10%, lançar modelo fechado custa reputação |
| Filosofia **Comercial agressivo** | Receita +15%, pesquisa +5%, board mais paciente | Papers rendem metade, governo e público desconfiam, menos talento |
| Trocar de filosofia | Muda de rumo | Reputação nos três eixos, moral da equipe, 24 meses de carência |
| Ramo exclusivo (ex.: Interpretabilidade x Escala agressiva) | Técnicas fortes do ramo escolhido | O rival fica 1,6x a 2x mais caro, ou fechado de vez (Agentes autônomos x Assistentes supervisionados) |
| Publicar paper | Reputação científica, talento por 12 meses | Rivais usam a técnica 2 meses depois |
| Liberar pesos | Reputação, ecossistema (utilidade no mercado e talento) | Receita da API daquele modelo cai pela metade; governo reage mal se a segurança for baixa |
| Dados da web | Baratos e fartos | Qualidade baixa (capacidade e segurança menores) e processos a partir de 2020 |
| Dados licenciados | Qualidade alta, sem risco | Caros e com cota mensal |
| Dados sintéticos | Baratos, qualidade alta | Exigem um modelo lançado com capacidade 60+ |
| Rodada (Série A a D) | Caixa grande | Diluição, metas do board e, às vezes, vetos |
| IPO | O maior caixa do jogo | Mais diluição e cobrança de crescimento todo trimestre |

Recusar tudo também é caminho: sem filosofia, sem rodadas e sem publicar, o lab segue com o que tem.

## Fornecedoras e contratos

Cinco empresas fictícias vendem compute, armazenamento e processamento de dados. As regras ficam em `SupplierSystem` (`sim/systems/supplier_system.gd`), o conteúdo em `data/suppliers/` e os números em `suppliers` no `balance.json`. `data/compute/nuvem.json` continua sendo a lista de gerações, com o preço de referência.

| Fornecedora | Vende | Ganha | Paga |
| --- | --- | --- | --- |
| Tapajós | Os três serviços | Sem limite de unidades, armazenamento barato | Só o preço de referência |
| Viridia | GPUs | Mais PFLOPS por unidade, meses antes | Cota pequena até a relação crescer |
| Rubra | GPUs | Menor preço por PFLOPS | Chega quase um ano depois |
| Prisma | Os três serviços | Melhor processamento, chips próprios | Multa 30% maior; esfria se você passar de 25% do mercado |
| Vitral | Os três serviços | Créditos na assinatura | Lista mais cara |

- **Modalidades:** avulso (livre, preço do mês), 12 meses (-15%) e 36 meses (-30%), com preço travado. Sair antes custa metade do que falta. Exclusividade tira mais 5%, fecha o serviço para as outras e as esfria. Vencido, o contrato vira avulso: nada desliga.
- **Crises de oferta** (`crises.json`) encarecem o avulso e cortam cotas. Quem tem contrato não sente.
- **Tecnologia:** a data e o desempenho de cada geração, por fornecedora, são sorteados no começo da partida. Armazenamento e processamento melhoram todo janeiro.
- **Armazenamento:** os primeiros 100 bi de tokens comprados cabem no lab. O excedente é cobrado sozinho no avulso da Tapajós.
- **Processamento:** a cada mês leva o volume contratado até a qualidade da fornecedora, da pior fonte para a melhor. Conta por dia, como a cobrança.
- **Relação (0 a 100):** cliente, conta-chave (35), parceiro (60) e estratégico (85) dão desconto, cota e visão dos lançamentos. Parceiro com contrato ativo recebe o benefício próprio dela. Ações: reunião, negociar, caso de sucesso e desenvolver a próxima geração juntos.
- **Telas:** o Compute é um fluxo (`FluxoCompute`): origens à esquerda, a divisão entre treino e API no meio, destinos à direita. Alugar, comprar, dados, contratos, fornecedoras e datacenter abrem em gavetas por cima das origens (`compute_*.gd`), com o fluxo à vista ao lado. `ComputeSystem.split` faz a conta de qualquer divisão, e `ModelSystem.pflops_for_deadline` diz quanto o treino precisa para terminar no prazo mínimo. `SupplierSystem.quote` faz a conta que aparece antes de assinar, e é a mesma da assinatura.
- **Marca e história:** cada empresa tem logo em `assets/fornecedoras/<id>.svg` ([Figma](https://www.figma.com/design/2cu8ieWG5A5Z5Q7as1ERLK)) e história em `lore`, no mesmo JSON. O botão História mostra o texto na aba Fornecedoras. A história explica o porquê das regras, acontece antes de 2017 e não muda nenhum número.
- **Contabilidade:** GPU fica na linha de compute; dados, reuniões e multas, na linha "Fornecedoras".

**Save versão 27:** o aluguel antigo vira avulso da Tapajós, no mesmo preço.


## Arquitetura

### Simulação separada da interface

Toda a regra do jogo mora em classes `RefCounted` dentro de `sim/core`. A classe `Simulation` junta relógio, estado, RNG e dados, e não sabe que existe tela ou autoload. Os autoloads são uma casca fina por cima:

| Autoload | Papel |
|---|---|
| `EventBus` | Sinais entre sistemas. Todo sinal global é declarado ali, com comentário. |
| `GameState` | Dono da `Simulation` atual e do `DataRegistry`. Novo jogo, salvar, carregar. |
| `GameClock` | Chama `SimClock.update(delta)` a cada frame. Pausa e velocidades. |
| `Telemetry` | Abre um CSV por partida e grava uma linha por mês fechado. |

**Por que assim:** os testes e o `tools/simulate.gd` criam uma `Simulation` direto, sem abrir janela, e rodam anos de jogo em milissegundos. Isso é o que permite balancear com 100 seeds.
**Custo:** existe uma camada a mais. Uma tela nunca mexe na `Simulation` sem passar pelo `GameState`, e sinais da simulação são repassados para o `EventBus`.

### Tempo

- Calendário gregoriano real, começando em janeiro de 2017. É o único tempo que a simulação enxerga: um `day_passed` por dia do mês.
- **Dia do campus.** Por cima do calendário, cada mês tem `clock.visible_days_per_month` dias visíveis (3 por padrão, de 1 a 10), com manhã, tarde e noite. A hora (`SimClock.hour()`) é calculada da fração do mês que já passou, então não existe um segundo relógio para sair de sincronia nem para salvar.
- Um dia do campus dura `clock.day_seconds` (120 s) em 1x. `clock_speeds` (1, 4 e 20) divide essa duração: 30 s em 2x, 6 s em 3x. Com 3 dias por mês, o mês leva 6 min, 90 s ou 18 s. A noite (20h às 6h) ocupa só 25% do dia.
- A partida começa e o mês fecha às 6h, ao amanhecer: a equipe precisa desse tempo para vir a pé e se sentar antes da hora.
- `month_passed` é emitido no dia 1 do mês novo; a `Simulation` então roda o tick mensal e emite `month_closed` com as métricas do mês que acabou.
- Se um frame travar, o relógio avança no máximo 31 dias e descarta o resto, em vez de tentar recuperar o atraso de uma vez.

**Por que o dia visível não muda a simulação:** o número de dias por mês muda a duração da partida, e não a dificuldade. O bot, a telemetria e o balanceamento seguem iguais.
**Custo:** um dia do campus cobre cerca de dez dias do calendário. Um prazo de "7 dias" acaba antes do anoitecer, e a pesquisa anda também à noite, com o escritório vazio.

### Rotina das pessoas

`Rotina.agenda()` monta o dia de cada pessoa a partir do id dela e do dia: chegada, duas pausas, almoço em turnos e saída (em crunch, também jantar). A jornada é a do ritmo de trabalho (`people.work_paces`: `start_hour` e `end_hour`). O `Campus` leva a pessoa até a mesa, um móvel, a mesa de um colega ou a rua.

- É só apresentação: não produz, não custa e não entra no save.
- Todo mundo chega e vai embora a pé, em qualquer velocidade. Cada um chega entre 1h antes da entrada e 12 min depois (`Rotina.chegada`): metade é costume da pessoa, metade muda com o dia. A pessoa sai de casa antes dessa hora, conforme a distância até a mesa, e aperta o passo se precisar (`PRESSA`). A ordem na porta também muda a cada dia. Em 2x e 3x o relógio corre mais que as pernas: a equipe se senta mais tarde, sem efeito na produção.
- Uma partida aberta antes do expediente começa com o escritório vazio. Aberta no meio do dia, com cada um no seu lugar.
- A mochila vai nas costas e fica ao lado da cadeira. Quem não tem mesa segue com ela. Quem entra acena para quem está perto da porta.
- Copa, sofá e mesa de reunião servem refeição. Sem vaga livre, a pessoa almoça fora. Se não dá tempo de ir e voltar, come na mesa; o café, ela pula.
- Quem toma café na copa volta para a mesa com a caneca na mão.
- Na pausa tudo congela: pessoas, gestos e luz. Só a câmera e a construção respondem. Quem é contratado ou muda de mesa com o jogo parado aparece direto no lugar.
- Braços e pernas mexem no `peca.gdshader`, pela marca de membro no segundo UV da malha. MultiMesh não aceita esqueleto.
- Com 150 pessoas, a rotina custa em média 1,3 ms de script por quadro, contra 0,6 ms de quando a maioria saltava (medido sem placa de vídeo, num servidor).
- As lâmpadas acendem à noite só enquanto houver alguém dentro. São cor somada no shader, sem luz extra para a placa de vídeo.

### Pensamentos

`MoodSystem.reasons()` lista o que afeta cada pessoa: as parcelas do alvo de moral (`PeopleSystem.morale_parts`, as mesmas que `tick_month` soma) e o que a mesa, a sala e o ruído fazem com a produção dela. Um dos motivos com peso de `people.thought_min_weight` ou mais vira o balão, com mais chance para o mais forte.

- De longe, o balão mostra só o símbolo. De perto, ou com a pessoa sob o cursor ou selecionada, mostra a frase e o número.
- Contorno verde com seta para cima ajuda; vermelho com seta para baixo atrapalha.
- No máximo 7 balões por vez (`Pensamentos.MAX`), por 6 segundos. O balão some se o motivo acabar antes.
- Frases em `data/people/pensamentos.json`. Motivo novo em `morale_parts` precisa de uma entrada lá: `test_pensamentos.gd` cobra.
- Candidatos e o fundador não pensam, porque não têm moral.

**Custo:** um ponto de moral e um ponto percentual de produção pesam igual na escolha do assunto. É simples de ler, mas não mede qual dos dois custa mais ao lab.

### Dados em JSON

Cada arquivo em `data/` tem um `type`:

```json
{"type": "tech", "items": [{"id": "attention", "name": "...", "category": "...",
  "research_cost": 100, "unlock_year": 2017, "requires": []}]}

{"type": "config", "id": "balance", "values": {"start_cash": 5000000}}
```

O `DataRegistry` valida campos obrigatórios e tipos (o esquema está em `SCHEMAS`), detecta ids duplicados, pré-requisitos inexistentes e ciclos na árvore de tecnologia. Erros não derrubam o jogo: ficam numa lista e aparecem como aviso na abertura do jogo.

**Por que JSON e não `.tres`:** abre o jogo para mods, dá para gerar e revisar dados em Python e o diff no Git é legível.
**Custo:** não há editor visual no Godot nem checagem de tipo em tempo de edição. A validação no carregamento compensa parte disso.
**Pontos de atenção:**
- No Godot, todo número de JSON chega como `float`. Converta com `int()` ao ler campos inteiros.
- Campos extras são aceitos (compatibilidade para frente). Um erro de digitação num campo opcional passa calado.
- O carregamento com `allow_override = true` já existe para os mods da Fase 3: um id repetido substitui o anterior.

### Glossário e explicações na interface

Os termos do jogo (compute, PF-dias, MoE, contexto longo, diluição, board, runway, holofote...) estão em `data/glossary/glossario.json`, tipo `glossary_term`. Cada verbete tem `term`, `category` e `short` (o tooltip), e opcionalmente `long`, `formula`, `gains`, `pays`, `aliases`, `related`, `tab` e `tech`.

Na interface, `Glossary` (em `ui/glossary.gd`) liga um rótulo a um termo:

```gdscript
grid.add_child(Glossary.label("Alinhamento", "alinhamento"))      # rótulo + "?"
var box := Glossary.title(UIKit.card("Board"), "board")            # "?" no título do card
kpis.add_child(Glossary.kpi(UIKit.kpi("Valuation", ...), "valuation"))
Glossary.attach(botao, "pesos_abertos")                            # só tooltip
```

Passar o mouse mostra o resumo; clicar no "?" abre o verbete completo na aba Glossário, que tem busca (sem acento) e categorias.

- **Números sempre atuais:** nos textos, `{cfg:market.price_elasticity}` vira o valor do balanceamento da partida e `{pct:caminho}` vira porcentagem (caminhos de `estrategia.json` começam com `strategy.`). Um caminho errado aparece como "?" e quebra um teste.
- **Técnicas:** um verbete com `tech` mostra os efeitos tirados do próprio dado da técnica, então não há número de efeito escrito à mão.
- **Testes** (`tests/unit/test_glossario.gd`): categoria fora da lista, termo relacionado ou técnica inexistente, caminho de config inválido e id usado na interface que não existe no JSON.

**Por que em dados:** dá para corrigir uma explicação sem mexer em código, e um mod ou tradução troca só o JSON.
**Custo:** a prosa (o que não é número) ainda pode ficar para trás quando uma mecânica muda. Ao mudar uma regra, procure o termo no glossário.
**Pontos de atenção:**
- Tooltip só existe com mouse. Por isso todo termo importante também tem o "?" clicável e a aba Glossário.
- O tooltip padrão do Godot não quebra linha; `Glossary.wrap_text` quebra em 64 caracteres.
- Na janela da rodada seed os termos só têm tooltip, sem "?", porque a janela cobre as abas.

### Aleatoriedade com seed

`SeededRng` tem uma seed por partida (0 a 2^31-1) e um stream independente por sistema: `sim.rng.stream("market").randf()`.

**Por que streams:** com um gerador só, adicionar uma chamada aleatória no sistema de pessoas mudaria todos os sorteios do mercado, e a mesma seed deixaria de reproduzir a mesma partida.
**Regra:** nunca use `randi()`/`randf()` globais na simulação. Sempre um stream nomeado.
**Detalhe técnico:** o estado do RNG é um inteiro de 64 bits e o JSON guarda números como double (53 bits). Por isso o estado vai para o save como texto.

### Save

- JSON com `save_version`, `game_version` e data. Fica em `user://saves/<slot>.json`, com três espaços (`slot1` a `slot3`). `SaveSystem.peek` lê o resumo que o menu mostra.
- Gravação atômica: escreve num `.tmp` e só depois troca. O save anterior vira `.bak`.
- Ao mudar o formato, suba `SaveSystem.CURRENT_SAVE_VERSION` e adicione o passo em `_migrate_step()`. Saves de versão mais nova que a suportada são recusados com mensagem clara.
- Um teste garante que salvar no meio e continuar (com o bot jogando) dá o mesmo resultado que nunca ter salvo: textos, inteiros e decisões idênticos, floats iguais até 1e-9.
- **Ponto de atenção:** o `String.to_float` do Godot 4.6 não arredonda certo, e cerca de 27% dos doubles voltam do JSON com 1 ulp de diferença, mesmo com `full_precision`. Na prática não muda nenhuma decisão, mas o save não é bit a bit idêntico. Se isso virar problema (replays, multiplayer), a saída é gravar floats como texto hexadecimal.
- Save da Fase 0 (versão 1) abre na Fase 1 como uma partida sem rodada seed captada.

### Telemetria

Um CSV por partida, uma linha por mês de jogo:

```
run_id,seed,game_version,from_save,month_index,month,cash,monthly_fixed_costs,compute_pflops,market_share,capability_score,safety_score
```

- No jogo, os arquivos vão para `user://telemetry` (Linux: `~/.local/share/godot/app_userdata/SingulArity/telemetry`). O botão "Abrir pasta da telemetria" abre essa pasta.
- `run_id` e `seed` se repetem em toda linha, então dá para juntar centenas de arquivos com `pd.concat` ou `read_csv_auto('pasta/*.csv')` no DuckDB, sem join.
- Separador decimal é ponto. Para abrir no Excel em português, importe indicando o ponto como decimal.
- As colunas são fixadas pela primeira linha. Para adicionar uma métrica, inclua em `WorldState.metrics()`; partidas antigas terão um CSV sem a coluna nova.
- Colunas da Fase 1, depois das seis originais: `revenue`, `costs`, `net_income`, `headcount`, `avg_morale`, `research_points`, `techs_researched`, `models_launched`, `tokens_served_m`, `api_price`, `founder_equity`, `game_over`. `capability_score` e `safety_score` são do modelo que está na API.

### Sistemas da Fase 1

Cada sistema é uma classe com funções estáticas que recebem a `Simulation` (ex.: `PeopleSystem.hire(sim, id)`). A interface chama as ações pelos métodos da `Simulation` (`sim.hire()`, `sim.start_training()`...), que devolvem `""` ou a mensagem de erro e emitem `changed`.

**Por que funções estáticas:** um sistema que guardasse referência para a `Simulation` criaria um ciclo de `RefCounted`, que o Godot não libera sozinho. Também deixa cada regra testável isolada.
**Custo:** não há estado privado por sistema; tudo mora no `WorldState`.

Entidades (funcionários, clusters, modelos, linhas da DRE) são `Dictionary`, como linhas de uma tabela. O save vira cópia direta e a migração de versão é mexer em chaves. O custo é perder checagem de tipo no compilador; cada entidade tem um construtor único no sistema dono e os testes comparam o estado inteiro antes e depois do save.

Ordem do fechamento do mês: mercado do mês que acabou, DRE e caixa, moral e candidatos, e só então os rivais lançam (valendo para o mês novo). Pesquisa, treino e custos de salário e compute andam por dia.

### Fórmulas principais

Todos os pesos estão em `data/config/balance.json`.

- **Capacidade** = (base + 20·log10(params/0,1 + 1) + 6·log2(orçamento × (1 − alinhamento)) + bônus das técnicas) × qualidade da equipe de treino (0,8 a 1,2). O mesmo cálculo vale para os rivais, então o leaderboard é comparável.
- **Segurança** = base + técnicas + 0,25 × habilidade média de segurança da equipe + 100 × fração de alinhamento (limite 100).
- **Prazo do treino** = PF-dias necessários ÷ (PFLOPS de treino × eficiência da equipe × bônus de infraestrutura).
- **Demanda** = logit multinomial com uma "opção de fora" (não usar LLM): utilidade = 0,05·capacidade + 0,01·segurança − 1,2·ln(preço/preço de referência) + bônus da equipe de produto. A fatia de cada lab anda 50% do caminho até o alvo a cada mês. Quando o jogador perde fatia, anda 65%, vezes o nível de atendimento.
- **Capacidade de atendimento** = PFLOPS de inferência × 1,3 milhão de M tokens ÷ custo de inferência do modelo. O que passa disso não é atendido.

**Pontos de atenção:**
- Da demanda que o jogador não atende, 60% vai para os rivais e o resto some (ver "Dinheiro que aperta").
- Rivais não têm caixa próprio na Fase 1: lançam por calendário (intervalo do JSON com variação sorteada) e não reagem ao jogador.
- Benchmarks saturam: `100 × (1 − e^(−capacidade/dificuldade))` mais um ruído fixo por modelo. Testes difíceis aparecem com os anos.

### Bot e balanceamento

`AutoPlayer` (em `sim/ai`) joga usando só as ações públicas, em três estilos: cauteloso, equilibrado e agressivo. Serve de teste de integração e gera telemetria para balancear. Resultado com 8 seeds e 96 meses (jan/2017 a dez/2024) no balance atual:

| Estilo | Sobreviveram | Observação |
|---|---|---|
| cauteloso | 7 de 8 | Share baixo (3 a 6%), caixa positivo |
| equilibrado | 3 de 8 | Share maior (8 a 20%), quebras em 2023-24 |
| agressivo | 0 de 8 | Share de até 26%, mas gasta mais do que fatura |

Leitura: o jogo pune quem escala compute mais rápido do que a receita, que é o dilema pretendido. Mas o bot é ingênuo (aluga até o limite de queima e não prevê lançamentos rivais), então esses números medem o bot tanto quanto o jogo. A rodada de balanceamento guiada por telemetria está na Fase 3.

### Sistemas da Fase 2

Seguem o mesmo padrão da Fase 1 (funções estáticas sobre a `Simulation`, estado no `WorldState`) e moram em `sim/systems/`: `ReputationSystem`, `IdentitySystem`, `OpennessSystem`, `DataSystem` e `InvestorSystem`. Os números ficam em `data/strategy/estrategia.json`, que entra em `sim.cfg.strategy`; por isso os overrides de teste e do `simulate.gd` também alcançam ele (`--set=strategy.investors.revenue_multiple:8`).

Onde a Fase 2 toca a Fase 1:

- **Pesquisa:** custo de cada técnica = base × filosofia × atraso de ramo (`ResearchSystem.cost_of`). Status novo `LOCKED_BRANCH`. Velocidade × filosofia. (A etapa de pesquisa em profundidade, mais abaixo, acrescenta áreas, incerteza e o multiplicador de custo.)
- **Modelos:** capacidade prevista × fator de dados (0,85 a 1,15); segurança + qualidade dos dados + filosofia. Só para o jogador.
- **Lançamento:** pode sair com pesos abertos (`launch_model(id, true)`); a filosofia pode barrar ou cobrar.
- **Mercado:** utilidade do jogador + reputação pública + ecossistema; receita × pesos abertos × filosofia.
- **Pessoas:** chance de candidato estrela × reputação científica × filosofia × (papers recentes + ecossistema).
- **Rivais:** técnicas publicadas pelo jogador chegam antes. Cada rival segue até dois ramos exclusivos (ver "Rivais com personalidade").
- **DRE:** linhas novas "Dados de treino" e "Processos e acordos".
- **Fim de jogo:** além da falência, o board pode afastar o CEO se a pressão chegar a 100 e o fundador tiver menos de 50%.

Decisões e trade-offs:

- **Reputação volta para 50 aos poucos (2% da distância por mês).** Sem isso, uma boa ação em 2018 valeria para sempre. Custo: quem quer ficar no topo precisa repetir boas ações.
- **Filosofia multiplica só ganhos de reputação.** Se multiplicasse perdas também, a filosofia viraria escudo ou armadilha dupla.
- **Ramo escolhido no primeiro ponto de pesquisa, não ao entrar na fila.** A fila é planejamento e pode mudar; gastar pontos é compromisso. O tooltip da árvore avisa antes.
- **Dados não são consumidos pelo treino.** O mesmo corpus serve vários modelos, como na prática. A decisão fica em quanto e de onde, sem microgestão. O fator usa a regra de Chinchilla (20 tokens por parâmetro) para cobertura.
- **Valuation por fórmula simples** (receita anualizada × 6 + capacidade × $100 mil). O jogador entende o que move o número. Custo: não reage a hype nem a ciclos de mercado; isso entra com os eventos do mundo.
- **Maioria protege o fundador.** Diluir traz caixa e tira controle: é o trade-off central dos investidores. Com mais de 50%, o board pressiona e trava ações, mas não te afasta.
- **Vetos podem ser ignorados**, com custo em pressão do board. Proibir de vez tiraria a escolha do jogador.

Colunas novas na telemetria: `rep_public`, `rep_scientific`, `rep_government`, `philosophy`, `ecosystem`, `papers`, `open_models`, `data_btokens_bought`, `lawsuits`, `valuation`, `board_pressure`, `is_public`.

O bot ganhou o básico da Fase 2: filosofia por estilo (cauteloso: segurança; agressivo: comercial; equilibrado: nenhuma), compra de dados da fonte mais barata até cobrir o maior modelo viável, toda rodada que abrir e IPO. Com 8 seeds e 96 meses:

| Estilo | Sobreviveram | Fins |
|---|---|---|
| cauteloso | 6 de 8 | 2 falências |
| equilibrado | 3 de 8 | 3 afastamentos pelo board, 2 falências |
| agressivo | 1 de 8 | 7 falências |

**Pontos de atenção:**
- O bot aceita toda rodada e ignora as metas do board, por isso é afastado: isso mede o bot, não só o jogo. Ele também compra só a fonte mais barata (web) e acumula processos.
- As rodadas trazem muito caixa perto da economia da Fase 1 (uma Série A típica fica entre $10 mi e $20 mi). A rodada de balanceamento é da Fase 3.
- Saves da Fase 1 carregam sem migração: os campos novos começam no padrão e a reputação é iniciada no load.

### Rivais com personalidade

Os rivais deixaram de ser um calendário. Cada um tem um **arquétipo** (`data/rivals/arquetipos.json`) que decide como age, e a lógica mora em `RivalSystem`. Os números de balance ficam em `strategy.rivals` (`data/strategy/estrategia.json`).

| Arquétipo | Labs | Como age |
|---|---|---|
| Big tech | Helix Dynamics, Sable Systems (entra em 2023) | A matriz cobre o caixa, nunca quebra. Reage devagar a preço, antecipa lançamento com orçamento 1,5x. |
| Startup agressiva | Vanta Labs, Kairo AI (entra em 2019) | Vive de rodadas, corta preço quando você ganha mercado, corre para lançar quando você passa à frente. Pode quebrar. |
| Pesquisa aberta | Open Meridian | Publica papers (a técnica fica 30% mais barata para você) e lança com pesos abertos. Não reage a lançamentos. |
| Lab de segurança | Aegis Research (entra em 2020) | Lançamentos raros e seguros, preço premium, papers de vez em quando. |

- **Economia própria:** caixa += receita do mercado − gasto mensal (piso que cresce 45% ao ano + parte da receita reinvestida) − custo de treino de cada lançamento. Sem caixa para treinar, o rival treina um tamanho menor ou adia.
- **Rodadas e falência:** com menos de 6 meses de caixa, startups tentam rodada (chance maior com mais share). Três meses seguidos no negativo: o lab quebra, sai do mercado e os clientes dele migram.
- **Reação a preço:** se você cobra menos que o rival e tem mais share, ele anda parte do caminho até o seu preço por mês, sem passar de 50% do preço de referência. Sem pressão, volta devagar ao preço do arquétipo.
- **Reação a lançamento:** quando você lança um modelo melhor que o melhor dele, quem reage antecipa o próximo lançamento em 2 a 3 meses.
- **Ramos exclusivos:** até dois por rival, pela preferência do arquétipo, com 12 meses a mais de atraso nas técnicas de ramo.
- A aba **Mercado** mostra cada lab com perfil, situação (caixa folgado, ok, apertado, bancado pela matriz, quebrou ou data de entrada), modelos lançados e ramos. O caixa exato fica escondido de propósito: saber o que o rival tem é a etapa de inteligência sobre rivais.

Decisões e trade-offs:

- **Receita do rival vem da mesma fórmula de mercado do jogador.** Assim preço e qualidade valem igual para todos. Custo: a força dos rivais depende do balance de `burn_base`, `reinvest` e `start_cash`.
- **Big tech nunca quebra.** É o papel dela: pressão constante. Custo: o jogador não tira esses labs do mercado, só as startups.
- **Rivais novos entram por data, não por evento.** Previsível e fácil de ler. Com o plano de ritmo, a entrada passa a depender da maturidade do mercado.

Bot com 8 seeds e 96 meses, antes e depois dos rivais com personalidade:

| Estilo | Antes | Depois | Fins depois |
|---|---|---|---|
| cauteloso | 6 de 8 | 4 de 8 | 4 falências (2023-11 a 2025-01) |
| equilibrado | 3 de 8 | 2 de 8 | 4 falências, 2 afastamentos pelo board |
| agressivo | 1 de 8 | 1 de 8 | 7 falências |

**Ponto de atenção:** mais labs dividem o mesmo mercado, então o share do jogador cai mais rápido de 2023 em diante, e as quebras se concentram entre o fim de 2023 e 2024. Isso já acontecia antes (o bot equilibrado tinha 7% a 19% de share no fim de 2024) e ficou mais forte. O bot também não reage aos rivais: não ajusta preço nem muda de ramo. A correção de fundo é a etapa "Mercado que amadurece e holofote" do [plano de ritmo](docs/plano-ritmo-fase2.md), que muda de onde vem o dinheiro no começo do jogo.

### Mercado que amadurece e holofote

No começo da partida a IA é assunto de laboratório: quase ninguém paga por ela e o prejuízo é normal. Sobrevive quem chama atenção. A lógica mora em `SpotlightSystem`; os números ficam em `strategy.maturity` e `strategy.spotlight`, e os marcos históricos em `data/world/marcos.json`.

- **Maturidade do mercado (0 a 100):** curva por ano (2 em 2017, 52 em 2024, 95 em 2030) mais o bônus de cada marco histórico batido (+3 a +8; +25 somando todos). Multiplica o tamanho do mercado de API de 5% (maturidade 0) a 140% (maturidade 100). Fases na interface: curiosidade acadêmica, primeiros clientes, corrida comercial e mercado maduro.
- **Marcos históricos:** texto coerente, conversa útil, assistente popular, raciocínio em várias etapas e agente útil. Cada um tem data mínima e capacidade mínima. O primeiro lab a lançar um modelo que passa do limiar leva o marco, ganha holofote e puxa a maturidade para todos.
- **Holofote (0 a 100 por lab):** cai 12% por mês. Sobe com paper (+8), lançamento (+5), recorde de capacidade (+14), pesos abertos (+6) e marco (+20 a +35), com retorno decrescente: com 80 de holofote, +10 rende cerca de 4.
- **Fatia de atenção** = holofote do lab ÷ (soma dos labs + 40 de ruído de fundo). Divide um bolo mensal de **bolsas e contratos de pesquisa** ($2,5 mi × (1 − maturidade)^1,5), que aparece na DRE como linha própria. Rivais recebem a parte deles no caixa.
- **Rodadas:** cada rodada abre com receita mínima **ou** holofote mínimo (Série A 25, B 35, C 45, D 55).
- **Valuation:** + holofote × $600 mil, peso que cai para 30% com o mercado maduro.
- **Talento:** chance de candidato estrela × (1 + holofote/100 × 0,6).
- **Board:** a pressão de meta perdida vai de 40% (mercado imaturo) a 100% (maduro).
- **Telemetria:** colunas novas `grants`, `spotlight`, `milestones_won` e `maturity`.
- **Interface:** KPI de holofote no Painel, card "Holofote e maturidade do mercado" na aba Mercado (atenção por lab, de onde veio o seu holofote, marcos), linha de bolsas na DRE e no gráfico de resultado, e o próximo marco em disputa no calendário.

| Decisão | Ganha | Paga |
|---|---|---|
| Publicar paper cedo | Holofote, bolsas, rodada antes de ter receita | Rivais usam a técnica em 2 meses |
| Lançar rápido para bater recorde | Holofote de recorde e chance de levar o marco | Modelo menor, menos tempo de treino e segurança |
| Segurar o lançamento | Modelo melhor depois | O holofote cai 12% por mês enquanto isso |

Decisões e trade-offs:

- **Maturidade híbrida (calendário + marcos).** Só calendário pareceria roteiro; só marcos deixaria partidas diferentes demais e difíceis de balancear. Custo: mais números para calibrar.
- **Holofote separado da reputação.** Reputação é o que pensam de você e muda devagar; holofote é quanto estão olhando agora e some rápido. Custo: mais um número na tela, por isso a aba Mercado mostra de onde ele veio e quanto vai cair.
- **Retorno decrescente e decaimento** seguram a bola de neve de quem brilha cedo.
- **Save versão 3.** Saves antigos carregam com holofote zerado e nenhum marco batido.

Bot com 8 seeds e 96 meses (sobreviventes):

| Estilo | Antes dos rivais | Com rivais | Com holofote |
|---|---|---|---|
| cauteloso | 6 de 8 | 4 de 8 | 6 de 8 |
| equilibrado | 3 de 8 | 2 de 8 | 3 de 8 |
| agressivo | 1 de 8 | 1 de 8 | 1 de 8 |

Com o holofote, a receita de 2017 cai para cerca de 1/10, e as bolsas cobrem o começo (o bot equilibrado recebe perto de $0,9 mi/mês em meados de 2017). As quebras seguem concentradas no segundo semestre de 2024, quando os rivais passam o jogador em capacidade e o share dele cai para 1% a 3%. Isso é do bot, que não acompanha a corrida, e é alvo das próximas etapas (ritmo e pesquisa).

**Pontos de atenção:**
- Papers e pesos abertos rendem muito holofote, então labs fechados dependem de recordes e marcos. Demos e parcerias, que dariam holofote sem abrir nada, ficam para o calendário do mundo.
- Existe um vale entre 2020 e 2021: as bolsas encolhem antes de a receita crescer. É de propósito (quem não construiu tração cai ali), mas pesa no balanço.

### Ritmo base: ciclo de vida do modelo e pausa automática

O relógio continua igual; o que muda é quanto tempo cada etapa leva e quantas decisões aparecem no caminho. Números em `training` (`data/config/balance.json`).

1. **Fundamentos:** o primeiro treino pede Mecanismo de atenção e Tokenização por subpalavras pesquisados (`required_techs`).
2. **Pré-treino:** além do compute, tem prazo mínimo de 150 dias mais 45 por década de parâmetros acima de 100M (100M: 150 dias; 10B: 240; 1T: 330). Compute a mais não encurta esse piso. A spec mostra os dois prazos.
3. **Avaliação (30 dias):** revela a capacidade real, até 8% acima ou abaixo da prevista (stream `training`).
4. **Pronto:** o jogador escolhe entre lançar, fazer red teaming ou anunciar.
   - **Red teaming:** 30 dias por rodada, até 3 rodadas; +8, +4 e +2 de segurança.
   - **Anúncio:** uma vez por modelo, +6 de holofote. Lançar em até 60 dias rende +4; passar disso custa 4 de reputação pública.

| Decisão | Ganha | Paga |
|---|---|---|
| Lançar logo depois da avaliação | Chega antes dos rivais, recorde e marco | Segurança só a do treino |
| Red teaming | Segurança (atende filosofia e governo) | 30 dias por rodada: o holofote cai e os rivais andam |
| Anunciar | Holofote agora e mais no lançamento | Reputação pública se atrasar |

**Pausa automática** (botão "Auto-pausa" na barra do topo, ligada por padrão, salva com a partida): o relógio para quando algo pede decisão. Isso vale para o fim do pré-treino, da avaliação e do red teaming, para marcos históricos, labs novos no mercado, metas do board perdidas e anúncios vencidos. Área de pesquisa que sobe de nível só para o relógio se a fila não tiver mais o que pesquisar. `Simulation.notify(msg, level, pause)` marca esses eventos. Os runs headless (`advance_months`) ignoram a pausa.

Ritmo medido com o bot, 8 seeds e 96 meses, antes e depois desta etapa:

| Medida | Antes | Depois |
|---|---|---|
| Primeiro modelo lançado (equilibrado) | março ou abril de 2017 | setembro ou outubro de 2017 |
| Modelos lançados até o fim de 2019 | 7 a 10 | 3 a 4 |
| Modelos lançados até o fim de 2022 | 10 a 16 | 5 a 9 |
| Sobreviventes (cauteloso / equilibrado / agressivo) | 6 / 3 / 1 | 3 / 5 / 3 |

Com menos modelos, cada lançamento pesa mais, e o holofote cai entre um e outro. O cauteloso perdeu sobreviventes porque paga 30 dias de red teaming em todo modelo. O equilibrado e o agressivo ganharam, porque gastam menos compute em modelos que ficariam pouco tempo no ar. As quebras se dividem entre o vale de 2021-2022 (bolsas encolhendo) e o fim de 2024. Técnicas pesquisadas até 2018 não mudaram (6); os custos de pesquisa sobem na etapa da árvore nova.

**Save versão 4:** modelos de saves antigos ainda não lançados ficam prontos, e um treino em andamento perde o prazo mínimo.

### Dia do lançamento

![Veredito de um lançamento com recorde: logo do lab, raios e confete](docs/img/dia-do-lancamento.png)

Lançar um modelo pela primeira vez para o relógio e abre uma cena em tela cheia, só de interface (`DiaLancamento`). Trocar o modelo da API por um já lançado não abre a cena.

| Ato | O que se mexe |
|---|---|
| Abertura | O papel se abre em círculo sobre o campus, a rede neural liga da esquerda para a direita, a logo salta e o nome do modelo cai letra por letra |
| Testes | Cada benchmark é uma corrida: a logo do lab corre até a nota e, se passa a do melhor rival, ela tomba |
| Ranking | O modelo entra por baixo e troca de lugar com cada rival que passou. Se não passou nenhum, tenta e volta |
| Veredito | Letras caindo e uma onda; em recorde, estreia ou marco, também raios, confete e fanfarra |
| Balanço | O jornal chega girando, os rivais digitam e respondem, e os números sobem |

- **A cena não muda regra nenhuma.** `ModelSystem.launch` aplica os efeitos como antes. `LaunchSystem` tira uma foto do estado antes, compara depois e devolve um relatório, que sai no sinal `Simulation.launched`. Por isso o bot, o save e o balanceamento ficaram iguais.
- **É uma lista de passos com hora marcada.** Clique, Espaço ou Enter vão para o próximo ato; "Pular" ou Esc vão para o balanço. Pular roda os passos que faltam com as animações já no fim (`Tween.custom_step`), então o balanço é sempre o mesmo.
- **Duração:** cerca de 18 segundos em recorde, estreia e marco, e 12 nos outros, que correm 1,5 vez mais rápido.
- **O 3D para enquanto a cena cobre a tela** (`Viewport.disable_3d`), e volta na saída.
- **As falas dos rivais** estão em `data/rivals/reacoes_lancamento.json`, por arquétipo e por humor: `antecipa` (o rival adiantou o próximo modelo por causa do seu), `passou` e `frente`. A data que aparece embaixo da fala é a real.
- **Preferências:** no menu, em Configurações, ficam o volume e a chave que troca a cena por um aviso curto.

| Escolha | Ganha | Paga |
|---|---|---|
| Cena na interface, sem palco no campus | Animação livre, sem peça 3D nem câmera; cabe em qualquer campus | A equipe não aparece comemorando |
| Cena que para o relógio | O lançamento vira o ponto alto do ciclo | Interrompe quem joga rápido; por isso pula por ato, pula tudo e desliga |
| Relatório só de leitura | Balanceamento e saves intactos | A cena não traz decisão nova além do atalho para o preço |
| Falas em JSON, por arquétipo | Texto novo sem mexer em código | Com cerca de 15 lançamentos por partida, elas se repetem |
| Sons gerados por script | Sem licença de terceiros, ajustáveis no código | Timbre mais simples que o de um som gravado |

### Pesquisa em profundidade: áreas, projetos com incerteza e árvore até 2030

Etapa 4 do [plano de ritmo](docs/plano-ritmo-fase2.md). A árvore foi de 28 para 61 técnicas, de 2017 a 2030 (`data/techs/arvore_2030.json`), e ganhou três camadas. Números em `research` (`data/config/balance.json`).

1. **Áreas com nível** (`data/research/areas.json`): arquitetura, treino, dados, alinhamento, eficiência e produto. A `category` de cada técnica é a área dela, e o `DataRegistry` recusa área inexistente. Cada técnica tem um `tier` de 1 a 5. Concluir uma técnica dá à área uma experiência igual ao custo base dela, e a área sobe de nível aos 50, 400, 1.200, 3.000 e 6.000 pontos. Uma técnica de nível N pede a área no nível N−1; se faltar, o status novo é `LOCKED_AREA`.
2. **Projetos com incerteza:** ao chegar no custo, um sorteio (stream `research`) decide o resultado.
   - A chance de dar certo é 1 − risco, mais 4% por nível da área acima do mínimo, mais 12% × a fração dos pontos que vem de gente da área, mais 15% por tentativa que já falhou. Fica entre 40% e 97%.
   - O risco padrão por nível é 5%, 10%, 18%, 26% e 35%, e uma técnica pode ter `risk` próprio.
   - **Se falhar,** metade do progresso fica.
   - **Se der certo,** há 6% de chance de descoberta, mais 10% × a fração da área. A descoberta rende 50% a mais de experiência e +5 de holofote.
3. **Pesquisadores por área:** todo candidato tem uma `research_area` de interesse e rende 50% a mais pesquisando técnicas dela. Uma estrela da área conta como um nível a mais para destravar técnicas.
4. **Custo:** o custo base de cada técnica é o do arquivo × `cost_mult` (2,5). O custo efetivo continua × filosofia × ramo × desconto de paper rival.
5. **Rivais:** técnicas profundas viram conhecimento comum mais devagar. `ResearchSystem.known_by` soma 9 meses por nível acima de 1 ao atraso de cada rival.

| Decisão | Ganha | Paga |
|---|---|---|
| Especializar numa área | Técnicas profundas antes, mais chance de sucesso | As outras áreas ficam no nível baixo e as técnicas delas, travadas |
| Contratar pesquisadores da área do que vem na fila | +50% de pontos e mais chance de sucesso e de descoberta | Candidato da área certa nem sempre aparece no mês |
| Ir atrás de uma técnica profunda cedo | Efeito grande antes dos rivais (que só a conhecem bem depois) | Risco alto: uma falha custa metade do progresso |
| Técnicas baratas de base (agendas, deduplicação, API de completions) | Destravam o nível da área e dão eficiência | Pouca capacidade direta |

**Telas:** a aba Pesquisa tem um card "Áreas de pesquisa" (nível, experiência até o próximo, quem pesquisa ali), a chance de dar certo da pesquisa atual e, na árvore, a área e o nível de cada técnica. O tooltip mostra as chances de sucesso e de descoberta. A aba Pessoas mostra a área de cada pessoa, e o glossário ganhou "Área de pesquisa" e "Projeto de pesquisa".

**Bot:** escolhe a técnica com mais valor por ponto em vez da mais barata. O valor é capacidade + 0,3 × segurança + 10 × ganhos de custo e velocidade. Na árvore maior, a mais barata quase sempre é fraca.

Medido com o bot, 8 seeds e 96 meses, contra a main de antes desta etapa:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 3 / 5 / 3 | 4 / 6 / 5 |
| Técnicas pesquisadas até meados de 2024 (equilibrado) | 12 a 20, de 28 | 15 a 19, de 61 |
| Capacidade média em julho de 2021 (equilibrado) | 87 | 80 |
| Primeiro modelo lançado (equilibrado) | setembro ou outubro de 2017 | outubro ou novembro de 2017 |

**Calibragem:** a primeira versão, com custo 3x e rivais 3 meses por nível, quebrou o bot em todas as partidas (0 / 1 / 2). A pesquisa ficava mais lenta só para o jogador, e os rivais seguiam o calendário. Com custo 2,5x e rivais 9 meses por nível, o mundo inteiro desacelera junto.

**Pontos de atenção:**
- Oito seeds dão muito ruído. A melhora na sobrevivência vem em parte do bot mais esperto, não só do balanço.
- Rivais conhecem todas as técnicas do mundo, com atraso: eles não têm áreas nem incerteza. A inteligência sobre rivais (etapa 7) é onde isso pode ganhar camadas.
- Uma falha de pesquisa não pausa o jogo. Só a subida de nível de área pausa, porque abre decisões novas na fila.

**Save versão 5:** a experiência das áreas é refeita pelas técnicas já pesquisadas (em `Simulation.from_dict`, que tem os dados), e cada pessoa sem área recebe uma.

### Calendário do mundo e eras

Etapa 5 do [plano de ritmo](docs/plano-ritmo-fase2.md). `WorldSystem` (`sim/systems/world_system.gd`) roda no fechamento de cada mês, depois dos investidores. Os dados ficam em `data/world/` e os limites de chance em `world` (`balance.json`). A aba nova **Mundo** reúne tudo isso.

1. **Eras** (`eras.json`): Transformers (2017), Escala (2020), Assistentes (2023) e Agentes (2026).
   - Cada era tem 4 ou 5 metas opcionais (capacidade lançada, papers, fatia de mercado, nível de área, segurança na API, receita, reputação, marcos).
   - Meta cumprida paga na hora: caixa entra na DRE como "Prêmios de metas da era", e holofote ou reputação entram direto.
   - Na virada da era, o jogo pausa com um relatório (metas cumpridas de quantas) e as metas novas começam do zero.
2. **Calendário** (`calendario.json`), com eventos que pedem decisão e pausam o jogo:

   | Evento | Quando | Escolhas |
   |---|---|---|
   | Conferência de pesquisa | Dezembro, desde 2017 | Submeter paper ($30 mil, chance 30% + 0,5% por ponto de reputação científica), mandar a equipe ou não ir |
   | Feira de tecnologia | Junho, desde 2019 | Demo ao vivo ($100 mil, chance 40% + 0,8% por ponto de segurança do modelo na API), estande ou ficar de fora |
   | Audiência de regulação | Setembro, desde 2020 | Defender autorregulação, pedir regras claras ou ficar em silêncio |
   | Cúpula de segurança | Março, a cada 2 anos desde 2023 | Assinar o compromisso ou não |

   - A decisão fica aberta até o fechamento do mês seguinte; depois disso vale a escolha padrão.
   - O custo entra na DRE como "Eventos". Escolhas com chance sorteiam no stream `world`, e a chance fica entre 10% e 95%.
3. **Hype e inverno** (`ciclos.json`): períodos fixos que multiplicam a demanda de API (0,9 a 1,12) e o valuation (0,8 a 1,25). O começo de cada ciclo pausa o jogo e aparece no calendário.

| Decisão | Ganha | Paga |
|---|---|---|
| Perseguir as metas da era | Caixa, holofote e reputação | Desvia dinheiro e foco do que dá receita |
| Submeter paper na conferência | Holofote e reputação científica | $30 mil, e um paper recusado custa reputação |
| Demo pública na feira | Muito holofote e reputação pública | $100 mil; com um modelo inseguro, a demo pode dar errado em público |
| Pedir regras claras na audiência | Reputação nos três eixos | Pressão do board (regras atrasam o produto) |
| Assinar o compromisso de segurança | Governo e público | Pressão do board |
| Captar no hype | Valuation até 25% maior | O hype acaba, e quem gastou contando com ele sofre no inverno |

**Bot:** em cada evento, pega a primeira escolha possível que caiba em uma fatia do caixa. A lista de cada evento começa pelas escolhas mais ativas.

Medido com o bot, 8 seeds e 96 meses, contra a main de antes desta etapa:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 4 / 6 / 5 | 6 / 8 / 6 |
| Metas de era cumpridas até o fim de 2024 (equilibrado) | - | 8 a 11, de 14 |
| Caixa médio em julho de 2023 (equilibrado) | $81 mi | $133 mi |

**Pontos de atenção:**
- O jogo ficou mais fácil para o bot. As recompensas e o holofote dos eventos chegam justamente no vale de 2020-2021. Com hype a 1,4x o caixa subia ainda mais, por isso os ciclos foram suavizados (1,08 a 1,25). O ajuste fino fica para a rodada de balanceamento da Fase 3.
- O bot cumpre muitas metas sem mirar nelas, porque elas acompanham o que ele já faz. Metas que pedem escolhas fora do caminho natural (segurança alta, reputação) são as que ele mais perde.
- Os ciclos são fixos por data, então quem já jogou sabe quando vem o inverno. Ciclos que reagem a marcos e incidentes estão no backlog.
- O paper aceito na conferência não conta como paper publicado (aba Estratégia): ele não entrega a técnica aos rivais.

**Save versão 6:** saves antigos entram na era da data atual, sem decisões abertas nem histórico.

### Histórias inesperadas

`StorySystem` (`sim/systems/story_system.gd`) sorteia situações com gente do lab, rivais e modelos que existem na partida. São 45 em `data/stories/`: 42 sorteadas e 3 que só chegam como continuação de outra. Os prazos, limites e a memória ficam em `stories` (`balance.json`), e o sorteio usa o stream `stories`.

1. **Cena.** A primeira vem entre 100 e 170 dias, e as outras a cada 110 a 200 dias. Só entra no sorteio a história que tem elenco e condições cumpridas, e nenhuma se repete na partida. Não começa com o tutorial ligado nem com outra decisão aberta.
2. **Escolha.** Duas ou três opções, com o que muda na hora e o que está em jogo depois. Sem resposta em 31 dias, vale a opção marcada na tela.
3. **Volta.** Meses depois a escolha acaba bem ou mal, e a tela liga as duas datas. A chance usa o valor **do dia da volta** (moral da pessoa, reputação, relação com o rival...), então dá para melhorá-la até lá. Se alguém do elenco já saiu, a história termina sem consequência.

O custo é calculado em meses de custo fixo, congelado no dia da cena, para pesar igual num lab pequeno e num grande. A moral que uma história dá ou tira é uma lembrança que some em 12 meses.

| Escolha | Ganha | Paga |
|---|---|---|
| Investir na situação (dinheiro ou dias de pesquisa) | Chance de moral, reputação, talento ou caixa meses depois | O custo sai agora, e pode acabar mal |
| Pedir ou cobrar de alguém | Resolve sem dinheiro | Moral da pessoa agora, e em 7 finais ela pode sair do lab |
| Deixar para lá | Nada volta depois em 36 das 45 histórias | Costuma custar um pouco de moral ou de reputação, e a chance de ganhar passa |

Na interface, `ui/historia.gd` mostra a cena e a volta, com o retrato de quem está nelas. Abre sozinha só com a pausa automática ligada; sem ela, a cena espera em "Precisa de você" e a volta fica no log. A aba Mundo lista as abertas, as que ainda vão voltar e as últimas quatro.

**Bot:** escolhe entre as opções que cabem em 10% do caixa, por um hash da história e do estilo.

Medido com o bot, 6 seeds e 156 meses, contra a main de antes:

| Medida | Antes | Depois |
|---|---|---|
| Chegaram ao fim sem ser afastados (cauteloso / equilibrado / agressivo) | 2 / 6 / 6 | 2 / 5 / 6 |
| Caixa final médio, cauteloso | $579 mi | $736 mi |
| Caixa final médio, equilibrado | $17,1 bi | $16,2 bi |
| Caixa final médio, agressivo | $40,5 bi | $39,8 bi |
| Histórias por partida (equilibrado, 3 seeds) | - | 23 a 31 |
| Voltas que acabaram bem (equilibrado, 3 seeds) | - | 27 de 43 |

**Pontos de atenção:**
- O afastamento do equilibrado é da seed 2. As histórias somaram 3 pontos de pressão do board nessa partida, de 100, então o que mudou foi o rumo do sorteio, não uma história pesada. Seis seeds são poucas para separar isso de um efeito pequeno.
- Uma partida mostra pouco mais da metade das histórias. Na segunda já há repetição, e escrever mais é só acrescentar ao JSON.
- O bot decide sem ler a história. Quem escolhe pela chance e cuida da moral deve acertar mais que ele.

**Save versão 32:** saves antigos marcam a primeira história a partir do dia em que são abertos. **Telemetria:** `stories_seen` e `stories_decided`.

### Reputação com memória, limiares e imprensa

Etapa 6 do [plano de ritmo](docs/plano-ritmo-fase2.md). A regra continua em `ReputationSystem`; os limiares ficam em `ThresholdSystem` (`data/strategy/limiares.json`) e as manchetes em `PressSystem` (`data/world/manchetes.json`). Os números estão em `reputation` (`estrategia.json`) e `press` (`balance.json`).

1. **Memória.** Toda chamada a `ReputationSystem.apply(sim, deltas, fonte)` grava a causa em `state.reputation_log` (últimas 60). A aba Estratégia mostra as 3 mais recentes de cada eixo. `ReputationSystem.recent_causes(sim, eixo, n)` é a leitura pronta para qualquer interface.
2. **Assimetria.**
   - Ganho: multiplicado por `1 - valor/100 × 0,5`. Em 80, um +5 vira +3.
   - Perda de 4 pontos ou mais: deixa uma cicatriz de 1,5 vez a perda. O eixo não passa de 100 menos as cicatrizes, que encolhem 0,5 por mês.
3. **Limiares** (com histerese de 3 pontos para não piscar com o desvio mensal):

   | Limiar | Exige | Destrava |
   |---|---|---|
   | Contratos com o governo | Governo 65 | $120 mil por mês na DRE ("Contratos com o governo") |
   | Convite da conferência | Científica 65 | +20 pontos de chance para o paper na conferência |
   | Parceria com editoras | Público 60 | Dados licenciados 20% mais baratos |
   | Investidores de primeira linha | Científica 70 | Valuation 10% maior |

4. **Imprensa.** Lançamentos, recordes, papers, pesos abertos, marcos, processos, eventos do calendário, limiares, troca de filosofia e falências de rivais viram manchete em `state.press` (últimas 30). O tom sobre o jogador segue a reputação pública: simpático a partir de 60, desconfiado abaixo de 35. A aba Mundo mostra as 10 mais recentes.

| Decisão | Ganha | Paga |
|---|---|---|
| Subir um eixo até o limiar | Renda, chance ou desconto permanentes enquanto ficar lá | Cada ponto perto do topo custa mais |
| Arriscar algo que pode dar errado em público | Holofote e reputação se der certo | Uma perda grande deixa cicatriz por meses |
| Manter a imprensa simpática | Manchetes boas a cada lançamento | Não rende nada direto; é o termômetro do público |

Medido com o bot, 8 seeds e 96 meses, contra a main de antes desta etapa:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 6 / 8 / 6 | 6 / 8 / 6 |
| Governo no fim (cauteloso / equilibrado / agressivo) | 66 / 60 / 54 | 59 / 54 / 51 |
| Limiares ativos no fim (média) | - | 0,4 / 0 / 0 |
| Pontos de cicatriz abertos no fim (média) | - | 8 / 8 / 9 |

**Pontos de atenção:**
- O bot quase nunca chega a um limiar: ele não mira reputação. Os limiares são recompensa para quem joga de propósito por um eixo, e o bot não mede isso.
- A reputação pública do bot fica baixa (20 a 30), então a imprensa sobre ele tende a ser desconfiada. Isso já acontecia antes; agora fica visível.
- A reputação é guardada com 4 casas decimais para o save carregar idêntico ao jogo que continuou rodando.
- A interface desta etapa é mínima de propósito: a aba atual vai virar a interface do mundo 3D, que lê os mesmos campos do estado.

**Save versão 7:** saves antigos começam sem memória nem cicatrizes, e os limiares que a reputação já cumpre ligam sem aviso.

### Inteligência e relações com rivais

Etapa 7 do [plano de ritmo](docs/plano-ritmo-fase2.md). `IntelSystem` (`sim/systems/intel_system.gd`) roda no fechamento do mês, logo depois dos rivais. Os números ficam em `intel` e `relations` (`estrategia.json`), e os campos novos moram no estado de cada rival (`intel`, `relation`, `history`, `analysts`, `partner_until`). A aba Mercado ganhou o card "Inteligência e relações".

1. **Inteligência** (0 a 100 por rival). Todo mês anda 35% da distância até um alvo:

   | Fonte | Soma ao alvo |
   |---|---|
   | Base | 10 |
   | Reputação científica acima de 50 | 0,5 por ponto |
   | Cada ex-funcionário do rival na sua equipe | 20 |
   | Analistas ($15 mil por mês por rival) | 30 |
   | Parceria ativa | 25 |

   | Inteligência | Revela |
   |---|---|
   | 25 | Caixa estimado (a faixa estreita com mais inteligência) |
   | 50 | Ramos e quantas técnicas o rival usa |
   | 75 | Mês e capacidade estimada do próximo modelo, com aviso 2 meses antes (pausa o jogo) |

2. **Candidatos de rivais.** 15% dos candidatos vêm de um rival ativo (sorteio no stream `intel`) e pedem 25% a mais de salário. Contratar um deles soma inteligência e piora a relação com o rival.
3. **Relação** (-100 a 100 por rival): -4 quando você passa o melhor modelo dele, -8 quando você leva alguém de lá, +2 por paper seu para labs abertos, +15 numa parceria; volta 5% por mês para 0. Abaixo de -30 o rival fica hostil e reage 1,5x mais ao seu preço; a partir de 30 fica cordial e reage pela metade.
4. **Parceria de pesquisa:** $150 mil, relação mínima 0, uma por vez, 12 meses. Sua pesquisa rende 10% a mais; o parceiro passa a usar as técnicas que você pesquisou.
5. **Histórico:** lançamentos, rodadas, cortes de preço, parcerias, perdas de gente e falência de cada rival (últimos 20).

| Decisão | Ganha | Paga |
|---|---|---|
| Contratar analistas | Caixa e pesquisa do rival, aviso antes do lançamento | $15 mil por mês por rival |
| Contratar gente de um rival | Inteligência sem custo mensal | Salário 25% maior e um rival menos amigável |
| Parceria de pesquisa | Pesquisa 10% mais rápida, relação e inteligência | $150 mil, e o parceiro fica mais forte com as suas técnicas |
| Passar o rival num lançamento | Mercado e holofote | Relação pior, e um rival hostil corta preço mais forte |

Medido com o bot, 8 seeds e 96 meses, contra a main de antes desta etapa:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 6 / 8 / 6 | 6 / 8 / 7 |
| Inteligência média no fim | - | 12 / 12 / 15 |
| Relação média no fim | - | 0 / 0 / -2 |

**Pontos de atenção:**
- O bot não contrata analistas nem propõe parcerias, então os números medem só os efeitos passivos (candidatos de rivais, relação). O agressivo ganhou um sobrevivente, dentro da variação entre seeds.
- A inteligência mostra estimativas, não o número exato: o caixa e a capacidade vêm em faixa, para a informação ter valor sem virar trapaça.
- A parceria fortalece um rival de propósito. Com um lab aberto, as técnicas já vazariam pelos papers; com uma startup, ela pode passar você.

**Save versão 8:** rivais de saves antigos começam com inteligência e relação zeradas e sem histórico.

### Segurança e incidentes

`IncidentSystem` (`sim/systems/incident_system.gd`) roda no fechamento do mês, depois do calendário do mundo. Os tipos ficam em `data/strategy/incidentes.json` e os números em `incidents` (`balance.json`).

1. **Chance por mês** do modelo na API:

   ```
   chance = 12% × ((100 - segurança) / 100)² × exposição
   exposição = 0,5 + maturidade do mercado / 100
   ```

   Com segurança 50 e mercado no meio, dá uns 3% ao mês; com 80, uns 0,5%. Modelos com pesos abertos podem sofrer uso malicioso (3% × falta de segurança × exposição). Depois de um incidente há 6 meses sem outro.
2. **Tipos:** jailbreak (desde 2019), alucinação em público (2018), vazamento de dados de usuários (2021) e uso malicioso dos pesos abertos (2019). Cada um tira reputação na hora, o que pode virar cicatriz.
3. **Resposta:** pausa o jogo e fica aberta até o fechamento do mês seguinte, como os eventos do calendário; sem decisão, vale a padrão (a mais passiva). As respostas usam o formato das escolhas do calendário, mais `offline_months` (API fora do ar, sem receita) e `safety_patch` (segurança a mais no modelo). O custo entra na DRE como "Respostas a incidentes".
4. **Rivais** sofrem incidentes com a mesma fórmula, pela segurança do último modelo: vira manchete e entra no histórico do rival.

| Decisão | Ganha | Paga |
|---|---|---|
| Lançar com pouca segurança | Tempo e compute | Incidentes mais prováveis, com reputação e cicatriz |
| Corrigir e publicar | Segurança no modelo e reputação de volta | Caixa |
| Tirar do ar | Mais segurança e confiança de governo e público | Um mês sem receita da API |
| Minimizar ou esconder | Nada custa agora | Se der errado, a perda de reputação é maior (e no vazamento, multa) |

Medido com o bot, 8 seeds e 96 meses, contra a main de antes deste épico:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 6 / 8 / 7 | 6 / 7 / 7 |
| Incidentes por partida (média) | - | 0,6 / 1,8 / 1,8 |
| Reputação pública no fim | 30 / 21 / 23 | 29 / 20 / 20 |

**Pontos de atenção:**
- O jogo ficou um pouco mais punitivo, como esperado. O equilibrado perdeu a seed 5, que já terminava com só $2 mi no caixa; o caminho mudou e ela quebrou em 2022.
- Incidentes são raros de propósito (1 ou 2 por partida para quem lança com segurança média). Mais que isso viraria ruído e puniria quem não pode pagar red teaming no começo.
- O bot responde com a primeira resposta que cabe no orçamento, que é sempre a que corrige.

**Save versão 9:** saves antigos começam sem incidentes em aberto nem histórico.

### Compute avançado: datacenter próprio, energia e hardware

Até aqui todo compute era alugado na nuvem. Agora o lab pode construir um datacenter e comprar GPUs. As regras ficam em `InfraSystem` (`sim/systems/infra_system.gd`), os números em `data/compute/datacenters.json`, `data/compute/energia.json` e no bloco `infra` de `balance.json`.

| Datacenter | Libera | Preço | Tamanho | Energia | Custo fixo/mês |
|---|---|---|---|---|---|
| Sala de servidores | 2017 | $300 mil | 8 x 6 m | 500 kW | $10 mil |
| Datacenter pequeno | 2019 | $3 mi | 12 x 12 m | 6.000 kW | $60 mil |
| Campus | 2023 | $40 mi | 20 x 24 m | 72.000 kW | $400 mil |

O de 72.000 kW não cabe na rede elétrica do campus: pede um terreno fora (ver "Datacenters fora do campus").

- **Hardware próprio:** cada unidade custa 18 meses do aluguel da mesma GPU e fica presa à sua geração. Por mês, paga só manutenção (15% do aluguel), energia e o fixo do datacenter. Chega de 1 a 4 meses depois da compra (ver "Datacenter montado à mão"). A troca se paga em uns 22 meses, perto do intervalo entre gerações, então comprar é uma aposta: barato por mês, mas o caixa fica preso e a geração seguinte chega.
- **Energia é limite e custo:** cada GPU consome kW (`power_kw` em `nuvem.json`). Racks, refrigeração e rede dividem o limite de cada prédio. O preço sobe 5% ao ano.
- **Contratos de energia:** mercado livre (preço do mês, oscila até 25%), contrato fixo (trava o preço com 10% a mais por 3 anos) ou renovável (30% a mais por 3 anos, dá reputação com público e governo). Contrato com prazo é compromisso: não dá para trocar antes de vencer. No fim do contrato volta ao mercado livre.
- **Contabilidade:** obra e compra são investimento (capex). Saem do caixa no fechamento do mês, mas não entram na DRE de uma vez: o hardware deprecia em linha reta por 4 anos, a partir da chegada. No dia da compra, vender devolve tudo; depois, 85% do preço menos a idade, e 35% a menos a cada geração nova no mercado, com piso de 10%. O runway já desconta o que foi comprado no mês.

| Escolha | Ganha | Paga |
|---|---|---|
| Alugar | Flexibilidade, troca de geração sem perda | Aluguel cheio todo mês |
| Comprar | Custo mensal bem menor | Caixa preso, entrega demorada, hardware que envelhece |
| Contrato fixo ou renovável | Preço previsível (e reputação, no renovável) | Prêmio de 10% ou 30% por 3 anos |

O bot só troca aluguel por hardware, nunca aumenta o parque comprando. Ele constrói quando já aluga 10 ou mais unidades da geração mais nova e o caixa paga a obra, um lote de 10 e ainda guarda 6 meses de gasto. No aperto, vende hardware como último recurso. Esses limites do bot ficam em `infra.bot_*` no `balance.json`.

Medido com o bot, 8 seeds e 96 meses, contra a main de antes deste épico:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 6 / 7 / 7 | 6 / 7 / 8 |
| Caixa no fim, mediana ($ mi) | 3,0 / 13,3 / 4,9 | 3,0 / 12,8 / 11,2 |
| Compute no fim, mediana (PFLOPS) | 1.052 / 3.926 / 3.064 | 1.052 / 3.876 / 5.227 |
| Partidas com hardware próprio | - | 0 / 2 / 8 |

**Pontos de atenção:**
- Quem mais ganha com hardware próprio é quem aluga muito (o agressivo). Para o cauteloso, o aluguel é pequeno e a obra não compensa.
- As primeiras versões do bot quebravam mais (3 sobreviventes no agressivo): ele construía e não enchia o prédio, e o aluguel liberado pela compra era realugado no mesmo mês. Um jogador humano pode cair na mesma armadilha, o que é parte do trade-off.
- Nesta medição, de quando o prédio levava meses para abrir, o bot às vezes construía e não chegava a comprar. O custo é a obra mais o fixo mensal.
- Energia hoje é pequena perto do aluguel. Ela pesa mais no campus e nas gerações mais novas.

**Save versão 10:** saves antigos começam sem datacenter, sem hardware e no mercado livre de energia.

### Datacenter montado à mão

O prédio pronto é um salão vazio com uma grade de 1 m. Em **Construir, aba Datacenter**, o jogador põe racks, refrigeração, rede e transformador. As regras ficam em `RackSystem` (`sim/systems/rack_system.gd`), as peças em `data/compute/pecas_datacenter.json` e os números no bloco `infra` de `balance.json`.

![Montagem do datacenter com a camada de calor](docs/img/datacenter-calor.png)

| Peça | Faz | Paga |
|---|---|---|
| Rack (uma GPU) | Compute | Uma célula, mais um corredor livre na frente |
| Refrigeração a ar | Tira 240 kW dos racks a até 3 células, no máximo 120 kW de cada um | O lugar de um rack e 40 kW |
| Refrigeração líquida (2022) | Tira 1.500 kW, sem limite por rack | $900 mil e 60 kW |
| Switch de treino | Liga 12 racks a até 4 células | O lugar de um rack |
| Transformador (até 3 por prédio) | +15% da energia do prédio | O lugar de quatro racks |

- **Calor:** rack sem refrigeração rende 40%; com parte dela, algo entre 40% e 100%. As gerações B-5 em diante passam de 120 kW, então pedem refrigeração líquida.
- **Rede:** no treino, rack em rede rende 110% e rack solto rende 85%. Na inferência os dois rendem 100%, e a nuvem fica sempre em 100%. Quem só atende clientes não precisa de switch.
- **Fila de entrega:** 4 meses no ano em que a geração sai, 2 no seguinte e 1 depois. Paga na encomenda; até chegar, o rack só reserva lugar e energia.
- **Montar por mim:** arruma os racks em fileiras e compra a refrigeração que falta. Comprar pela aba Compute já faz isso. Não põe switch nem transformador, então treina pior que uma boa planta.
- **Camada de calor:** com a aba aberta, cada rack ganha uma tampa verde (frio), amarela (morno) ou vermelha (quente), com uma, duas ou três barras. Com uma peça na mão, as tampas já mostram o resultado.

Medido com o bot equilibrado, nas mesmas 16 seeds e 96 meses, contra a main de antes. O bot compra já montado e não usa switch:

| Mediana | Antes | Depois |
|---|---|---|
| Sobreviventes | 16 de 16 | 16 de 16 |
| Caixa no fim | $1.407 mi | $1.355 mi |
| Participação de mercado | 18,4% | 20,3% |
| GPUs próprias | 50 | 49 |

Comparando seed com seed, o caixa final muda -0,9% na mediana.

**Pontos de atenção:**
- O switch é barato perto dos racks ($60 mil para 12 racks). Quem treina no próprio datacenter quase sempre vai querer um; o custo de verdade é o lugar na grade.
- Uma compra de GPU recém-lançada passa meses sem render, então a nuvem continua sendo o caminho rápido.
- Calor, rede e compute são recalculados só quando algo muda (ação, chegada de lote, quebra ou queda de energia), e o resultado fica guardado em cada prédio.

**Save versão 26:** cada GPU já comprada ganha um rack, com refrigeração de graça. Se não couber tudo, o lab recebe um datacenter pequeno extra, para ninguém perder hardware. O extra também cobra custo fixo mensal.

#### Falhas, queda de energia e manutenção

![Datacenter com peças quebradas e sem energia da rede](docs/img/datacenter-falhas.png)

| Peça ou plano | Faz | Paga |
|---|---|---|
| Baterias | Seguram metade do prédio no primeiro dia de queda | $150 mil, $2 mil por mês e uma célula |
| Gerador | Segura metade do prédio até a energia voltar; dois seguram tudo | $600 mil, $12 mil por mês e duas células |
| Manutenção enxuta | Custa 20% menos | 50% mais quebras, conserto em 45 dias |
| Manutenção padrão | O ponto de partida | Conserto em 30 dias |
| Manutenção preventiva | 60% menos quebras, conserto em 12 dias | Custa 20% mais |

- **Quebra:** um rack frio e novo tem 1,5% de chance por mês. Sem refrigeração são 4 vezes mais, e cada ano de uso soma 25%. "Consertar hoje" resolve na hora, por mais dinheiro.
- **Efeito em cadeia:** refrigerador parado esquenta os vizinhos, switch parado tira o grupo da rede e a líquida vaza nos racks encostados.
- **Queda de energia:** 4% de chance por mês em cada prédio. Sete em cada dez duram um dia; as outras, de 3 a 6. O que desliga pode queimar, e os clientes da API recebem crédito.
- **Uma falha atrasa um treino, mas nunca o cancela.**

As regras estão em `FaultSystem` (`sim/systems/fault_system.gd`) e os planos em `data/compute/manutencao.json`.

Medido com o bot equilibrado, nas mesmas 16 seeds e 96 meses, contra a main de antes. O bot só aluga (termina no prédio comercial, com 6 dos 8 espaços), não compra gerador e fica no plano padrão:

| Mediana | Antes | Depois |
|---|---|---|
| Sobreviventes | 16 de 16 | 16 de 16 |
| Caixa no fim | $1.286 mi | $1.168 mi |
| Participação de mercado | 19,8% | 18,2% |
| Pessoas | 24 | 23,5 |

Comparando seed com seed, a mediana do caixa final cai 2,0% e a da participação, 18,2%. Cada partida teve de 12 a 47 quebras e de 0 a 3 quedas de energia.

**Pontos de atenção:**
- O bot não testa terreno próprio, gerador nem os outros planos. Os preços deles saíram de conta, não de partida jogada.
- Terreno próprio é só para o escritório. Os dos datacenters são outros (ver abaixo).
- Devolver um espaço perde as luvas, e vender o terreno perde parte da construção: ampliar cedo demais custa caro.

#### Datacenters fora do campus

![Os quatro lugares: polo industrial, serra fria, deserto solar e zona franca do litoral](docs/img/datacenter-lugares.png)

Em **Compute, Datacenter próprio, Lugares e prédios** (sem prédio ainda: Mais GPUs, Compra), o jogador compara os lugares por foto e quatro números, compra o terreno, espera a licença e constrói. "Visitar" leva até lá, e com terreno próprio surge uma barra embaixo da data para trocar de lugar.

![Menu com a foto de cada lugar](docs/img/datacenter-lugares-menu.png)

| Lugar | Terreno e licença | Rede | Ganha | Paga |
|---|---|---|---|---|
| Campus do lab | Grátis, na hora | 13 MW | Nenhum custo extra | Não cabe o prédio de 72 MW |
| Polo industrial | $8 mi, 1 mês | 90 MW | 60% menos quedas de luz | Terreno caro, energia a 110% |
| Serra fria | $4 mi, 3 meses | 160 MW | Energia a 65%; o frio poupa refrigeração e quebra menos | API rende 85%, equipe mais cara |
| Deserto solar | $2 mi, 1 mês | 240 MW | Energia a 40% | Pede quase o dobro de refrigeração, API rende 90%, 50% mais quedas |
| Zona franca do litoral | $3 mi, 2 meses | 120 MW | Obra a 70%, energia a 80%, API cheia | Dobro de quedas e o maior risco de imposto |

- **Clima** multiplica o que cada refrigerador tira e divide a chance de quebra das peças.
- **Chega à API** é a distância até o cliente: só reduz a inferência. O treino rende igual em todo lugar.
- **Imposto novo:** fora do campus, a energia pode encarecer 50% por 12 meses. A chance vai de 5% (polo) a 40% (litoral) por ano, menor com boa reputação no governo e maior com a ruim.
- **Equipe local** custa de $50 mil a $90 mil por mês em cada lugar com prédio.
- **Peças não viajam** entre lugares. Vender o terreno vazio devolve 80%.

As regras estão em `SiteSystem` (`sim/systems/site_system.gd`), os lugares em `data/compute/locais.json` e as fotos saem do próprio jogo com `tools/fotos_lugares.gd`.

Conta do mesmo datacenter pequeno, cheio de B-5, em janeiro de 2024:

| Lugar | Racks | PFLOPS na API | PFLOPS no treino | Energia/mês | Conserto/mês | Fixo/mês |
|---|---|---|---|---|---|---|
| Campus | 38 | 9.500 | 8.075 | $366 mil | $309 mil | $60 mil |
| Polo | 38 | 9.500 | 8.075 | $403 mil | $309 mil | $120 mil |
| Serra | 38 | 8.075 | 8.075 | $238 mil | $221 mil | $150 mil |
| Deserto | 37 | 8.325 | 7.862 | $147 mil | $402 mil | $130 mil |
| Litoral | 37 | 9.250 | 7.862 | $291 mil | $354 mil | $110 mil |

**Pontos de atenção:**
- No prédio pequeno a economia é modesta. Ela cresce com o prédio de 72 MW, que gasta umas 12 vezes mais energia e agora só cabe fora do campus.
- O bot só constrói no campus, então as partidas dele ficaram idênticas e não testam estes preços. Os números saíram da conta acima.
- O que já está pronto no campus continua valendo, mesmo acima da rede nova. O limite só impede construir mais.

**Save versão 30:** saves antigos começam sem terrenos, com todos os datacenters no campus.

### Produtos: chat, contratos enterprise, foco e apps

A API era a única receita. Agora há quatro peças, todas em `ProductSystem` (`sim/systems/product_system.gd`), com números no bloco `products` de `balance.json`, focos em `data/products/focos.json` e clientes em `data/products/clientes.json`. Na interface ficam na aba Produtos (chat e contratos) e na spec do modelo (foco).

- **Chat para consumidor** (a partir de 2019, modelo com capacidade 40+): lançar custa $500 mil e a operação $60 mil por mês. A fatia do público que assina segue uma logística da atratividade:

  `u = base + a·(capacidade − melhor rival) + r·(rep. pública − 50) + h·holofote + apelo do foco − e·ln(preço / $20)`

  Os usuários andam 30% do caminho por mês até o alvo. Cada usuário consome 2 milhões de tokens por mês do compute de inferência.
- **Compute primeiro para produtos:** chat e contratos usam a inferência antes da API (`ProductSystem.api_capacity`). Sem compute para todos, parte dos usuários cancela e os contratos podem cair.
- **Contratos enterprise:** propostas aparecem por sorteio (stream `enterprise`), no máximo 3 abertas, e valem 3 meses. Cada uma exige capacidade e segurança mínimas e, em algumas, um foco. Aceito, o contrato paga todo mês enquanto o modelo na API cumprir, estiver no ar e tiver compute (90% ou mais). Se falhar num fechamento, há multa, perda de reputação pública e fim do contrato. Alguns dão reputação ao concluir.
- **Foco do modelo** (spec do treino): generalista (sem perda), código (−5% de capacidade, +0,25 de utilidade na API, exigido por clientes de software), multimodal (−6%, apelo no chat, exigido por estúdios) e agentes (2023, −8%, os contratos mais caros).
- **Ecossistema de apps:** apps sobre a API crescem com a fatia e com preço abaixo da referência, e somam utilidade da API no logit com retorno decrescente (teto de 0,6).
- **DRE:** a receita passa a ser API + chat + enterprise, com as partes em linhas próprias. Custos de produtos (lançamento, operação do chat, multas) ficam em "Produtos".
- **Leituras para o 3D:** `chat_target`, `reserved_tokens`, `api_capacity`, `served_fraction`, `requirement_gap` e `api_utility`.

| Escolha | Ganha | Paga |
|---|---|---|
| Lançar o chat | Receita recorrente que não depende do preço da API | $500 mil, custo fixo e compute de inferência |
| Assinatura cara | Mais receita por usuário | Menos usuários |
| Aceitar um contrato | Receita alta e previsível, às vezes reputação | Obrigação: trocar de modelo, sair do ar ou faltar compute vira multa |
| Foco especializado | Vantagem na API, no chat ou em contratos exclusivos | De 5% a 8% de capacidade geral |
| API barata | Mais apps, API mais atraente | Menos receita por token |

O bot lança o chat no preço de referência quando tem 10 vezes o custo de lançamento em caixa. Ele aceita contratos que cumpre e que não tomam mais que metade da capacidade, e escolhe o foco pelo estilo: cauteloso generalista, equilibrado código e agressivo agentes.

Medido com o bot, 8 seeds e 96 meses, contra a main com o compute avançado:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 6 / 7 / 8 | 7 / 7 / 7 |
| Receita no fim, mediana ($ mi/mês) | 3,8 / 9,1 / 10,5 | 9,5 / 13,4 / 18,2 |
| Caixa no fim, mediana ($ mi) | 3,0 / 12,8 / 11,2 | 8,2 / 9,3 / 9,1 |
| Parte da receita vinda de produtos (média da partida) | - | 17–31% / 8–22% / 6–17% |
| Pico de usuários do chat (mil) | - | 13–99 / 32–144 / 45–280 |

**Pontos de atenção:**
- O cauteloso é quem mais ganha: a API dele é pequena e os contratos de segurança alta (banco, hospital) combinam com o estilo.
- O caixa do equilibrado e do agressivo caiu um pouco, mesmo com mais receita: eles reinvestem em compute, e duas das perdas foram afastamento pelo board, não falência.
- Os contratos são o produto mais forte para o bot (até 5 ao mesmo tempo). O chat fica entre 30 e 280 mil usuários; dá para subir o peso dele se a ideia for um mercado de consumo maior.

**Save versão 11:** saves antigos começam sem chat, sem contratos e sem apps. Modelos antigos contam como generalistas.

### Equipes: líder, foco, relações e desejos

Regras em `TeamSystem` (`sim/systems/team_system.gd`), números no bloco `teams` de `balance.json` e conteúdo em `data/people/` (`focos_de_equipe.json`, `desejos.json`, `historias.json`). Na interface, a aba Pessoas tem uma ficha por equipe e o card de quem você clica mostra o perfil.

- **Líder:** os colegas produzem até 25% a mais, conforme a nota de liderança, aprendem mais rápido e se entendem melhor. Quem lidera produz 25% a menos. Acima de 4 pessoas, equipe sem líder perde 4% por pessoa a mais (até 20%).
- **Foco:** um por equipe, preso por 60 dias depois da troca. Pesquisa: corrida, método ou fronteira. Treino: prazo, excelência ou segurança. Produto: crescimento ou eficiência. Todas: formação.
- **Relações:** cada par da mesma equipe vai de −100 a 100 e anda 10% por mês até um alvo: afinidade sorteada (±50), personalidade (+30 ou −45), área de interesse em comum (+10), líder (até +12), crunch (−15) e conforto do escritório. A média muda até 10% da produção e 8 pontos de moral. A partir de 45 são grandes parceiros; de −35 para baixo, conflito.
- **Saída de um parceiro:** quem fica perde 8 de moral.
- **Desejo:** realizado, dá +5 de moral para sempre. Depois de 18 meses sem acontecer, −4 até ser realizado.
- **Aprendizado:** cada pessoa ganha perto de 1,4 ponto por ano na habilidade que usa, até 95. O salário de mercado sobe junto e, a partir de 80, chegam propostas de rivais.

| Escolha | Ganha | Paga |
|---|---|---|
| Nomear líder | Produção, moral e aprendizado dos colegas | 25% da produção de quem lidera |
| Trocar o foco | O resultado que você precisa agora | Outro resultado, e 60 dias sem poder trocar |
| Mediar conflito | Relação e afinidade melhores | Um quarto dos dois salários, no máximo a cada 6 meses |
| Separar os dois | Fim do conflito, de graça | Alguém fora da equipe em que rende mais |
| Formação | Aprendizado três vezes mais rápido | 15% da produção, salários maiores e mais propostas de rivais |

Medido com o bot, 36 seeds e 84 meses, contra a main com campus e fundador (medianas no fim, cauteloso / equilibrado / agressivo):

| Medida | Antes | Depois |
|---|---|---|
| Falências em 36 partidas | 0 / 0 / 1 | 0 / 0 / 0 |
| Caixa ($ mi) | 91 / 197 / 239 | 98 / 163 / 252 |
| Moral | 61 / 63 / 68 | 63 / 67 / 72 |
| Capacidade | 106 / 112 / 125 | 105 / 114 / 126 |

**Pontos de atenção:** no equilibrado, a mediana do caixa caiu 17%, mas ele varia muito entre partidas (metade central de $124 a 251 mi antes e de $100 a 256 mi depois). O foco do treino entra na capacidade e na segurança quando o treino começa, e trocar no meio só muda a velocidade. O bot sempre nomeia o mais apto e faz mediação quando pode pagar, então quem ignora as relações deve ver mais conflitos do que ele.

### Projetos e produtos do lab

Regras em `ProjectSystem` (`sim/systems/project_system.gd`), números no bloco `projects` de `balance.json` e conteúdo em `data/products/` (`linhas.json`, `recursos.json`, `projetos_internos.json`). Na interface, a aba Produtos reúne projetos, produtos, chat e contratos.

- **Projeto:** até 4 ao mesmo tempo. Cada um tem alvo, nome, até 3 recursos, ritmo e pessoas. Quem entra sai da produção da equipe até a entrega, mas continua nela para salário, moral e relações. Líderes não entram.
- **Trabalho por dia:** soma das aptidões ÷ 100, com expoente 0,85 pelo tamanho do grupo. A aptidão é 50% engenharia, 30% dados e 20% pesquisa. `ProjectSystem.output_of` é o único lugar que faz essa conta.
- **Qualidade:** `25 + 0,6 × aptidão média de quem trabalhou`, mais o ritmo.
- **Produto:** seis tipos entre 2018 e 2023, cada um com capacidade mínima. Vira assinatura mensal, usa a inferência antes da API e perde metade dos usuários por mês se o modelo não atingir o mínimo.
- **Envelhecimento:** depois de 12 meses sem versão nova, a atração cai todo mês. A versão custa 35% do trabalho original, mais os recursos que entram.
- **Projetos internos:** ferramentas de pesquisa, esteira de treino e bateria de testes, com três níveis permanentes; demonstração pública dá holofote e pode repetir.

| Escolha | Ganha | Paga |
|---|---|---|
| Pôr alguém num projeto | Produto, versão ou melhoria permanente | O que a pessoa produziria na equipe |
| Ritmo rápido | 25% menos trabalho | 12 pontos de qualidade |
| Ritmo caprichado | 10 pontos de qualidade | 35% mais trabalho |
| Mais recursos | Público, preço ou consumo melhores | Trabalho extra e a perda própria de cada recurso |
| Versão nova | Qualidade renovada e fim do envelhecimento | Gente ocupada em algo que já existe |
| Encerrar um produto | Compute e custo fixo de volta | A receita e 1 ponto de reputação pública |

Medido com o bot, 36 seeds e 84 meses, contra a main com equipes (medianas no fim, cauteloso / equilibrado / agressivo):

| Medida | Antes | Depois |
|---|---|---|
| Falências em 36 partidas | 0 / 0 / 0 | 0 / 0 / 0 |
| Caixa ($ mi) | 98 / 163 / 252 | 99 / 166 / 296 |
| Receita de produtos no último mês, com chat e contratos ($ mi) | 2,8 / 2,7 / 4,6 | 3,1 / 4,4 / 8,4 |
| Capacidade | 105 / 114 / 126 | 105 / 116 / 129 |
| Moral | 63 / 67 / 72 | 63 / 67 / 71 |
| Produtos no ar | - | 2 / 5 / 5 |
| Projetos entregues | - | 3 / 7 / 10 |

**Pontos de atenção:** o agressivo ganha mais porque tem gente sobrando para projetos, e parte da diferença vem de o bot contratar mais (18 para 21 pessoas). O caixa varia muito entre partidas, então a diferença do cauteloso e do equilibrado é ruído. A pesquisa continua em uma técnica por vez: o paralelo vale para projetos.

**Save versão 16:** saves antigos abrem sem projetos nem produtos próprios.

### Modelos que trabalham no lab: copiloto e estagiário

Regras em `AutomationSystem` (`sim/systems/automation_system.gd`), números no bloco `automation` de `balance.json` e fases em `data/automation/fases.json`. É a primeira entrega da substituição gradual das equipes; as fases seguintes estão no [backlog](docs/backlog.md).

O jogador escolhe na aba Pessoas o **modelo da casa** (qualquer um já avaliado, lançado ou não) e a **autonomia** de cada equipe. Na aba Compute, reserva a fatia de **compute interno**, que sai antes da divisão entre treino e inferência.

| Fase | Técnica | Capacidade mínima (treino / produto / pesquisa) | Parte do modelo | Velocidade | Produção |
|---|---|---|---|---|---|
| Copiloto | `tool_use` | 100 / 105 / 110 | 25% | 3x | 1,2x |
| Estagiário | `code_assistants` | 130 / 135 / 140 | 50% | 6x | 1,71x |

- **Produção:** `1 ÷ ((1 − parte) + parte ÷ velocidade)`, a lei de Amdahl. A parte humana limita a equipe: com metade delegada, nenhum modelo passa de 2x.
- **Velocidade:** cresce com a capacidade acima do mínimo, até 1,5x. O foco em código rende mais 30% no treino e 15% no produto.
- **Adaptação:** a parte delegada sobe 10 pontos por mês e cai na hora se faltar compute ou se o modelo piorar.
- **Compute pedido:** pessoas × tokens da fase × custo de inferência do modelo da casa.
- **Erros:** até 3 pontos no copiloto e 12 no estagiário, vezes `1 − segurança ÷ 100`. Na pesquisa tiram chance de sucesso, no treino tiram segurança do modelo novo e no produto tiram aptidão nos projetos.

| Escolha | Ganha | Paga |
|---|---|---|
| Copiloto | 20% mais produção e 1 ponto de moral | Compute interno, erros pequenos e 10% menos aprendizado |
| Estagiário | 71% mais produção | Quatro vezes os tokens, erros maiores, 40% menos aprendizado e 3 pontos de moral |
| Usar o modelo mais capaz | Fases mais cedo e mais velocidade | Custo de inferência maior, logo mais compute |
| Reservar compute interno | Autonomia por inteiro | Treino mais lento e menos tokens vendidos |

**Por que o multiplicador vem depois dos tetos de treino e de produto:** equipes grandes já batem no teto, então dentro dele o modelo não mudaria nada.

Medido com o bot, 36 seeds e até 120 meses, contra a main com projetos (medianas em dezembro de 2023, cauteloso / equilibrado / agressivo):

| Medida | Antes | Depois |
|---|---|---|
| Caixa ($ mi) | 99 / 166 / 296 | 99 / 166 / 297 |
| Capacidade | 105 / 116 / 129 | 105 / 116 / 129 |
| Pontos de pesquisa no mês | 129 / 271 / 1134 | 129 / 271 / 1337 |
| Moral | 63 / 67 / 71 | 63 / 67 / 72 |
| Duração da partida (meses) | 109 / 102 / 105 | 109 / 102 / 107 |
| Partidas que chegam aos 120 meses | 6 / 0 / 3 | 6 / 0 / 2 |
| Partidas que usam a autonomia em algum momento | - | 0% / 8% / 97% |

**Pontos de atenção:**
- O efeito na economia ainda é pequeno. O bot cauteloso nunca usa, o equilibrado quase nunca, e só o agressivo mostra diferença. O pedido de compute dele fica perto de 1% a 2% do total.
- A maioria das partidas do bot acaba entre 2025 e 2026, antes de as fases avançadas fazerem sentido.
- O bot limita o compute interno a 8% do total, então os números não medem quem aposta tudo na automação.

**Save versão 17:** saves antigos abrem com todas as equipes só com gente e sem compute interno.

### Fim de jogo que se sustenta

Antes desta etapa, a maioria das partidas do bot acabava entre 2025 e 2026. A causa principal era o próprio bot, e o resto era falta de conteúdo depois de 2024:

- **Compute parado:** o treino tem prazo mínimo, e o bot mantinha todo o parque alugado depois de o compute do treino acabar. Agora ele aluga o que a API e o treino pedem, devolve a sobra e troca GPUs velhas pela geração nova.
- **Modelo caro de servir:** o bot treinava o maior modelo possível, mesmo que servir custasse mais que o preço da API. Agora servir precisa custar no máximo 60% do preço. O bot também não cancela mais um treino já pago e aumenta a pesquisa com a receita.
- **GPUs até 2030:** três gerações novas (2026, 2028 e 2030). Cada uma custa cerca de 37% menos por PFLOPS que a anterior.
- **Mercado que amadurece:** a demanda cresce 2,3x ao ano até 2024. Depois, cada ano rende 70% do crescimento do anterior (`MarketSystem.growth_years`).
- **Metas do board:** metas de receita e o crescimento trimestral esperado encolhem no mesmo ritmo (`MarketSystem.growth_pace`). O nome da meta mostra o valor real.

| Escolha | Ganha | Paga |
|---|---|---|
| Alugar só o que usa | Margem alta e caixa para a próxima geração | Fila na API se a demanda subir de repente |
| Modelo maior que o mercado paga | Capacidade e holofote | Prejuízo em cada token servido |
| Esperar a próxima GPU | Compute mais barato | Meses atrás dos rivais |

Medido com o bot até dezembro de 2030 (168 meses), 12 seeds por estilo. "Antes" são 36 seeds de até 120 meses (cauteloso / equilibrado / agressivo):

| Medida | Antes | Só o bot novo | Bot e jogo novos |
|---|---|---|---|
| Partidas que chegam ao fim | 17% / 3% / 6% (aos 120 meses) | 50% / 100% / 100% | 50% / 67% / 58% |
| Receita no último mês ($ mi) | - | 699 / 18.515 / 27.551 | 48 / 687 / 868 |
| Caixa no fim ($ bi) | - | 6,7 / 158 / 259 | 1,4 / 18 / 42 |

Receita e caixa são medianas das partidas que chegaram ao fim.

**Pontos de atenção:**
- Sem a desaceleração, a receita chegava a $27 bi por mês. Com ela, quem joga bem ainda termina muito rico, e dinheiro deixa de ser a restrição no fim. O freio das próximas fases precisa ser compute, segurança e controle.
- Nas 36 partidas novas não houve falência. As 15 derrotas são do board, que afasta o fundador sem maioria quando a receita para de crescer. O bot ignora esse risco; o jogador recebe avisos nas pressões 50 e 75.
- As tabelas de balanceamento das etapas anteriores foram medidas com o bot antigo e não se comparam com esta.

### Equipe mista e equipe de Segurança

Regras em `AuditSystem` (`sim/systems/audit_system.gd`), números no bloco `audit` de `balance.json`, incidentes em `data/strategy/incidentes.json` (`source` "internal"). É a terceira entrega da substituição gradual das equipes.

- **Equipe mista:** nova fase de autonomia, com `computer_use` e capacidade 160 / 165 / 170 (treino / produto / pesquisa). O modelo faz 75% do trabalho a 10x, e a produção chega a 3,1x.
- **Equipe de Segurança:** quarta equipe, sem autonomia. Confere o trabalho dos modelos conforme habilidade de segurança, moral e cultura. Revisão completa corta os erros pela metade e reforça o red teaming em até 50%.
- **Lacuna de segurança:** trabalho de equipe mista que ninguém confere afasta a segurança real da medida. Modelo novo nasce com a lacuna do lab mais parte da lacuna do modelo da casa, em proporção ao que o treino delegou.
- **O que o jogador vê:** uma faixa, como "65 a 80". O mercado usa a nota medida; os incidentes usam a real. Avaliação com lacuna grande avisa que os testes "saíram bons demais".
- **Auditoria:** a equipe descobre a segurança real de um modelo e corrige metade da lacuna.
- **Incidentes internos:** agentes que mudam os próprios testes ou abrem acessos. Respostas trocam caixa, autonomia ou risco.
- **Rivais:** cada arquétipo automatiza com o próprio atraso e a própria revisão (`automation_lag_months`, `automation_review`). Ganham 1% de capacidade por fase e acumulam lacuna.

| Escolha | Ganha | Paga |
|---|---|---|
| Equipe mista | 3,1x a produção | Quatro vezes os tokens do estagiário, 60% menos aprendizado, 5 pontos de moral e risco de lacuna |
| Gente na Segurança | Menos erros e incidentes, lacuna parada | Salários de quem não produz |
| Auditar | Segurança conhecida e metade da lacuna corrigida | Metade da revisão enquanto dura, e a nota pública pode cair |
| Demitir quem foi substituído | Folha menor | 5 pontos a mais de moral dos colegas, público −2 e governo −1 |
| Passar a pessoa para a Segurança | Revisão, sem perda de reputação | Salário continua, e quem sabe pouco de segurança rende pouco |

Medido com o bot até dezembro de 2030, 12 seeds por estilo (cauteloso / equilibrado / agressivo). O cauteloso fica no copiloto, o equilibrado confere tudo e o agressivo não confere nada:

| Medida | Antes | Depois |
|---|---|---|
| Partidas que chegam a dezembro de 2030 | 58% / 67% / 75% | 42% / 83% / 92% |
| Caixa final, mediana ($ bi) | 0,6 / 15,8 / 42,6 | 0,6 / 21,6 / 53,5 |
| Receita do último mês, mediana ($ mi) | 21 / 480 / 1.134 | 9 / 965 / 1.291 |
| Incidentes por partida, média | 0,3 / 1,9 / 1,5 | 0,3 / 3,2 / 6,1 |
| Lacuna do lab em janeiro de 2029, mediana | - | 0 / 0 / 29 |

**Pontos de atenção:**
- Não conferir ainda compensa em dinheiro: o agressivo tem quatro vezes mais incidentes e mesmo assim termina mais rico. Quem cobra essa conta é o laço de autoaperfeiçoamento, abaixo.
- O cauteloso, que não passa do copiloto, piorou: os rivais automatizam e ele não. Com 12 seeds, a diferença de 7 para 5 partidas pode ser acaso.
- As diferenças de sobrevivência entre os estilos vêm de poucas partidas; servem para achar problema, não para afinar número.

**Save versão 20:** saves antigos abrem com a equipe de Segurança vazia e sem lacuna.

### Equipe autônoma e estações de agentes

Regras em `AutomationSystem` (seção "Estações de agentes") e `CampusSystem`; números nos blocos `automation` de `balance.json`, na fase 4 de `data/automation/fases.json` e em `data/campus/itens.json`. É a quarta entrega da substituição gradual das equipes.

- **Equipe autônoma:** fase 4, com `agent_orchestration` (2028) e capacidade 200 / 205 / 210 (treino / produto / pesquisa). O modelo faz 90% do trabalho a 20x, e a produção chega a 6,9x.
- **Estação de agentes:** móvel do campus com 4 postos, que contam como mais gente na equipe (habilidade 60, segurança 30). Cada estação trabalha para uma equipe e só funciona na fase 4. Dá para comprar no modo Construir ou pela ficha da equipe.
- **Posto acompanhado:** cada pessoa acompanha até 3 postos, que rendem no ritmo de quem confere (6,9x).
- **Posto sozinho:** rende a velocidade cheia do modelo (20x ou mais), gasta 3x o compute, erra o dobro e abre o dobro da lacuna. Uma equipe só com estações funciona sem ninguém.
- **Ninguém percebe:** sem gente no treino nem na Segurança, some o aviso de que os testes "saíram bons demais".
- **Mesa de supervisão:** até 25% mais revisão da equipe de Segurança, uma para cada 4 pessoas.
- **Foco em agentes:** o modelo da casa com esse foco é 25% mais rápido, da equipe mista em diante.
- **No campus:** estações acendem quando trabalham e seguem acesas à noite. A plaquinha da equipe vazia diz "só agentes".
- **Projetos de produto** continuam pedindo gente: agentes não entram neles.

| Escolha | Ganha | Paga |
|---|---|---|
| Equipe autônoma | 6,9x a produção | Quatro vezes os tokens da equipe mista, 80% menos aprendizado, 7 pontos de moral e o dobro da lacuna |
| Estação de agentes | 4 postos sem contratar | $400 mil, espaço no prédio, compute e revisão |
| Ficar sem ninguém numa equipe | Velocidade máxima e folha menor | Compute 3x, pesquisa que falha mais, modelos menos seguros e a lacuna em dobro |
| Mesa de supervisão | Mais revisão com a mesma equipe | $90 mil e espaço |

Medido com o bot até dezembro de 2030, 12 seeds por estilo (cauteloso / equilibrado / agressivo):

| Medida | Antes | Depois |
|---|---|---|
| Partidas que chegam a dezembro de 2030 | 42% / 83% / 92% | 42% / 83% / 92% |
| Caixa final, mediana ($ bi) | 0,6 / 21,6 / 53,5 | 0,6 / 25,5 / 52,9 |
| Receita do último mês, mediana ($ mi) | 9 / 965 / 1.291 | 9 / 1.196 / 1.262 |
| Incidentes por partida, média | 0,3 / 3,2 / 6,1 | 0,3 / 3,6 / 6,8 |

Experimento à parte, fora do repositório: o bot agressivo com até 30% do compute para uso interno e até 6 estações por equipe, 12 seeds. Numa versão ele manteve as pessoas; na outra, demitiu cada equipe assim que os agentes deram conta.

| Medida | Com gente | Sem ninguém |
|---|---|---|
| Partidas que chegam a dezembro de 2030 | 12 de 12 | 12 de 12 |
| Pessoas no fim, mediana | 48 | 6 |
| Caixa final, mediana ($ bi) | 53,3 | 47,7 |
| Receita do último mês, mediana ($ mi) | 1356 | 974 |
| Incidentes por partida, média | 7,4 | 7,8 |
| Lacuna em janeiro de 2029, mediana | 32 | 34 |
| Capacidade do melhor modelo no fim, mediana | 321 | 315 |

**Pontos de atenção:**
- Quem limita a equipe autônoma é o compute, não o preço da estação. O bot reserva 8% e por isso só o treino costuma chegar à fase 4 antes de 2030.
- Esvaziar o lab ainda não é o melhor caminho nem um desastre. Quem cobra essa conta é o laço de autoaperfeiçoamento, abaixo.
- Pôr gente de volta numa equipe vazia deixa os agentes mais lentos: eles passam a esperar a revisão. É a regra, mas surpreende; a ficha da equipe mostra quantos postos estão sozinhos.

**Save versão 21:** cada móvel guarda a equipe a que está ligado; saves antigos abrem sem estações.

### Laço de autoaperfeiçoamento e finais

Regras em `LoopSystem` (`sim/systems/loop_system.gd`), números no bloco `loop` de `balance.json`, crise em `data/strategy/incidentes.json` e pacto em `data/world/calendario.json`. É a quinta e última entrega da substituição gradual das equipes. Na interface, o laço fica no topo da aba Modelos (`ui/laco.gd`).

- **Quando abre:** técnica "Autoaperfeiçoamento assistido" (2030), modelo da casa com capacidade 240 e Treino na fase 4.
- **Geração:** o modelo da casa refina o próprio sucessor em 60 dias mais 30 de avaliação, na vaga de treino. A primeira rende +16 de capacidade; cada uma rende 8% menos e pede 1,6x o compute da anterior (a primeira, 3 milhões de PF-dias).
- **Decisão:** cada geração pronta espera você auditar, soltar ou descartar. A lacuna de segurança passa para a próxima e cresce até 85. A tela mostra uma faixa, nunca o valor exato.
- **Auditoria:** leva 25% mais trabalho por geração. Interpretabilidade, protocolos de controle e verificação formal aceleram.
- **Crise:** a chance mensal é `0,5 × (1 − segurança real)²`. Primeiro o modelo resiste a ser desligado; insistir pode levar à perda de controle; tentar retomá-lo à força e falhar encerra a partida. Desligar o laço sempre resolve, e as equipes voltam à fase 2. É também o que acontece se você não responder.
- **AGI:** com uma geração de capacidade 400, dá para anunciar. Auditada e com segurança 70 ou mais, é "AGI segura". Sem isso, a chance de dar certo é a segurança real: "AGI na corrida" ou "Intervenção do governo".
- **Pacto de ritmo:** proposto em abril, ano sim, ano não, a partir de 2029. Por 24 meses ninguém passa da equipe mista. Rivais honestos lançam mais devagar; cada um tem 60% de chance de trapacear em segredo.

| Escolha | Ganha | Paga |
|---|---|---|
| Ligar o laço | Capacidade que o pré-treino não alcança | A vaga de treino, compute que cresce 1,6x por geração e lacuna |
| Auditar cada geração | Segurança conhecida e o caminho da AGI segura | Meses por geração e menos revisão nesse tempo |
| Soltar sem auditar | Tempo | Lacuna que se acumula e crise que pode encerrar a partida |
| Descartar | Não herda a lacuna | O tempo e o compute da geração |
| Assinar o pacto | Governo +8, público +5, rivais mais lentos | Laço proibido, autonomia limitada, board +8 e rivais que trapaceiam |
| Sair do pacto antes | Autonomia de volta | Governo −12, público −8, ciência −4; nada, se um rival já foi pego |

Medido com o bot até dezembro de 2033, 12 seeds por estilo (cauteloso / equilibrado / agressivo). O equilibrado audita tudo; o agressivo solta tudo e insiste na crise:

| Medida | Antes | Depois |
|---|---|---|
| Afastado pelo board | 8 / 2 / 1 | 8 / 2 / 1 |
| AGI segura | - | 0 / 8 / 0 |
| AGI na corrida | - | 0 / 0 / 1 |
| Intervenção do governo | - | 0 / 0 / 9 |
| Ainda jogando em dezembro de 2033 | 4 / 10 / 11 | 4 / 2 / 1 |
| Capacidade no fim, mediana de quem passou de 2029 | 246 / 353 / 335 | 249 / 394 / 394 |
| Caixa final, mediana ($ bi) | 0,6 / 117 / 133 | 0,8 / 114 / 115 |
| Incidentes por partida, média | 0,3 / 4,5 / 9,8 | 0,3 / 4,2 / 11,7 |

**Pontos de atenção:**
- Auditar tudo quase sempre termina bem: 8 de 10 partidas equilibradas que passaram de 2029. Se parecer fácil demais, os números a mexer são `agi_safety` e `audit_growth`.
- Anunciar a AGI encerra a partida. Quem quiser seguir jogando é só não anunciar.
- O bot equilibrado e o agressivo recusam o pacto e o cauteloso não chega ao laço, então o equilíbrio do pacto só foi conferido por teste, não por partida.
- O caixa de mais de $100 bilhões em 2033 já existia antes desta entrega. Sobra dinheiro no fim de jogo, e o limite do laço acaba sendo o tempo, não o custo.

Colunas novas na telemetria: `loop_generation`, `loop_blind` (gerações soltas sem auditoria) e `end_reason`. Quando a partida acaba no meio do mês, `simulate.gd` grava uma última linha com o desfecho.

**Save versão 23:** saves antigos abrem com o laço desligado e sem pacto.

### Cenários, objetivos e linha do tempo

Cenários em `data/scenarios/`, finais em `data/endings/`. As regras ficam em quatro sistemas de `sim/systems/`: `ScenarioSystem` (começo e objetivo), `GoalSystem` (condições), `EndingSystem` (finais escolhidos) e `TimelineSystem` (momentos da tela final).

![Escolha do cenário no menu Nova partida](docs/img/cenarios.png)

| Cenário | Ganha | Paga | Objetivo |
|---|---|---|---|
| Partida livre | O começo de sempre | Nenhum objetivo marca o caminho | - |
| Herança da universidade (2017) | Reputação científica 55, duas técnicas e a filosofia Ciência aberta | Rodada seed pela metade | Ecossistema 40 por 12 meses, com metade da empresa, até dez/2025 |
| O longo inverno (2017) | Salários 20% menores, rivais captam menos | Mercado mais lento, seed 40% menor, valuation pela metade | 9 meses de lucro e $50 mi, até dez/2024 |
| Sem chips no mercado (2017) | Os rivais pagam o mesmo preço | GPU 2,5 vezes mais cara a partida toda | Capacidade 100 e 25% do mercado, até dez/2023 |
| A virada (2021) | Lab pronto, com equipe, técnicas e modelos | API fora do ar por 4 meses, $15 mi, público 15, pressão do board 55 | 6 meses de lucro, público 15 e pressão até 30, até dez/2023 |
| Chegada tardia (2022) | Seed 25 vezes maior e técnicas até 2020 | Rivais com cinco anos de vantagem | 15% do mercado por 6 meses, até dez/2027 |

- **Começo tardio.** O jogo roda de janeiro de 2017 até o dia da chegada, com o bot no lugar do jogador (A virada) ou com a garagem parada (Chegada tardia). Rivais, marcos e preços saem coerentes e mudam com a seed. O custo é esperar alguns segundos na criação; `GameState.new_game_in_background` faz isso em outra thread, e a tela não trava.
- **Regras do cenário.** `multiply` multiplica o valor que a dificuldade deixou, então as duas escolhas se somam. `setup` arruma o lab no dia da chegada.
- **Objetivo.** Conferido no fechamento de cada mês. Só contam os meses desde que o jogador assumiu. Cumprir ou perder o prazo não encerra a partida. Cumprido, vira conquista e ganha um ✓ no menu.
- **Conquistas herdadas.** O que o lab já tinha feito antes de mudar de mãos não entra na coleção do jogador.

Dois finais novos, na sub-aba **Finais** de Estratégia. Cumprir as condições só abre a opção: quem encerra é o jogador.

| Final | Condições | Ganha | Paga |
|---|---|---|---|
| Dominância de mercado | 60% do mercado por 12 meses | Não depende do laço nem da AGI | Chance de `confiança / 50`, em que a confiança é a média da reputação com o público e o governo. Se falhar, o antitruste divide o lab |
| Código aberto vencedor | Ecossistema 85 por 24 meses, 5 modelos abertos, reputação científica 60, metade da empresa e capital fechado | Sem sorteio | Receita menor com pesos abertos, menos investimento e nada de bolsa |

![Tela final com a linha do tempo da partida](docs/img/tela-final.png)

A tela final mostra a fatia de mercado mês a mês, com até 12 momentos numerados. Nada é gravado durante o jogo: os momentos saem do que o estado já guarda (modelos, rodadas, incidentes, marcos, histórias), como uma view sobre as tabelas, e por isso saves antigos também têm linha do tempo. A troca: o que o jogo não registra não aparece, e os registros com limite de tamanho perdem os itens mais velhos em partidas muito longas.

Medido com o bot, 3 seeds por estilo. O estilo `aberto` é novo: abre os pesos de tudo e não vende a maioria. Partidas que cumpriram o objetivo:

| Cenário | Cauteloso | Equilibrado | Agressivo | Aberto |
|---|---|---|---|---|
| Herança da universidade | 0 | 0 | 0 | 3 |
| O longo inverno | 2 | 2 | 1 | 1 |
| Sem chips no mercado | 0 | 1 | 3 | 1 |
| A virada | 2 | 2 | 2 | 1 |
| Chegada tardia | 0 | 0 | 3 | 0 |

Medido de novo em 23/12/2026, com a economia de "Dinheiro que aperta". Das 60 partidas, 3 faliram antes do prazo; antes, nenhuma. Duas metas ficaram impossíveis, porque pediam 24 e 12 meses seguidos de lucro, e foram refeitas. Dominância: com 70% do mercado por 24 meses, nenhuma das 12 partidas do equilibrado e do agressivo chegava lá até 2030. Com 60% por 12 meses, 3 das 12 chegam. Código aberto: o `aberto` encerra em março de 2028 e em abril de 2030, em 2 de 2 seeds.

**Pontos de atenção:**
- O agressivo cumpre dois dos cinco objetivos em todas as seeds; antes eram quatro. O longo inverno passou a premiar quem guarda dinheiro.
- São 3 seeds por caso. Uma partida a mais ou a menos muda a tabela, então ela serve para dizer se a meta é possível, não quão difícil ela é.
- O bot não muda de estilo para mirar o objetivo. Os números dizem que dá para cumprir, não quanto um jogador vai sofrer.
- A reputação com o público cai para menos de 20 em quase toda partida do bot depois de 2025. Sem cuidar dela, a dominância é um sorteio ruim.
- Nos cenários de 2021 e 2022 não há tutorial: ele ensina o começo de 2017.

**Bot:** `tools/simulate.gd` aceita `--cenario=ID` e `--bot=aberto`; `--months` conta do dia em que o jogador assume. **Telemetria:** `scenario`, `scenario_done` e `house_capability`.

**Save versão 33:** saves antigos viram partida livre.

### Dinheiro que aperta: apostas, atendimento e investidas

Antes, dinheiro deixava de importar em 2020: do quarto ano em diante, a mediana do caixa cobria de 5 a 11 anos de custos. O lucro mediano ficava entre 53% e 84% da receita; agora fica entre 11% e 24%. Três regras fazem isso. Elas ficam em `BetSystem` e `CustomerSystem`, o conteúdo em `data/bets/` e `data/market/atendimento.json`, e os números em `bets` e `customers` no `balance.json`.

![Uma aposta com a conta antes de assinar](docs/img/apostas.png)

**Apostas grandes** (Finanças, Apostas). Uma por vez. O preço é uma parte do valuation do dia: 25% saem na hora e o resto em parcelas.

| Aposta | Meses | Preço | Meta | Ganha | Paga |
|---|---|---|---|---|---|
| Treino recorde | 12 | 10% | Lançar um modelo melhor que todos os dos rivais | Modelos 8% mais capazes; depois, holofote e um ano de API mais atraente | Atraso no treino perde tudo |
| Tomada de mercado | 6 | 7% | Terminar com a fatia 25% maior | API muito mais atraente; depois, metade das investidas por um ano | Cliente novo pede compute |
| Salto de pesquisa | 8 | 6% | Sorteio de 35% a 85%, conforme o nível da área | A técnica mais cara ao alcance | Se falhar, sobra parte do progresso |
| Assistente nacional | 12 | 12% | Segurança 45 e reputação com o governo 45 no fim | 1,7 vez o valor, em 24 parcelas | O dinheiro fica parado mais tempo |

Desistir perde o que foi pago e cobra 20% do que falta. Fechar o mês com caixa negativo derruba a aposta e tira 4 de reputação com o público. Entre duas apostas passam 4 meses.

**Atendimento.** Suporte e vendas levam de 15% da receita, num lab pequeno, a 50%, num gigante, em escala logarítmica. O nível muda a conta e a fidelidade, com 3 meses de espera entre trocas:

| Nível | Custo | Clientes saem | Investidas |
|---|---|---|---|
| Enxuto | × 0,75 | × 1,35 | × 1,8 |
| Padrão | × 1 | × 1 | × 1 |
| Dedicado | × 1,25 | × 0,6 | × 0,5 |

![Um rival faz proposta aos clientes do lab](docs/img/clientes.png)

**Investidas** (Mercado, Clientes). Um rival faz proposta a 10% a 40% dos clientes. A chance cresce com a fatia do jogador, com a vantagem do modelo do rival e com a hostilidade dele. Há um mês para responder:

| Resposta | Ganha | Paga |
|---|---|---|
| Cobrir a oferta | Ninguém sai | 3 meses do que esses clientes pagam, na hora |
| Baixar o preço | Só um terço sai | API 15% mais barata por 6 meses, para todos |
| Deixar ir | Não custa nada | Eles ficam 12 meses com o rival |

Medido com o bot, 18 partidas até 2030 (seeds 1 a 6), a partir do quarto ano:

| | Cauteloso | Equilibrado | Agressivo |
|---|---|---|---|
| Caixa em meses de custo, antes | 67 | 111 | 135 |
| Caixa em meses de custo, agora | 9 | 9 | 9 |
| Meses no prejuízo, antes | 8% | 1% | 1% |
| Meses no prejuízo, agora | 35% | 22% | 25% |
| Caixa mediano em dez/2030, antes | $1,7 bi | $24,7 bi | $53,6 bi |
| Caixa mediano em dez/2030, agora | $0,5 bi | $6,0 bi | $6,4 bi |

O caixa final do cauteloso é das 3 partidas que chegaram a 2030; nas outras 3 o board afastou o jogador, antes e agora.

As rodadas de investimento também encolheram (`revenue_multiple` de 6 para 5 e `value_per_point` do holofote de 600 mil para 400 mil), porque o caixa delas pagava qualquer aposta.

**Pontos de atenção:**
- Nenhuma das 18 partidas livres faliu. O aperto é de escolha, não de sobrevivência; com a GPU 2,5 vezes mais cara, no cenário Sem chips, 2 de 12 quebraram.
- O bot segura quase toda investida, porque quase sempre tem caixa para cobrir. Se jogar der a mesma sensação, o ajuste é `cover_months`.
- As parcelas entram na DRE, então apostar atrapalha objetivos que pedem lucro seguido.
- O bot mede a economia, não a diversão. O teste com 3 a 5 pessoas continua no backlog.

**Telemetria:** `service_cost`, `bet_cost`, `bets_won`, `bets_lost`, `raids_total`, `raids_held` e `customers_gone`. **Save versão 34:** saves antigos abrem sem aposta e com atendimento padrão.

### Pessoas avançado: disputa de talentos, estrelas e cultura

Regras em `TalentSystem` (`sim/systems/talent_system.gd`), números no bloco `talent` de `balance.json` e habilidades das estrelas em `data/people/estrelas.json`. Na interface, tudo fica na aba Pessoas.

- **Rivais levando sua gente:** quem tem habilidade 80+ ou é estrela pode receber proposta de um rival com caixa (no máximo uma por mês). A chance sobe quando a pessoa ganha abaixo do mercado. A proposta pausa o jogo e vale 30 dias. Cobrir iguala o salário e sobe a moral; liberar perde a pessoa. Sem resposta, ela decide sozinha: quanto maior a proposta e menor a moral, mais chance de ir.
- **Headhunter:** custa 6 salários de mercado de uma estrela e traz alguém de um rival, com 50% de chance de ser estrela, pedindo 140% do mercado. O rival atrasa o próximo lançamento em um mês e a relação cai 10. Uma busca a cada 6 meses.
- **Estrelas com habilidade única:** visão de pesquisa (+12% de pesquisa, na equipe de Pesquisa), mestre do treino (+12% de velocidade de treino), guardiã da segurança (+4 de segurança nos modelos, no Treino), ímã de talentos, celebridade (holofote todo mês) e fiel à missão (resiste a propostas). Cada habilidade conta uma vez só: duas estrelas iguais não dobram o efeito.
- **Cultura da empresa:** um eixo de 0 (velocidade) a 100 (segurança). Red teaming e treino concluído com alinhamento alto puxam para segurança; crunch, lançar modelo com segurança abaixo de 30 e minimizar incidente puxam para velocidade. A filosofia puxa devagar (segurança 75, comercial 25). Com `c = (cultura − 50) / 50`: segurança dos modelos `+8·c`, pesquisa e treino `×(1 − 0,05·c)`, moral de quem é de segurança `+6·c` e de engenharia `−6·c`.
- **Leituras para o 3D:** `culture_axis`, `culture_name`, `perk_of`, `perk_active`, `poach_chance` e `hunt_block_reason`.

| Escolha | Ganha | Paga |
|---|---|---|
| Cobrir proposta | Mantém a pessoa, moral sobe | Folha mais alta |
| Liberar | Folha menor | Perde a pessoa, que vai para o rival |
| Headhunter | Estrelas que o mercado não traz; atrasa o rival | Taxa, salário de 140% e relação pior |
| Cultura de segurança | Modelos mais seguros, gente de segurança feliz | Pesquisa e treino mais lentos, engenharia insatisfeita |
| Cultura de velocidade | Pesquisa e treino mais rápidos | Modelos menos seguros |

O bot cobre propostas quando o aumento cabe no orçamento e libera quando não cabe. Só o agressivo usa o headhunter, quando tem 100 vezes a taxa em caixa.

Medido com o bot, 8 seeds e 96 meses, contra a main com produtos:

| Medida | Antes | Depois |
|---|---|---|
| Sobreviventes (cauteloso / equilibrado / agressivo) | 8 / 7 / 7 | 8 / 6 / 8 |
| Caixa no fim, mediana ($ mi) | 16,6 / 16,6 / 13,5 | 9,5 / 15,1 / 21,2 |
| Capacidade no fim, mediana | 114 / 116 / 127 | 112 / 114 / 141 |
| Cultura no fim | - | 82–85 / 49–50 / 25 |
| Pessoas levadas por rivais (por partida) | - | 0–1 / 0–2 / 1–6 |

**Pontos de atenção:**
- A primeira versão deixou o agressivo forte demais (caixa mediano de $225 mi, até 29 estrelas). Três mudanças corrigiram isso: cada habilidade passou a contar uma vez só, o headhunter passou a fazer uma busca a cada 6 meses (antes era um intervalo por rival) e a taxa passou de 3 para 6 salários.
- O cauteloso perde um pouco de velocidade com a cultura de segurança: o caixa mediano caiu, mas os 8 seguem vivos. A segurança extra rende mais em incidentes e contratos que exigem segurança do que o bot aproveita.
- O equilibrado perdeu uma partida por afastamento pelo board, não por falência. As perdas ficam na faixa do ruído entre seeds.

**Save versão 12:** saves antigos começam com cultura 50, sem propostas de rivais, e estrelas antigas ganham uma habilidade única.

### Fundador: aparência, origem e skills

Toda partida nova começa criando quem fundou o lab. Regras em `FounderSystem` (`sim/systems/founder_system.gd`), números no bloco `founder` de `balance.json` e conteúdo em `data/founder/`. Na partida, tudo fica na aba **Fundador** (F12).

![Tela de criação do fundador](docs/img/fundador-criacao.png)

- **Aparência:** rosto, pele, cabelo, cor do cabelo, roupa, cor da roupa, barba e acessório. Não muda a partida e pode ser trocada quando quiser. O fundador tem mesa própria na recepção do campus; clicar nele abre a aba.
- **Origem:** define as habilidades iniciais, o caixa e uma reputação. São cinco: academia, big tech, startups, política pública e garagem.
- **Habilidades (0 a 10):** pesquisa, engenharia, negócios, liderança e comunicação. Na criação há 5 pontos para distribuir (9 na garagem), até o nível 6.
- **Foco:** a habilidade em foco vale inteira e as outras valem 40%. Só o foco rende experiência todo mês. Trocar exige 3 meses de intervalo.
- **Experiência por fazer:** publicar, concluir técnica, lançar modelo, fechar rodada, assinar contrato e contratar também treinam a habilidade ligada a cada ação.
- **Especializações:** nos níveis 4 e 8 cada habilidade abre dois caminhos, e escolher um fecha o outro até o fim da partida. São 20 no total e valem com qualquer foco.

| Escolha | Ganha | Paga |
|---|---|---|
| Academia | Pesquisa 4, +8 de reputação científica | -$100 mil, negócios em 0 |
| Big tech | Engenharia 4, +$150 mil | -6 de reputação pública, comunicação em 0 |
| Startups | Negócios 4, +$50 mil | -8 de reputação científica, pesquisa em 0 |
| Política pública | Comunicação 4, +8 de reputação com governos | -$50 mil, engenharia em 0 |
| Garagem | 4 pontos livres a mais | -$150 mil, nenhuma habilidade alta de saída |
| Manter um foco só | Chega antes ao nível 8 e à segunda especialização | As outras quatro áreas valem 40% e quase não evoluem |
| Trocar de foco | Responde ao momento do lab | 3 meses preso à escolha nova |
| Especialização com custo (ex.: Treino sem rede) | Efeito maior (+20% de velocidade de treino) | Perda permanente (-4 de segurança) |

**Por que assim:** o fundador só está num lugar por vez. Sem foco e sem caminhos que se excluem, ele viraria uma lista de bônus que todo mundo pega igual.

Medido com o bot, 8 seeds e 96 meses, contra a versão com o campus construído. Cada estilo joga com uma origem diferente:

| Medida (cauteloso / equilibrado / agressivo) | Sem fundador | Com fundador |
|---|---|---|
| Sobreviventes de 8 | 8 / 5 / 8 | 8 / 6 / 6 |
| Caixa no fim, média ($ mi) | 10,5 / 25,9 / 23,7 | 8,5 / 19,2 / 39,6 |
| Receita acumulada, média ($ mi) | 335 / 563 / 1.001 | 391 / 610 / 982 |
| Capacidade no fim, média | 111 / 118 / 133 | 111 / 117 / 129 |

O agressivo foi repetido com 24 seeds por causa da queda de 8 para 6: ficou em 21 sem fundador e 19 com, dentro do ruído.

Origens comparadas com o bot equilibrado, 24 seeds, antes de juntar com o campus construído: startups 19 sobreviventes, big tech 17, academia 16, política pública 14, garagem 13, sem fundador 14.

**Pontos de atenção:**
- Startups sobrevivia em 24 de 24 na primeira versão, porque "Board na mão" cortava 25% da pressão do board, que é o que mais derruba o bot. O corte caiu para 10% e os bônus de receita diminuíram. A origem segue um pouco à frente.
- O bot não troca de foco conforme a situação. O valor de trocar na hora certa só aparece com gente jogando.
- As diferenças entre as origens ficam quase todas dentro do ruído de 24 seeds (cerca de 2,4 partidas de desvio).

`tools/simulate.gd` aceita `--fundador=startups` (ou outra origem) para comparar e `--fundador=nenhum` para desligar. Sem fundador, os efeitos são neutros: as 24 partidas do bot saem idênticas às da versão anterior. Colunas novas na telemetria: `founder_level` (soma dos níveis), `founder_focus` e `founder_perks`.

**Save versão 14:** saves antigos seguem sem fundador, e o jogador cria um na aba Fundador quando quiser. **Versão 18:** quem já tinha fundador fica com o rosto redondo e pode trocar.

### Interface

Painéis montados em código com o `UIKit` (tema claro, cards, tabelas). Cada aba é um `GamePanel` com dois níveis de atualização: `rebuild()` refaz listas e botões quando o jogador age, quando o mês fecha ou quando a aba fica visível; `refresh_live()` só troca textos e barras a cada dia. Refazer tudo a cada dia piscaria a tela e tiraria o foco dos campos.

O que pede decisão sai de `Pendencias.listar(sim)`: `[{nivel, painel, texto, detalhe}]`, recalculado a cada dia e nunca salvo. Sistema novo que faça uma pergunta ao jogador entra ali. Ação grave ou sem volta passa por `UIKit.confirm()`. As regras de uso estão em [`docs/guia-visual.md`](docs/guia-visual.md).

Gráficos (`LineChart`) e a rede de técnicas (`TechTreeView`) são desenhados com `_draw`, sem plugins. As camadas da rede saem dos dados (`TechTreeView.camadas`): cada técnica fica depois dos pré-requisitos e perto do ano dela, então técnica nova no JSON entra sozinha. Quando o layout do Figma existir, os painéis podem virar cenas `.tscn` sem mexer na simulação.

### Testes

Executor próprio em `tests/run_tests.gd`, sem dependências. Cada `tests/unit/test_*.gd` estende `TestCase`, e cada método `test_*` vira um teste. Os asserts seguem os nomes do GUT.

**Por que não GUT ou gdUnit4 agora:** o executor tem 60 linhas, roda em CI sem instalar nada e cobre o que a simulação pura precisa.
**Quando trocar:** se precisarmos testar cenas e interface (cliques, timers, mocks), vale instalar o GUT pela AssetLib; os testes atuais migram quase sem mudança.

O GitHub Actions (`.github/workflows/tests.yml`) baixa o Godot 4.6, roda os testes e uma simulação de 3 seeds em todo PR.

## Convenções

- GDScript com tipos estáticos sempre que possível.
- Dinheiro é `int` em dólares inteiros, para não acumular erro de ponto flutuante.
- Comentários e textos em português; identificadores de código em inglês.
- Nomes de empresas são fictícios.
