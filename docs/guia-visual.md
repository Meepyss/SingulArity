# Guia visual: Campus claro

Interface de papel claro, com texto grafite e âmbar, na mesma luz do campus 3D. O Rodrigo pediu o tema claro em 21/12/2026, depois de ver o jogo com o Terminal de Operações, escuro, que ele tinha escolhido no mesmo dia. Layout e funções vieram do Terminal; mudaram as cores, os cantos, as linhas de tela, que saíram, e em 22/12/2026 a tipografia e as divisórias.

As duas partes descrevem o que está no código.

## Interface

Os valores moram em [`ui/temas/claro.json`](../ui/temas/claro.json) e só lá. O `UIKit` lê o arquivo e monta o `Theme` do Godot. Os nomes dos tokens (`colors.accent`, `labs.helix`...) servem como nomes de variáveis no Figma. O tema escuro segue em `ui/temas/terminal.json`, coberto pelos testes, mas sem seletor no jogo: para voltar a ele, troque `ThemeTokens.DEFAULT_ID`.

| Papel | Token | Cor |
| --- | --- | --- |
| Fundo da tela | `colors.bg` | `#f0e9da` |
| Fundo de card | `colors.card` | `#fffdf7` |
| Borda | `colors.border` | `#cfc3a8` |
| Divisória | `colors.line` | `#e4dac3` |
| Título | `colors.title` | `#2c3230` |
| Texto | `colors.text` | `#2c3230` |
| Texto secundário | `colors.muted` | `#5f6560` |
| Destaque, seleção, jogador | `colors.accent` | `#8f4e00` |
| Botão ligado (texto em `on_pressed`) | `colors.button_pressed` | `#ffb000` |
| Bom, atenção, ruim | `good`, `warn`, `bad` | `#2b7220`, `#7a6200`, `#bb2d18` |

Regras:

- **Fonte:** Barlow no texto e Barlow Semi Condensed 600, em maiúsculas, nos títulos e números de destaque (licença OFL, em `ui/fontes/`). O Rodrigo escolheu entre três versões em 22/12/2026. `UIKit._font` liga os algarismos de mesma largura (`tnum`); sem isso a coluna de número se desalinha. Ganha: cabe mais por linha e parece placar. Paga: nome próprio longo em maiúsculas cansa, então valor (técnica, modelo, era) fica como se escreve.
- **Escala de texto:** 12 legenda, 13 apoio, 14 texto, 16 título, 20 título de janela que para o jogo, 26 número de destaque, multiplicados por `font_scale` (1,08, porque a Barlow é miúda). O teste `test_temas.gd` recusa outro tamanho (44 é só o nome do jogo). Na dúvida entre dois degraus, mude a cor ou o peso, não o tamanho.
- **Dois pesos de linha.** `border` contorna card, janela e controle, e marca cabeçalho e total de tabela. `line`, mais clara, separa itens dentro deles. Linha separa grupos; não cerque o que uma linha já separa.
- **Âmbar é ação ou foco, em dois tons.** O vivo (`button_pressed`, `progress`) só preenche área; escrito sobre branco ele não se lê, então o que se escreve usa o queimado (`accent`). Item selecionado, barra de progresso e a linha do jogador nos gráficos. Título, ícone parado e texto corrido nunca são âmbar.
- **Verde, amarelo e vermelho são só estado.** Não use como cor de categoria.
- **Card branco sobre janela creme.** `card` é o que se lê; `bg` é o fundo da janela que os separa.
- **Cantos levemente arredondados (8 px em card, 5 px em controle), borda de 1 px, título dentro do card com uma linha embaixo** (`UIKit.card("Título")` já faz).
- **Barras em blocos** (`UIKit.progress`).
- **Tabela tem linha fina entre as fileiras,** não faixa de fundo. Total vai em 600 com traço forte em cima (`Tabela.totais`), e zero vira "—". Lista de nome e valor é uma `Tabela` sem cabeçalho. Na DRE, conta zerada nos seis meses some; o CSV da partida tem todas.
- **Número à direita, texto à esquerda.** `UIKit.table` alinha sozinha a coluna em que toda célula é número. A partir de mil, `UIKit.num` separa o milhar e larga as casas.
- **Nome de lab usa `UIKit.lab_tag`:** a cor fica no quadradinho e o texto fica neutro. Três das sete cores (jogador, Vanta e Aegis) passam em 3:1, para gráfico, mas não em 4,5:1, para texto.
- **Caixa de seleção e puxador de barra deslizante** são desenhados em `Icones` com as cores do tema. Os padrões do Godot são para fundo escuro.
- **Botão de cards lado a lado fica no pé** (`UIKit.no_pe`), na mesma altura em todos.
- **Contraste mínimo** de 4,5:1 em texto e 3:1 em linhas de gráfico. O teste `test_temas.gd` cobra os dois.
- **Texto longo usa `UIKit.wrap`, não `UIKit.label`.** Uma linha que não quebra empurra o log para fora da tela. O `ui_smoke.gd` falha se isso acontecer em 1600 px.

As sete cores de lab foram escolhidas para continuar distintas entre si em visão normal e nas simulações de protanopia e deuteranopia (menor distância OKLab entre dois labs: 20,3 e 11,5; os pisos usados foram 15 e 8). A Kairo ficou marrom quase preto de propósito: com sete cores escuras o bastante para o fundo branco, faltam matizes, e a diferença dela é a luminosidade. Trocar uma delas pede refazer essa conta.

### Regras de uso (UX)

![Aba Painel aberta sobre o campus](img/interface-painel.png)

