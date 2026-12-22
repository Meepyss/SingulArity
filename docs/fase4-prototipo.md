# Fase 4: protótipo descartável do mundo 3D

Primeiro item da Fase 4 no [`backlog.md`](backlog.md) ("Decisões antes de começar"): uma sala, mesas no grid e colaboradores andando até a mesa, para medir o custo real antes de assumir a fase. O código está em [`prototipos/mundo3d/`](../prototipos/mundo3d/) e **não deve ser promovido para o jogo**: ele existe para gerar números e decisões. Quando a Fase 4 começar de verdade, a camada `world3d/` é escrita do zero com o que está aqui como referência.

## O que o protótipo faz

| Peça | Como foi feita | Por quê |
| --- | --- | --- |
| Sala 14 x 10 m | Primitivas do Godot (`BoxMesh`, `CapsuleMesh`), paredes baixas, porta e copa | Nenhum asset externo, nada de arte de terceiros |
| Câmera | Ortográfica isométrica, gira em passos de 90°, zoom e pan | É o padrão do gênero e esconde a falta de detalhe |
| Construção | Grid de 1 m, prévia verde/vermelha, rotação, custo ao vivo, desfazer | Testa o fluxo do modo construção |
| Mobília automática | Tecla M: uma mesa para cada colaborador sem mesa | Simula o "modo automático" para quem não quer construir |
| Colaboradores | Um avatar por funcionário da `Simulation`; cor da equipe, indicador de moral baixa, "sem mesa", sem equipe e crunch | Valida a leitura de estado sobre o avatar |
| Navegação | `NavigationRegion3D` com re-bake a cada móvel e `NavigationAgent3D` por avatar | Testa o custo de pathfinding com layout mudando |
| Clique no avatar | Mostra nome, equipe, moral e salário | Ponte para o painel de Pessoas |
| Simulação | Só lê `GameState.sim.state` e só chama ações públicas (`hire`, pausa, velocidade) | Prova que a regra "3D só lê e envia ações" se sustenta |

O layout (mesas, plantas, gasto em obra) fica **local na cena**: ainda não existe modelo de layout no `WorldState` nem ação de compra de item. O gasto aparece no HUD mas não sai do caixa.

### Como rodar

```bash
godot --path . res://prototipos/mundo3d/escritorio.tscn           # jogar com janela
godot --headless -s prototipos/mundo3d/fumaca.gd                   # fumaça: todo mundo senta?
xvfb-run godot -s prototipos/mundo3d/fumaca.gd -- --screenshot=/tmp/sala.png
prototipos/mundo3d/bench_matriz.sh > bench.txt                     # benchmark nos 3 renderers
```

Controles: B construir, Tab troca item, R gira, clique coloca, Ctrl+Z desfaz, M mobília automática, H contrata, Espaço pausa, 1 a 3 velocidade, Q/E gira a câmera, roda zoom, WASD ou botão do meio move.

## Medições

### Onde foi medido

Container de nuvem com 4 núcleos e renderização por software (`llvmpipe`), sem Vulkan. Por isso:

- **FPS e tempo de frame não representam uma máquina real** e não devem ser usados para decidir nada.
- **Draw calls, tempo de script, tempo de física e tempo de bake** são custo de CPU e de estrutura da cena, e valem como comparação entre abordagens.
- Forward+ e Mobile caíram para Compatibility (sem Vulkan), então a comparação de renderers ainda precisa rodar numa máquina com GPU: `bench_matriz.sh`.

### Resultados (Compatibility, sombra direcional ligada salvo indicação)

Cena do benchmark: chão de 60 x 60 m, 120 mesas como obstáculos, racks por `MultiMesh` num galpão ao lado, avatares andando sem parar entre pontos aleatórios.

| Carga | Avatares como | Sombra | Draw calls | Física (ms/frame) | Script dos avatares (ms/frame) |
| --- | --- | --- | ---: | ---: | ---: |
| 50 avatares, 500 racks | Nós (`NavigationAgent3D` + `Label3D`) | sim | 864 | 0,73 | 0,02 |
| 50 avatares, 500 racks | Nós | não | 238 | 0,82 | 0,03 |
| 50 avatares, 500 racks | `MultiMesh` + consulta de caminho | sim | 466 | 0,06 | 0,18 |
| 50 avatares, 500 racks | `MultiMesh` | não | 124 | 0,13 | 0,20 |
| 200 avatares, 2.000 racks | Nós | sim | 2.060 | 2,67 | 0,06 |
| 200 avatares, 2.000 racks | Nós | não | 580 | 3,07 | 0,06 |
| 200 avatares, 2.000 racks | `MultiMesh` | sim | 467 | 0,07 | 0,54 |
| 200 avatares, 2.000 racks | `MultiMesh` | não | 124 | 0,11 | 0,49 |

Outros números:

- **Bake da navegação:** cerca de 1 ms na sala do protótipo e 18 a 23 ms num andar de 60 x 60 m com 120 mesas, síncrono.
- **Código:** cerca de 1.000 linhas de GDScript para sala, câmera, construção, avatares, fumaça e benchmark, sem nenhum asset.

