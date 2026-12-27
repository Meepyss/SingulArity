---
name: direcao-de-arte
description: >
  Direção de arte do SingulArity: estilo Campus diurno, paleta e regras das peças 3D feitas no
  Blender. Use ao criar ou mudar qualquer coisa que se vê no jogo (móvel, prédio, pessoa, aviso,
  emblema, luz, cor, ícone, cor de tela), ao propor um visual novo e ao revisar uma imagem do jogo.
  Para layout e uso das telas, junte `interface-do-jogo`; para nós `Control` do Godot, `godot-ui-control`.
---

# Direção de arte do SingulArity

O jogo é um campus de laboratório de IA visto de cima, claro e acolhedor, onde a máquina ligada
brilha em âmbar. Esta skill diz como decidir e conferir. Os valores exatos ficam nas fontes
abaixo, para não existirem em dois lugares.

## Onde está a verdade

| O quê | Fonte |
| --- | --- |
| Princípios, formas, trade-offs e decisões do Rodrigo | `docs/guia-visual.md` |
| Cores do mundo 3D | `PALETA` em `arte/blender/pecas.py` |
| Cores, cantos e fontes da interface | `ui/temas/claro.json` |
| Limite de triângulos por peça | `Pecas.LIMITES` em `assets/modelos/pecas.gd` |
| Luz por hora do dia | `QUADROS` em `mundo3d/ceu.gd` |
| Móveis e prédios à venda | `data/campus/` |

Se o guia e o código divergirem, vale o código; corrija o guia no mesmo PR. Leia a seção do guia
sobre o que vai mudar antes de começar.

## Princípios para decidir

1. **Informação antes de enfeite.** Cor saturada é de quem importa: roupa da equipe, aviso, LED.
   Madeira, parede, concreto e gramado ficam em tons médios.
2. **Âmbar é máquina ligada no mundo e ação ou foco na interface.** Não use como decoração.
3. **Verde, amarelo e vermelho são só estado,** e nunca sozinhos: todo aviso tem também forma ou
   símbolo próprio.
4. **O chão diz onde se está.** Escritório é madeira, datacenter é concreto. Os racks são o maior
   bloco escuro da cena.
5. **Tudo se lê de longe primeiro.** De longe importam silhueta, cor da equipe e aviso. Rosto e
   detalhe pequeno são para o zoom próximo.
6. **A marca é do jogador.** O que deve seguir a cor do lab usa `marca` ou `marca_clara`; parede
   pintável usa `parede_pintada`. Roupa de equipe e âmbar das telas não seguem a marca.
7. **Distância do Software Inc.** Ele é referência de mecânica, não de arte. Nada de copiar modelo,
   imagem ou composição. O guia lista o que nos separa dele.

## Paleta: qual nome usar

São os nomes da `PALETA` do script; a cor de cada um está lá.

| Papel | Nomes |
| --- | --- |
| Escritório | `madeira`, `piso`, `piso_linha`, `estofado`, `feltro` |
| Datacenter e máquinas | `piso_dc`, `equipamento`, `servidor`, `metal`, `tecla` |
| Paredes e vidro | `parede`, `parede_topo`, `parede_pintada`, `vidro` |
| Natureza | `gramado`, `caminho`, `copa`, `copa_clara`, `tronco`, `vaso`, `terra` |
| Luz de máquina (muda por instância) | `tela`, `led` |
| Pessoa (muda por instância) | `roupa`, `pele`, `cabelo` |
| Marca do jogador | `marca`, `marca_clara` |
| Conquista | `ouro`, `cristal` |
| Aviso | `aviso_grave`, `aviso_atencao`, sempre com `contorno` |

- Procure primeiro uma cor que já exista. Para um tom da mesma cor use `"roupa:sombra"`,
  `"pele:corado"`, `"pele:rubor"` ou `"pele:boca"`.
- Cor nova entra na `PALETA`, mas o shader lê a ordem das linhas: não reordene nem insira no meio
  sem ajustar `peca.gdshader`. Linha nova muda
  o UV de todas as peças: exporte tudo, sem `--so`.