- **O que pede decisão tem lugar próprio.** `Pendencias.listar(sim)` alimenta a lista "Precisa de você" e as marcas no dock e nas plaquinhas. Só entra o que o jogador resolve com uma ação, com o nome da aba onde se resolve. Fato consumado vai para o log.
- **Aviso rápido leva o símbolo do nível,** não só a borda colorida.
- **O que o jogador digitou não some** quando a aba se refaz no fechamento do mês (hoje: preço da API).
- **O essencial primeiro.** Na aba: números no topo, depois a ação, depois as tabelas.
- **Tela não explica, mostra.** Como o jogo funciona se aprende no tutorial e no "?", que abre o Glossário. Na tela só fica texto de estado ("Nenhum produto ainda"), de perigo e de ação sem volta. Os textos que saíram estão em `data/tutorial/guias.json`, abertos pelo "?" no título de cada janela.
- **Situação do lab** no Painel são cinco frentes (`Frente`): era, equipe, pesquisa, treino e API. Cada uma diz o que acontece, quanto falta e abre a sua aba no clique. Pesquisa e treino usam as contas das plaquinhas do campus.
- **Número com forma.** KPI com histórico leva uma `MiniLinha` (24 meses, sem eixo); proporção ou meta leva uma `BarraMetas`, em que o traço é a meta e o fim escuro é o teto. Nenhum valor aparece só no desenho.
- **Ganho e perda levam ▲▼ ou +/-,** e a cor só acompanha.
- **Aba comprida se divide em sub-abas** (`GamePanel.subabas()`), a mais usada primeiro. Hoje: Mercado e Estratégia. As outras entram uma por vez.
- **Pesquisa é uma rede neural** (`TechTreeView`, `Neuronio`). Técnica é neurônio, pré-requisito é conexão, e a rede acende em verde da esquerda para a direita. Cada situação tem forma além da cor: cheio, anel de progresso, contorno grosso, fino, tracejado ou X. Passar o mouse isola o caminho. Ganha: a rede inteira cabe na largura da janela e se vê o progresso de relance. Paga: as colunas deixaram de ser anos (o ano fica na etiqueta de cada técnica ainda não inventada) e o custo das bloqueadas só aparece no tooltip.
- **Área de pesquisa tem ícone próprio** (`area_*` em `Icones`), não cor: verde, amarelo e vermelho já são estado. Área nova pede ícone novo; o teste cobra.
- **Lista longa mostra só os primeiros** (15 no ranking, 8 em papers) e um botão "Ver todos". O modelo que está na API do jogador aparece sempre.
- **Três níveis:** urgente (losango vermelho), atenção (bola amarela) e sugestão (ponto, sem marca).
- **Cor nunca sozinha.** Todo nível tem símbolo em `UIKit.LEVEL_SYMBOLS`. No log, quem carrega a cor é o símbolo; o texto fica neutro.
- **Multa é sempre vermelha** (`UIKit.BAD`), no valor e não só na palavra: no pedido, no contrato, na tabela de clientes enterprise e na confirmação, onde ganha linha própria (`custo` em `UIKit.confirm`). Pedido do Rodrigo em 23/12/2026. Nome de categoria (DRE) e texto do Glossário ficam neutros: ali não há valor a pagar.
- **Confirmar só o que é grave ou sem volta,** com `UIKit.confirm(título, efeito, ação, callback)`. O texto diz o que se perde e o botão nomeia a ação; nunca "Tem certeza?" com "Sim". Hoje: demitir, cancelar treino, quebrar contrato com multa, vender GPU depois do dia da compra, pesos abertos, IPO, ramo que fecha outro, carregar e sair para o menu inicial.
- **Barra só com o que se usa o tempo todo.** O resto fica no Menu (Esc).
- **Quando o jogo para sozinho, ele diz por quê.**
- **Texto de 12 px no mínimo** na base de 1600 x 900 (cerca de 14 px em 1080p), e o jogador aumenta para 110% ou 125%.
- **Aba não passa de 1200 px de conteúdo,** nem com a partida cheia. O CI confere com 30 e 84 meses.

### Logo dos laboratórios

![Editor da logo do laboratório](img/logo-lab.png)

![Vértices do símbolo](img/logo-vertices.png)

Pedido do Rodrigo em 22/12/2026: o jogador monta a logo do lab dentro do jogo, e as mesmas peças sorteiam o dos rivais. `LogoSystem` guarda as peças, `LogoLab` desenha em SVG e `EditorLogo` é a tela, na nova partida e em Construir, aba Marca.

- **Peças** em `data/campus/logo.json`: 11 formas, 24 símbolos (um deles é a inicial do nome), 10 padrões, 4 bordas, 3 tamanhos, 8 giros e 17 cores para fundo, símbolo e padrão. Peça nova é só uma linha com o traçado (`path`): forma e padrão em grade de 48, símbolo centrado no zero, de -10 a 10.
- **Vértices.** Em "Editar vértices", o jogador redesenha a forma ou o símbolo a partir da peça escolhida (`TelaVertices`). Quadrado é canto reto, círculo é curva, e o + no meio do lado cria um vértice. Uma parte dentro de outra abre um furo. São até 48 vértices por parte e 16 partes; o ponto prende na grade de 48. Toda peça do JSON traz os vértices em `points`, e o teste confere que eles refazem o traçado do símbolo.
- **Rival sorteado por partida,** num stream só dele: a mesma seed e a mesma logo do jogador repetem as mesmas logos, e nenhum outro sorteio muda. Dois labs não começam com a mesma forma nem o mesmo símbolo.
- **O fundo do rival é a cor do lab.** Ela liga a logo à linha dos gráficos, e foi conferida para daltonismo. O preço é o Helix ser sempre azul; muda o desenho. Nos gráficos, o jogador continua em âmbar, seja qual for a cor da logo.
- **Logo é só de laboratório,** sempre ao lado do nome dele. Modelo não tem imagem própria: o Rodrigo testou uma arte gerada por modelo em 22/12/2026, ela se confundia com a logo no Ranking, e a ideia foi descartada.
- **O símbolo sempre se lê.** Cor com contraste menor que 2:1 contra o fundo ou o padrão fica desligada no editor.
- **Abaixo de 28 px** saem padrão e borda, e o símbolo cresce.
- **Cor livre só aqui.** Logo não é estado: verde, amarelo e vermelho numa logo de lab não avisam nada, porque ela vem sempre ao lado do nome.
- **No campus, a logo vira objeto 3D.** Ver "Letreiro com a logo", abaixo.