### Renderers numa GPU real (notebook do Rodrigo)

Intel Iris Xe integrada (Alder Lake GT2), Mesa 25.2.8, Zorin OS 18.2 com Wayland, **Godot 4.8** (não o 4.6 do projeto), commit `585fb5d`. Nenhum fallback: Mobile e Forward+ rodaram em Vulkan 1.4, Compatibility em OpenGL 4.6. Uma rodada por caso, com o PC em uso; três casos do Forward+ não terminaram porque as janelas foram fechadas.

FPS médio (maior é melhor):

| Avatares / racks | Modo | Sombra | Compatibility | Mobile | Forward+ |
| --- | --- | --- | ---: | ---: | ---: |
| 50 / 500 | nós | sim | 435 | 399 | 346 |
| 50 / 500 | nós | não | 862 | 778 | 493 |
| 50 / 500 | `MultiMesh` | sim | 603 | 452 | 349 |
| 50 / 500 | `MultiMesh` | não | 1.035 | 882 | 593 |
| 200 / 2.000 | nós | sim | 245 | 265 | 210 |
| 200 / 2.000 | nós | não | 418 | 475 | sem dado |
| 200 / 2.000 | `MultiMesh` | sim | 401 | 377 | sem dado |
| 200 / 2.000 | `MultiMesh` | não | 719 | 643 | sem dado |

- Forward+ foi o mais lento nos cinco casos comparáveis; Compatibility venceu o Mobile em seis de oito.
- Todos os casos passaram de 200 fps, inclusive a meta do backlog (200 avatares e 2.000 racks) com sombra, num vídeo integrado.
- A cena é simples (primitivas, uma luz). Forward+ só compensaria com muitas luzes, GI ou pós-processo, que o estilo proposto não usa.
- Diferenças pequenas entre Compatibility e Mobile podem ser ruído; os FPS absolutos podem mudar no 4.6.

### Com as peças do Blender

Mesma cena com 200 avatares e 2.000 racks em `MultiMesh`, com sombra, trocando as primitivas dos avatares e racks pelas peças definitivas (`--pecas=1`). Medido no container, em `llvmpipe`:

| Peças | Draw calls | Triângulos por frame, com sombra | FPS por software |
| --- | ---: | ---: | ---: |
| Primitivas | 467 | 305 mil | 19 |
| Blender | 467 | 3,1 milhões | 4,9 |

Com as pessoas novas (rosto, mãos e cabelos) a mesma cena vai a 3,9 milhões de triângulos e 468 chamadas.

O jogo monta diferente do benchmark: cada pessoa tem duas poses, rosto, cabelo e às vezes óculos. Conta para 200 pessoas e 2.000 racks, somando os triângulos de cada peça na imagem e nas três passadas de sombra:

| Cena, com sombra | Pessoas antigas | Pessoas novas | Novas, sem desenhar a pose fora de uso |
| --- | ---: | ---: | ---: |
| 200 pessoas | 0,99 milhão | 2,59 milhões | 1,57 milhão |
| 200 pessoas e 2.000 racks | 3,07 milhões | 4,67 milhões | 3,65 milhões |
| Chamadas das pessoas | 12 | 48 | 48 |

Rosto não faz sombra: um miolo de 64 triângulos dentro do corpo faz a sombra da cabeça. O contador de triângulos do Godot mostrou menos que a conta (2,37 em vez de 2,59 milhões), sem causa identificada; a tabela usa a conta, que é o pior caso.

As chamadas de desenho não mudam; os triângulos crescem dez vezes. O FPS por software não representa uma máquina real. Falta rodar no notebook com a Iris Xe:

```bash
godot -s prototipos/mundo3d/bench.gd --rendering-method gl_compatibility -- --mode=multimesh --pecas=1
```

Se ficar pesado, o primeiro corte é a sombra dos racks. O segundo é não desenhar a pose que não está em uso.

### O que os números dizem

1. **Draw call é o gargalo estrutural, não a física.** Cada objeto com malha e material próprios vira uma chamada, e a sombra direcional multiplica isso por cerca de 3,5 no Compatibility. Só as 120 mesas soltas já custam 120 chamadas. No jogo, mobília igual precisa ser agrupada (`MultiMesh` por tipo de item ou malha mesclada por sala), e não um nó por móvel.
2. **Avatar como nó não escala para 200 colaboradores.** Com `NavigationAgent3D` + `Label3D` por avatar foram 2.060 draw calls e ~3 ms de física por frame. Com `MultiMesh` e caminho pedido direto ao `NavigationServer3D`, 467 chamadas e ~0,5 ms de script. A meta de "200 colaboradores" do backlog pede o segundo modelo desde o início.
3. **Indicador sobre o avatar só quando há algo a dizer.** Um `Label3D` por avatar é um draw call a mais por avatar. O indicador deve aparecer só em estado anormal (moral baixa, sem mesa, ocioso) ou ser um `MultiMesh` de ícones.
4. **Racks por `MultiMesh` são baratos.** 2.000 racks não mudaram o número de chamadas de forma relevante. O datacenter em escala industrial é viável desde que cada tipo de equipamento seja um `MultiMesh`.
5. **O bake precisa de geometria montada em código.** Deixar o Godot ler as malhas visuais para o bake gera aviso de desempenho (ele copia da GPU para a CPU e trava a renderização). O protótipo monta a geometria a partir das malhas primitivas. No jogo, a geometria de navegação deve sair do modelo de layout (o grid), não da cena.
6. **Bake síncrono serve para uma sala, não para um prédio.** 20 ms por móvel colocado num andar grande vira travada perceptível. Caminhos: bake por sala ou por pedaço, ou bake em thread com a malha antiga valendo até a nova ficar pronta.
7. **A separação simulação/3D se sustentou.** O protótipo não mudou nada em `sim/` nem em `ui/`, e os 108 testes, a simulação de fumaça e a fumaça da interface continuam passando. O que faltou na simulação para o 3D ter sentido de jogo está em "O que falta na simulação" abaixo.