- As cores são as do material. Na tela o piso e o gramado saem mais claros, então julgue pela
  imagem renderizada ao meio-dia, não pelo hexadecimal.
- Cor de lab na interface não se troca a olho: o conjunto foi conferido para daltonismo (ver guia).

## Peças 3D

**Todo objeto 3D do jogo é modelado no Blender,** por função em `arte/blender/pecas.py`, e
exportado em `.glb`. Nada de primitivas do Godot nem de kits prontos. Primitiva só vale em
protótipo descartável.

Regras de forma:

- 1 unidade = 1 m, origem no chão, frente em -Y no Blender (+Z no Godot).
- Cantos arredondados por chanfro de um segmento, cor chapada, sem textura nem emissão.
- Uma malha e um material por peça, porque as cópias saem num `MultiMesh`.
- Não modele o que a câmera nunca vê: `caixa(..., sem=(...))` tira faces.
- Exagere a silhueta: pessoa tem cabeça grande, objeto tem uma forma que o distingue a 30 m.
- Rosto, cabelo, roupa e acessório são camadas na posição do corpo. Todo cabelo serve nos quatro
  rostos.
- Braço e perna que se mexem precisam da marca em UV2 (ver guia, "Peças").

Passo a passo para uma peça nova:

1. Procure uma peça parecida em `pecas.py` e reaproveite `caixa`, `tubo`, `esfera`, `anel`, `placa`.
2. Escreva a função com o nome da peça e inclua-a em `PECAS`.
3. Dê um limite em `Pecas.LIMITES`, perto do de peças do mesmo porte.
4. Se o jogador compra, acrescente o item em `data/campus/`, com tamanho no grid que contenha a peça.
5. Exporte e importe:

   ```bash
   blender -b --factory-startup --python-exit-code 1 -P arte/blender/pecas.py -- assets/modelos --so=nome_da_peca
   godot --headless --import
   ```

6. Rode `godot --headless -s tests/run_tests.gd`.
7. Olhe a peça na cena, com `campus.gd` abaixo ou no próprio jogo. `--vitrine` e `--lotado` montam
   listas fixas: acrescente a peça nova ao script para ela aparecer.

   ```bash
   xvfb-run -s "-screen 0 1600x900x24" godot -s prototipos/arte3d/campus.gd -- --vitrine --screenshot=/tmp/vitrine.png
   ```

8. Atualize a tabela de peças do guia.

Sem Blender no ambiente, não troque a peça por primitiva: deixe a função escrita e diga que falta
exportar.

## Luz

Pinte olhando para o meio-dia, que é a luz de referência, e confira também à noite. Não aumente a
energia para "dar vida": acima da atual as paredes estouram para branco. Tela, LED e aviso são
material sem sombreamento, não emissão, que transformava o âmbar em amarelo.

## Interface

O tema claro é o padrão. Cor sai de token do `claro.json`, nunca escrita no código. Card branco
sobre janela creme, com borda e sombra para se separar do campus. O âmbar vivo preenche área; texto
e ícone usam o queimado (`accent`). Fonte Barlow, títulos em Barlow Semi Condensed maiúscula. Ícone é traço de 1,8 px em grade de 24.
Informação que tem lugar no mundo vai para a plaquinha do lugar, não para um card novo.

## Conferência antes de entregar

Gere uma imagem do jogo e olhe para ela. Teste verde não prova que ficou bom.

- [ ] De longe, dá para dizer o que é e se há algo errado?
- [ ] A cor nova tem papel na paleta ou só enfeita?
- [ ] Âmbar e cores de estado ficaram nos seus papéis?
- [ ] Funciona com outra cor de marca e à noite?
- [ ] Parece da mesma família das peças vizinhas (chanfro, escala, saturação)?
- [ ] Triângulos no limite e testes passando?
- [ ] O guia visual foi atualizado, com o que se ganha e o que se paga?

Direção nova (outro estilo, outra luz, trocar o tema) é decisão do Rodrigo: mostre duas ou três
versões da mesma cena, com trade-offs, antes de aplicar.