### Letreiro com a logo

![A logo no letreiro, de dia e à noite](img/logo-3d.png)

Pedido do Rodrigo em 22/12/2026. "Sua logo" é o primeiro emblema da aba Marca e vale para o letreiro e para a Escultura da marca. Os seis emblemas do Blender continuam na lista.

- **Única exceção à regra do Blender.** A logo só existe depois que o jogador a desenha, então `Logo3D` monta a malha durante a partida. O suporte, o mastro e os refletores são do Blender. Não use `Logo3D` para mais nada: objeto que dá para modelar antes continua em `pecas.py`.
- **Mesmas regras de forma das outras peças:** cor chapada, chanfro de um segmento com a normal das faces grandes, uma malha e o material comum. Borda e símbolo saltam da face; o padrão é pintado nela.
- **O que se perde para o Blender:** a logo é sempre uma placa em relevo, com a mesma espessura. Não há volume livre, como o da órbita ou do cristal.
- **Custo:** de mil a seis mil triângulos na maioria das logos, contra até 500 de um emblema do Blender. São no máximo algumas cópias por campus. A malha só é refeita quando a logo muda.
- **De costas,** a forma aparece pelo avesso, e o símbolo é virado para se ler certo. Símbolo maior que a forma também fica pelo avesso, senão o objeto abriria.
- **À noite,** os refletores acendem a logo junto com as lâmpadas do escritório.

## O jogo na tela: campus com janelas flutuantes

Layout escolhido pelo Rodrigo em 21/12/2026 entre três (console acoplado, janelas flutuantes e prancheta clara). No mesmo dia ele pediu para juntar interface e mundo 3D num jogo só: o campus é a tela do jogo, e as abas viraram janelas sobre ele.

![O jogo: campus com plaquinhas, cards e dock](img/jogo-campus.png)