## Decisões propostas

### Estilo de arte e pipeline

**Proposta:** low-poly isométrico com cores chapadas e uma luz direcional com sombra, como no protótipo. Mobília e prédios em Blender exportados como glTF, sem kits prontos (decisão do Rodrigo em 21/12/2026: todo objeto é modelado no Blender). Avatares estilizados sem esqueleto (corpo e cabeça separados, animação procedural de andar, sentar e digitar).

- Ganha: custo de arte baixo, leitura clara com muita gente na tela, funciona bem em Compatibility e em máquina fraca.
- Paga: visual menos rico; animação procedural tem teto (gestos, reunião e interação entre avatares ficam limitados). Se um dia quisermos avatares com esqueleto, o custo de arte e de CPU (skinning) sobe bastante.
- Atenção: kits CC0 dão cara genérica. O guia visual próprio (paleta, forma dos móveis) precisa vir antes de produzir assets, como o backlog já pede.

### Renderer

O projeto usa Compatibility hoje. O protótipo roda bem nele com o estilo proposto.

| Renderer | Ganha | Paga |
| --- | --- | --- |
| Compatibility (atual) | Build web para o itch.io continua funcionando; roda em máquina fraca e integrada; nada muda no projeto | Iluminação mais simples (poucas luzes por objeto, sem GI); sombra cara em draw calls; menos efeitos de pós-processo |
| Mobile | Vulkan com custo moderado; mais luzes | Não exporta para web; exige Vulkan ou D3D12 |
| Forward+ | Melhor iluminação (muitas luzes, SSAO, GI); lida melhor com muitas chamadas | Não exporta para web; pesa em máquina fraca; muda a cara dos painéis já feitos |

**Proposta:** manter Compatibility. Na Iris Xe ele segurou mais de 400 fps com 200 avatares e 2.000 racks por `MultiMesh` com sombra e foi o mais rápido na maior parte dos casos, então não há motivo para perder o build web. Reavaliar só se o guia visual pedir muitas luzes dinâmicas ou GI. A decisão final é do Rodrigo.

### Modo automático

**Proposta:** quem não constrói recebe um escritório e um datacenter "padrão" que acompanham o tamanho da equipe e do compute, com móveis básicos e uma penalidade pequena de produtividade e eficiência (por exemplo, 5% a 10%, número em `balance.json`). Construir à mão destrava itens melhores (computadores de geração nova, salas de reunião, refrigeração líquida) que superam o padrão.

- Ganha: o 3D vira escolha, não obrigação, como o pilar de liberdade pede; o bot e a telemetria jogam no modo automático sem mudança.
- Paga: precisa de balanceamento para o ganho de construir valer o tempo; se a penalidade for alta, vira obrigação; se for baixa, ninguém constrói.

## O que falta na simulação

Para o 3D ter efeito de jogo, a simulação precisa ganhar (em `sim/`, testado headless, antes de qualquer cena):

- Modelo de layout no `WorldState` (prédios, andares, grid, itens) com save versionado e migração.
- Catálogo `data/items/` validado pelo `DataRegistry` (o `itens.json` do protótipo é só um rascunho).
- Ações públicas: comprar, mover e vender item, com custo saindo do caixa.
- Regras de efeito: mesa por colaborador, conforto e qualidade de computador afetando moral e produtividade.

## Estimativa de custo da fase

Com o que o protótipo mostrou, os itens mais caros da Fase 4 são, em ordem: arte (mobília, prédios, avatares), o modelo de layout com save e balanceamento, e a otimização (agrupamento por `MultiMesh`, bake por pedaço, indicadores). Câmera, grid e pathfinding básico saíram rápido e não são o risco. O backlog estima que a fase custa mais do que as Fases 1 e 2 somadas; o protótipo não contradiz isso, mas mostra que o custo está concentrado em arte e em sistemas de simulação, não na parte 3D em si.

## Próximos passos sugeridos

1. Confirmar a escolha do renderer (a medição na Iris Xe favorece Compatibility).
2. Fechar o guia visual (moodboard no Figma) antes de qualquer asset.
3. Modelo de layout e catálogo de itens na simulação, com testes headless, sem cena.
4. Só então a camada `world3d/` definitiva, já com `MultiMesh` para mobília e avatares.
