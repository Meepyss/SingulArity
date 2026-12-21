# Guia visual: Terminal de Operações

Estilo escolhido pelo Rodrigo em 21/12/2026 entre três propostas. A ideia: o jogador comanda o lab de uma mesa de operações. A interface é o terminal; o mundo 3D é o que esse terminal monitora.

A parte de interface descreve o que está no código. A parte de 3D é **proposta**: define paleta e formas antes de produzir qualquer asset, como o [`backlog.md`](backlog.md) pede, e pode mudar no moodboard do Figma.

## Interface

Os valores moram em [`ui/temas/terminal.json`](../ui/temas/terminal.json) e só lá. O `UIKit` lê o arquivo e monta o `Theme` do Godot. Os nomes dos tokens (`colors.accent`, `labs.helix`...) servem como nomes de variáveis no Figma.

| Papel | Token | Cor |
| --- | --- | --- |
| Fundo da tela | `colors.bg` | `#0b0a07` |
| Fundo de card | `colors.card` | `#13110c` |
| Borda | `colors.border` | `#3a3322` |
| Texto | `colors.text` | `#efe3c4` |
| Texto secundário | `colors.muted` | `#a0957d` |
| Destaque, seleção, jogador | `colors.accent` | `#ffb000` |
| Bom, atenção, ruim | `good`, `warn`, `bad` | `#8be36b`, `#ffe066`, `#ff6a4d` |

Regras:

- **Fonte:** IBM Plex Mono em tudo (licença OFL, em `ui/fontes/`). 600 em títulos e números grandes, 400 no resto.
- **Âmbar é ação ou foco.** Título, item selecionado, barra de progresso e a linha do jogador nos gráficos. Texto corrido nunca é âmbar.
- **Verde, amarelo e vermelho são só estado.** Não use como cor de categoria.
- **Cantos retos, borda de 1 px, título de card sobre a borda** e em maiúsculas (`UIKit.card("Título")` já faz).
- **Barras em blocos** (`UIKit.progress`).
- **Contraste mínimo** de 4,5:1 em texto e 3:1 em linhas de gráfico. O teste `test_temas.gd` cobra os dois.
- **Texto longo usa `UIKit.wrap`, não `UIKit.label`.** Fonte monoespaçada é larga, e uma linha que não quebra empurra o log para fora da tela. O `ui_smoke.gd` falha se isso acontecer em 1600 px.

As sete cores de lab foram escolhidas para continuar distintas entre si em visão normal e nas simulações de protanopia e deuteranopia (menor distância OKLab entre dois labs: 19,4 e 11,1; os pisos usados foram 15 e 8). Trocar uma delas pede refazer essa conta.

## Mundo 3D (proposta)

![Estudo de paleta e formas: escritório e datacenter](img/estudo-3d.png)

A imagem é um estudo feito só com primitivas no renderer Compatibility ([`prototipos/arte3d/estudo.gd`](../prototipos/arte3d/estudo.gd)). Serve para julgar cor, proporção e leitura, não como asset.

### Princípios

1. **O fundo é o do terminal.** O prédio flutua sobre o mesmo quase preto da interface, e assim os painéis entram por cima sem emenda.
2. **O escritório é quente e o datacenter é escuro.** Gente trabalha em madeira e parede clara; máquina vive no escuro, desenhada pelos LEDs. Dá para saber onde se está sem ler nada.
3. **Âmbar é luz de máquina ligada.** Tela acesa, LED, faixa de corredor. Mesa sem ninguém fica com a tela apagada, então a sala mostra a ocupação sozinha.
4. **Cor saturada só em quem importa.** Cenário em tons de terra; a roupa da equipe e os avisos são os pontos de cor.

### Paleta

| Elemento | Cor | Observação |
| --- | --- | --- |
| Piso do escritório / linhas do grid | `#4a4436` / `#5a5342` | Grid sempre visível, discreto |
| Piso do datacenter | `#2f2d28` | |
| Parede / topo da parede | `#b8a98a` / `#efe3c4` | O topo claro desenha a planta da sala |
| Madeira / metal | `#8a6a42` / `#3b3930` | |
| Rack, monitor | `#1d1b16` | Corpo escuro para o LED aparecer |
| Tela, LED normal | `#ffb000` | Igual a `colors.accent` |
| LED saudável, LED com falha | `#8be36b`, `#ff6a4d` | Iguais a `good` e `bad` |
| Planta / vaso | `#5f9a4a` / `#a5583c` | |
| Pesquisa, Treino, Produto | `#9f7dff`, `#e87bb0`, `#43bbc5` | Roupa; nenhuma repete cor de estado |
| Sem equipe | `#a0957d` | Neutro, de propósito |

### Formas

- **Grid de 1 m**, como no protótipo. Mesa ocupa 2 x 1, rack 1 x 1.
- **Peças em blocos, com poucas faces** e cor chapada, sem textura. Cada tipo de móvel é uma malha só, para caber num `MultiMesh`.
- **Avatar** sem esqueleto: tronco em cone truncado, cabeça e cabelo, com cerca de 1,5 m e cabeça grande. Rosto sem traços. Tom de pele e cabelo variam por colaborador; a roupa mostra a equipe.
- **Aviso** em losango sobre a cabeça, só em estado fora do normal: vermelho para moral baixa, amarelo para sem mesa ou ocioso. Clicar dá o motivo.
- **Paredes recortadas:** as duas do fundo com 1,4 m, as duas da frente com 0,35 m.
- **Câmera** ortográfica isométrica, girando em passos de 90°.

### Luz

Uma luz direcional quente (`#ffe9c4`) com sombra e ambiente frio e fraco (`#cfc6e0`). Telas e LEDs usam material sem sombreamento, não emissão: no estudo, a emissão somada à luz estourou o âmbar para amarelo.

## Trade-offs

| Escolha | Ganha | Paga |
| --- | --- | --- |
| Um só estilo, sem seletor de tema | Uma combinação para testar e manter | Quem prefere fundo claro não tem opção; um segundo JSON em `ui/temas/` cobre isso no futuro |
| Fonte monoespaçada | Números alinham em coluna sem esforço | Ocupa mais largura; textos longos quebram mais cedo |
| Linhas de tela (`shape.scanlines`) | Personalidade de monitor antigo | Tira um pouco de nitidez; está em 0,1 e pode ir a 0 no JSON |
| Cor chapada sem textura no 3D | Arte barata e poucos materiais | Menos riqueza de perto; o zoom máximo precisa de limite |
| Equipe pela cor da roupa | Lê de longe com muita gente | Só cabem poucas equipes, e quem não distingue as cores precisa do clique ou de um ícone |

## Distância do Software Inc

O [backlog](backlog.md) lista o jogo como referência de leitura e mecânica, não de arte. O que afasta o SingulArity: fundo de terminal no lugar de cidade e gramado, datacenter como prédio próprio e dominante, e âmbar como luz de máquina. Nenhuma imagem ou modelo do jogo foi usado aqui.

## Pontos em aberto

- Levar esta paleta para variáveis no Figma e montar o moodboard com fotos reais de labs e datacenters.
- Testar a leitura com 200 colaboradores: o estudo tem 9.
- Definir como um rack mostra a geração da GPU (altura, cor do painel ou quantidade de LEDs).