- **O jogo abre no menu inicial** (`MenuInicial`): janela à esquerda sobre o campus do último save, ou a garagem vazia, e uma segunda janela ao lado para a opção escolhida. Barra, dock e cards só aparecem com a partida aberta.
- **O mundo ocupa a tela inteira.** Em cima, a barra de estado (data, caixa, runway, share, velocidade). Embaixo, o dock com Construir, os quatro grupos de abas, os três cards e as abas de consulta.
- **Informação mora onde acontece.** Cada lugar tem uma plaquinha com o número que importa (`Etiquetas.conteudo`): pesquisa atual, treino, modelo no ar, equipe, nuvem, datacenter. Clicar nela ou no lugar abre a aba. Informação nova que tem lugar no mundo entra na plaquinha, não num card.
- **Pessoa se resolve no mundo.** Clicar em alguém abre um card com contratar, trocar de equipe e dar aumento (`Cartoes.pessoa`). Demitir fica só na aba Pessoas, de propósito.
- **Card** (316 px) fica num canto: "Precisa de você", Placar, Log e Pessoa. O dock mostra e esconde os três primeiros.
- **Dock por grupos** (`Dock`), escolhido pelo Rodrigo em 22/12/2026 entre cinco versões. As abas se juntam pela pergunta que leva o jogador até elas: **Lab** (com quem e com o que trabalho), **Criação** (o que estamos fazendo), **Setor** (o que acontece lá fora) e **Empresa** (dinheiro e rumo). Cada grupo mostra um resumo curto e abre a última aba usada; as irmãs ficam na tira de abas em cima da janela. Conquistas e Glossário são consulta e ficam fora dos grupos. Aba nova entra em `Dock.GRUPOS`, e um teste cobra. Ganha: o dock não cresce mais para os lados, e cada botão já diz algo. Paga: chegar a uma aba irmã custa um segundo clique, a janela perde 38 px de altura, e Mercado e Estratégia ficam com dois níveis de abas.
- **Construir troca o dock por uma barra própria** (`Construir`), pedida pelo Rodrigo em 23/12/2026 com The Sims como referência e enxugada no mesmo dia, porque mostrava texto e opção demais. Uma categoria por vez: as fechadas são só ícone, a aberta mostra o nome. O catálogo é foto e preço; nome e efeito aparecem num balão ao passar o mouse. Atalho (como "Sentar por equipe") só aparece quando há o que resolver, e o que ainda não se pode ter não aparece. Com um móvel ou sala escolhido, a barra vira a ficha dele, com ações em ícones. Ganha: lê-se pela foto, e o campus fica livre dos lados. Paga: comparar efeitos pede passar o mouse em cada um, e as outras abas pedem sair do modo antes.
- **Mudar de prédio é uma vitrine** (`Mudanca`): uma maquete por endereço (`predio_*`), com aluguel e área embaixo. Escolher abre a conta: de quanto para quanto, o que vai para o inventário e o que fica para trás. Mudar pede uma confirmação em vermelho, na mesma janela, com o que se perde e quanto custou. O aluguel mostrado é o do que abre na mudança, não o do prédio inteiro. As maquetes são peças do Blender como as outras, com luz mais forte na foto; o detalhe do lab nelas segue a cor da marca.
- **Contorno diz o estado do móvel** (`Realce`): claro é "o clique pega este", âmbar é "escolhido", verde é "cabe" e vermelho é "não cabe". A cor nunca vai sozinha: o apontado leva o nome, o que não cabe leva X no chão e o motivo escrito, e o de origem leva a moldura tracejada. O contorno usa a malha da própria peça, então móvel novo já nasce com ele. Ele aparece através do que está na frente, de propósito.
- **Barra do topo** tem rótulo em cima e valor embaixo, em grupos separados por linha: tempo, dinheiro, mercado e controles. No dock, o grupo da aba aberta é o botão âmbar cheio, e na tira, a própria aba; cartão à vista é só um traço âmbar. A pendência mais grave das abas marca também o grupo.
- **Aba** abre no centro (até 1264 x 760), uma por vez. Enquanto há aba aberta, cards e plaquinhas saem da frente. O campus em volta também não responde: nada se destaca nem se clica até a aba fechar, só a câmera segue o mouse. Construir e o card da pessoa não travam o campus.
- **Janela** tem fundo opaco, borda de 1 px, sombra e título em grafite com ícone e uma linha embaixo. Arrasta pelo título e nunca sai da área entre as barras. Só aba muda de tamanho.
- **Teclado:** F1 a F12 abrem as doze primeiras abas (Conquistas e Glossário, só pelo dock; o Glossário também pelos "?"), na ordem de `Main.PANELS` e não na dos grupos; a dica de cada aba na tira diz a tecla. L abre o log, Esc fecha a janela aberta e, sem nenhuma, chama o menu.
- **Ícones** são traços de 1,8 px em grade de 24, com nome nos grupos e na tira. No dock, cards e consulta ficam sem nome, e em Construir só a categoria aberta tem; a dica aparece ao passar o mouse.
- **Emblemas das conquistas** são outra família: um SVG por conquista em `assets/conquistas/<id>.svg`, editável no [Figma](https://www.figma.com/design/sK3RyhHr85fxV3x1TVrXRI). Grade de 48, margem de 3 a 5, traço de 2,4 com pontas redondas e só três cores: grafite `#2C3230`, âmbar `#FFB000` e papel `#FFFDF7`, que `Icones.conquista` troca pelas do tema. O desenho ilustra o nome da conquista, não a categoria, e o âmbar vai na forma principal. Apagado, o âmbar vira areia e o grafite vira cinza. Ganha: cada uma se reconhece sem ler. Paga: conquista nova pede um desenho novo, e o teste cobra.
- **Lista com detalhe** (`ListaEscolha`): para escolher entre opções parecidas. A linha inteira se clica, a escolhida ganha traço âmbar à esquerda, e o detalhe ao lado traz números, ações e motivo de bloqueio. Ganha: a lista só compara e o detalhe só age. Paga: um clique antes de agir. Usada nas gavetas do Compute.
- **Compute é um fluxo com gavetas** (`FluxoCompute`), escolhido pelo Rodrigo em 23/12/2026 entre três versões. A largura da faixa é a quantidade de PFLOPS: origens à esquerda, a coluna que se arrasta no meio, destinos à direita com quanto precisa, sobra ou falta. O resto abre numa gaveta por cima das origens, e o pedido em montagem já entra no fluxo como faixa tracejada. Treino é âmbar e a API é azul (`api` no tema). As fotos são racks do Blender (`tools/fotos_compute.gd`).
- **Âmbar cheio é só o botão que decide** (`UIKit.principal`), um por gaveta. Opção escolhida entre poucas leva contorno âmbar e fundo claro (`UIKit.opcao`).

![A aba Compute: origens, divisão e destinos](img/compute-fluxo.png)

- **Apostas: quatro cartões e um gráfico.** O cartão escolhido leva contorno âmbar, o gráfico mostra o caixa mês a mês com e sem a aposta, e o painel ao lado tem a meta, a conta e o único botão em âmbar cheio. Ganha: vê-se quanto o caixa afunda antes de assinar. Paga: a previsão repete o último mês e erra se a receita mudar.
- **Clientela numa barra só** (`BarraClientela`): cada trecho tem a cor de quem atende. Listrado é cliente seu com proposta de um rival. Cada resposta à investida repete a barra já com o resultado. O padrão listrado e a legenda dispensam a cor. Ganha: as três respostas se comparam de relance. Paga: durante a investida, o histórico delas sai da tela para tudo caber sem rolar.
- **Marcas das fornecedoras** são a terceira família: `assets/fornecedoras/<id>.svg`, editável no [Figma](https://www.figma.com/design/2cu8ieWG5A5Z5Q7as1ERLK) (página "Marcas e história"). Grade de 48, formas cheias em tons médios, sem fundo, e as cores são da empresa: não mudam com o tema. Servem só para identificar a empresa, ao lado do nome; verde e vinho ali não são estado, e a silhueta distingue cada uma sem depender da cor. Ganha: a tabela de ofertas se lê pela marca. Paga: cinco paletas a mais na tela, por isso a marca nunca passa de 36 px.

### Como o campus é montado

`PlantaCampus.montar(sim)` calcula a planta a partir do estado; `Campus` desenha. O escritório vem de `state.campus`: o jogador compra, posiciona e gira cada móvel (barra Construir, que esconde plaquinhas e placar enquanto está aberta). Nos datacenters, ele faz o mesmo com racks, refrigeração, switch e transformador, na grade de cada prédio.

**Salas.** A divisória tem 1,2 m, com vidro em cima, para a câmera ver quem está dentro de qualquer lado. Cada linha de 1 m é uma cópia de `divisoria` ou `divisoria_porta`, e `divisoria_poste` fecha só quinas e pontas. A porta é alta, na cor do lab, e leva em cima a placa da função (`placa_*`): cor da equipe mais um símbolo, para não depender só da cor. Função nova pede uma placa nova. As marcas de ruído (`ruido_medio`, `ruido_alto`) só aparecem com a aba Salas aberta: amarelo com uma onda e vermelho com duas. Ganha: a planta se lê de longe. Paga: até dez tipos de peça a mais, ou dez chamadas de desenho.

**Marca do lab.** A cor escolhida pinta letreiro, emblema, sofá, copa, tapete, carpete e divisórias; a parede tem cor própria. São dois parâmetros do shader (`Pecas.pintar`), então valem para todas as peças sem chamada de desenho a mais. Peça nova que deva seguir a marca usa `marca` ou `marca_clara` da paleta. A roupa das equipes e o âmbar das telas não mudam: eles são informação.

| No campus | O que mostra |
| --- | --- |
| Mesas | Monitor aceso é mesa ocupada; a roupa diz a equipe |
| Células verdes ou vermelhas | Onde o móvel que está na mão cabe ou não |
| Gente em pé na recepção | Candidatos do mês (na frente) e quem está sem equipe ou sem mesa (com aviso amarelo) |
| Duas divisas na cor do lab sobre a cabeça | Líder da equipe. Dá lugar ao aviso amarelo, que também marca quem está em conflito |
| Mesa na recepção, ao lado da fila | O fundador, com a aparência que o jogador escolheu; clicar abre a aba Fundador |
| Losango vermelho | Moral abaixo do ponto em que a pessoa pode pedir demissão |
| Balão de pensamento | O que está mexendo com a pessoa agora. Contorno verde e seta para cima ajuda, vermelho e seta para baixo atrapalha; o símbolo diz o motivo |
| Mochila | Nas costas de quem chega, vai embora ou não tem mesa; no chão, ao lado da cadeira de quem está trabalhando |
| Antena | GPUs alugadas na nuvem |
| Placa, salão de concreto | Terreno livre e datacenter. Cada rack é uma GPU comprada |
| Caixote de madeira | Rack que ainda não chegou |
| Parte escura atrás de uma divisória, com placa de chave | Espaço do prédio que o lab não alugou. A placa marca o próximo da fila |
| Terra batida ao lado do prédio | Parte do terreno próprio ainda sem bloco |
| Chave de boca amarela sobre a peça | Peça quebrada, esperando conserto |
| Raio vermelho sobre o datacenter, racks apagados | Prédio sem energia da rede |
| Neve com montanhas, areia com painéis solares, pátio com galpões, areia com contêineres e mar | Terreno fora do campus. O chão diz qual é o lugar, e a torre de energia aparece em todos |
| Poça no chão | Refrigeração líquida quebrada, vazando nos racks encostados |
| Caixa clara com chaminé, estante com blocos verdes | Gerador e baterias |
| Armário claro com ventiladores, tanques azuis, armário baixo com cabos, caixa com aletas | Refrigeração a ar, refrigeração líquida, switch e transformador. A silhueta diz qual é |
| LEDs vermelhos nos racks | Rack quente, ou API fora do ar quando são todos |
| Tampa verde, amarela ou vermelha, com uma, duas ou três barras | Só na aba Datacenter: rack frio, morno ou quente. O número de barras repete a cor, para quem não a distingue |
| Argola azul em volta da tampa | Só na aba Datacenter: rack ligado a um switch |

## Animação de comemoração

Vale para o dia do lançamento e para o próximo momento grande que ganhar cena.

- **Entrada passa do ponto e assenta** (`TRANS_BACK`), número sobe desacelerando, página velha sai pelo lado. Nada treme a tela.
- **A festa é proporcional.** Raios, confete e fanfarra só em recorde, estreia ou marco. Resultado comum tem letreiro e uma onda; o último lugar tem um tropeço, sem deboche.
- **O âmbar da rede e dos raios é máquina ligada:** o modelo novo acendendo. O verde continua só para teste vencido e recorde.
- **O meio da tela fica sem rede** (`CLAREIRA`), porque é onde está o texto.
- **Sem clarão:** nada pisca a tela inteira, por causa de quem tem fotossensibilidade.
- **Toda animação aceita ser cortada** e termina no mesmo lugar. Use `_anima()`, não `create_tween()` solto.

## Som

A fonte é [`arte/som/sons.py`](../arte/som/sons.py), que gera os WAV de `assets/sons/` com numpy (`python3 arte/som/sons.py`). `Sons.tocar(nome)` toca um efeito.

- **Som confirma, nunca informa sozinho.** Tudo o que ele diz também está na tela.
- **Só em momento raro.** Hoje, só o dia do lançamento tem som. Clique, aba e relógio ficam em silêncio.
- **Teste vencido sobe um degrau da escala; teste perdido toca uma nota grave.** A sequência de vitórias se ouve crescer.
- **Volume** em Configurações, com 70% de início e zero como mudo.

## Mundo 3D: Campus diurno

Direção escolhida pelo Rodrigo em 21/12/2026 entre três versões da mesma cena (maquete escura, holograma e campus diurno).

![Campus diurno: escritório, datacenter e jardim](img/estudo-3d.png)

A imagem usa as peças definitivas do Blender no renderer Compatibility, montadas por [`prototipos/arte3d/campus.gd`](../prototipos/arte3d/campus.gd). No jogo, o chão também é peça do Blender.

### Princípios

1. **Mundo e interface são claros.** O campus tem manhã, tarde e uma noite curta (25% do dia), mas a luz de referência é a do meio-dia, e os painéis entram por cima com fundo opaco. Quem separa os dois é a cor (creme e branco sobre verde), a borda e a sombra; por isso card, janela e plaquinha sempre têm sombra.
2. **O escritório é madeira, o datacenter é concreto.** O chão diz onde se está; os racks escuros são o maior bloco preto da cena e puxam o olho para o que o lab tem de mais caro.
3. **Âmbar é luz de máquina ligada.** Tela acesa, LED, faixa de corredor. Mesa sem ninguém fica com a tela apagada.
4. **Cor saturada só em quem importa.** Roupa da equipe, avisos e LEDs. Madeira, parede, concreto e gramado ficam em tons médios.

### Paleta

| Elemento | Cor | Observação |
| --- | --- | --- |
| Gramado / caminhos e fundo | `#93ad72` / `#d9cfb8` | |
| Piso do escritório / linhas do grid | `#c9a877` / `#b8966a` | Grid discreto |
| Piso do datacenter | `#b9bdb8` | Concreto |
| Parede / topo da parede | `#e6e0d2` / `#f2ead8` | O topo claro desenha a planta da sala |
| Vidro | `#9fc6d6` | Opaco: transparência custa ordenação no Compatibility |
| Madeira / metal | `#e2c795` / `#8d958f` | |
| Rack, monitor, contorno de aviso | `#2c3230` | |
| Tapete | `#cf8f7a` | Marca áreas de equipe ou convivência |
| Copa e planta / tronco / vaso | `#6fa354` / `#8a6a4a` / `#d9784f` | |
| Tela, LED normal | `#ffb000` | Igual a `colors.accent` |
| LED saudável, LED com falha | `#8be36b`, `#ff6a4d` | Iguais a `good` e `bad` |
| Pesquisa, Treino, Produto | `#7a5be0`, `#d9568f`, `#1f97a8` | Roupa; nenhuma repete cor de estado |
| Segurança | `#ece7dc` | Roupa clara, como jaleco: separa por luminosidade, sem gastar outra cor saturada |
| Sem equipe | `#8a8474` | Neutro, de propósito |
| Roupa do fundador | `#39424a`, `#2f4a7a`, `#7d3045`, `#d8ccb0` | Fora das cores de equipe, para não parecer funcionário |

São as cores do material, antes da luz: na tela o piso e o gramado aparecem mais claros.

### Formas

- **Grid de 1 m**, como no protótipo. Mesa ocupa 2 x 1, rack 1 x 1.
- **Peças de cantos arredondados**, cor chapada, sem textura. Cada tipo de móvel é uma malha só, para caber num `MultiMesh`.
- **Pessoas** com cerca de 1,5 m e cabeça grande, sem esqueleto. Rosto com olhos, sobrancelha, nariz, boca e orelhas, em quatro formatos. Rosto, pele, cabelo e óculos variam por colaborador e saem do id, então a mesma pessoa tem sempre a mesma cara. A roupa mostra a equipe, e o cordão do crachá tem a cor do lab.
- **Aviso** sobre a cabeça, só em estado fora do normal: losango vermelho para moral baixa, bola amarela para sem mesa ou ocioso. Sempre com contorno escuro e **tamanho constante na tela**, qualquer que seja o zoom. Clicar dá o motivo.
- **Paredes recortadas:** as duas do fundo com 1,4 m, as duas da frente com 0,35 m.
- **Entorno:** gramado, caminhos e árvores redondas. São cenário e saem primeiro se faltar desempenho.
- **Todo objeto é modelado no Blender** (regra do Rodrigo, 21/12/2026) e exportado em `.glb`. Nada de primitivas do Godot nem de kits prontos no jogo. Veja "Peças" abaixo.
- **Câmera** ortográfica isométrica, girando em passos de 90°.

- **Posto de agente não tem cadeira.** A estação é uma torre de seis faces, escura como os racks, com telas em volta: de longe, some a mesa de madeira e aparece a máquina. À noite, com o escritório vazio, as estações seguem acesas. Ganha-se a leitura de quem trabalha ali sem nenhum texto; paga-se um escritório menos acolhedor, que é a intenção. A marca é só um friso, para a torre apagada não parecer ligada em labs de marca amarela.

### Peças

**Troféus** são peças de 1 x 1 m sobre `_pedestal()`, com placa dourada na frente. O que os distingue de longe é a silhueta de cima do pedestal, então cada um tem uma só forma grande. Com o ícone da aba e o contorno âmbar do aviso, eles são a cara das conquistas. O emblema de uma conquista ganha é a exceção ao "ícone parado nunca é âmbar": aceso ou apagado é a informação do cartão. Ganha-se um prêmio que fica à vista no escritório; paga-se uma peça nova por objeto, e por isso só 13 das 56 conquistas têm um.

![Vitrine das peças: postos, avatares, avisos e racks nos três estados](img/pecas-3d.png)

A fonte é [`arte/blender/pecas.py`](../arte/blender/pecas.py): cada função modela uma peça e exporta um `.glb` em `assets/modelos/`. Para mudar uma peça, edite a função e rode:

```bash
blender -b --factory-startup --python-exit-code 1 -P arte/blender/pecas.py -- assets/modelos
godot --headless --import
```

| Peça | Triângulos |
| --- | ---: |
| Corpo em pé / sentado | 1.302 / 1.270 |
| Rosto (cada um dos quatro) | 788 |
| Cabelo curto / coque / longo / raspado | 312 / 458 / 430 / 330 |
| Cabelo cacheado / rabo / topete / Chanel | 738 / 416 / 444 / 430 |
| Blazer / moletom / colete | 260 / 306 / 280 |
| Barba / óculos / fone / cachecol | 184 / 144 / 308 / 164 |
| Refeição / caneca / mochila | 122 / 96 / 178 |
| Balão de pensamento / símbolo do motivo (13) | 367 / 5 a 44 |
| Mesa com computador / cadeira | 280 / 248 |
| Rack | 260 |
| Estação de agentes / mesa de supervisão | 572 / 346 |
| Árvore / planta | 420 / 346 |
| Módulos de parede, coluna e piso (1 m) | 4 a 46 |
| Quadro / aviso grave / aviso de atenção | 62 / 16 / 336 |
| Marcas de obra: grade / origem / proibida / seta | 16 / 24 / 6 / 2 |
| Antena / guindaste / placa de terreno | 478 / 472 / 88 |
| Espaço apagado: piso / parede / divisa / placa de aluga | 6 / 10 / 36 / 178 |
| Maquetes dos endereços (`predio_*`) | 500 a 2214 |
| Gerador / baterias | 258 / 414 |
| Aviso de conserto / de energia / poça | 88 / 40 / 28 |
| Serra: montanha / pinheiro | 81 / 120 |
| Deserto: rocha / cacto / painel solar | 72 / 138 / 68 |
| Polo: galpão / chaminé | 58 / 176 |
| Litoral: contêineres / palmeira | 384 / 310 |
| Torre de energia | 360 |
| Chão (gramado, caminho, obra, neve, areia, pátio, mar) | 2 |
| Troféus: paper / globo / foguete | 158 / 558 / 368 |
| Troféus: robô / escudo / garagem | 430 / 214 / 238 |

- **Um material para tudo.** Cada face aponta para um quadradinho de `paleta.png`, e `peca.gdshader` troca equipe, pele, cabelo e luzes por instância. Assim todas as cópias de uma peça saem numa chamada de desenho.
- **Membros que se mexem.** O segundo UV da malha marca braços e pernas (U = 0,125 e 0,25 pernas, 0,375 e 0,5 braços, x negativo primeiro; V = quanto a junta do meio dobra) e o shader gira cada um conforme `Pecas.Gesto`. Malha sem a marca fica parada.
- **No código**, use `Pecas.varias("rack", posicoes, dados)`, com `Pecas.variacao(equipe, pele, cabelo, luz)` para cada cópia. O cabelo é uma peça à parte, na mesma posição do avatar. Roupa, barba e acessório do fundador seguem a mesma regra (`Pecas.do_fundador`).
- **Pessoa é um conjunto de camadas** na mesma posição: corpo, rosto, cabelo e o que mais ela usar (`Pecas.da_equipe` e `Pecas.do_fundador`). Sentada, tudo menos o corpo sobe 3 cm. O crânio é igual nos quatro rostos, então todo cabelo serve em todos.
- **Rosto esculpido e reduzido:** o script esculpe uma malha densa, reduz para 460 triângulos e copia as normais da densa. O rosto parece liso por uma fração do custo. Rosto não projeta sombra: a do nariz caía na boca e parecia bigode.
- **Membros marcados em UV2**, para o shader animar sem esqueleto. U é o membro (0 tronco e cabeça; 0,125 e 0,25 pernas; 0,375 e 0,5 braços; o menor de cada par é o lado direito da pessoa) e V é a dobra do cotovelo ou joelho, de 0 a 1. Alturas em pé: ombro 0,93 m, cotovelo 0,745, quadril 0,50 e joelho 0,27. `test_pecas.gd` confere.
- **Tom da mesma cor:** escreva `"roupa:sombra"`, `"pele:corado"`, `"pele:rubor"` ou `"pele:boca"` no lugar do nome da cor. Acompanha a cor de cada instância e não gasta quadradinho da paleta.
- **Uma peça só:** `--so=barba,acess_fone` no fim do comando exporta só as citadas.
- **Limites** por peça ficam em `Pecas.LIMITES`, e `test_pecas.gd` cobra. São estimativa: falta medir numa GPU real.
- **Cor nova** entra na `PALETA` do script. A ordem das linhas 2 a 5 é lida pelo shader.
- **LOD automático desligado** na importação: ele deformava avisos e cabelos de longe, e as peças já são leves.

![Pessoas: antes em cima, depois embaixo](img/pessoas.png)

### Luz

Ao meio-dia, uma luz direcional quente (`#fff1d6`, energia 0,5) com sombra e ambiente azulado (`#c9d6ea`, energia 0,34). As outras horas são quadros em `mundo3d/ceu.gd`: manhã clara, fim de tarde alaranjado e noite azul, com o escritório aceso enquanto houver alguém dentro. Pinte peças novas olhando para o meio-dia. Mais que isso estoura as paredes para branco. Telas, LEDs e avisos usam material sem sombreamento, não emissão: a emissão somada à luz estourou o âmbar para amarelo.

### Teste com 200 colaboradores

![Andar com 200 pessoas em 20 ilhas](img/estudo-3d-lotado.png)

Vista do andar inteiro em 1600 x 900 (`campus.gd -- --lotado`), com 619 mil triângulos em 44 chamadas de desenho:

- **A equipe se lê** pela cor da roupa, porque cada bloco de ilhas é de uma equipe. Com equipes misturadas não foi testado.
- **O aviso não se lia** no tamanho original: tinha poucos pixels e o amarelo se confundia com os monitores âmbar. Daí o contorno, a forma própria e o tamanho constante.
- **O rosto e a pessoa não se leem** nessa distância, e tudo bem: identidade fica para o zoom próximo ou o clique.

O custo com 200 avatares e 2.000 racks está em [`fase4-prototipo.md`](fase4-prototipo.md).

## Trade-offs

| Escolha | Ganha | Paga |
| --- | --- | --- |
| Um só estilo, sem seletor de tema | Uma combinação para testar e manter | Quem prefere fundo escuro não tem opção no jogo; o JSON escuro já existe, falta o seletor |
| Fonte monoespaçada | Números alinham em coluna sem esforço | Ocupa mais largura; textos longos quebram mais cedo |
| Sem linhas de tela (`shape.scanlines` em 0) | Texto mais nítido | Menos cara de monitor antigo |
| Suavização de serrilhado no 3D (MSAA 2x) | Beiradas mais limpas | Custa vídeo; não medido em GPU real. Desliga em `project.godot` |
| Escolha de lugar por cartão com foto (`ui/cartao_foto.gd`), tirada do próprio jogo | Compara de relance, com pouco texto | A foto envelhece se a cena mudar: rode `tools/fotos_lugares.gd` de novo |
| Cor chapada sem textura no 3D | Arte barata e poucos materiais | Menos riqueza de perto; o zoom máximo precisa de limite |
| Pendências calculadas do estado, sem guardar "lido" | Some sozinha quando resolvida e não entra no save | O jogador não consegue dispensar uma sugestão que não quer seguir |
| Confirmação em ações sem volta | Um clique errado não custa a partida | Um clique a mais para quem já decidiu |
| Sub-abas | Preço, demanda e receita aparecem sem rolar | Um clique a mais para ir de rivais a ranking |
| Telas sem explicação | Menos texto entre o jogador e o número | Quem pula o tutorial depende do "?" para entender uma regra |
| Espaço não alugado apagado, e não vazio | O limite do lab se lê no chão, sem abrir tela | Uma mancha escura no escritório claro; por isso ela tem divisória e placa, para não parecer sombra nem erro |
| Mini-linha sem eixo nos KPIs | Dá para ver subir ou cair sem ler | Não serve para comparar um KPI com outro: cada linha tem a sua escala |
| Campus como tela do jogo | Um jogo só: a decisão acontece onde a coisa está | Mais custo de vídeo que painéis 2D; quem quer só números abre as abas pelo teclado |
| Prédio que se monta sozinho | Funciona já, sem regra nova nem save | O jogador ainda não constrói nem escolhe onde ficam as coisas |
| Caminhada numa grade de 1/6 m (`Caminhos`), com a sombra de cada peça tirada da malha dela | Ninguém atravessa móvel nem parede, e peça nova já nasce como obstáculo | Cerca de 1 ms por rota no prédio grande |
| O dia começa às 6h e cada um chega até 1h antes da entrada, em ordem que muda a cada manhã (`Rotina.chegada`) | A equipe se senta perto da hora, e a fila na porta fica menor | A hora anda uns 14% mais depressa de dia, e o amanhecer passa com o escritório vazio; com 150 pessoas, ou em 3x, ainda há quem se sente depois da entrada |
| Quem anda olha 1,2 m à frente, desvia para a direita e espera a vez (`Multidao`); a porta recebe um de cada vez por lado | Ninguém passa por dentro de ninguém, e chegada grande vira fila | Dobra o custo dos funcionários com 150 pessoas; quem fica barrado pelo tempo de andar 4 m pede licença e passa rente |
| Janelas flutuantes, não painéis fixos | O campus aparece inteiro enquanto se joga | Um painel aberto cobre o centro da cena, e o jogador gerencia janelas |
| Todo objeto modelado no Blender | Identidade própria e controle de forma, cor e peso | Mais trabalho por peça que usar kit pronto |
| Interface clara sobre mundo claro | Jogo e painéis parecem uma coisa só | Menos separação que o escuro, compensada com sombra; cansa mais em sala escura; cores de estado e de lab precisam ser mais fechadas |
| Campus com jardim e cantos arredondados | Identidade própria do lugar, bom para crescer em vários prédios | Mais modelos e mais triângulos que uma maquete de caixas |
| Rosto com traços nas pessoas | Dá para reconhecer cada um de perto e o retrato do fundador tem expressão | A pessoa em uso passa de cerca de 700 para 2.500 triângulos, e a expressão é fixa: não muda com a moral |
| Pensamento em balão passageiro, não um rótulo fixo | O campus parece vivo e o olho vai para o que mudou | Quem não estava olhando perde o balão; por isso o motivo também fica no card da pessoa |
| Equipe pela cor da roupa | Lê de longe com muita gente | Só cabem poucas equipes, e quem não distingue as cores precisa do clique ou de um ícone |

## Distância do Software Inc

O [backlog](backlog.md) lista o jogo como referência de leitura e mecânica, não de arte. O Campus diurno é a mais próxima dele das três direções, por ter gramado e luz do dia, então a distância precisa ser cuidada nos modelos:

- datacenter como prédio próprio e dominante, em escala industrial, não uma sala de servidores;
- móveis arredondados e pessoas de cabeça grande com rosto próprio, desenhados do zero;
- âmbar como luz de máquina e a fonte de terminal na interface;
- campus isolado com jardim, sem ruas, carros ou quarteirões de cidade.

Nenhuma imagem ou modelo do jogo foi usado aqui.

## Pontos em aberto

- Texto menor ainda abaixo dos 18 px em 1080p que a diretriz de acessibilidade do Xbox pede; só em 125% chega lá.
- Encurtar os parágrafos no topo dos cards.
- Montar o moodboard no Figma com fotos reais de labs e datacenters. O arquivo "SingulArity: guia visual" ainda traz a paleta escura da interface e precisa receber a clara; enquanto divergirem, valem o JSON e este guia.
- Medir as peças numa GPU real e ajustar `Pecas.LIMITES`.
- Dar aos painéis uma versão compacta: abertos, eles cobrem o centro da tela.
- Testar equipes misturadas na mesma sala.
- Definir como um rack mostra a geração da GPU (altura, cor do painel ou quantidade de LEDs).
