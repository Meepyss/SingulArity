"""Peças 3D do SingulArity, modeladas por script no Blender.

Este arquivo é a fonte: mudou uma peça aqui, rode de novo e versione o .glb.
Cada peça vira uma malha só, com um material só. A cor não está no material:
cada face aponta para um quadradinho da paleta (paleta.png), e o shader
peca.gdshader troca roupa, pele, cabelo e luzes por instância. É isso que deixa
200 avatares ou 2.000 racks caberem em uma chamada de desenho por tipo.

Uso, na raiz do repositório:
    blender -b --factory-startup --python-exit-code 1 -P arte/blender/pecas.py -- assets/modelos [pecas.blend] [--so=mesa,rack]
O segundo argumento é opcional e salva um .blend com tudo lado a lado, para olhar.
`--so` exporta só as peças citadas, sem reescrever os outros .glb.

Convenções: 1 unidade = 1 m, origem no chão, frente da peça em -Y (vira +Z no
Godot). Testado no Blender 4.0 e 5.3.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

# --- Paleta ------------------------------------------------------------------
# Linhas 0 e 1: cor fixa. Linha 2: trocada por instância (aqui vai um exemplo,
# para a peça aparecer colorida fora do jogo). Linhas 3 e 4: opções da troca.
# Linha 5: cor fixa que não recebe luz e, no fim, mais opções de cabelo. Linha 6: cor fixa do
# terreno e, no fim, as roupas do fundador.
# Linha 7: cores que o jogador escolhe (marca e parede), marcador do modo
# construção (sem luz) e materiais dos móveis. O shader depende desta ordem.
PALETA = [
    [("madeira", "e2c795"), ("metal", "8d958f"), ("equipamento", "2c3230"), ("servidor", "414a47"),
     ("parede", "e6e0d2"), ("parede_topo", "f2ead8"), ("vidro", "9fc6d6"), ("vaso", "d9784f")],
    [("copa", "6fa354"), ("copa_clara", "80b562"), ("tronco", "8a6a4a"), ("calca", "4a5560"),
     ("piso", "c9a877"), ("piso_linha", "b8966a"), ("piso_dc", "b9bdb8"), ("piso_dc_linha", "a3a8a2")],
    [("roupa", "d9568f"), ("pele", "c68e63"), ("cabelo", "2a2019"), ("tela", "ffb000"),
     ("led", "8be36b"), ("terra", "5b4636"), ("estofado", "5f6b70"), ("tecla", "566060")],
    [("equipe_pesquisa", "7a5be0"), ("equipe_treino", "d9568f"), ("equipe_produto", "1f97a8"), ("equipe_nenhuma", "8a8474"),
     ("pele_1", "f0cfae"), ("pele_2", "c68e63"), ("pele_3", "8a5a3c"), ("pele_4", "5c3b28")],
    [("cabelo_1", "2a2019"), ("cabelo_2", "6b4526"), ("cabelo_3", "c9a15a"), ("cabelo_4", "8c8578"),
     ("luz_tela", "ffb000"), ("luz_ok", "8be36b"), ("luz_falha", "ff6a4d"), ("luz_apagada", "1b201e")],
    [("aviso_grave", "ff6a4d"), ("aviso_atencao", "ffe066"), ("contorno", "2c3230"), ("grafico", "ffb000"),
     ("cabelo_5", "a8482a"), ("cabelo_6", "3f74b5"), ("cabelo_7", "d983a6"), ("cabelo_8", "ece7dc")],
    [("gramado", "93ad72"), ("caminho", "d9cfb8"), ("terra_obra", "b08f6a"), ("obra", "d9784f"),
     ("fundador_1", "39424a"), ("fundador_2", "2f4a7a"), ("fundador_3", "7d3045"), ("fundador_4", "d8ccb0")],
    [("marca", "e8960c"), ("parede_pintada", "e6e0d2"), ("celula_ok", "8be36b"), ("celula_ruim", "ff6a4d"),
     ("ouro", "d9a62e"), ("cristal", "bfe3ee"), ("feltro", "4f9a72"), ("marca_clara", "f0b95e")],
]
COLUNAS, LINHAS = 8, len(PALETA)
UV = {nome: ((c + 0.5) / COLUNAS, 1.0 - (l + 0.5) / LINHAS)
      for l, linha in enumerate(PALETA) for c, (nome, _) in enumerate(linha)}

# Tons da mesma cor, sem gastar quadradinho: o shader lê em que terço do
# quadradinho a face aponta. "roupa:sombra" acompanha a cor da equipe,
# "pele:corado" e "pele:rubor" o tom de pele.
TONS = {"": (0.5, 0.5), "sombra": (0.17, 0.5), "corado": (0.83, 0.5), "rubor": (0.83, 0.17)}


def uv_de(cor):
    nome, _, tom = cor.partition(":")
    (u, v), (du, dv) = UV[nome], TONS[tom]
    return (u + (du - 0.5) / COLUNAS, v - (dv - 0.5) / LINHAS)


# Tons da mesma cor, sem gastar quadradinho: o shader lê em que terço do
# quadradinho a face aponta. "roupa:sombra" acompanha a cor da equipe,
# "pele:corado", "pele:rubor" e "pele:boca" o tom de pele.
TONS = {"": (0.5, 0.5), "sombra": (0.17, 0.5), "corado": (0.83, 0.5), "rubor": (0.83, 0.17), "boca": (0.83, 0.83)}


def uv_de(cor):
    nome, _, tom = cor.partition(":")
    (u, v), (du, dv) = UV[nome], TONS[tom]
    return (u + (du - 0.5) / COLUNAS, v - (dv - 0.5) / LINHAS)


partes = []
prontas = []
material = None


def criar_material(pasta):
    img = bpy.data.images.new("paleta", COLUNAS, LINHAS)
    px = []
    for linha in reversed(PALETA):  # o Blender guarda a imagem de baixo para cima
        for _, cor in linha:
            px += [int(cor[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1.0]
    img.pixels = px
    img.filepath_raw = os.path.join(pasta, "paleta.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    m = bpy.data.materials.new("peca")
    m.use_nodes = True
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


# --- Formas básicas ----------------------------------------------------------

def malha(verts, faces, cores, suave=True, chanfro=0.0):
    """Cria uma parte. `cores` é um nome da paleta ou um nome por face."""
    me = bpy.data.meshes.new("parte")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    if isinstance(cores, str):
        cores = [cores] * len(faces)
    uv = me.uv_layers.new(name="UVMap")
    for poli, cor in zip(me.polygons, cores):
        poli.use_smooth = suave
        for i in poli.loop_indices:
            uv.data[i].uv = uv_de(cor)
    me.materials.append(material)
    if hasattr(me, "use_auto_smooth"):  # saiu no Blender 4.1
        me.use_auto_smooth = True
        me.auto_smooth_angle = math.radians(50 if not chanfro else 180)
    ob = bpy.data.objects.new("parte", me)
    bpy.context.collection.objects.link(ob)
    if chanfro:
        # Um segmento só, com a normal das faces grandes: parece arredondado
        # com 44 triângulos em vez de centenas.
        b = ob.modifiers.new("chanfro", "BEVEL")
        b.width = chanfro
        b.segments = 1
        b.harden_normals = True
        b.limit_method = "NONE"
    partes.append(ob)
    return ob


def caixa(tam, centro, cor, chanfro=0.0, sem=(), rot=None):
    """Caixa. `sem` tira faces que ninguém vê: x- x+ y- y+ z- z+."""
    x, y, z = (t / 2 for t in tam)
    v = [Vector(p) for p in ((-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                             (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z))]
    f = {"z-": (3, 2, 1, 0), "z+": (4, 5, 6, 7), "y-": (0, 1, 5, 4),
         "x+": (1, 2, 6, 5), "y+": (2, 3, 7, 6), "x-": (3, 0, 4, 7)}
    m = Matrix.Translation(centro) @ (rot.to_4x4() if rot else Matrix())
    return malha([m @ p for p in v], [q for k, q in f.items() if k not in sem], cor, False if not chanfro else True, chanfro)


def placa(larg, alt, centro, cor):
    """Retângulo virado para a frente (-Y): telas e LEDs."""
    x, z = larg / 2, alt / 2
    c = Vector(centro)
    return malha([c + Vector(p) for p in ((-x, 0, -z), (x, 0, -z), (x, 0, z), (-x, 0, z))], [(0, 1, 2, 3)], cor, False)


def tampo(larg, prof, centro, cor):
    """Retângulo virado para cima."""
    x, y = larg / 2, prof / 2
    c = Vector(centro)
    return malha([c + Vector(p) for p in ((-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0))], [(0, 1, 2, 3)], cor, False)


def tubo(pontos, cores, lados=8, achatar=(1, 1)):
    """Anéis ao longo de um caminho. pontos = [(posição, raio)]; raio 0 fecha em bico.

    `cores` tem um nome por trecho ou um só para tudo.
    """
    if isinstance(cores, str):
        cores = [cores] * (len(pontos) - 1)
    pos = [Vector(p) for p, _ in pontos]
    verts, aneis = [], []
    eixo_x = Vector((1, 0, 0))
    for i, (p, r) in enumerate(pontos):
        d = (pos[min(i + 1, len(pos) - 1)] - pos[max(i - 1, 0)]).normalized()
        a = (eixo_x - d * eixo_x.dot(d)).normalized()
        b = d.cross(a)
        if r == 0:
            aneis.append([len(verts)] * lados)
            verts.append(pos[i])
            continue
        aneis.append(list(range(len(verts), len(verts) + lados)))
        for k in range(lados):
            t = math.tau * k / lados
            verts.append(pos[i] + a * math.cos(t) * r * achatar[0] + b * math.sin(t) * r * achatar[1])
    faces, fc = [], []
    for i in range(len(pontos) - 1):
        for k in range(lados):
            j = (k + 1) % lados
            quad = [aneis[i][k], aneis[i][j], aneis[i + 1][j], aneis[i + 1][k]]
            faces.append(tuple(dict.fromkeys(quad)))
            fc.append(cores[i])
    return malha(verts, faces, fc)


def esfera(raio, centro, cor, lados=10, aneis=6, escala=(1, 1, 1)):
    c = Vector(centro)
    verts = [c + Vector((0, 0, -raio * escala[2]))]
    for i in range(1, aneis):
        fi = math.pi * i / aneis
        for k in range(lados):
            t = math.tau * k / lados
            verts.append(c + Vector((math.sin(fi) * math.cos(t) * raio * escala[0],
                                     math.sin(fi) * math.sin(t) * raio * escala[1], -math.cos(fi) * raio * escala[2])))
    verts.append(c + Vector((0, 0, raio * escala[2])))
    faces = []
    topo = len(verts) - 1
    for k in range(lados):
        j = (k + 1) % lados
        faces.append((0, 1 + j, 1 + k))
        for i in range(aneis - 2):
            a = 1 + i * lados
            faces.append((a + k, a + j, a + lados + j, a + lados + k))
        a = 1 + (aneis - 2) * lados
        faces.append((a + k, a + j, topo))
    return malha(verts, faces, cor)


def anel(raio, grossura, centro, cor, giro=None, voltas=20, lados=6):
    """Argola em pé (no plano XZ), sem emenda."""
    m = Matrix.Translation(centro) @ (giro.to_4x4() if giro else Matrix())
    verts, faces = [], []
    for i in range(voltas):
        a = math.tau * i / voltas
        for k in range(lados):
            t = math.tau * k / lados
            r = raio + math.cos(t) * grossura
            verts.append(m @ Vector((math.cos(a) * r, math.sin(t) * grossura, math.sin(a) * r)))
            j, q = (i + 1) % voltas, (k + 1) % lados
            faces.append((i * lados + k, i * lados + q, j * lados + q, j * lados + k))
    return malha(verts, faces, cor)


def contorno(ob, escala, centro):
    """Cópia maior e pelo avesso: vira um contorno escuro em volta da peça."""
    c = Vector(centro)
    verts = [c + (v.co - c) * escala for v in ob.data.vertices]
    faces = [tuple(reversed(p.vertices)) for p in ob.data.polygons]
    return malha(verts, faces, "contorno")


def terminar(nome, pasta):
    """Junta as partes numa malha só e exporta."""
    grafo = bpy.context.evaluated_depsgraph_get()
    bpy.ops.object.select_all(action="DESELECT")
    for ob in partes:
        nova = bpy.data.meshes.new_from_object(ob.evaluated_get(grafo))
        ob.modifiers.clear()
        ob.data = nova
        ob.select_set(True)
    bpy.context.view_layer.objects.active = partes[0]
    if len(partes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = ob.data.name = nome
    bpy.ops.export_scene.gltf(filepath=os.path.join(pasta, nome + ".glb"), use_selection=True, export_format="GLB",
                              export_animations=False, export_yup=True)
    ob.data.calc_loop_triangles()
    print("PECA %-18s %4d triângulos" % (nome, len(ob.data.loop_triangles)))
    ob.hide_set(True)
    prontas.append(ob)
    partes.clear()


# --- Peças -------------------------------------------------------------------

def mesa():
    caixa((1.8, 0.85, 0.06), (0, 0, 0.69), "madeira", 0.022)
    for x in (-0.8, 0.8):
        caixa((0.07, 0.72, 0.05), (x, 0, 0.025), "metal", sem=("z-",))
        caixa((0.07, 0.1, 0.62), (x, 0.12, 0.355), "metal", sem=("z-", "z+"))
    caixa((1.55, 0.03, 0.28), (0, 0.3, 0.5), "metal")
    caixa((0.38, 0.55, 0.42), (0.54, 0.02, 0.43), "parede", 0.018)
    for z in (0.33, 0.52):
        placa(0.16, 0.025, (0.54, -0.257, z), "metal")
    # monitor
    tubo([((-0.1, 0.2, 0.72), 0.14), ((-0.1, 0.2, 0.735), 0.13), ((-0.1, 0.2, 0.735), 0)], "equipamento", 10)
    caixa((0.06, 0.04, 0.2), (-0.1, 0.21, 0.82), "equipamento", sem=("z-", "z+"))
    caixa((0.8, 0.05, 0.48), (-0.1, 0.18, 1.07), "equipamento", 0.018)
    placa(0.73, 0.41, (-0.1, 0.152, 1.075), "tela")
    # teclado, mouse, caneca e bloco de notas
    caixa((0.5, 0.17, 0.022), (-0.1, -0.2, 0.731), "equipamento", sem=("z-",))
    tampo(0.46, 0.13, (-0.1, -0.2, 0.744), "tecla")
    caixa((0.065, 0.1, 0.025), (0.26, -0.2, 0.732), "equipamento", sem=("z-",))
    tubo([((-0.68, -0.05, 0.72), 0.038), ((-0.68, -0.05, 0.82), 0.045), ((-0.68, -0.05, 0.8), 0)], ["vaso", "terra"], 8)
    caixa((0.2, 0.27, 0.015), (0.62, -0.12, 0.728), "parede_topo", sem=("z-",))


def cadeira():
    caixa((0.5, 0.48, 0.08), (0, 0, 0.4), "estofado", 0.03)
    caixa((0.46, 0.07, 0.46), (0, 0.26, 0.74), "estofado", 0.03, rot=Matrix.Rotation(-0.12, 3, "X"))
    caixa((0.07, 0.03, 0.24), (0, 0.26, 0.46), "equipamento", sem=("z-", "z+"))
    for x in (-0.27, 0.27):
        caixa((0.045, 0.26, 0.03), (x, 0, 0.6), "equipamento")
        caixa((0.035, 0.05, 0.2), (x, -0.04, 0.49), "equipamento", sem=("z-", "z+"))
    tubo([((0, 0, 0.1), 0.035), ((0, 0, 0.37), 0.03)], "equipamento", 6)
    for i in range(5):
        a = math.tau * i / 5 + math.pi / 2
        r = Matrix.Rotation(a, 3, "Z")
        caixa((0.27, 0.045, 0.035), r @ Vector((0.135, 0, 0.1)), "metal", sem=("x-",), rot=r)
        caixa((0.06, 0.04, 0.07), r @ Vector((0.25, 0, 0.04)), "equipamento", sem=("z-",), rot=r)


def rack():
    caixa((0.92, 0.9, 1.92), (0, 0.03, 0.98), "equipamento", 0.03)
    caixa((0.84, 0.82, 0.06), (0, 0.03, 1.96), "metal", 0.02)
    for x in (-0.42, 0.42):
        caixa((0.05, 0.05, 1.82), (x, -0.43, 0.98), "metal", sem=("y+", "z-"))
    for i in range(8):
        z = 0.2 + i * 0.22
        caixa((0.76, 0.03, 0.18), (0, -0.43, z), "servidor", sem=("y+", "x-", "x+"))
        placa(0.46, 0.05, (-0.11, -0.447, z + 0.035), "tela")
        placa(0.08, 0.05, (0.29, -0.447, z + 0.035), "led")
        placa(0.62, 0.018, (-0.03, -0.447, z - 0.045), "equipamento")
    for x in (-1, 1):  # respiro lateral
        for z in (0.6, 1.0, 1.4):
            caixa((0.01, 0.5, 0.1), (x * 0.461, 0.05, z), "servidor", sem=("x-" if x > 0 else "x+",))


# --- Pessoas -----------------------------------------------------------------
# Corpo, rosto e cabelo são peças separadas, todas na mesma posição: o rosto e o
# cabelo servem nas duas poses, e o jogo só sobe tudo um pouco quando a pessoa senta.
#
# Os membros levam uma marca no segundo mapa UV (UV2 no Godot), para o shader
# girar braços e pernas sem esqueleto, que MultiMesh não aceita:
#   U = membro (0 é tronco e cabeça; os outros estão em MEMBRO)
#   V = dobra no sentido do Godot: 0 antes do cotovelo ou joelho, 1 depois dele
# Convenção no Blender: "esquerda" é x negativo. Medidas em metros, em pé.


# --- Pessoas -----------------------------------------------------------------
# Corpo, rosto e cabelo são peças separadas, todas na mesma posição: o rosto e o
# cabelo servem nas duas poses, e o jogo só sobe tudo um pouco quando a pessoa senta.
#
# Os membros levam uma marca no segundo mapa UV (UV2 no Godot), para o shader
# girar braços e pernas sem esqueleto, que MultiMesh não aceita:
#   U = membro (0 é tronco e cabeça; os outros estão em MEMBRO)
#   V = dobra no sentido do Godot: 0 antes do cotovelo ou joelho, 1 depois dele
# Convenção no Blender: "esquerda" é x negativo. Medidas em metros, em pé.

CABECA = 1.27        # centro da cabeça
CRANIO = 0.23        # raio do crânio, igual em todos os rostos: todo cabelo serve em todos
Q = CABECA - 0.86    # base do tronco
QUADRIL, JOELHO = 0.5, 0.27
OMBRO, COTOVELO = 0.93, 0.745
OMBRO_X, QUADRIL_X = 0.2, 0.095
SENTADO = 0.03       # quanto o tronco sobe na pose sentada
MEMBRO = {"perna": {-1: 0.125, 1: 0.25}, "braco": {-1: 0.375, 1: 0.5}}


def membro(ob, tipo, lado, dobras):
    """Marca uma parte como membro. `dobras` tem o V de cada vértice, ou um número para todos."""
    uv = ob.data.uv_layers.new(name="Membro")
    for poli in ob.data.polygons:
        for i in poli.loop_indices:
            v = dobras if isinstance(dobras, (int, float)) else dobras[ob.data.loops[i].vertex_index]
            uv.data[i].uv = (MEMBRO[tipo][lado], 1.0 - v)  # o glTF inverte o V
    return ob


def aneis(secoes, cores, lados=10, fecha=(False, False)):
    """Pele sobre seções elípticas: [(centro, raio x, raio y)], horizontais e de baixo para cima."""
    if isinstance(cores, str):
        cores = [cores] * (len(secoes) - 1)
    verts, faces, fc = [], [], []
    for c, rx, ry in secoes:
        for k in range(lados):
            t = math.tau * (k + 0.5) / lados
            verts.append(Vector(c) + Vector((math.cos(t) * rx, math.sin(t) * ry, 0)))
    for i in range(len(secoes) - 1):
        for k in range(lados):
            j = (k + 1) % lados
            faces.append((i * lados + k, i * lados + j, (i + 1) * lados + j, (i + 1) * lados + k))
            fc.append(cores[i])
    if fecha[0]:
        faces.append(tuple(reversed(range(lados))))
        fc.append(cores[0])
    if fecha[1]:
        faces.append(tuple(range(len(verts) - lados, len(verts))))
        fc.append(cores[-1])
    return malha(verts, faces, fc)


# Silhueta do tronco: (altura acima de Q, meia largura, meia profundidade, avanço em y).
TRONCO = [(0.045, 0.166, 0.124, 0.0), (0.07, 0.172, 0.13, 0.0), (0.2, 0.158, 0.122, -0.004), (0.36, 0.176, 0.13, -0.008),
          (0.46, 0.196, 0.124, 0.0), (0.525, 0.188, 0.104, 0.006), (0.56, 0.135, 0.09, 0.008), (0.58, 0.09, 0.08, 0.008)]


def _silhueta(z):
    """Meia largura, meia profundidade e avanço do tronco na altura z acima de Q."""
    z = min(max(z, TRONCO[0][0]), TRONCO[-1][0])
    for a, b in zip(TRONCO, TRONCO[1:]):
        if z <= b[0]:
            f = (z - a[0]) / (b[0] - a[0])
            return [a[i] + (b[i] - a[i]) * f for i in (1, 2, 3)]


def _peito(x, z, folga):
    """Ponto na frente do tronco. z acima de Q."""
    rx, ry, cy = _silhueta(z)
    return (x, cy - ry * math.sqrt(max(1 - (x / rx) ** 2, 0.0)) - folga, Q + z)


def _frente(pontos, cor, folga=0.012):
    """Recorte colado na frente do tronco. pontos = [(x, altura acima de Q)], anti-horário visto de frente."""
    return malha([_peito(x, z, folga) for x, z in pontos], [tuple(range(len(pontos)))], cor, False)


def _casca(perfil, cor, abertura, lados=14):
    """Roupa por cima do tronco, aberta na frente. perfil = [(altura acima de Q, folga)]; abertura em graus."""
    verts, faces = [], []
    meio = math.radians(abertura) / 2
    for z, folga in perfil:
        rx, ry, cy = _silhueta(z)
        for k in range(lados + 1):
            t = -math.pi / 2 + meio + (math.tau - 2 * meio) * k / lados
            verts.append((math.cos(t) * (rx + folga), cy + math.sin(t) * (ry + folga), Q + z))
    n = lados + 1
    for i in range(len(perfil) - 1):
        for k in range(lados):
            faces.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
    return malha(verts, faces, cor)


def _tronco(sobe=0.0):
    """Camisa com barra e gola, pescoço, cós da calça e crachá no cordão."""
    antes = len(partes)
    aneis([((0, y, Q + z), rx, ry) for z, rx, ry, y in TRONCO], ["roupa:sombra"] + ["roupa"] * (len(TRONCO) - 2), 12)
    aneis([((0, 0, Q + 0.01), 0.1, 0.09), ((0, 0, Q + 0.03), 0.152, 0.112), ((0, 0, Q + 0.075), 0.158, 0.118)], "calca", 12, (True, False))
    # Miolo escondido dentro do rosto: é ele que faz a sombra da cabeça (ver Pecas.varias).
    esfera(CRANIO - 0.03, (0, 0.01, CABECA), "pele", 8, 5)
    aneis([((0, 0.012, Q + 0.55), 0.066, 0.064), ((0, 0.012, Q + 0.7), 0.062, 0.062)], "pele", 9)
    aneis([((0, 0.008, Q + 0.565), 0.098, 0.088), ((0, 0.008, Q + 0.61), 0.086, 0.08), ((0, 0.012, Q + 0.6), 0.054, 0.054)], "roupa:sombra", 12)
    for lado in (-1, 1):
        trilho = [(0.012, 0.34), (0.026, 0.4), (0.04, 0.46), (0.056, 0.525), (0.064, 0.57)]
        verts = [_peito(lado * (x + dx), z, 0.009) for x, z in trilho for dx in (0, 0.015)]
        faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2)[::lado] for i in range(len(trilho) - 1)]
        malha(verts, faces, "marca", False)
    c = Vector(_peito(0, 0.29, 0.012))
    caixa((0.078, 0.012, 0.105), c, "parede_topo", sem=("y+",))
    placa(0.034, 0.04, c + Vector((-0.015, -0.0075, 0.012)), "estofado")
    placa(0.056, 0.01, c + Vector((0, -0.0075, -0.03)), "marca")
    for ob in partes[antes:]:
        for v in ob.data.vertices:
            v.co.z += sobe


def _mao(pulso, d, lado, marca, lados=7):
    """Palma, dedos juntos e polegar para a frente do corpo."""
    pulso, d = Vector(pulso), Vector(d).normalized()
    dentro = Vector((-lado, 0, 0))
    dentro = (dentro - d * dentro.dot(d)).normalized()  # normal da palma
    frente = d.cross(dentro) * lado                     # para onde o polegar aponta
    verts, faces = [], []
    cortes = [(-0.012, 0.03, 0.03, 0), (0.022, 0.036, 0.024, 0), (0.055, 0.04, 0.022, 0.004), (0.088, 0.032, 0.018, 0.012), (0.108, 0.016, 0.01, 0.018)]
    for ao_longo, larg, esp, curva in cortes:
        c = pulso + d * ao_longo + dentro * curva
        for k in range(lados):
            t = math.tau * k / lados
            verts.append(c + frente * math.cos(t) * larg + dentro * math.sin(t) * esp)
    for i in range(len(cortes) - 1):
        for k in range(lados):
            j = (k + 1) % lados
            faces.append((i * lados + k, i * lados + j, (i + 1) * lados + j, (i + 1) * lados + k))
    faces.append(tuple(range(len(verts) - lados, len(verts))))
    if (verts[1] - verts[0]).cross(verts[lados] - verts[0]).dot(verts[0] - pulso) < 0:
        faces = [tuple(reversed(f)) for f in faces]
    membro(malha(verts, faces, "pele"), "braco", lado, marca)
    base = pulso + d * 0.022 + frente * 0.028
    membro(tubo([(base, 0.015), (base + frente * 0.022 + d * 0.026 + dentro * 0.006, 0.014),
                 (base + frente * 0.024 + d * 0.05 + dentro * 0.012, 0)], "pele", 5), "braco", lado, marca)


def _braco(lado, ombro, cotovelo, pulso):
    """Manga fechada no ombro, para girar sem abrir buraco, com punho e mão."""
    ombro, cotovelo, pulso = (Vector((lado * p[0], p[1], p[2])) for p in (ombro, cotovelo, pulso))
    a, b = (cotovelo - ombro).normalized(), (pulso - cotovelo).normalized()
    pontos = [(ombro - a * 0.036, 0), (ombro - a * 0.026, 0.036), (ombro + a * 0.012, 0.059), (ombro.lerp(cotovelo, 0.45), 0.058),
              (cotovelo - a * 0.03, 0.052), (cotovelo, 0.052), (cotovelo + b * 0.03, 0.05), (pulso - b * 0.03, 0.044),
              (pulso - b * 0.03, 0.049), (pulso, 0.048), (pulso - b * 0.004, 0.028)]
    dobra = [0, 0, 0, 0, 0.1, 0.5, 0.9, 1, 1, 1, 1]
    lados = 8
    ob = tubo(pontos, ["roupa"] * 7 + ["roupa:sombra"] * 3, lados)
    v = [0] + [dobra[i] for i in range(1, len(pontos)) for _ in range(lados)]
    membro(ob, "braco", lado, v)
    _mao(pulso, b, lado, 1.0)


def _sapato(x, y, lado, marca):
    """Tênis com sola clara. (x, y) é o tornozelo; o bico aponta para -Y, um pouco aberto."""
    cortes = [(0.062, 0.03, 0.055), (0.045, 0.048, 0.085), (-0.02, 0.054, 0.092), (-0.085, 0.058, 0.068), (-0.135, 0.052, 0.054), (-0.157, 0.036, 0.042)]
    r = Matrix.Rotation(lado * 0.14, 3, "Z")
    verts, faces, cores = [], [], []
    for yy, larg, alt in cortes:
        for px, pz in ((-1.06, 0), (-1.06, 0.024), (-1, 0.026), (-0.62, alt), (0.62, alt), (1, 0.026), (1.06, 0.024), (1.06, 0)):
            verts.append(r @ Vector((px * larg, yy, pz)) + Vector((x, y, 0)))
    n = 8
    tom = ["parede_topo", "parede_topo"] + ["equipamento"] * 3 + ["parede_topo"] * 2
    for i in range(len(cortes) - 1):
        for k in range(n - 1):
            faces.append((i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1))
            cores.append(tom[k])
    for base, ordem in ((0, 1), (len(verts) - n, -1)):
        faces += [tuple(base + k for k in q)[::ordem] for q in ((0, 1, 6, 7), (2, 3, 4, 5))]
        cores += ["parede_topo", "equipamento"]
    membro(malha(verts, faces, cores), "perna", lado, marca)


def avatar_em_pe():
    lados = 8
    for lado in (-1, 1):
        x = lado * QUADRIL_X
        # Quadril em cúpula: a perna gira para a frente e para trás dentro do tronco.
        pontos = [((x * 0.9, 0, QUADRIL + 0.05), 0), ((x * 0.92, 0, QUADRIL + 0.03), 0.05), ((x * 0.95, 0, QUADRIL - 0.02), 0.076),
                  ((x, 0, JOELHO + 0.1), 0.07), ((x, 0, JOELHO + 0.03), 0.062), ((x, -0.002, JOELHO), 0.062), ((x, 0, JOELHO - 0.03), 0.06),
                  ((x, 0.004, 0.105), 0.056), ((x, 0.004, 0.105), 0.061), ((x, 0.004, 0.07), 0.061), ((x, 0.004, 0.075), 0.04)]
        dobra = [0, 0, 0, 0, 0.1, 0.5, 0.9, 1, 1, 1, 1]
        membro(tubo(pontos, ["calca"] * 7 + ["calca:sombra"] * 3, lados), "perna", lado,
               [0] + [dobra[i] for i in range(1, len(pontos)) for _ in range(lados)])
        _sapato(x, 0.01, lado, 1.0)
        _braco(lado, (OMBRO_X, 0.004, OMBRO), (OMBRO_X + 0.022, 0.012, COTOVELO), (OMBRO_X + 0.03, -0.016, 0.585))
    _tronco()


def avatar_sentado():
    """Origem no centro da cadeira; as mãos chegam ao teclado da mesa."""
    for lado in (-1, 1):
        x = lado * QUADRIL_X
        tubo([((x, 0.09, 0.5), 0), ((x, 0.08, 0.5), 0.05), ((x, 0.02, 0.488), 0.074), ((x, -0.27, 0.49), 0.066), ((x * 1.04, -0.335, 0.48), 0.066),
              ((x * 1.05, -0.355, 0.42), 0.062), ((x * 1.05, -0.36, 0.11), 0.054), ((x * 1.05, -0.36, 0.11), 0.06),
              ((x * 1.05, -0.36, 0.072), 0.06), ((x * 1.05, -0.36, 0.076), 0.04)], ["calca"] * 6 + ["calca:sombra"] * 3, 8)
        _sapato(x * 1.05, -0.355, lado, 0.0)
        _braco(lado, (OMBRO_X, 0.0, OMBRO + SENTADO), (OMBRO_X + 0.045, -0.115, COTOVELO + 0.06), (0.15, -0.345, 0.79))
    _tronco(SENTADO)
    # No sentado a perna não se mexe: tira a marca dos sapatos.
    for ob in partes:
        uv = ob.data.uv_layers.get("Membro")
        if uv and uv.data[0].uv[0] in MEMBRO["perna"].values():
            for d in uv.data:
                d.uv = (0.0, 1.0)


# --- Rosto -------------------------------------------------------------------

def _sino(x, z, cx, cz, lx, lz):
    return math.exp(-(((x - cx) / lx) ** 2 + ((z - cz) / lz) ** 2))


def _cabeca_ponto(d, f):
    """Superfície do rosto na direção d. Da testa para cima é igual em todos os rostos."""
    p = Vector((d.x, d.y * 0.96, d.z)) * CRANIO
    baixo = max(0.0, -d.z)
    p.x *= 1 - f["afina"] * baixo ** f["quadro"]
    p.y *= 1 - 0.16 * baixo ** 2
    p.z *= 1 + f["queixo"] * baixo ** 2
    if d.y < 0:
        frente = min(1.0, -d.y * 2.5)
        x, z = d.x * CRANIO, d.z * CRANIO
        ax = abs(x)
        fundo = 0.0
        fundo += f["bochecha"] * _sino(ax, z, 0.1, -0.075, 0.05, 0.045)
        fundo -= 0.012 * _sino(ax, z, 0.08, -0.008, 0.05, 0.036)               # órbitas
        fundo += 0.006 * _sino(ax, z, 0.075, 0.05, 0.07, 0.018)                # sobrancelha
        fundo += f["nariz"] * 0.45 * _sino(ax, z, 0, -0.02, 0.016, 0.035)      # ponte do nariz
        fundo += f["nariz"] * _sino(ax, z, 0, -0.055, f["nariz_larg"], 0.018)  # ponta
        fundo += f["nariz"] * 0.35 * _sino(ax, z, 0.019, -0.06, 0.012, 0.012)  # asas
        fundo += 0.007 * _sino(ax, z, 0, -0.12, 0.045, 0.02)                  # boca
        fundo -= 0.006 * _sino(ax, z, 0, -0.148, 0.04, 0.01)
        fundo += 0.012 * _sino(ax, z, 0, -0.175, 0.045, 0.03)                  # queixo
        p.y -= fundo * frente
    return p + Vector((0, 0, CABECA))


def _direcao(lon, lat):
    """lon em graus a partir da frente, para x positivo; lat em graus acima do centro."""
    a, b = math.radians(lon), math.radians(lat)
    return Vector((math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b)))


def _esculpir(funcao, cor, alvo, colunas=72, linhas=48):
    """Esculpe em malha densa, reduz a `alvo` triângulos e guarda as normais da densa:
    o rosto parece liso com uma fração do custo."""
    verts = [funcao(Vector((0, 0, -1)))]
    for i in range(1, linhas):
        for k in range(colunas):
            verts.append(funcao(_direcao(360 * k / colunas, -90 + 180 * i / linhas)))
    verts.append(funcao(Vector((0, 0, 1))))
    topo = len(verts) - 1
    faces = []
    for k in range(colunas):
        j = (k + 1) % colunas
        faces.append((0, 1 + j, 1 + k))
        for i in range(linhas - 2):
            a = 1 + i * colunas
            faces.append((a + k, a + j, a + colunas + j, a + colunas + k))
        faces.append((topo - colunas + k, topo - colunas + j, topo))
    denso = malha(verts, faces, cor)
    partes.remove(denso)
    leve = malha(verts, faces, cor)
    d = leve.modifiers.new("reduz", "DECIMATE")
    d.ratio = alvo / (2 * colunas * (linhas - 1))
    d.use_symmetry = True
    d.symmetry_axis = "X"
    t = leve.modifiers.new("normais", "DATA_TRANSFER")
    t.object = denso
    t.use_loop_data = True
    t.data_types_loops = {"CUSTOM_NORMAL"}
    t.loop_mapping = "POLYINTERP_NEAREST"
    return leve


def _no_rosto(f, x, z, folga):
    """Ponto da frente do rosto em (x, z acima do centro da cabeça)."""
    d = Vector((x, 0, z)) / CRANIO
    for _ in range(12):
        d.y = -math.sqrt(max(0.0, 1 - d.x ** 2 - d.z ** 2))
        p = _cabeca_ponto(d, f)
        d.x += (x - p.x) / CRANIO
        d.z += (z + CABECA - p.z) / CRANIO
    return p + Vector((0, -folga, 0))


def _tira(f, pontos, cor, folga, espessura=0.0):
    """Fita colada no rosto. pontos = [(x, z, meia largura)]; com espessura ganha volume."""
    verts, faces = [], []
    passo = 3 if espessura else 2
    for i, (x, z, l) in enumerate(pontos):
        a, b = pontos[max(i - 1, 0)], pontos[min(i + 1, len(pontos) - 1)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        n = Vector((-d.y, d.x))
        verts.append(_no_rosto(f, x - n.x * l, z - n.y * l, folga))
        if espessura:
            verts.append(_no_rosto(f, x, z, folga + espessura))
        verts.append(_no_rosto(f, x + n.x * l, z + n.y * l, folga))
    for i in range(len(pontos) - 1):
        for k in range(passo - 1):
            faces.append((i * passo + k, (i + 1) * passo + k, (i + 1) * passo + k + 1, i * passo + k + 1))
    return malha(verts, faces, cor)


def _olho(f, lado):
    """Globo raso com íris, brilho e pálpebra, encaixado na órbita."""
    lx, lz = f["olho"]
    c = Vector((lado * 0.083, _no_rosto(f, 0.083, -0.012, 0).y, CABECA - 0.012))
    vira = Matrix.Rotation(lado * 0.3, 3, "Z")  # acompanha a curva do rosto

    def ponto(x, z, avanco):
        """x e z de -1 a 1 dentro do olho."""
        return c + vira @ Vector((x * lx, 0.006 - 0.02 * math.sqrt(max(0.0, 1 - min(1.0, x * x + z * z) * 0.95)) - avanco, z * lz))

    def disco(cx, cz, rx, rz, cor, avanco, n, meio=False):
        verts = [ponto(cx, cz, avanco)]
        for r in ((0.6, 1.0) if meio else (1.0,)):
            verts += [ponto(cx + math.cos(math.tau * k / n) * rx * r, cz + math.sin(math.tau * k / n) * rz * r, avanco) for k in range(n)]
        faces = [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)]
        if meio:
            faces += [(1 + k, 1 + n + k, 1 + n + (k + 1) % n, 1 + (k + 1) % n) for k in range(n)]
        return malha(verts, faces, cor)

    disco(0, 0, 1, 1, "parede_topo", 0.0, 12, True)
    prop = lz / lx
    olhar = -lado * 0.08
    disco(olhar, -0.02, 0.8 * prop, 0.8, "equipamento", 0.003, 10)
    disco(olhar + 0.2, 0.3, 0.24 * prop, 0.24, "parede_topo", 0.0055, 5)
    # Pálpebra de cima: um arco grosso que dá o contorno do olho.
    verts, faces, n = [], [], 7
    for k in range(n):
        a = math.radians(188 - 196 * k / (n - 1))
        x, z = math.cos(a), math.sin(a)
        verts += [ponto(x * 0.96, z * 0.86, 0.004), ponto(x * 1.12, z * 1.16, -0.001)]
    for k in range(n - 1):
        faces.append((2 * k, 2 * k + 2, 2 * k + 3, 2 * k + 1))
    malha(verts, faces, "equipamento")


def _rosto(**f):
    _esculpir(lambda d: _cabeca_ponto(d, f), "pele", 460)
    for lado in (-1, 1):
        _olho(f, lado)
        g, z = f["sobrancelha"], f["sobrancelha_z"]
        arco = f["arco"]
        _tira(f, [(lado * 0.04, z + arco * 0.45, g * 0.8), (lado * 0.068, z + arco, g), (lado * 0.1, z + arco * 0.85, g * 0.85),
                  (lado * 0.13, z - 0.006, g * 0.3)], "cabelo", 0.002, 0.007)
        esfera(0.047, (lado * (CRANIO - 0.002), 0.012, CABECA - 0.022), "pele", 7, 5, (0.42, 0.72, 1))
        esfera(0.026, (lado * (CRANIO + 0.012), 0.002, CABECA - 0.02), "pele:rubor", 5, 3, (0.42, 0.72, 1))
        # Bochecha corada, bem de leve.
        malha([_no_rosto(f, lado * 0.118 + math.cos(math.tau * k / 8) * 0.024, -0.07 + math.sin(math.tau * k / 8) * 0.014, 0.004) for k in range(8)],
              [tuple(range(8))], "pele:rubor")
    # Boca: linha de sorriso com o lábio de baixo.
    m, s, zb = f["boca"], f["sorriso"], -0.12
    pts = [-1, -0.6, 0, 0.6, 1]
    _tira(f, [(m * u, zb + s * u * u - 0.004, 0.0075 * (1.05 - u * u)) for u in pts], "pele:corado", 0.0025)
    _tira(f, [(m * 1.05 * u, zb + s * u * u + 0.003, 0.0025 * (1.2 - 0.6 * u * u)) for u in pts], "pele:boca", 0.0035)


def rosto_redondo():
    _rosto(afina=0.1, quadro=1.6, queixo=-0.02, bochecha=0.014, nariz=0.03, nariz_larg=0.023, olho=(0.034, 0.038),
           sobrancelha=0.009, sobrancelha_z=0.052, arco=0.012, boca=0.04, sorriso=0.012)


def rosto_oval():
    _rosto(afina=0.24, quadro=1.5, queixo=0.05, bochecha=0.009, nariz=0.032, nariz_larg=0.019, olho=(0.036, 0.034),
           sobrancelha=0.0075, sobrancelha_z=0.05, arco=0.016, boca=0.036, sorriso=0.009)


def rosto_quadrado():
    _rosto(afina=0.16, quadro=4.0, queixo=0.05, bochecha=0.004, nariz=0.037, nariz_larg=0.026, olho=(0.033, 0.029),
           sobrancelha=0.0125, sobrancelha_z=0.043, arco=0.006, boca=0.046, sorriso=0.005)


def rosto_fino():
    _rosto(afina=0.34, quadro=1.25, queixo=0.1, bochecha=0.005, nariz=0.039, nariz_larg=0.017, olho=(0.035, 0.03),
           sobrancelha=0.0085, sobrancelha_z=0.047, arco=0.012, boca=0.034, sorriso=0.007)


# --- Cabelo ------------------------------------------------------------------

def _calota(linha, volume, cor="cabelo", lados=20, aneis=6):
    """Cabelo sobre o crânio. `linha(lon)` diz até que latitude ele desce e `volume(lon, lat)`
    a altura do fio, em metros; lon 0 é a testa e 180 a nuca."""
    c = Vector((0, 0, CABECA))
    achata = Vector((1, 0.97, 1))
    verts = [c + Vector((0, 0, CRANIO + volume(0, 90)))]
    lons = [((360 * k / lados + 180) % 360) - 180 for k in range(lados)]
    for i in range(1, aneis + 2):
        for lon in lons:
            fim = linha(lon)
            lat = 90 - (90 - fim) * min(i, aneis) / aneis
            r = CRANIO + volume(lon, lat) if i <= aneis else CRANIO - 0.015  # o último anel entra na cabeça
            if i == aneis:
                r = CRANIO + max(volume(lon, lat) * 0.7, 0.006)
            verts.append(c + _direcao(lon, lat) * r * achata)
    faces = [(0, 1 + k, 1 + (k + 1) % lados) for k in range(lados)]
    for i in range(aneis):
        a = 1 + i * lados
        for k in range(lados):
            j = (k + 1) % lados
            faces.append((a + k, a + lados + k, a + lados + j, a + j))
    return malha(verts, faces, cor)


def _contorno_cabelo(testa, lado, nuca):
    """Linha do cabelo: testa, costeleta na frente da orelha e nuca (latitudes)."""
    pontos = [(0, testa), (38, testa - 3), (58, lado + 14), (72, lado), (95, lado + 12), (120, nuca + 6), (180, nuca)]

    def linha(lon):
        a = abs(lon)
        for (a0, v0), (a1, v1) in zip(pontos, pontos[1:]):
            if a <= a1:
                return v0 + (v1 - v0) * (a - a0) / (a1 - a0)
        return nuca
    return linha


def cabelo_raspado():
    _calota(_contorno_cabelo(36, -6, -26), lambda lon, lat: 0.011, lados=22, aneis=7)


def cabelo_curto():
    """Repartido de lado, com a franja jogada."""
    base = _contorno_cabelo(33, -8, -26)

    def volume(lon, lat):
        topo = max(0.0, math.sin(math.radians(lat)))
        onda = 0.007 * math.cos(math.radians(lon * 5 + lat * 2)) * (1 - topo)
        frente = max(0.0, math.cos(math.radians(lon - 25)))
        return 0.016 + 0.03 * topo + 0.022 * frente * topo ** 0.5 + onda
    _calota(lambda lon: base(lon) + (9 * math.sin(math.radians(-lon * 2.2)) if abs(lon) < 60 else 0), volume, lados=24)


def cabelo_topete():
    """Laterais baixas e topete alto, em mechas para trás."""
    _calota(_contorno_cabelo(36, -6, -24), lambda lon, lat: 0.013, lados=20, aneis=5)
    for x, alto, larg in ((-0.1, 0.045, 0.062), (-0.035, 0.07, 0.068), (0.035, 0.075, 0.068), (0.1, 0.05, 0.062)):
        z = CABECA + math.sqrt(CRANIO ** 2 - x * x)
        tubo([((x * 1.05, -0.165, z - 0.075), 0), ((x * 1.05, -0.18, z - 0.03), larg * 0.65), ((x, -0.125, z + alto * 0.55), larg),
              ((x * 0.9, -0.01, z + alto * 0.35), larg), ((x * 0.8, 0.1, z - 0.045), larg * 0.8), ((x * 0.7, 0.18, z - 0.12), 0)], "cabelo", 7, (1, 0.8))


def cabelo_cacheado():
    """Volume feito de bolas: lê como cacho sem precisar de textura."""
    _calota(_contorno_cabelo(38, 0, -22), lambda lon, lat: 0.03, lados=14, aneis=4)
    n = 0
    for lat, quantos, raio, desvio in ((8, 7, 0.078, 0), (40, 7, 0.086, 0.5), (72, 3, 0.095, 0)):
        for i in range(quantos):
            abre = 62 if lat < 20 else 0  # livre na frente do rosto
            lon = abre + (360 - 2 * abre) * (i + (0.0 if abre else desvio)) / (quantos - (1 if abre else 0))
            r = raio * (1 + 0.1 * math.sin(n * 2.4))
            esfera(r, Vector((0, 0.01, CABECA)) + _direcao(lon, lat + 4 * math.sin(n * 1.7)) * (CRANIO + 0.012), "cabelo", 6, 4)
            n += 1


def _puxado(lon, lat):
    """Cabelo preso: sulcos finos correndo para trás."""
    return 0.014 + 0.005 * math.cos(math.radians(lon * 9)) * max(0.0, math.cos(math.radians(lat)))


def cabelo_coque():
    _calota(_contorno_cabelo(35, -4, -24), _puxado, lados=24)
    c = Vector((0, 0.12, CABECA + 0.235))
    esfera(0.092, c, "cabelo", 10, 6, (1, 1, 0.88))
    tubo([(c + Vector((0, -0.028, -0.07)), 0.066), (c + Vector((0, -0.02, -0.045)), 0.075), (c + Vector((0, -0.012, -0.03)), 0.062)], "marca", 9)
    tubo([(c + Vector((-0.06, -0.01, 0.05)), 0), (c + Vector((0, -0.05, 0.068)), 0.03), (c + Vector((0.075, 0.0, 0.03)), 0)], "cabelo", 5)


def cabelo_rabo():
    _calota(_contorno_cabelo(35, -4, -24), _puxado, lados=24)
    tubo([((0, 0.2, CABECA + 0.13), 0.036), ((0, 0.235, CABECA + 0.145), 0.042), ((0, 0.25, CABECA + 0.145), 0.03)], "marca", 8)
    tubo([((0, 0.23, CABECA + 0.14), 0.03), ((0, 0.285, CABECA + 0.13), 0.062), ((0, 0.335, CABECA + 0.04), 0.075), ((0, 0.34, CABECA - 0.08), 0.066),
          ((0, 0.31, CABECA - 0.2), 0.048), ((0, 0.335, CABECA - 0.3), 0)], "cabelo", 8, (1.05, 0.85))


def _solto(linha, volume, abre, base, pontas, lados=26, aneis=5):
    """Cabelo solto numa malha só: a calota continua para baixo até z = base, aberta `abre`
    graus para cada lado do rosto. `pontas` estreita (< 1) ou abre (> 1) a barra."""
    calota = _calota(linha, volume, lados=lados, aneis=aneis)
    partes.remove(calota)
    verts = [v.co.copy() for v in calota.data.vertices][:-lados]  # sem o anel que entra na cabeça
    faces = [tuple(p.vertices) for p in calota.data.polygons][:-lados]
    ultimo = len(verts) - lados
    lons = [((360 * k / lados + 180) % 360) - 180 for k in range(lados)]
    alturas = [CABECA - 0.1, (CABECA + base) / 2 - 0.04, base]
    raios = [1.03, 1.0, pontas]
    for i, (z, f) in enumerate(zip(alturas + [base + 0.01, CABECA - 0.02], raios + [pontas * 0.86, 0.9])):
        for k, lon in enumerate(lons):
            d = _direcao(lon, 0)
            if abs(lon) <= abre:  # na frente do rosto, só vira para dentro da cabeça
                verts.append(Vector((0, 0, CABECA)) + (verts[ultimo + k] - Vector((0, 0, CABECA))) * 0.93)
                continue
            mecha = math.cos(k * math.pi) * (0.005 if i in (1, 2) else 0)
            r_ = (CRANIO + 0.034 + mecha) * f
            verts.append(Vector((d.x * r_, d.y * r_ * 0.95 + 0.012, z + (2.6 * mecha if i == 2 else 0))))
    for i in range(5):
        a = ultimo + i * lados
        for k in range(lados):
            j = (k + 1) % lados
            if i and abs(lons[k]) <= abre and abs(lons[j]) <= abre:
                continue
            faces.append((a + k, a + lados + k, a + lados + j, a + j))
    bpy.data.objects.remove(calota)
    return malha(verts, faces, "cabelo")


def cabelo_longo():
    """Repartido no meio, solto até as costas."""
    base = _contorno_cabelo(30, 2, 2)
    _solto(lambda lon: base(lon) + max(0.0, 14 - abs(lon) * 0.7),
           lambda lon, lat: 0.034 - 0.014 * math.exp(-(lon / 14) ** 2) * (lat < 89), 62, CABECA - 0.36, 0.84)


def cabelo_franja():
    """Chanel com franja reta."""
    _solto(lambda lon: 17 if abs(lon) < 52 else 2, lambda lon, lat: 0.034 + 0.003 * math.cos(math.radians(lon * 13)), 56, CABECA - 0.2, 0.96)


# --- Camadas de roupa, barba e acessórios --------------------------------------
# Servem nas duas poses, na mesma posição do avatar, como o cabelo.

def roupa_blazer():
    """Camisa clara no decote, gravata, lapelas e barra; a manga é a do avatar."""
    _casca([(0.0, 0.022), (0.07, 0.02), (0.2, 0.016), (0.36, 0.016), (0.46, 0.014), (0.53, 0.014), (0.585, 0.012)], "roupa", 24, 16)
    _frente([(0, 0.21), (0.046, 0.36), (0.046, 0.46), (0.045, 0.575), (-0.045, 0.575), (-0.046, 0.46), (-0.046, 0.36)], "parede_topo", 0.03)
    _frente([(0, 0.215), (0.024, 0.27), (0.014, 0.4), (0.011, 0.53), (0.02, 0.565), (-0.02, 0.565), (-0.011, 0.53), (-0.014, 0.4), (-0.024, 0.27)], "marca", 0.036)
    for lado in (-1, 1):
        for pts, cor, folga in (([(0, 0.03), (lado * 0.05, 0.02), (lado * 0.06, 0.24), (0, 0.24)], "roupa", 0.024),
                                ([(0, 0.18), (lado * 0.05, 0.24), (lado * 0.105, 0.4), (lado * 0.08, 0.425), (lado * 0.092, 0.45), (lado * 0.07, 0.565),
                                  (lado * 0.045, 0.565), (lado * 0.052, 0.4)], "roupa:sombra", 0.04)):
            _frente(pts if lado > 0 else pts[::-1], cor, folga)
    for z in (0.09, 0.15):
        esfera(0.011, _peito(0.012, z, 0.027), "equipamento", 5, 3)


def roupa_moletom():
    """Capuz nas costas, bolso canguru, barra e cordões."""
    _casca([(0.04, -0.008), (0.045, 0.014), (0.085, 0.014), (0.092, -0.008)], "roupa:sombra", 0, 14)
    tubo([((0, 0.03, Q + 0.52), 0.12), ((0, 0.03, Q + 0.57), 0.142), ((0, 0.026, Q + 0.63), 0.13), ((0, 0.02, Q + 0.625), 0.1), ((0, 0.015, Q + 0.58), 0.08)],
         ["roupa", "roupa", "roupa:sombra", "roupa:sombra"], 12, (1, 0.9))
    esfera(0.125, (0, 0.125, Q + 0.5), "roupa", 9, 6, (1.0, 0.6, 0.95))
    _frente([(-0.1, 0.09), (0.1, 0.09), (0.105, 0.13), (0.07, 0.21), (-0.07, 0.21), (-0.105, 0.13)], "roupa:sombra", 0.014)
    for lado in (-1, 1):
        a, b = Vector(_peito(lado * 0.04, 0.55, 0.02)), Vector(_peito(lado * 0.045, 0.4, 0.014))
        tubo([(b, 0.009), (b + Vector((0, 0, 0.025)), 0.006), (a, 0.006)], "parede_topo", 4)


def roupa_colete():
    """Colete acolchoado aberto, por cima da camiseta."""
    gomos = [(0.03, 0.012), (0.07, 0.034), (0.13, 0.018), (0.19, 0.036), (0.25, 0.018), (0.31, 0.034), (0.37, 0.018), (0.43, 0.03), (0.49, 0.016),
             (0.55, 0.024), (0.575, 0.03)]
    _casca(gomos, "equipamento", 58, 14)


ROSTO_BARBA = dict(afina=0.14, quadro=3.0, queixo=0.1, bochecha=0.01, nariz=0.0, nariz_larg=0.02)


def barba():
    """Barba cheia com bigode, folgada o bastante para servir nos quatro rostos."""
    f = ROSTO_BARBA
    verts, faces = [], []
    lados, linhas = 16, 5
    for i in range(linhas + 1):
        for k in range(lados + 1):
            u = -1 + 2 * k / lados  # -1 e 1 são as costeletas
            lon = 88 * u
            alto = -36 + 34 * abs(u) ** 1.6
            if abs(u) < 0.3:  # abre em volta da boca
                alto = -37
            lat = alto + (-74 - alto) * i / linhas
            p = _cabeca_ponto(_direcao(lon, lat), f)
            c = Vector((0, 0, CABECA))
            cheio = -0.012 if i in (0, linhas) else 0.014
            verts.append(c + (p - c) * (1 + cheio / CRANIO))
    n = lados + 1
    malha(verts, [(i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1) for i in range(linhas) for k in range(lados)], "cabelo")
    for lado in (-1, 1):
        _tira(f, [(lado * 0.002, -0.088, 0.009), (lado * 0.03, -0.09, 0.011), (lado * 0.058, -0.104, 0.007), (lado * 0.07, -0.125, 0.002)],
              "cabelo", 0.004, 0.012)


def _aro(centro, raio, cor, lados=12, grosso=0.0075, giro=0.0):
    c = Vector(centro)
    r = Matrix.Rotation(giro, 3, "Z")
    verts, faces = [], []
    for k in range(lados):
        d = Vector((math.cos(math.tau * k / lados), 0, math.sin(math.tau * k / lados)))
        verts += [c + r @ (d * (raio - grosso)), c + r @ (d * raio + Vector((0, -grosso, 0))), c + r @ (d * (raio + grosso))]
    for k in range(lados):
        j = (k + 1) % lados
        for i in (0, 1):
            faces.append((3 * k + i, 3 * k + i + 1, 3 * j + i + 1, 3 * j + i))
    return malha(verts, faces, cor)


def acess_oculos():
    """Só a armação: a lente esconderia os olhos."""
    y, z = -0.242, CABECA - 0.01
    for lado in (-1, 1):
        _aro((lado * 0.083, y + 0.006, z), 0.056, "equipamento", giro=lado * 0.2)
        a, b, c = Vector((lado * 0.137, y + 0.018, z + 0.012)), Vector((lado * 0.215, -0.13, z + 0.012)), Vector((lado * 0.238, 0.005, z + 0.008))
        tubo([(a, 0.007), (b, 0.007), (c, 0.007)], "equipamento", 4)
    tubo([((-0.03, y - 0.004, z + 0.012), 0.007), ((0, y - 0.01, z + 0.018), 0.007), ((0.03, y - 0.004, z + 0.012), 0.007)], "equipamento", 4)


def acess_fone():
    pts = [Vector((math.cos(math.radians(a)) * 0.275, 0, CABECA + 0.02 + math.sin(math.radians(a)) * 0.29)) for a in range(0, 181, 20)]
    tubo([(p, 0.02) for p in pts], "equipamento", 6)
    for x in (-1, 1):
        esfera(0.085, (x * 0.262, 0, CABECA), "equipamento", 8, 5, (0.5, 1, 1))
        esfera(0.055, (x * 0.29, 0, CABECA), "vaso", 6, 4, (0.45, 1, 1))


def acess_cachecol():
    tubo([((0, 0.01, Q + 0.52), 0.1), ((0, 0.005, Q + 0.55), 0.142), ((0, 0.005, Q + 0.6), 0.146), ((0, 0.01, Q + 0.65), 0.12), ((0, 0.01, Q + 0.63), 0.08)],
         ["vaso", "vaso", "vaso", "vaso:sombra"], 12, (1, 0.95))
    giro = Matrix.Rotation(0.03, 3, "X")
    caixa((0.085, 0.03, 0.3), (0.065, -0.15, Q + 0.42), "vaso", 0.01, rot=giro)
    for i in range(3):
        caixa((0.02, 0.02, 0.035), (0.037 + i * 0.028, -0.156, Q + 0.255), "parede_topo", sem=("y+", "z+"), rot=giro)


# --- Comida --------------------------------------------------------------------

def refeicao():
    """Marmita aberta com arroz, salada e um garfo ao lado. Origem na base."""
    caixa((0.26, 0.18, 0.05), (0, 0, 0.025), "marca", sem=("z-", "z+"))
    tampo(0.25, 0.17, (0, 0, 0.036), "parede_topo")
    esfera(0.055, (-0.062, 0, 0.032), "parede_topo", 7, 4, (1, 1.2, 0.6))
    for x, y, cor in ((0.03, 0.035, "copa"), (0.075, 0.03, "copa_clara")):
        esfera(0.034, (x, y, 0.044), cor, 5, 3, (1, 1, 0.7))
    caixa((0.09, 0.045, 0.024), (0.055, -0.035, 0.048), "tronco", sem=("z-",))
    caixa((0.012, 0.15, 0.006), (0.16, -0.01, 0.004), "metal", sem=("z-",))
    caixa((0.028, 0.045, 0.006), (0.16, 0.08, 0.004), "metal", sem=("z-",))


def caneca():
    """Já na mão direita do avatar em pé (x negativo), com a marca desse braço: gira junto
    com ele no shader. Fica de pé quando o antebraço aponta para a frente."""
    c = Vector((-(OMBRO_X + 0.03) + 0.052, -0.022, 0.52))
    cima = Vector((0, -1, 0))
    membro(tubo([(c - cima * 0.045, 0), (c - cima * 0.045, 0.034), (c + cima * 0.045, 0.038), (c + cima * 0.045, 0.031), (c + cima * 0.03, 0.03), (c + cima * 0.03, 0)],
                ["marca", "marca", "marca", "marca_clara", "terra"], 9), "braco", -1, 1.0)
    membro(tubo([(c + Vector((x, y, 0)), 0.007) for x, y in ((-0.033, -0.026), (-0.06, -0.018), (-0.06, 0.016), (-0.032, 0.024))], "marca", 4), "braco", -1, 1.0)


def planta():
    tubo([((0, 0, 0), 0.15), ((0, 0, 0.32), 0.21), ((0, 0, 0.35), 0.21), ((0, 0, 0.32), 0.18), ((0, 0, 0.32), 0)],
         ["vaso", "vaso", "vaso", "terra"], 10)
    tubo([((0, 0, 0.3), 0.03), ((0.02, 0, 0.7), 0.025)], "tronco", 5)
    esfera(0.29, (0, 0, 0.72), "copa", 9, 6, (1, 1, 0.9))
    esfera(0.2, (0.17, -0.1, 0.92), "copa_clara", 8, 5)
    esfera(0.19, (-0.16, -0.04, 0.98), "copa", 8, 5)
    esfera(0.17, (0.02, 0.1, 1.12), "copa_clara", 6, 5)


def arvore():
    tubo([((0, 0, 0), 0.17), ((0, 0, 0.15), 0.12), ((0.02, 0, 0.8), 0.1), ((0, 0, 1.3), 0.08)], "tronco", 7)
    tubo([((0.02, 0, 0.75), 0.05), ((0.35, -0.1, 1.15), 0.035)], "tronco", 5)
    esfera(0.72, (0, 0.05, 1.75), "copa", 12, 8, (1, 1, 0.92))
    esfera(0.48, (0.42, -0.22, 1.5), "copa_clara", 10, 6)
    esfera(0.46, (-0.3, -0.12, 2.25), "copa_clara", 10, 6)


def _parede(alt):
    # Módulo de 1 m, sem as pontas: encosta no vizinho sem emenda.
    caixa((1, 0.2, alt - 0.05), (0, 0, (alt - 0.05) / 2), "parede_pintada", sem=("z-", "z+", "x-", "x+"))
    caixa((1, 0.2, 0.05), (0, 0, alt - 0.025), "parede_topo", sem=("z-", "x-", "x+"))


def parede():
    _parede(1.4)


def parede_baixa():
    _parede(0.35)


def parede_janela():
    caixa((1, 0.2, 0.45), (0, 0, 0.225), "parede_pintada", sem=("z-", "x-", "x+"))
    caixa((1, 0.2, 0.2), (0, 0, 1.25), "parede_pintada", sem=("z+", "x-", "x+"))
    caixa((1, 0.2, 0.05), (0, 0, 1.375), "parede_topo", sem=("z-", "x-", "x+"))
    caixa((1, 0.04, 0.7), (0, 0, 0.8), "vidro", sem=("z-", "z+", "x-", "x+"))
    for x in (-0.48, 0.48):
        caixa((0.04, 0.2, 0.7), (x, 0, 0.8), "parede_topo", sem=("z-", "z+"))
    caixa((1, 0.26, 0.04), (0, 0, 0.46), "parede_topo", sem=("x-", "x+"))


def coluna():
    """Fecha o encontro de duas paredes altas."""
    caixa((0.22, 0.22, 1.36), (0, 0, 0.68), "parede_pintada", sem=("z-", "z+"))
    caixa((0.22, 0.22, 0.05), (0, 0, 1.385), "parede_topo", sem=("z-",))


def coluna_baixa():
    caixa((0.22, 0.22, 0.31), (0, 0, 0.155), "parede_pintada", sem=("z-", "z+"))
    caixa((0.22, 0.22, 0.05), (0, 0, 0.335), "parede_topo", sem=("z-",))


def quadro():
    """Quadro de métricas: a linguagem da interface, na parede. Costas em y = 0."""
    caixa((2.8, 0.06, 0.9), (0, -0.03, 0.8), "equipamento", 0.015)
    for i in range(8):
        h = 0.12 + 0.07 * i
        placa(0.22, h, (-1.12 + i * 0.32, -0.066, 0.43 + h / 2), "grafico")
    placa(2.5, 0.012, (0, -0.066, 0.42), "metal")


def _piso(borda, cor):
    tampo(1, 1, (0, 0, 0), borda)
    tampo(0.97, 0.97, (0, 0, 0.004), cor)


def piso_escritorio():
    _piso("piso_linha", "piso")


def piso_datacenter():
    _piso("piso_dc_linha", "piso_dc")


def chao_gramado():
    """Terreno de 1 m; o jogo estica a peça, que é de uma cor só."""
    tampo(1, 1, (0, 0, 0), "gramado")


def chao_caminho():
    tampo(1, 1, (0, 0, 0), "caminho")


def chao_obra():
    tampo(1, 1, (0, 0, 0), "terra_obra")


def antena():
    """Enlace com a nuvem: prato numa base de concreto, com armário ao lado."""
    caixa((2.6, 2.6, 0.12), (0, 0, 0.06), "piso_dc", 0.03)
    tubo([((0, 0, 0.12), 0.32), ((0, 0, 0.3), 0.26), ((0, 0, 1.35), 0.13), ((0, 0, 1.5), 0.13)], "metal", 10)
    eixo = Vector((0, -0.72, 0.69)).normalized()
    c = Vector((0, 0.02, 1.62))
    # prato: casca de fora (costas) e casca de dentro
    tubo([(c - eixo * 0.16, 0), (c - eixo * 0.14, 0.3), (c + eixo * 0.06, 0.78), (c + eixo * 0.3, 1.1), (c + eixo * 0.34, 1.1)],
         ["metal", "metal", "metal", "parede_topo"], 18)
    tubo([(c + eixo * 0.34, 1.1), (c + eixo * 0.34, 1.04), (c + eixo * 0.12, 0.74), (c - eixo * 0.05, 0.3), (c - eixo * 0.06, 0)],
         ["parede_topo", "parede", "parede", "parede"], 18)
    foco = c + eixo * 0.95
    tubo([(c - eixo * 0.05, 0.03), (foco, 0.03)], "metal", 5)
    esfera(0.1, foco, "equipamento", 8, 5)
    caixa((0.7, 0.5, 1.1), (0.85, 0.75, 0.67), "equipamento", 0.03)
    placa(0.4, 0.05, (0.85, 0.497, 1.0), "tela")
    placa(0.4, 0.05, (0.85, 0.497, 0.88), "led")


def guindaste():
    """Grua de obra: aparece enquanto um datacenter está em construção."""
    caixa((1.3, 1.3, 0.2), (0, 0, 0.1), "piso_dc", 0.03)
    for x in (-0.2, 0.2):
        for y in (-0.2, 0.2):
            caixa((0.07, 0.07, 4.2), (x, y, 2.3), "obra", sem=("z-", "z+"))
    for i in range(6):
        z = 0.5 + i * 0.68
        for y in (-0.2, 0.2):
            caixa((0.4, 0.05, 0.05), (0, y, z), "obra", sem=("x-", "x+"))
        for x in (-0.2, 0.2):
            caixa((0.05, 0.4, 0.05), (x, 0, z), "obra", sem=("y-", "y+"))
    caixa((0.55, 0.55, 0.45), (0, 0, 4.55), "parede_topo", 0.03)
    placa(0.36, 0.22, (0, -0.277, 4.6), "vidro")
    caixa((4.4, 0.2, 0.16), (1.5, 0, 4.88), "obra", 0.02)
    caixa((0.7, 0.45, 0.4), (-0.75, 0, 4.66), "metal", 0.03)
    tubo([((0, 0, 4.9), 0.07), ((0, 0, 5.6), 0.04)], "obra", 5)
    tubo([((0, 0, 5.55), 0.02), ((3.4, 0, 4.95), 0.02)], "equipamento", 4)
    tubo([((2.9, 0, 4.85), 0.02), ((2.9, 0, 2.3), 0.02)], "equipamento", 4)
    caixa((0.9, 0.5, 0.35), (2.9, 0, 2.1), "madeira", 0.02)


def placa_terreno():
    """Placa de terreno livre, com o desenho do rack que cabe ali."""
    for x in (-0.6, 0.6):
        caixa((0.08, 0.08, 1.1), (x, 0.03, 0.55), "tronco", sem=("z-",))
    caixa((1.7, 0.08, 0.95), (0, 0, 1.3), "equipamento", 0.02)
    for i in range(3):
        placa(0.36, 0.62, (-0.5 + i * 0.5, -0.045, 1.3), "servidor")
        for k in range(3):
            placa(0.26, 0.06, (-0.5 + i * 0.5, -0.05, 1.12 + k * 0.18), "grafico")


def aviso_grave():
    c = (0, 0, 0)
    contorno(tubo([((0, 0, -0.24), 0), ((0, 0, 0), 0.17), ((0, 0, 0.24), 0)], "aviso_grave", 4), 1.35, c)


def aviso_atencao():
    c = (0, 0, 0)
    contorno(esfera(0.17, c, "aviso_atencao", 12, 8), 1.32, c)


def insignia_lider():
    """Duas divisas, como em uniforme: lê de longe e não parece aviso."""
    for z in (-0.13, 0.1):
        verts = [(x, y, z + dz) for y in (-0.05, 0.05)
                 for x, dz in ((-0.24, -0.12), (0, 0.06), (0.24, -0.12), (0.24, 0.02), (0, 0.2), (-0.24, 0.02))]
        faces = [(0, 1, 4, 5), (1, 2, 3, 4), (11, 10, 7, 6), (10, 9, 8, 7)]
        faces += [(i, i + 6, (i + 1) % 6 + 6, (i + 1) % 6) for i in range(6)]
        ob = malha(verts, faces, "marca", suave=False)
        contorno(ob, 1.18, (0, 0, z + 0.04))


# --- Móveis e marca do lab ----------------------------------------------------
# O tamanho no grid de cada móvel está em data/campus/itens.json.

def _pes(larg, prof, alt, cor="metal", raio=0.03):
    for x in (-larg / 2, larg / 2):
        for y in (-prof / 2, prof / 2):
            tubo([((x, y, 0), raio), ((x, y, alt), raio)], cor, 5)


def _monitor(x, y, z, larg, alt, giro=0.0):
    r = Matrix.Rotation(giro, 3, "Z")
    c = Vector((x, y, z))
    caixa((0.05, 0.04, 0.2), c + Vector((0, 0.03, -alt / 2 - 0.08)), "equipamento", sem=("z-", "z+"))
    caixa((0.24, 0.16, 0.015), (x, y + 0.02, 0.728), "equipamento", sem=("z-",))
    caixa((larg, 0.045, alt), c, "equipamento", 0.015, rot=r)
    ob = placa(larg - 0.06, alt - 0.06, (0, -0.026, 0), "tela")
    for v in ob.data.vertices:
        v.co = r @ v.co + c


def mesa_dupla():
    caixa((1.86, 0.88, 0.06), (0, 0, 0.69), "parede_topo", 0.022)
    caixa((1.86, 0.03, 0.34), (0, 0.4, 0.9), "marca", 0.012)
    for x in (-0.82, 0.82):
        caixa((0.09, 0.74, 0.05), (x, 0, 0.025), "equipamento", sem=("z-",))
        caixa((0.09, 0.12, 0.62), (x, 0.1, 0.355), "equipamento", sem=("z-", "z+"))
    _monitor(-0.42, 0.18, 1.06, 0.74, 0.44, 0.14)
    _monitor(0.34, 0.18, 1.06, 0.74, 0.44, -0.14)
    caixa((0.5, 0.17, 0.022), (-0.05, -0.2, 0.731), "servidor", sem=("z-",))
    tampo(0.46, 0.13, (-0.05, -0.2, 0.744), "tecla")
    caixa((0.065, 0.1, 0.025), (0.32, -0.2, 0.732), "servidor", sem=("z-",))
    tubo([((0.72, -0.05, 0.72), 0.038), ((0.72, -0.05, 0.82), 0.045), ((0.72, -0.05, 0.8), 0)], ["marca", "terra"], 8)


def estacao_pesquisa():
    """Tela curva e uma torre com GPU acesa ao lado."""
    caixa((1.9, 0.9, 0.07), (0, 0, 0.69), "equipamento", 0.025)
    tampo(1.2, 0.5, (-0.1, -0.12, 0.727), "marca")
    for x in (-0.84, 0.84):
        caixa((0.12, 0.8, 0.05), (x, 0, 0.025), "metal", sem=("z-",))
        caixa((0.12, 0.2, 0.62), (x, 0.05, 0.355), "metal", sem=("z-", "z+"))
    for x, giro in ((-0.62, 0.35), (-0.1, 0.0), (0.42, -0.35)):
        r = Matrix.Rotation(giro, 3, "Z")
        c = Vector((x, 0.2 - abs(giro) * 0.24, 1.1))
        caixa((0.55, 0.05, 0.5), c, "equipamento", rot=r)
        ob = placa(0.53, 0.44, (0, -0.027, 0), "tela")
        for v in ob.data.vertices:
            v.co = r @ v.co + c
    caixa((0.08, 0.05, 0.24), (-0.1, 0.24, 0.82), "metal", sem=("z-", "z+"))
    caixa((0.4, 0.2, 0.015), (-0.1, 0.22, 0.732), "metal", sem=("z-",))
    caixa((0.55, 0.17, 0.022), (-0.1, -0.22, 0.739), "servidor", sem=("z-",))
    tampo(0.5, 0.13, (-0.1, -0.22, 0.752), "led")
    caixa((0.24, 0.44, 0.5), (0.79, 0.1, 0.975), "servidor", 0.015)
    for z in (0.86, 1.0, 1.14):
        placa(0.17, 0.07, (0.79, -0.124, z), "led" if z == 1.0 else "tela")


def estacao_agentes():
    """Torre de seis faces com telas em volta, sem cadeira: ali ninguém senta."""
    tubo([((0, 0, 0), 0), ((0, 0, 0), 0.86), ((0, 0, 0.1), 0.86), ((0, 0, 0.16), 0.78), ((0, 0, 0.16), 0)], "metal", 6)
    tubo([((0, 0, 0.16), 0.46), ((0, 0, 1.5), 0.38)], "equipamento", 6)
    # A marca é só um friso: apagada, a torre não pode parecer ligada.
    tubo([((0, 0, 1.46), 0.49), ((0, 0, 1.54), 0.49)], "marca", 6)
    tubo([((0, 0, 1.54), 0.5), ((0, 0, 1.64), 0.5), ((0, 0, 1.7), 0.42), ((0, 0, 1.7), 0)], "metal", 6)
    for k in range(6):
        r = Matrix.Rotation(math.tau * k / 6, 3, "Z")
        # Telas alternadas com racks finos: de qualquer lado se vê luz.
        if k % 2 == 0:
            caixa((0.58, 0.07, 0.5), r @ Vector((0, -0.52, 1.12)), "equipamento", 0.015, rot=r)
            face = placa(0.5, 0.42, (0, -0.558, 1.12), "tela")
            caixa((0.5, 0.26, 0.05), r @ Vector((0, -0.56, 0.72)), "servidor", 0.012, rot=r)
        else:
            caixa((0.4, 0.2, 1.0), r @ Vector((0, -0.46, 0.7)), "servidor", 0.02, rot=r)
            face = placa(0.26, 0.05, (0, -0.565, 1.05), "led")
        for v in face.data.vertices:
            v.co = r @ v.co
    tubo([((0, 0, 1.68), 0.03), ((0, 0, 1.92), 0.03)], "metal", 5)
    esfera(0.09, (0, 0, 1.98), "tela", 8, 5)


def mesa_supervisao():
    """Console largo com o painel do que os agentes fazem, para a Segurança."""
    caixa((2.7, 0.8, 0.07), (0, -0.04, 0.69), "parede_topo", 0.025)
    caixa((2.5, 0.12, 0.6), (0, 0.18, 0.35), "equipamento", sem=("z-",))
    for x in (-1.25, 1.25):
        caixa((0.1, 0.74, 0.66), (x, -0.04, 0.33), "metal", 0.015, sem=("z-",))
    for x, giro in ((-0.88, 0.32), (0, 0.0), (0.88, -0.32)):
        r = Matrix.Rotation(giro, 3, "Z")
        c = Vector((x, 0.27 - abs(giro) * 0.36, 1.34))
        caixa((0.84, 0.05, 0.86), c, "equipamento", 0.015, rot=r)
        faces = [placa(0.76, 0.46, (0, -0.029, 0.15), "tela")]
        for i in range(3):
            faces.append(placa(0.2, 0.18, (-0.26 + 0.26 * i, -0.029, -0.24), "led" if i != 1 else "tela"))
        for ob in faces:
            for v in ob.data.vertices:
                v.co = r @ v.co + c
    for x in (-0.6, 0.6):
        caixa((0.08, 0.05, 0.24), (x, 0.24, 0.82), "metal", sem=("z-", "z+"))
    caixa((0.6, 0.17, 0.022), (0, -0.24, 0.735), "servidor", sem=("z-",))
    tampo(0.54, 0.13, (0, -0.24, 0.748), "tecla")
    # Botão de parar tudo: a peça mais importante da mesa.
    tubo([((0.62, -0.22, 0.725), 0.09), ((0.62, -0.22, 0.76), 0.09), ((0.62, -0.22, 0.76), 0)], "contorno", 8)
    tubo([((0.62, -0.22, 0.76), 0.06), ((0.62, -0.22, 0.8), 0.055), ((0.62, -0.22, 0.8), 0)], "aviso_grave", 8)


def luminaria():
    tubo([((0, 0, 0), 0), ((0, 0, 0), 0.19), ((0, 0, 0.04), 0.17), ((0, 0, 0.04), 0)], "equipamento", 10)
    tubo([((0, 0, 0.03), 0.02), ((0, 0, 1.4), 0.02)], "equipamento", 5)
    tubo([((0, 0, 1.3), 0.25), ((0, 0, 1.66), 0.15), ((0, 0, 1.66), 0)], ["parede_topo", "parede_topo"], 12)
    tubo([((0, 0, 1.31), 0), ((0, 0, 1.31), 0.24)], "grafico", 12)


def sofa():
    caixa((1.86, 0.78, 0.24), (0, 0, 0.24), "marca", 0.05)
    caixa((1.86, 0.22, 0.52), (0, 0.3, 0.5), "marca", 0.05)
    for x in (-0.84, 0.84):
        caixa((0.2, 0.8, 0.4), (x, 0, 0.36), "marca", 0.05)
    for x in (-0.37, 0.37):
        caixa((0.72, 0.56, 0.14), (x, -0.08, 0.42), "marca_clara", 0.04)
    caixa((0.34, 0.12, 0.3), (-0.5, 0.12, 0.62), "parede_topo", 0.04, rot=Matrix.Rotation(-0.3, 3, "X"))
    _pes(1.6, 0.56, 0.14, "tronco")


def copa():
    """Balcão com máquina de café, xícaras e frutas."""
    caixa((1.88, 0.62, 0.86), (0, 0.08, 0.45), "parede_topo", 0.02)
    caixa((1.94, 0.7, 0.06), (0, 0.07, 0.91), "madeira", 0.02)
    for x in (-0.62, 0, 0.62):
        placa(0.54, 0.66, (x, -0.235, 0.47), "marca")
        placa(0.16, 0.025, (x, -0.24, 0.74), "metal")
    caixa((0.5, 0.42, 0.52), (-0.55, 0.12, 1.2), "equipamento", 0.03)
    caixa((0.42, 0.16, 0.05), (-0.55, -0.12, 0.96), "metal", sem=("z-",))
    placa(0.3, 0.09, (-0.55, -0.093, 1.36), "tela")
    tubo([((-0.55, -0.12, 1.24), 0.03), ((-0.55, -0.12, 1.14), 0.02)], "metal", 5)
    for x in (-0.12, 0.04, 0.2):
        tubo([((x, 0.0, 0.94), 0.045), ((x, 0.0, 1.04), 0.055), ((x, 0.0, 1.02), 0)], ["marca", "terra"], 8)
    tubo([((0.62, 0.08, 0.94), 0.1), ((0.62, 0.08, 1.02), 0.2), ((0.62, 0.08, 0.98), 0)], "madeira", 10)
    for x, y, cor in ((0.55, 0.04, "vaso"), (0.69, 0.03, "copa_clara"), (0.62, 0.17, "vaso")):
        esfera(0.08, (x, y, 1.04), cor, 7, 5)


def pebolim():
    caixa((1.0, 1.5, 0.28), (0, 0, 0.78), "madeira", 0.02)
    tampo(0.84, 1.34, (0, 0, 0.923), "feltro")
    tampo(0.84, 0.02, (0, 0, 0.926), "parede_topo")
    for lado in (-1, 1):
        caixa((0.05, 1.5, 0.08), (lado * 0.475, 0, 0.96), "madeira", sem=("z-",))
        caixa((1.0, 0.05, 0.08), (0, lado * 0.725, 0.96), "madeira", sem=("z-",))
    for i, y in enumerate((-0.5, -0.17, 0.17, 0.5)):
        lado = 1 if i % 2 else -1
        tubo([((-0.62, y, 1.02), 0.013), ((0.62, y, 1.02), 0.013)], "metal", 4)
        tubo([((lado * 0.6, y, 1.02), 0.03), ((lado * 0.74, y, 1.02), 0.03)], "equipamento", 6)
        for x in (-0.24, 0, 0.24):
            caixa((0.06, 0.04, 0.15), (x, y, 1.0), "marca" if i % 2 else "servidor")
    _pes(0.84, 1.3, 0.66, "tronco", 0.045)


def aquario():
    caixa((1.86, 0.66, 0.6), (0, 0, 0.3), "equipamento", 0.02)
    caixa((1.8, 0.6, 0.62), (0, 0, 0.93), "cristal", sem=("z-", "z+"))
    caixa((1.86, 0.66, 0.08), (0, 0, 1.27), "equipamento", 0.02)
    placa(1.7, 0.1, (0, -0.302, 0.67), "madeira")
    for x, z, cor in ((-0.55, 0.95, "vaso"), (-0.1, 1.08, "grafico"), (0.4, 0.88, "vaso"), (0.62, 1.1, "marca")):
        malha([(x - 0.1, -0.306, z), (x, -0.306, z - 0.05), (x + 0.07, -0.306, z), (x, -0.306, z + 0.05),
               (x - 0.17, -0.306, z - 0.05), (x - 0.17, -0.306, z + 0.05)], [(0, 1, 2, 3), (4, 0, 5)], cor, False)
    for x in (-0.75, 0.15, 0.78):
        malha([(x - 0.05, -0.305, 0.7), (x + 0.05, -0.305, 0.7), (x + 0.02, -0.305, 1.05)], [(0, 1, 2)], "copa", False)


def quadro_pe():
    """O quadro de métricas, em pé, para ficar em qualquer lugar."""
    for x in (-1.2, 1.2):
        caixa((0.07, 0.6, 0.05), (x, 0, 0.025), "metal", sem=("z-",))
        caixa((0.07, 0.07, 1.6), (x, 0.05, 0.82), "metal", sem=("z-",))
    caixa((2.7, 0.06, 1.0), (0, 0, 1.15), "equipamento", 0.015)
    for i in range(8):
        h = 0.72 - 0.075 * i
        placa(0.2, h, (-1.1 + i * 0.315, -0.036, 0.74 + h / 2), "grafico")
    placa(2.4, 0.012, (0, -0.036, 0.72), "metal")


def estante():
    caixa((1.84, 0.4, 0.05), (0, 0.1, 0.03), "madeira", sem=("z-",))
    for x in (-0.9, 0, 0.9):
        caixa((0.05, 0.4, 1.5), (x, 0.1, 0.75), "madeira", sem=("z-",))
    caixa((1.8, 0.03, 1.46), (0, 0.29, 0.75), "piso_linha")
    for z in (0.5, 1.0, 1.5):
        caixa((1.84, 0.4, 0.05), (0, 0.1, z), "madeira")
    cores = ["marca", "servidor", "parede_topo", "vaso", "vidro", "marca_clara"]
    n = 0
    for z in (0.055, 0.525, 1.025):
        for x0 in (-0.86, 0.05):
            x = x0
            for larg, alt in ((0.12, 0.34), (0.09, 0.28), (0.15, 0.36), (0.1, 0.3), (0.13, 0.26)):
                caixa((larg, 0.26, alt), (x + larg / 2, 0.07, z + alt / 2), cores[(n * 5 + n // 4) % 6], sem=("z-", "y+"))
                x += larg + 0.012
                n += 1


def mesa_reuniao():
    """Mesa oval com seis cadeiras baixas e uma tela no centro."""
    tubo([((0, 0, 0.66), 0), ((0, 0, 0.66), 0.95), ((0, 0, 0.73), 0.95), ((0, 0, 0.73), 0)], "madeira", 18, (1.05, 0.72))
    tubo([((0, 0, 0), 0.4), ((0, 0, 0.08), 0.36), ((0, 0, 0.08), 0.1), ((0, 0, 0.66), 0.1)], "equipamento", 10)
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        r = Matrix.Rotation(a, 3, "Z")
        c = Vector((math.cos(a) * 1.16, math.sin(a) * 1.02, 0))
        caixa((0.4, 0.42, 0.08), c + Vector((0, 0, 0.42)), "marca", 0.03, rot=r)
        caixa((0.07, 0.4, 0.36), c + r @ Vector((0.2, 0, 0.68)), "marca", 0.025, rot=r)
        tubo([(c, 0.16), (c + Vector((0, 0, 0.04)), 0.04), (c + Vector((0, 0, 0.4)), 0.03)], "metal", 6)
    for x, y in ((-0.45, 0.2), (0.4, -0.22), (0.35, 0.28)):
        caixa((0.2, 0.27, 0.012), (x, y, 0.737), "parede_topo", sem=("z-",))
    tubo([((0, 0, 0.73), 0.1), ((0, 0, 0.8), 0.08), ((0, 0, 0.8), 0)], "servidor", 8)


def tapete():
    tampo(1.92, 1.92, (0, 0, 0.008), "marca")
    tampo(1.62, 1.62, (0, 0, 0.011), "marca_clara")
    tampo(1.46, 1.46, (0, 0, 0.014), "marca")


def _faixa(larg, prof, centro, cor, giro=0.0):
    """Tampo girado em torno do próprio centro, em graus."""
    r = Matrix.Rotation(math.radians(giro), 3, "Z")
    v = [Vector(centro) + r @ Vector((x * larg / 2, y * prof / 2, 0)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return malha(v, [(0, 1, 2, 3)], cor, False)


def piso_carpete():
    tampo(1, 1, (0, 0, 0), "marca")
    tampo(0.985, 0.985, (0, 0, 0.004), "marca_clara")


def celula_ok():
    """Marcador do modo construção: a célula serve."""
    tampo(0.92, 0.92, (0, 0, 0.03), "celula_ok")


def celula_ruim():
    """A célula não serve: o X diz o mesmo que o vermelho."""
    tampo(0.92, 0.92, (0, 0, 0.03), "celula_ruim")
    for giro in (45, -45):
        _faixa(0.62, 0.1, (0, 0, 0.036), "contorno", giro)


def _pedestal(alt=0.7):
    caixa((0.62, 0.62, 0.1), (0, 0, 0.05), "equipamento", 0.02)
    caixa((0.46, 0.46, alt - 0.1), (0, 0, alt / 2 + 0.05), "parede_topo", 0.02)
    placa(0.28, 0.1, (0, -0.232, alt * 0.62), "ouro")


def trofeu_equipe():
    _pedestal(0.5)
    for x, y, h, cor in ((-0.13, 0.06, 0.34, "equipe_pesquisa"), (0.13, 0.06, 0.38, "equipe_produto"), (0, -0.08, 0.3, "equipe_treino")):
        tubo([((x, y, 0.55), 0.09), ((x, y, 0.55 + h * 0.6), 0.07), ((x, y, 0.55 + h * 0.7), 0.03)], cor, 7)
        esfera(0.08, (x, y, 0.55 + h * 0.95), "ouro", 7, 5)


def trofeu_modelo():
    """Cubo de cristal com a rede dentro."""
    _pedestal()
    caixa((0.36, 0.36, 0.36), (0, 0, 1.0), "cristal", 0.03, rot=Matrix.Rotation(math.pi / 4, 3, "Z"))
    tubo([((0, 0, 0.75), 0.14), ((0, 0, 0.8), 0.1), ((0, 0, 0.8), 0)], "ouro", 8)
    esfera(0.1, (0, 0, 1.25), "marca", 8, 5)


def trofeu_receita():
    _pedestal(0.5)
    for x, y, n in ((-0.11, 0.05, 6), (0.12, 0.07, 4), (0.02, -0.13, 3)):
        for i in range(n):
            z = 0.56 + i * 0.06
            tubo([((x, y, z), 0.105), ((x, y, z + 0.048), 0.105), ((x, y, z + 0.048), 0)], ["ouro", "ouro"], 10)


def trofeu_produto():
    """Caixa de software de prateleira, com a janela do programa na frente."""
    _pedestal()
    caixa((0.42, 0.14, 0.52), (0, 0, 0.98), "marca", 0.02)
    placa(0.32, 0.26, (0, -0.073, 1.04), "parede_topo")
    placa(0.32, 0.05, (0, -0.076, 1.145), "equipamento")
    for i, larg in enumerate((0.24, 0.18, 0.21)):
        placa(larg, 0.025, ((larg - 0.24) / 2, -0.077, 1.08 - i * 0.055), "grafico")
    placa(0.2, 0.05, (0, -0.073, 0.81), "ouro")


def trofeu_gpu():
    _pedestal()
    caixa((0.52, 0.09, 0.3), (0, 0, 0.98), "equipamento", 0.015, rot=Matrix.Rotation(0.12, 3, "Y"))
    for x in (-0.13, 0.13):
        tubo([((x, -0.05, 0.98 - x * 0.12), 0.1), ((x, -0.056, 0.98 - x * 0.12), 0)], "servidor", 10)
        tubo([((x, -0.06, 0.98 - x * 0.12), 0.035), ((x, -0.065, 0.98 - x * 0.12), 0)], "metal", 6)
    caixa((0.3, 0.05, 0.05), (0, 0, 0.8), "ouro")


def trofeu_lider():
    _pedestal(0.6)
    tubo([((0, 0, 0.65), 0.13), ((0, 0, 0.7), 0.05), ((0, 0, 0.84), 0.04), ((0, 0, 0.92), 0.14), ((0, 0, 1.18), 0.2),
          ((0, 0, 1.18), 0.17), ((0, 0, 1.0), 0)], "ouro", 12)
    for lado in (-1, 1):
        tubo([((lado * 0.16, 0, 0.98), 0.02), ((lado * 0.29, 0, 1.03), 0.02), ((lado * 0.28, 0, 1.14), 0.02), ((lado * 0.18, 0, 1.13), 0.02)],
             "ouro", 5)


def sino():
    caixa((0.7, 0.5, 0.08), (0, 0, 0.04), "tronco", 0.02)
    for x in (-0.28, 0.28):
        caixa((0.07, 0.09, 1.1), (x, 0, 0.6), "tronco", sem=("z-",))
    caixa((0.72, 0.1, 0.09), (0, 0, 1.18), "tronco", 0.015)
    tubo([((0, 0, 1.14), 0.03), ((0, 0, 1.06), 0.09), ((0, 0, 0.86), 0.14), ((0, 0, 0.74), 0.22), ((0, 0, 0.74), 0)], "ouro", 12)
    esfera(0.05, (0, 0, 0.71), "equipamento", 6, 4)


def trofeu_paper():
    """Primeira página emoldurada, com título, duas colunas e um gráfico."""
    _pedestal(0.5)
    caixa((0.5, 0.06, 0.66), (0, 0.02, 0.88), "ouro", 0.018)
    placa(0.4, 0.56, (0, -0.013, 0.88), "parede_topo")
    placa(0.26, 0.04, (0, -0.016, 1.09), "equipamento")
    for x in (-0.095, 0.095):
        for i in range(3):
            placa(0.15, 0.018, (x, -0.016, 1.01 - i * 0.04), "metal")
    for i, alt in enumerate((0.06, 0.1, 0.15, 0.21)):
        placa(0.055, alt, (-0.12 + i * 0.08, -0.016, 0.65 + alt / 2), "marca")


def trofeu_globo():
    _pedestal(0.5)
    tubo([((0, 0, 0.55), 0.13), ((0, 0, 0.6), 0.05), ((0, 0, 0.68), 0.04)], "ouro", 8)
    esfera(0.25, (0, 0, 0.95), "cristal", 12, 8)
    anel(0.31, 0.018, (0, 0, 0.95), "ouro", Matrix.Rotation(math.pi / 2 - 0.4, 3, "X"), 16, 4)
    for lat, lon in ((0.5, -1.2), (0.1, -1.9), (0.75, -2.1), (-0.3, -1.3), (0.2, -0.6), (-0.1, 0.6), (0.4, 2.2)):
        r = 0.245
        esfera(0.032, (r * math.cos(lat) * math.cos(lon), r * math.cos(lat) * math.sin(lon), 0.95 + r * math.sin(lat)), "ouro", 5, 3)


def trofeu_foguete():
    _pedestal(0.5)
    tubo([((0, 0, 0.55), 0.17), ((0, 0, 0.62), 0.1), ((0, 0, 0.7), 0.06)], "marca_clara", 8)
    tubo([((0, 0, 0.7), 0.07), ((0, 0, 0.78), 0.12), ((0, 0, 0.98), 0.135), ((0, 0, 1.16), 0.105)], "parede_topo", 10)
    tubo([((0, 0, 1.16), 0.105), ((0, 0, 1.28), 0.055), ((0, 0, 1.36), 0)], "marca", 10)
    tubo([((0, -0.12, 1.03), 0.055), ((0, -0.145, 1.03), 0.045), ((0, -0.145, 1.03), 0)], ["ouro", "vidro"], 8)
    for i in range(3):
        giro = Matrix.Rotation(math.pi / 2 + i * 2 * math.pi / 3, 3, "Z")
        caixa((0.13, 0.03, 0.2), giro @ Vector((0.155, 0, 0.74)), "marca", 0.01, rot=giro)


def trofeu_robo():
    """Robô de medalha no peito, com o rosto numa tela acesa."""
    _pedestal(0.5)
    for x in (-0.07, 0.07):
        caixa((0.08, 0.12, 0.12), (x, 0, 0.61), "equipamento", 0.01)
    caixa((0.3, 0.2, 0.24), (0, 0, 0.79), "parede_topo", 0.03)
    for x in (-0.19, 0.19):
        caixa((0.06, 0.1, 0.2), (x, 0, 0.8), "metal", 0.015)
    caixa((0.34, 0.24, 0.24), (0, 0, 1.05), "parede_topo", 0.04)
    placa(0.26, 0.14, (0, -0.123, 1.05), "equipamento")
    for x in (-0.06, 0.06):
        placa(0.04, 0.06, (x, -0.127, 1.055), "grafico")
    tubo([((0, 0, 1.17), 0.015), ((0, 0, 1.26), 0.015)], "metal", 5)
    esfera(0.035, (0, 0, 1.28), "marca", 6, 4)
    tubo([((0.06, -0.1, 0.81), 0.05), ((0.06, -0.118, 0.81), 0.05), ((0.06, -0.118, 0.81), 0)], "ouro", 8)


def trofeu_escudo():
    _pedestal()
    contornos = (0.19, 0.24, "ouro", 0.045), (0.14, 0.19, "cristal", 0.07)
    for meia, alt, cor, esp in contornos:
        # Da ponta de cima, no sentido anti-horário para quem olha de frente.
        perfil = [(0, alt * 1.18), (-meia, alt), (-meia, -alt * 0.15), (-meia * 0.62, -alt * 0.75), (0, -alt * 1.2),
                  (meia * 0.62, -alt * 0.75), (meia, -alt * 0.15), (meia, alt)]
        n = len(perfil)
        verts = [(x, -esp, 1.05 + z) for x, z in perfil] + [(x, esp, 1.05 + z) for x, z in perfil]
        faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
        faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
        malha(verts, faces, [cor] * len(faces), False)
    for (x, z), (larg, giro) in {(-0.045, 1.02): (0.1, -0.785), (0.035, 1.055): (0.18, 0.95)}.items():
        caixa((larg, 0.02, 0.035), (x, -0.078, z), "ouro", rot=Matrix.Rotation(-giro, 3, "Y"))
    caixa((0.16, 0.1, 0.06), (0, 0, 0.78), "ouro", 0.01)


def trofeu_garagem():
    """A primeira casa do lab, em escala, com o portão entreaberto."""
    _pedestal(0.5)
    caixa((0.56, 0.5, 0.03), (0, 0, 0.565), "gramado", 0.01)
    caixa((0.42, 0.34, 0.26), (0, 0.03, 0.71), "parede_topo", 0.01)
    # telhado de duas águas, com a cumeeira na largura
    verts = [(sx * 0.25, 0.03 + y, z) for sx in (-1, 1) for y, z in ((-0.23, 0.83), (0.23, 0.83), (0, 1.0))]
    malha(verts, [(0, 2, 1), (3, 4, 5), (0, 3, 5, 2), (1, 2, 5, 4), (0, 1, 4, 3)], ["parede_topo", "parede_topo", "marca", "marca", "marca"], False)
    placa(0.28, 0.19, (0, -0.143, 0.675), "equipamento")
    placa(0.22, 0.05, (0, -0.146, 0.61), "grafico")
    for i in range(3):
        caixa((0.29, 0.02, 0.034), (0, -0.145, 0.755 - i * 0.04), "metal")
    caixa((0.2, 0.12, 0.012), (0, -0.19, 0.583), "caminho")


# Emblemas: cabem em 1 x 1 x 1 m, com a base em z = 0. O mesmo desenho vai no
# letreiro e, ampliado pelo jogo, na escultura.

def emblema_nucleo():
    esfera(0.27, (0, 0, 0.5), "marca", 12, 8)
    for giro in (-0.5, 0.5):
        anel(0.46, 0.03, (0, 0, 0.5), "parede_topo", Matrix.Rotation(giro, 3, "Y") @ Matrix.Rotation(math.pi / 2, 3, "X"), 18, 4)


def emblema_camadas():
    for i in range(4):
        caixa((0.8 - i * 0.13, 0.8 - i * 0.13, 0.15), (0, 0, 0.13 + i * 0.23), "marca" if i % 2 == 0 else "parede_topo", 0.02,
              rot=Matrix.Rotation(i * 0.26, 3, "Z"))


def emblema_prisma():
    tubo([((0, 0, 0.02), 0), ((0, 0, 0.4), 0.4), ((0, 0, 1.0), 0)], ["marca_clara", "marca"], 5)
    b = partes[-1].data
    for p in b.polygons:
        p.use_smooth = False


def emblema_orbita():
    anel(0.38, 0.075, (0, 0, 0.5), "marca")
    esfera(0.14, (0, 0, 0.5), "parede_topo", 9, 6)
    esfera(0.1, (0.3, -0.06, 0.76), "ouro", 8, 5)


def emblema_chip():
    caixa((0.62, 0.2, 0.62), (0, 0, 0.5), "marca", 0.03)
    caixa((0.32, 0.24, 0.32), (0, 0, 0.5), "parede_topo", 0.02)
    for i in (-0.2, 0, 0.2):
        for lado in (-1, 1):
            caixa((0.12, 0.1, 0.07), (lado * 0.37, 0, 0.5 + i), "metal")
            caixa((0.07, 0.1, 0.12), (i, 0, 0.5 + lado * 0.37), "metal")


def emblema_broto():
    tubo([((0, 0, 0), 0.05), ((0.02, 0, 0.3), 0.045), ((0, 0, 0.6), 0.035)], "parede_topo", 6)
    for lado, z in ((-1, 0.62), (1, 0.7)):
        tubo([((0, 0, 0.5), 0), ((lado * 0.16, 0, z), 0.13), ((lado * 0.36, 0, z + 0.12), 0.12), ((lado * 0.48, 0, z + 0.24), 0)],
             "marca" if lado < 0 else "marca_clara", 8, (1, 0.5))


def letreiro():
    """Placa da entrada. O nome do lab e o emblema entram pelo jogo."""
    caixa((3.4, 0.5, 0.14), (0, 0, 0.07), "piso_dc", 0.03)
    caixa((3.2, 0.24, 0.72), (0, 0, 0.5), "marca", 0.03)
    placa(3.0, 0.03, (0, -0.123, 0.2), "parede_topo")
    caixa((0.7, 0.4, 0.2), (0, 0, 0.94), "parede_topo", 0.03)
    # O mastro entra na peça de cima e a segura, mesmo quando a base dela é uma ponta.
    caixa((0.07, 0.05, 0.42), (0, 0, 1.2), "metal", sem=("z-",))
    # Refletores nos cantos da placa, virados para o meio.
    for lado in (-1, 1):
        x = lado * 1.32
        caixa((0.2, 0.2, 0.035), (x, 0, 0.875), "equipamento", sem=("z-",))
        for y in (-0.055, 0.055):
            caixa((0.03, 0.025, 0.13), (x, y, 0.95), "metal", sem=("z-",))
        a, b = Vector((x + lado * 0.1, 0, 0.98)), Vector((x - lado * 0.13, 0, 1.12))
        tubo([(a, 0), (a, 0.055), (b, 0.085)], "equipamento", 8)
        tubo([(b, 0.072), (b + (b - a) * 0.02, 0)], "tela", 8)


def base_escultura():
    caixa((1.8, 1.8, 0.16), (0, 0, 0.08), "piso_dc", 0.03)
    caixa((1.3, 1.3, 0.24), (0, 0, 0.28), "parede_topo", 0.03)


# --- Datacenter montado à mão -------------------------------------------------
# O tamanho no grid de cada peça está em data/compute/pecas_datacenter.json. A
# silhueta diz o que ela é, porque de longe todas são armários.

def dc_ar():
    """Climatizador: armário claro com dois ventiladores na frente."""
    caixa((0.92, 0.88, 1.7), (0, 0.03, 0.88), "parede_topo", 0.04)
    caixa((0.84, 0.8, 0.1), (0, 0.03, 0.05), "equipamento", sem=("z-",))
    for z in (0.55, 1.2):
        placa(0.7, 0.58, (0, -0.415, z), "equipamento")
        anel(0.25, 0.022, (0, -0.42, z), "metal", voltas=12, lados=4)
        for i in range(3):
            caixa((0.42, 0.012, 0.07), (0, -0.425, z), "piso_dc", sem=("y+",), rot=Matrix.Rotation(i * math.pi / 3, 3, "Y"))
    # Saída de ar no topo, que é o que a câmera do jogo mais vê.
    caixa((0.7, 0.66, 0.1), (0, 0.03, 1.77), "metal", 0.02)
    for i in range(5):
        tampo(0.58, 0.05, (0, -0.17 + i * 0.1, 1.825), "equipamento")
    placa(0.1, 0.04, (0.34, -0.416, 1.62), "led")


def dc_liquida():
    """Unidade de refrigeração líquida: dois tanques azuis e canos por cima."""
    caixa((0.92, 0.88, 0.5), (0, 0.03, 0.25), "equipamento", 0.03, sem=("z-",))
    for x in (-0.23, 0.23):
        tubo([((x, 0.08, 0.5), 0.2), ((x, 0.08, 1.45), 0.2), ((x, 0.08, 1.6), 0.12), ((x, 0.08, 1.6), 0)],
             ["cristal", "metal", "metal"], 12)
        anel(0.205, 0.018, (x, 0.08, 0.95), "metal", giro=Matrix.Rotation(math.pi / 2, 3, "X"), voltas=12, lados=4)
        tubo([((x, 0.08, 1.58), 0.05), ((x, 0.08, 1.8), 0.05), ((0, 0.08, 1.88), 0.05)], "ouro", 6)
    tubo([((0, 0.08, 1.86), 0.06), ((0, 0.42, 1.86), 0.06)], "ouro", 6)
    caixa((0.5, 0.06, 0.26), (0, -0.4, 0.3), "servidor", 0.01)
    placa(0.26, 0.12, (-0.05, -0.435, 0.31), "tela")
    placa(0.06, 0.06, (0.16, -0.435, 0.31), "led")


def dc_switch():
    """Switch: armário baixo e aberto, com o leque de cabos subindo."""
    for x in (-0.38, 0.38):
        for y in (-0.33, 0.38):
            caixa((0.06, 0.06, 1.25), (x, y, 0.625), "metal", sem=("z-",))
    caixa((0.86, 0.82, 0.08), (0, 0.03, 0.06), "equipamento")
    caixa((0.86, 0.82, 0.06), (0, 0.03, 1.27), "equipamento", 0.02)
    for i in range(3):
        z = 0.32 + i * 0.32
        caixa((0.74, 0.62, 0.2), (0, 0.03, z), "servidor", 0.01)
        for k in range(6):
            placa(0.07, 0.07, (-0.28 + k * 0.112, -0.29, z), "led" if (i + k) % 3 else "tela")
    for k in range(4):
        x = -0.24 + k * 0.16
        tubo([((x, 0.03, 1.28), 0.032), ((x, 0.03, 1.5), 0.032), ((x * 0.35, 0.2, 1.72), 0.032)], "cristal", 5)
    esfera(0.1, (0, 0.2, 1.75), "equipamento", 8, 5)


def dc_transformador():
    """Transformador: tanque com aletas, três isoladores e base de concreto."""
    caixa((1.9, 1.9, 0.14), (0, 0, 0.07), "piso_dc", 0.03, sem=("z-",))
    caixa((1.15, 0.95, 1.1), (0, 0, 0.72), "metal", 0.04)
    for lado in (-1, 1):
        for i in range(5):
            caixa((0.05, 0.28, 0.85), (-0.42 + i * 0.21, lado * 0.6, 0.7), "servidor")
    for x in (-0.36, 0, 0.36):
        tubo([((x, 0, 1.25), 0.1), ((x, 0, 1.4), 0.06), ((x, 0, 1.45), 0.1), ((x, 0, 1.58), 0.06), ((x, 0, 1.75), 0.05), ((x, 0, 1.8), 0)],
             ["parede_topo", "parede_topo", "parede_topo", "ouro", "ouro"], 8)
    tubo([((0.72, -0.35, 0.5), 0.13), ((0.72, 0.35, 0.5), 0.13)], "equipamento", 8)
    caixa((0.42, 0.04, 0.42), (0, -0.78, 0.75), "equipamento", 0.01)
    # Raio, no lugar da placa de perigo.
    malha([Vector((x, -0.803, 0.75 + z)) for x, z in ((0.05, 0.16), (-0.1, -0.03), (-0.01, -0.03), (-0.05, -0.16), (0.1, 0.03), (0.01, 0.03))],
          [(0, 1, 2, 5), (3, 4, 5, 2)], "aviso_atencao", False)


def dc_caixote():
    """Rack encomendado que ainda não chegou."""
    caixa((0.84, 0.84, 1.5), (0, 0, 0.83), "madeira", 0.02)
    for x in (-0.3, 0.3):
        caixa((0.14, 0.9, 0.08), (x, 0, 0.04), "tronco", sem=("z-",))
    for z in (0.14, 0.83, 1.52):
        caixa((0.9, 0.9, 0.09), (0, 0, z), "tronco", sem=("z-",) if z < 0.2 else ())
    # Seta de "este lado para cima", na frente e na tampa.
    for m in (Matrix.Translation((0, -0.455, 1.18)), Matrix.Translation((0, 0, 1.568)) @ Matrix.Rotation(-math.pi / 2, 4, "X")):
        pts = ((-0.16, 0), (0.16, 0), (0, 0.18), (-0.06, -0.18), (0.06, -0.18), (0.06, 0), (-0.06, 0))
        malha([m @ Vector((x, 0, z)) for x, z in pts], [(0, 1, 2), (3, 4, 5, 6)], "equipamento", False)


def _termometro(cor, barras):
    """Tampa de rack da camada de calor: cor e número de barras dizem o mesmo."""
    caixa((0.94, 0.92, 0.05), (0, 0.03, 2.03), cor, sem=("z-",))
    for i in range(barras):
        tampo(0.56, 0.12, (0, 0.03 + (i - (barras - 1) / 2) * 0.22, 2.062), "contorno")


def calor_frio():
    _termometro("celula_ok", 1)


def calor_morno():
    _termometro("aviso_atencao", 2)


def calor_quente():
    _termometro("celula_ruim", 3)


def rede_ligada():
    """Rack ligado a um switch, na camada de calor: argola azul em volta da tampa."""
    for x, y, a, b in ((0, -0.46, 1.02, 0.06), (0, 0.52, 1.02, 0.06), (-0.48, 0.03, 0.06, 0.92), (0.48, 0.03, 0.06, 0.92)):
        caixa((a, b, 0.12), (x, y, 2.05), "cristal")


# --- Marcas do modo construção --------------------------------------------------
# Ficam no chão enquanto o jogador tem algo na mão; as células são celula_ok e
# celula_ruim, acima.

def celula_grade():
    """Uma célula do grid: só os cantos, para o piso continuar à vista."""
    for x in (-1, 1):
        for y in (-1, 1):
            tampo(0.09, 0.016, (x * 0.455, y * 0.492, 0.02), "contorno")
            tampo(0.016, 0.074, (x * 0.492, y * 0.447, 0.02), "contorno")


def celula_origem():
    """De onde o móvel saiu: moldura tracejada em âmbar."""
    for giro in range(4):
        r = Matrix.Rotation(math.radians(90 * giro), 3, "Z")
        for x in (-0.29, 0.0, 0.29):
            _faixa(0.19, 0.09, r @ Vector((x, -0.44, 0.026)), "grafico", 90 * giro)


def seta_frente():
    """Para onde o móvel está virado. Vai na borda da frente dele."""
    fora = [(-0.3, 0.02), (0.3, 0.02), (0, -0.36)]
    malha([Vector((x, y, 0.034)) for x, y in fora], [(0, 2, 1)], "contorno", False)
    malha([Vector((x, y, 0.04)) for x, y in ((-0.2, -0.02), (0.2, -0.02), (0, -0.27))], [(0, 2, 1)], "grafico", False)


# --- Salas do escritório -------------------------------------------------------
# Módulo de 1 m sobre a linha entre duas células. A divisória é baixa, com vidro
# em cima, para a câmera continuar vendo quem está dentro.

def divisoria():
    caixa((1.0, 0.08, 0.78), (0, 0, 0.39), "parede_pintada", sem=("z-", "z+"))
    caixa((1.0, 0.045, 0.4), (0, 0, 0.98), "vidro", sem=("z-", "z+"))
    caixa((1.0, 0.1, 0.05), (0, 0, 0.8), "madeira")
    caixa((1.0, 0.1, 0.05), (0, 0, 1.2), "madeira")


def divisoria_poste():
    caixa((0.13, 0.13, 1.28), (0, 0, 0.64), "madeira", 0.015, sem=("z-",))


def divisoria_porta():
    """Batente alto, que se acha de longe, com a folha aberta encostada."""
    for x in (-0.46, 0.46):
        caixa((0.08, 0.13, 2.0), (x, 0, 1.0), "madeira", 0.01, sem=("z-",))
    caixa((1.0, 0.13, 0.1), (0, 0, 2.02), "madeira", 0.01)
    r = Matrix.Rotation(math.radians(80), 3, "Z")
    caixa((0.8, 0.04, 1.86), Vector((-0.4, 0, 0.95)) + r @ Vector((0.4, 0, 0)), "marca", 0.01, rot=r)
    esfera(0.035, Vector((-0.4, 0, 0.95)) + r @ Vector((0.72, -0.04, 0)), "ouro", 6, 4)


def _placa_sala(cor, formas):
    """Placa sobre a porta. O símbolo se repete nas duas faces, sem espelhar."""
    for x in (-0.2, 0.2):
        caixa((0.03, 0.03, 0.12), (x, 0, 2.1), "metal", sem=("z-", "z+"))
    caixa((0.72, 0.07, 0.72), (0, 0, 2.5), cor, 0.03)
    for lado in (1, -1):
        for tom, pontos in formas:
            verts = [Vector((lado * x, -lado * (0.042 if tom != "equipamento" else 0.046), 2.5 + z)) for x, z in pontos]
            malha(verts, [tuple(range(len(pontos)))], tom, False)


def _ret(x, z, larg, alt):
    return ((x - larg / 2, z - alt / 2), (x + larg / 2, z - alt / 2), (x + larg / 2, z + alt / 2), (x - larg / 2, z + alt / 2))


def placa_simples():
    _placa_sala("metal", [("parede_topo", _ret(0, 0, 0.36, 0.08))])


def placa_pesquisa():
    """Frasco de laboratório."""
    _placa_sala("equipe_pesquisa", [("parede_topo", ((-0.22, -0.22), (0.22, -0.22), (0.06, 0.06), (-0.06, 0.06))),
        ("parede_topo", _ret(0, 0.12, 0.12, 0.13)), ("parede_topo", _ret(0, 0.21, 0.2, 0.05)), ("equipamento", _ret(0, -0.13, 0.2, 0.05))])


def placa_treino():
    """Curva subindo, em barras."""
    _placa_sala("equipe_treino", [("parede_topo", _ret(-0.18 + i * 0.12, -0.22 + h / 2, 0.08, h)) for i, h in enumerate((0.1, 0.2, 0.32, 0.44))])


def placa_produto():
    """Caixa com fita."""
    _placa_sala("equipe_produto", [("parede_topo", _ret(0, -0.06, 0.42, 0.3)), ("parede_topo", ((-0.21, 0.12), (0.21, 0.12), (0.15, 0.22), (-0.15, 0.22))),
        ("equipamento", _ret(0, 0.0, 0.08, 0.16))])


def placa_seguranca():
    """Escudo."""
    _placa_sala("feltro", [("parede_topo", ((-0.2, 0.2), (-0.2, -0.04), (0, -0.25), (0.2, -0.04), (0.2, 0.2))[::-1]), ("equipamento", _ret(0, 0.04, 0.07, 0.2)),
        ("equipamento", _ret(0, 0.04, 0.2, 0.07))])


def placa_reuniao():
    """Balão de conversa."""
    _placa_sala("fundador_2", [("parede_topo", _ret(0, 0.05, 0.46, 0.28)), ("parede_topo", ((-0.12, -0.23), (0.02, -0.09), (-0.14, -0.09))),
        ("equipamento", _ret(-0.12, 0.05, 0.06, 0.06)), ("equipamento", _ret(0, 0.05, 0.06, 0.06)), ("equipamento", _ret(0.12, 0.05, 0.06, 0.06))])


def placa_copa():
    """Xícara com alça e vapor."""
    _placa_sala("vaso", [("parede_topo", ((-0.14, -0.2), (0.1, -0.2), (0.15, 0.04), (-0.19, 0.04))), ("parede_topo", _ret(0.2, -0.02, 0.12, 0.04)),
        ("parede_topo", _ret(0.24, -0.08, 0.04, 0.12)), ("parede_topo", _ret(0.18, -0.13, 0.12, 0.04)),
        ("parede_topo", _ret(-0.09, 0.15, 0.04, 0.12)), ("parede_topo", _ret(0.04, 0.17, 0.04, 0.12))])


def _ondas(cor, quantas):
    """Célula barulhenta: a cor e o número de ondas dizem o mesmo."""
    tampo(0.96, 0.96, (0, 0, 0.022), cor)
    for i in range(quantas):
        y = (i - (quantas - 1) / 2) * 0.26
        for x, dy in ((-0.24, 0.05), (-0.08, -0.05), (0.08, 0.05), (0.24, -0.05)):
            tampo(0.16, 0.09, (x, y + dy, 0.03), "contorno")


def ruido_medio():
    _ondas("aviso_atencao", 1)


def ruido_alto():
    _ondas("celula_ruim", 2)


def mochila():
    """Nas costas do avatar em pé. O fundo fica a 0,56 m: baixada disso, ela para em pé no chão."""
    caixa((0.27, 0.13, 0.34), (0, 0.185, 0.73), "marca", 0.035)
    caixa((0.2, 0.06, 0.16), (0, 0.27, 0.66), "marca_clara", 0.02)
    caixa((0.09, 0.02, 0.035), (0, 0.185, 0.905), "equipamento", sem=("z-",))
    for x in (-0.115, 0.115):
        # Alças: por cima do ombro, pela frente do peito e de volta por baixo do braço.
        tubo([((x, 0.12, 0.87), 0.016), ((x, 0.03, 0.965), 0.016), ((x * 1.05, -0.09, 0.93), 0.016), ((x * 1.1, -0.145, 0.78), 0.016), ((x * 1.35, -0.04, 0.64), 0.016), ((x * 1.1, 0.12, 0.6), 0.016)],
             "equipamento", 4)


# --- Pensamentos -----------------------------------------------------------------
# Balão que o jogo vira para a câmera. A origem é a bolinha mais perto da cabeça.
# O contorno e a seta dizem se o pensamento é bom ou ruim; o símbolo diz do quê.
# Tudo em cor sem luz, para se ler igual de dia e de noite.

BALAO = Vector((0, 0, 0.62))  # centro da nuvem
PAPEL = "cabelo_8"            # o creme claro da linha sem luz da paleta


def _nuvem(raios, folga, y, cor):
    """Silhueta de nuvem: discos sobrepostos, todos no mesmo plano."""
    for x, z, r in raios:
        n = 16
        pts = [Vector((x + math.cos(math.tau * k / n) * (r + folga), y, z + math.sin(math.tau * k / n) * (r + folga))) for k in range(n)]
        malha(pts, [tuple(range(n))], cor, False)


def _balao(cor, sobe):
    nuvem = [(BALAO.x + x, BALAO.z + z, r) for x, z, r in ((0, 0, 0.27), (-0.24, -0.03, 0.2), (0.24, -0.03, 0.2), (-0.12, 0.13, 0.19), (0.13, 0.13, 0.19), (0, -0.12, 0.2))]
    bolhas = [(0, 0.02, 0.05), (0.03, 0.17, 0.075)]
    _nuvem(nuvem + bolhas, 0.075, 0.02, "contorno")
    _nuvem(nuvem + bolhas, 0.05, 0.01, cor)
    _nuvem(nuvem + bolhas, 0.0, 0.0, PAPEL)
    # Selo no canto, com a seta: não depende de enxergar verde e vermelho.
    c = (BALAO.x + 0.36, BALAO.z + 0.24)
    _nuvem([(c[0], c[1], 0.13)], 0.025, -0.02, "contorno")
    _nuvem([(c[0], c[1], 0.13)], 0.0, -0.03, cor)
    d = 1 if sobe else -1
    seta = [(-0.085, -0.015), (0.085, -0.015), (0, 0.085)]
    haste = [(-0.03, -0.08), (0.03, -0.08), (0.03, -0.01), (-0.03, -0.01)]
    for forma in (seta, haste):
        pts = [Vector((c[0] + x, -0.04, c[1] + z * d)) for x, z in forma]
        malha(pts, [tuple(range(len(pts)))[::d]], "contorno", False)


def balao_bom():
    _balao("celula_ok", True)


def balao_ruim():
    _balao("celula_ruim", False)


def _simbolo(formas):
    """Desenho chapado no meio da nuvem: [(cor, pontos em sentido anti-horário)], cada um à frente do anterior."""
    for i, (cor, pontos) in enumerate(formas):
        malha([Vector((BALAO.x + x, -0.012 - i * 0.004, BALAO.z + z)) for x, z in pontos], [tuple(range(len(pontos)))], cor, False)


def _disco(x, z, r, n=14):
    return tuple((x + math.cos(math.tau * k / n) * r, z + math.sin(math.tau * k / n) * r) for k in range(n))


def _traco(x0, z0, x1, z1, grosso=0.04):
    d = Vector((x1 - x0, z1 - z0)).normalized() * grosso / 2
    return ((x0 + d.y, z0 - d.x), (x1 + d.y, z1 - d.x), (x1 - d.y, z1 + d.x), (x0 - d.y, z0 + d.x))


def _arco(x, z, r, de, ate, n=5):
    p = [(x + math.cos(math.radians(de + (ate - de) * k / n)) * r, z + math.sin(math.radians(de + (ate - de) * k / n)) * r) for k in range(n + 1)]
    return [("contorno", _traco(*p[k], *p[k + 1], 0.045)) for k in range(n)]


def pensa_salario():
    """Moeda com cifrão."""
    _simbolo([("contorno", _disco(0, 0, 0.21)), ("aviso_atencao", _disco(0, 0, 0.175)),
              ("contorno", _ret(0, 0.085, 0.16, 0.04)), ("contorno", _ret(0, 0, 0.16, 0.04)), ("contorno", _ret(0, -0.085, 0.16, 0.04)),
              ("contorno", _ret(-0.06, 0.042, 0.04, 0.08)), ("contorno", _ret(0.06, -0.042, 0.04, 0.08)), ("contorno", _ret(0, 0, 0.03, 0.27))])


def pensa_ritmo():
    """Relógio."""
    _simbolo([("contorno", _disco(0, 0, 0.21)), (PAPEL, _disco(0, 0, 0.165)), ("contorno", _traco(0, -0.01, 0, 0.13)), ("contorno", _traco(-0.01, 0, 0.1, -0.05))])


def pensa_ruido():
    """Alto-falante com ondas."""
    _simbolo([("contorno", _ret(-0.16, 0, 0.09, 0.13)), ("contorno", ((-0.13, -0.06), (0.0, -0.17), (0.0, 0.17), (-0.13, 0.06)))]
             + _arco(-0.02, 0, 0.12, -45, 45, 3) + _arco(-0.02, 0, 0.21, -45, 45, 4))


def pensa_mesa():
    """Mesa com monitor."""
    _simbolo([("contorno", _ret(0, -0.05, 0.44, 0.05)), ("contorno", _ret(-0.18, -0.13, 0.045, 0.14)), ("contorno", _ret(0.18, -0.13, 0.045, 0.14)),
              ("contorno", _ret(0, 0.085, 0.25, 0.17)), ("grafico", _ret(0, 0.09, 0.19, 0.11)), ("contorno", _ret(0, -0.015, 0.05, 0.05))])


def pensa_conforto():
    """Vaso com planta."""
    _simbolo([("contorno", ((-0.09, -0.2), (0.09, -0.2), (0.13, -0.04), (-0.13, -0.04))), ("contorno", _traco(0, -0.05, 0, 0.1)),
              ("celula_ok", ((0, -0.02), (0.13, 0.03), (0.19, 0.16), (0.06, 0.12))), ("celula_ok", ((0, -0.02), (-0.06, 0.12), (-0.19, 0.16), (-0.13, 0.03))),
              ("celula_ok", ((0, 0.04), (0.055, 0.14), (0, 0.24), (-0.055, 0.14)))])


def _busto(x, z, e, cor):
    return [(cor, _disco(x, z + 0.09 * e, 0.075 * e)), (cor, tuple((x + math.cos(math.radians(a)) * 0.13 * e, z - 0.13 * e + math.sin(math.radians(a)) * 0.13 * e) for a in range(0, 181, 30)))]


def pensa_colega():
    """Duas pessoas."""
    _simbolo(_busto(0.1, 0.03, 1.0, "aviso_atencao") + _busto(-0.08, -0.02, 1.25, "contorno"))


def pensa_equipe():
    """Ponto de interrogação."""
    p = [(-0.09, 0.09), (-0.06, 0.155), (0.0, 0.18), (0.065, 0.15), (0.085, 0.085), (0.05, 0.03), (0.0, -0.01), (0.0, -0.07)]
    _simbolo([("contorno", _traco(*p[i], *p[i + 1], 0.06)) for i in range(len(p) - 1)] + [("contorno", _disco(0, -0.16, 0.042, 8))])


def pensa_lider():
    """Bandeira."""
    _simbolo([("contorno", _ret(-0.13, 0, 0.045, 0.42)), ("grafico", ((-0.11, 0.0), (0.19, 0.0), (0.12, 0.09), (0.19, 0.18), (-0.11, 0.18)))])


def pensa_foco():
    """Alvo."""
    _simbolo([("contorno", _disco(0, 0, 0.21)), (PAPEL, _disco(0, 0, 0.16)), ("contorno", _disco(0, 0, 0.11)), ("grafico", _disco(0, 0, 0.06, 10))])


def pensa_robo():
    """Cabeça de robô."""
    _simbolo([("contorno", _ret(0, 0.17, 0.03, 0.1)), ("grafico", _disco(0, 0.22, 0.035, 8)), ("contorno", _ret(0, -0.02, 0.36, 0.28)), ("contorno", _ret(0, -0.02, 0.44, 0.09)),
              ("grafico", _disco(-0.08, 0.02, 0.042, 8)), ("grafico", _disco(0.08, 0.02, 0.042, 8)), (PAPEL, _ret(0, -0.1, 0.17, 0.03))])


def pensa_desejo():
    """Estrela de cinco pontas."""
    def estrela(r):
        pontas = [(math.cos(math.radians(90 + 36 * k)) * r * (1 if k % 2 == 0 else 0.45), math.sin(math.radians(90 + 36 * k)) * r * (1 if k % 2 == 0 else 0.45)) for k in range(10)]
        return [((0, 0), pontas[k], pontas[(k + 1) % 10]) for k in range(10)]
    for y, r, cor in ((-0.012, 0.25, "contorno"), (-0.02, 0.185, "aviso_atencao")):
        for tri in estrela(r):
            malha([Vector((BALAO.x + x, y, BALAO.z - 0.01 + z)) for x, z in tri], [(0, 1, 2)], cor, False)


def pensa_sala():
    """Porta aberta."""
    _simbolo([("contorno", _ret(0, 0, 0.29, 0.42)), (PAPEL, _ret(0, -0.02, 0.21, 0.38)), ("grafico", ((-0.105, -0.21), (0.04, -0.17), (0.04, 0.13), (-0.105, 0.17))), ("contorno", _disco(0.01, -0.02, 0.022, 6))])


def pensa_cultura():
    """Bússola."""
    _simbolo([("contorno", _disco(0, 0, 0.21)), (PAPEL, _disco(0, 0, 0.165)), ("aviso_grave", ((0.035, -0.035), (0.11, 0.11), (-0.035, 0.035))), ("contorno", ((-0.035, 0.035), (-0.11, -0.11), (0.035, -0.035)))])


# --- Espaço que o lab não alugou ---------------------------------------------------

def piso_apagado():
    """Espaço do prédio que o lab não alugou: chão escuro, sem luz."""
    tampo(1, 1, (0, 0, 0), "equipamento")
    for x in (-0.25, 0.25):
        tampo(0.46, 0.96, (x, 0, 0.003), "servidor")


def parede_apagada():
    """Parede de fora no trecho sem luz."""
    caixa((1, 0.2, 1.35), (0, 0, 0.675), "servidor", sem=("z-", "z+", "x-", "x+"))
    caixa((1, 0.2, 0.05), (0, 0, 1.375), "calca", sem=("z-", "x-", "x+"))


def divisa_apagada():
    """1 m de lona na divisa com o espaço que ainda não é do lab."""
    for x in (-0.48, 0.48):
        caixa((0.05, 0.05, 1.0), (x, 0, 0.5), "metal", sem=("z-",))
    caixa((0.92, 0.03, 0.8), (0, 0, 0.52), "calca", sem=("x-", "x+"))
    caixa((1.0, 0.05, 0.05), (0, 0, 0.97), "metal", sem=("x-", "x+"))


def placa_aluga():
    """Cavalete com chave: espaço livre para alugar."""
    for s in (-1, 1):
        for x in (-0.55, 0.55):
            tubo([((x, s * 0.32, 0), 0.03), ((x, s * 0.03, 1.35), 0.03)], "tronco", 4)
    caixa((1.3, 0.06, 0.85), (0, -0.1, 0.95), "parede_topo", 0.02)
    anel(0.13, 0.035, (-0.3, -0.145, 0.95), "marca", voltas=12, lados=4)
    placa(0.55, 0.075, (0.1, -0.15, 0.95), "marca")
    for x in (0.22, 0.34):
        placa(0.06, 0.14, (x, -0.15, 0.88), "marca")


# --- Energia de reserva e falhas ----------------------------------------------------

def _raio(centro, escala=1.0, cor="aviso_atencao"):
    x0, y0, z0 = centro
    malha([Vector((x0 + x * escala, y0, z0 + z * escala)) for x, z in ((0.05, 0.16), (-0.1, -0.03), (-0.01, -0.03), (-0.05, -0.16), (0.1, 0.03), (0.01, 0.03))],
          [(0, 1, 2, 5), (3, 4, 5, 2)], cor, False)


def dc_gerador():
    """Gerador a diesel, 2 x 1 m: cabine clara sobre o tanque, radiador e escapamento."""
    caixa((1.9, 0.86, 0.26), (0, 0, 0.15), "equipamento", 0.03, sem=("z-",))
    caixa((1.8, 0.8, 0.92), (0, 0, 0.74), "parede_topo", 0.05)
    caixa((1.84, 0.84, 0.05), (0, 0, 1.0), "feltro", sem=("z-", "z+"))
    for i in range(6):  # venezianas do motor
        placa(0.62, 0.045, (-0.42, -0.404, 0.42 + i * 0.09), "servidor")
    placa(0.66, 0.56, (0.42, -0.404, 0.64), "servidor")  # porta do painel
    placa(0.26, 0.14, (0.3, -0.41, 0.78), "tela")
    placa(0.08, 0.08, (0.62, -0.41, 0.78), "led")
    _raio((0.42, -0.41, 0.54), 0.8)
    for i in range(5):  # radiador, no topo: é o que a câmera mais vê
        tampo(0.7, 0.07, (0.4, -0.24 + i * 0.12, 1.205), "equipamento")
    tubo([((-0.5, 0.12, 1.18), 0.1), ((-0.5, 0.12, 1.42), 0.1), ((-0.5, 0.12, 1.5), 0.06), ((-0.5, 0.12, 1.85), 0.06), ((-0.62, 0.12, 1.97), 0.06)],
         "equipamento", 8)
    anel(0.075, 0.018, (-0.5, 0.12, 1.52), "metal", voltas=10, lados=4)


def dc_baterias():
    """Estante de baterias: três andares de módulos com polos e o barramento."""
    for x in (-0.42, 0.42):
        for y in (-0.34, 0.38):
            caixa((0.05, 0.05, 1.42), (x, y, 0.71), "metal", sem=("z-",))
    for i in range(3):
        z = 0.12 + i * 0.46
        caixa((0.88, 0.8, 0.05), (0, 0.02, z), "equipamento")
        for k in range(3):
            x = -0.27 + k * 0.27
            caixa((0.23, 0.64, 0.27), (x, 0.02, z + 0.165), "feltro", sem=("z-",))
            placa(0.14, 0.05, (x, -0.304, z + 0.2), "led")
            for dx, cor in ((-0.05, "ouro"), (0.05, "servidor")):
                caixa((0.05, 0.05, 0.05), (x + dx, -0.2, z + 0.32), cor, sem=("z-",))
    caixa((0.9, 0.82, 0.05), (0, 0.02, 1.42), "equipamento", 0.02)
    tampo(0.5, 0.5, (0, 0.02, 1.446), "servidor")
    m = Matrix.Translation((0, 0.02, 1.45)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    malha([m @ Vector((x * 1.3, 0, z * 1.3)) for x, z in ((0.05, 0.16), (-0.1, -0.03), (-0.01, -0.03), (-0.05, -0.16), (0.1, 0.03), (0.01, 0.03))],
          [(0, 1, 2, 5), (3, 4, 5, 2)], "aviso_atencao", False)


def _aviso_chapa(pts, faces, cor):
    """Aviso flutuante: a figura extrudada, com contorno escuro."""
    n = len(pts)
    verts = [(x, y, z) for y in (-0.05, 0.05) for x, z in pts]
    lados = [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    todas = list(faces) + [tuple(i + n for i in reversed(f)) for f in faces] + lados
    contorno(malha(verts, todas, cor, suave=False), 1.22, (0, 0, 0))


def aviso_conserto():
    """Chave de boca: peça quebrada, esperando conserto. A forma já diz o que é."""
    pts = [(-0.06, -0.3), (0.06, -0.3), (0.06, 0.04), (0.17, 0.14), (0.17, 0.32), (0.07, 0.24), (0.07, 0.15),
           (-0.07, 0.15), (-0.07, 0.24), (-0.17, 0.32), (-0.17, 0.14), (-0.06, 0.04)]
    _aviso_chapa(pts, [(0, 1, 2, 11), (11, 2, 6, 7), (2, 3, 6), (3, 4, 5, 6), (10, 11, 7), (10, 7, 8, 9)], "aviso_atencao")


def aviso_energia():
    """Raio vermelho: o prédio está sem energia da rede."""
    pts = [(0.12, 0.36), (-0.2, -0.05), (-0.03, -0.05), (-0.12, -0.36), (0.2, 0.05), (0.03, 0.05)]
    _aviso_chapa(pts, [(0, 1, 2, 5), (3, 4, 5, 2)], "aviso_grave")


def poca():
    """Vazamento da refrigeração líquida: mancha irregular no concreto."""
    n = 14
    borda = [(0.95 + 0.22 * math.sin(i * 2.3)) for i in range(n)]
    for escala, z, cor in ((1.0, 0.012, "vidro"), (0.72, 0.016, "cristal")):
        v = [(0, 0, z)] + [(math.cos(i * math.tau / n) * r * escala, math.sin(i * math.tau / n) * r * escala, z) for i, r in enumerate(borda)]
        malha(v, [(0, i + 1, (i + 1) % n + 1) for i in range(n)], cor)


# --- Prédios em maquete, para a janela de mudança -------------------------------------
# Cada um é a "foto" de um endereço: maquete numa base, vista de frente e pela direita
# (-Y e +X no Blender). Costas e lado esquerdo não aparecem, então não ganham detalhe.
# O que é do lab leva a cor da marca. Escala livre: a foto enquadra a base inteira.

def _placa_x(prof, alt, centro, cor):
    """Retângulo virado para a direita (+X)."""
    y, z = prof / 2, alt / 2
    c = Vector(centro)
    return malha([c + Vector(p) for p in ((0, -y, -z), (0, y, -z), (0, y, z), (0, -y, z))], [(0, 1, 2, 3)], cor, False)


def _base(larg, prof, cor="gramado"):
    caixa((larg, prof, 0.12), (0, 0, -0.06), cor, 0.03, sem=("z-",))


def _chapa(larg, prof, x, y, cor, z=0.006):
    tampo(larg, prof, (x, y, z), cor)


def _arvorezinha(x, y, s=1.0):
    caixa((0.05 * s, 0.05 * s, 0.2 * s), (x, y, 0.1 * s), "tronco", sem=("z-", "z+"))
    esfera(0.2 * s, (x, y, 0.36 * s), "copa", 7, 5, (1, 1, 1.1))
    esfera(0.13 * s, (x + 0.07 * s, y - 0.06 * s, 0.5 * s), "copa_clara", 6, 4)


def _carro(x, y, cor, s=1.0, deitado=True):
    """`deitado`: comprido no eixo X."""
    a, b = (0.42 * s, 0.2 * s) if deitado else (0.2 * s, 0.42 * s)
    caixa((a, b, 0.1 * s), (x, y, 0.09 * s), cor, 0.02 * s, sem=("z-",))
    caixa((a * (0.55 if deitado else 0.85), b * (0.85 if deitado else 0.55), 0.09 * s), (x, y, 0.18 * s), "equipamento", 0.02 * s, sem=("z-",))


def _bloco(larg, prof, alt, x, y, cor="parede", z=0.0, topo="parede_topo"):
    """Corpo de prédio com a platibanda no alto."""
    caixa((larg, prof, alt), (x, y, z + alt / 2), cor, sem=("z-", "z+"))
    caixa((larg + 0.05, prof + 0.05, 0.06), (x, y, z + alt + 0.03), topo, 0.012, sem=("z-",))
    tampo(larg - 0.08, prof - 0.08, (x, y, z + alt + 0.062), "piso_dc")


def _janelas(larg, prof, x, y, z, colunas, fundos, alt=0.16, cor="vidro"):
    """Uma fila de janelas na frente e outra na direita de um bloco."""
    passo = larg / colunas
    for i in range(colunas):
        placa(passo * 0.68, alt, (x - larg / 2 + passo * (i + 0.5), y - prof / 2 - 0.006, z), cor)
    passo = prof / fundos
    for i in range(fundos):
        _placa_x(passo * 0.68, alt, (x + larg / 2 + 0.006, y - prof / 2 + passo * (i + 0.5), z), cor)


def _faixa_de_vidro(larg, prof, x, y, z, alt, cor="vidro"):
    """Vidro corrido em volta de um andar."""
    placa(larg - 0.06, alt, (x, y - prof / 2 - 0.006, z), cor)
    _placa_x(prof - 0.06, alt, (x + larg / 2 + 0.006, y, z), cor)


def _marca_no_topo(x, y, z, s=1.0):
    """Letreiro do lab em cima do prédio."""
    for dx in (-0.2, 0.2):
        caixa((0.03 * s, 0.03 * s, 0.12 * s), (x + dx * s, y, z + 0.06 * s), "metal", sem=("z-", "z+"))
    caixa((0.7 * s, 0.07 * s, 0.24 * s), (x, y, z + 0.24 * s), "marca", 0.02 * s)
    placa(0.44 * s, 0.05 * s, (x + 0.06 * s, y - 0.04 * s, z + 0.24 * s), "parede_topo")
    placa(0.08 * s, 0.1 * s, (x - 0.24 * s, y - 0.04 * s, z + 0.24 * s), "parede_topo")


def _casa(x, y, s, parede, telhado):
    caixa((0.8 * s, 0.7 * s, 0.45 * s), (x, y, 0.225 * s), parede, sem=("z-", "z+"))
    verts = [(x + sx * 0.46 * s, y + dy * s, z * s) for sx in (-1, 1) for dy, z in ((-0.42, 0.43), (0.42, 0.43), (0, 0.78))]
    malha(verts, [(0, 2, 1), (3, 4, 5), (0, 3, 5, 2), (1, 2, 5, 4)], [parede, parede, telhado, telhado], False)
    placa(0.15 * s, 0.29 * s, (x - 0.18 * s, y - 0.355 * s, 0.145 * s), "tronco")
    placa(0.22 * s, 0.17 * s, (x + 0.16 * s, y - 0.355 * s, 0.25 * s), "vidro")
    _placa_x(0.26 * s, 0.17 * s, (x + 0.405 * s, y, 0.25 * s), "vidro")


def predio_garagem():
    """A garagem de casa: portão entreaberto, luz acesa e o carro para fora."""
    _base(3.2, 3.0)
    _chapa(1.3, 1.45, -0.25, -0.77, "caminho")
    caixa((1.7, 1.5, 0.95), (-0.25, 0.55, 0.475), "parede", sem=("z-", "z+"))
    verts = [(-0.25 + sx * 0.98, 0.55 + dy, z) for sx in (-1, 1) for dy, z in ((-0.9, 0.88), (0.9, 0.88), (0, 1.5))]
    malha(verts, [(0, 2, 1), (3, 4, 5), (0, 3, 5, 2), (1, 2, 5, 4), (0, 1, 4, 3)], ["parede", "parede", "vaso", "vaso", "tronco"], False)
    placa(1.2, 0.7, (-0.25, -0.206, 0.37), "marca_clara")
    placa(0.5, 0.05, (-0.25, -0.211, 0.27), "equipamento")  # o tampo da mesa, lá dentro
    for i in range(3):
        caixa((1.24, 0.04, 0.12), (-0.25, -0.22, 0.68 - i * 0.13), "parede_topo", 0.01)
    _placa_x(0.42, 0.3, (0.607, 0.5, 0.55), "vidro")
    caixa((0.03, 0.03, 0.3), (0.95, -1.25, 0.15), "tronco", sem=("z-",))
    caixa((0.14, 0.22, 0.13), (0.95, -1.25, 0.34), "marca", 0.02)
    _carro(-0.25, -0.95, "equipe_produto", 1.7, False)
    _arvorezinha(1.15, 0.75, 2.1)
    _arvorezinha(1.2, -0.45, 1.2)


def predio_andar():
    """Prédio de rua com um andar do lab, aceso na cor da marca."""
    _base(3.4, 3.0, "piso_dc")
    _chapa(3.4, 0.5, 0, -1.25, "servidor")
    for i in range(5):
        _chapa(0.3, 0.04, -1.3 + i * 0.65, -1.25, "parede_topo", 0.01)
    _bloco(2.1, 1.7, 2.3, -0.2, 0.35, "vaso")
    caixa((2.16, 1.76, 0.07), (-0.2, 0.35, 0.62), "parede_topo", 0.01)
    placa(1.35, 0.42, (-0.42, -0.507, 0.27), "vidro")
    placa(0.32, 0.5, (0.55, -0.507, 0.25), "equipamento")
    caixa((1.5, 0.3, 0.05), (-0.42, -0.62, 0.55), "feltro", 0.01)
    for i in range(3):
        meu = i == 1
        z = 0.95 + i * 0.52
        _janelas(2.1, 1.7, -0.2, 0.35, z, 5, 4, 0.3, "marca_clara" if meu else "vidro")
        if meu:
            for dz in (-0.21, 0.21):
                caixa((2.16, 1.76, 0.05), (-0.2, 0.35, z + dz), "marca", 0.01)
    caixa((0.4, 0.4, 0.22), (-0.7, 0.7, 2.47), "metal", 0.02, sem=("z-",))
    tubo([((0.35, 0.6, 2.36), 0.17), ((0.35, 0.6, 2.7), 0.17), ((0.35, 0.6, 2.8), 0)], "tronco", 9)
    _carro(0.7, -1.33, "equipe_treino", 1.1)
    _arvorezinha(1.25, -0.72, 1.3)
    _arvorezinha(1.3, 0.55, 1.6)


def predio_comercial():
    """Prédio inteiro do lab: quatro andares de vidro, marquise e letreiro."""
    _base(4.6, 3.8)
    _chapa(4.6, 1.0, 0, -1.4, "caminho")
    _chapa(4.6, 0.42, 0, -1.69, "servidor", 0.01)
    _bloco(2.9, 1.9, 2.5, -0.35, 0.45)
    for i in range(4):
        z = 0.38 + i * 0.62
        _faixa_de_vidro(2.9, 1.9, -0.35, 0.45, z, 0.4, "vidro")
        for k in range(6):
            caixa((0.05, 0.05, 0.42), (-1.55 + k * 0.48, -0.51, z), "parede_topo", sem=("z-", "z+", "y+"))
        for k in range(4):
            caixa((0.05, 0.05, 0.42), (1.11, -0.28 + k * 0.48, z), "parede_topo", sem=("z-", "z+", "x-"))
    placa(0.7, 0.42, (-0.35, -0.54, 0.24), "marca_clara")
    caixa((1.1, 0.55, 0.07), (-0.35, -0.75, 0.52), "marca", 0.015)
    for x in (-0.82, 0.12):
        caixa((0.05, 0.05, 0.5), (x, -0.96, 0.25), "metal", sem=("z-", "z+"))
    _marca_no_topo(-0.35, -0.35, 2.56, 1.9)
    caixa((0.6, 0.45, 0.25), (0.45, 0.85, 2.68), "metal", 0.02, sem=("z-",))
    _carro(1.5, -1.72, "equipe_produto", 0.9)
    _carro(-1.6, -1.72, "parede_topo", 0.9)
    for x, y, t in ((1.75, -0.6, 1.3), (1.8, 0.4, 1.5), (1.7, 1.35, 1.3), (-2.05, -0.6, 1.1)):
        _arvorezinha(x, y, t)


def predio_sede():
    """Torre: base larga, dois corpos de vidro e o letreiro no alto."""
    _base(5.0, 4.4, "piso_dc")
    _chapa(5.0, 0.5, 0, -1.95, "servidor")
    _chapa(2.0, 1.0, -0.2, -1.15, "caminho")
    _bloco(3.4, 2.3, 0.75, -0.3, 0.55)
    _faixa_de_vidro(3.4, 2.3, -0.3, 0.55, 0.36, 0.5)
    placa(0.9, 0.5, (-0.2, -0.612, 0.27), "marca_clara")
    caixa((1.3, 0.5, 0.07), (-0.2, -0.82, 0.58), "marca", 0.015)
    # torre alta e a mais baixa, encostada
    for larg, prof, x, y, andares in ((1.55, 1.5, -0.75, 0.75, 11), (1.2, 1.3, 0.62, 0.65, 6)):
        alt = andares * 0.36
        caixa((larg, prof, alt), (x, y, 0.8 + alt / 2), "vidro", sem=("z-", "z+"))
        for i in range(andares + 1):
            caixa((larg + 0.05, prof + 0.05, 0.07), (x, y, 0.8 + i * 0.36), "parede_topo", sem=("z-",) if i else ())
        for sx in (-1, 1):
            caixa((0.09, 0.09, alt), (x + sx * larg / 2, y - prof / 2, 0.8 + alt / 2), "parede", sem=("z-", "z+"))
        caixa((0.09, 0.09, alt), (x + larg / 2, y + prof / 2, 0.8 + alt / 2), "parede", sem=("z-", "z+"))
    for i in (7, 8):  # os andares acesos, na cor do lab
        _faixa_de_vidro(1.55, 1.5, -0.75, 0.75, 0.98 + i * 0.36, 0.27, "marca_clara")
    _marca_no_topo(-0.75, 0.2, 4.8, 1.9)
    tubo([((-0.5, 1.2, 4.8), 0.03), ((-0.5, 1.2, 5.7), 0.012)], "metal", 5)
    tampo(0.8, 0.8, (0.62, 0.65, 3.0), "feltro")
    for x in (-1.9, -1.35, 0.95, 1.5, 2.1):
        _arvorezinha(x, -1.35, 1.0)
    _arvorezinha(2.05, 0.3, 1.4)
    _arvorezinha(2.05, 1.4, 1.4)
    _carro(1.3, -1.97, "equipe_treino", 0.75)
    _carro(-1.5, -1.97, "parede_topo", 0.75)


def predio_campus():
    """Campus: laboratório redondo no meio da praça e três alas em volta."""
    _base(7.4, 6.4)
    _chapa(7.4, 0.42, 0, -2.9, "servidor")
    _chapa(4.6, 3.2, 0.1, -0.7, "caminho")
    _chapa(0.8, 0.9, 0.1, -2.5, "caminho", 0.008)
    # o redondo, com cobertura na cor do lab
    c = (0.1, -0.55)
    tubo([((*c, 0.0), 0.95), ((*c, 0.16), 0.95), ((*c, 0.5), 0.95), ((*c, 0.62), 0.95), ((*c, 0.96), 0.95), ((*c, 1.06), 0.95)],
         ["parede", "vidro", "parede_topo", "vidro", "parede_topo"], 20)
    tubo([((*c, 1.04), 1.05), ((*c, 1.14), 1.05), ((*c, 1.32), 0.4), ((*c, 1.34), 0)], ["marca", "marca", "marca_clara"], 20)
    # alas: esquerda, fundo e direita
    for larg, prof, x, y, andares, colunas, fundos in ((1.3, 3.2, -2.55, 0.2, 3, 3, 7), (3.4, 1.2, 0.2, 2.25, 5, 8, 3), (1.3, 2.4, 2.65, 0.75, 2, 3, 6)):
        _bloco(larg, prof, andares * 0.45 + 0.1, x, y)
        for i in range(andares):
            _janelas(larg, prof, x, y, 0.3 + i * 0.45, colunas, fundos, 0.25, "marca_clara" if (i + colunas) % 4 == 0 else "vidro")
    _marca_no_topo(0.2, 1.85, 2.42, 2.0)
    for i in range(3):  # placas solares na ala da direita
        caixa((0.95, 0.42, 0.03), (2.65, 0.05 + i * 0.6, 1.12), "equipamento", rot=Matrix.Rotation(0.3, 3, "X"))
    # passarelas cobertas
    caixa((1.05, 0.22, 0.06), (-1.4, -0.3, 0.55), "parede_topo", 0.012)
    caixa((1.05, 0.22, 0.06), (1.55, -0.3, 0.55), "parede_topo", 0.012)
    caixa((0.22, 1.3, 0.06), (0.1, 1.0, 0.62), "parede_topo", 0.012)
    for x, y, t in ((-1.6, -1.9, 1.3), (-0.8, -2.1, 1.1), (1.0, -2.1, 1.1), (1.8, -1.9, 1.3), (2.9, -1.3, 1.5), (-3.2, -1.95, 1.4), (3.3, -2.2, 1.2), (3.35, 2.4, 1.6), (2.6, 2.7, 1.5), (-2.4, 2.7, 1.6), (-1.35, 0.9, 1.1), (1.5, 0.9, 1.1)):
        _arvorezinha(x, y, t)
    _carro(1.9, -2.92, "equipe_produto", 0.8)
    _carro(-1.7, -2.92, "vaso", 0.8)


def _lote_vago(larg, prof, x, y, passo=0.5):
    """Terra batida com estacas e corda em volta, e a placa na cor do lab."""
    _chapa(larg, prof, x, y, "terra_obra", 0.012)
    for sx in (-1, 1):
        for sy in (-1, 1):
            caixa((0.06, 0.06, 0.34), (x + sx * larg / 2, y + sy * prof / 2, 0.17), "obra", sem=("z-",))
    for sy in (-1, 1):
        caixa((larg, 0.025, 0.03), (x, y + sy * prof / 2, 0.26), "aviso_atencao", sem=("x-", "x+"))
    for sx in (-1, 1):
        caixa((0.025, prof, 0.03), (x + sx * larg / 2, y, 0.26), "aviso_atencao", sem=("y-", "y+"))
    n = max(2, int(larg / passo))
    for i in range(1, n):  # o traçado dos blocos no chão
        _chapa(0.03, prof - 0.15, x - larg / 2 + larg * i / n, y, "caminho", 0.018)
    for i in range(1, max(2, int(prof / passo))):
        _chapa(larg - 0.15, 0.03, x, y - prof / 2 + prof * i / max(2, int(prof / passo)), "caminho", 0.018)


def _placa_do_lote(x, y, s=1.0):
    for dx in (-0.3, 0.3):
        caixa((0.05 * s, 0.05 * s, 0.6 * s), (x + dx * s, y, 0.3 * s), "tronco", sem=("z-",))
    caixa((0.9 * s, 0.06 * s, 0.5 * s), (x, y, 0.72 * s), "marca", 0.02 * s)
    placa(0.6 * s, 0.08 * s, (x, y - 0.035 * s, 0.8 * s), "parede_topo")
    placa(0.4 * s, 0.06 * s, (x, y - 0.035 * s, 0.63 * s), "parede_topo")


def predio_bairro():
    """Lote de esquina entre casas."""
    _base(4.4, 3.8)
    _chapa(4.4, 0.45, 0, -1.67, "servidor")
    _chapa(4.4, 0.2, 0, -1.32, "caminho")
    _lote_vago(1.9, 1.9, -0.1, -0.1)
    _placa_do_lote(-0.1, -0.85, 1.0)
    _casa(-1.65, 0.0, 1.0, "parede", "vaso")
    _casa(1.6, 0.35, 1.05, "parede_topo", "tronco")
    _casa(-0.5, 1.45, 0.9, "parede_topo", "calca")
    _casa(0.75, 1.45, 0.9, "madeira", "vaso")
    _arvorezinha(1.7, -0.75, 1.2)
    _arvorezinha(-1.75, -0.9, 1.1)
    _arvorezinha(1.85, 1.45, 1.3)
    _carro(0.9, -1.68, "equipe_produto", 1.0)


def predio_avenida():
    """Frente larga numa avenida, com vizinhos altos."""
    _base(5.8, 4.4, "piso_dc")
    _chapa(5.8, 1.0, 0, -1.62, "servidor")
    for i in range(7):
        _chapa(0.42, 0.04, -2.5 + i * 0.84, -1.62, "parede_topo", 0.012)
    _lote_vago(3.0, 1.9, -0.15, 0.1)
    _placa_do_lote(-0.15, -0.65, 1.2)
    for larg, prof, alt, x, y, cor in ((0.95, 1.4, 1.9, -2.3, 0.3, "vaso"), (1.0, 1.1, 1.3, 2.25, 0.0, "parede"), (1.5, 0.75, 2.4, -0.85, 1.65, "parede"), (1.3, 0.75, 1.7, 0.85, 1.65, "madeira"), (0.9, 0.75, 2.8, 2.25, 1.6, "parede_topo")):
        _bloco(larg, prof, alt, x, y, cor)
        for i in range(int(alt / 0.4)):
            _janelas(larg, prof, x, y, 0.28 + i * 0.4, max(2, round(larg / 0.32)), max(2, round(prof / 0.32)), 0.2)
    for x in (-2.4, 1.75, 2.6):
        _arvorezinha(x, -0.85, 1.0)
    _carro(1.4, -1.83, "equipe_treino", 1.0)
    _carro(-0.7, -1.4, "equipe_produto", 1.0)
    _carro(-2.1, -1.83, "parede_topo", 1.0)


def predio_parque():
    """Hectares planos entre bosques, com um lago e a universidade ao fundo."""
    _base(8.0, 6.6)
    _chapa(8.0, 0.4, 0, -3.0, "servidor")
    _chapa(0.4, 1.0, 0.0, -2.4, "caminho")
    _lote_vago(5.2, 3.2, -0.4, -0.3, 0.8)
    _placa_do_lote(-0.4, -1.55, 1.6)
    n = 16  # lago
    malha([(3.1, -1.6, 0.014)] + [(3.1 + math.cos(i * math.tau / n) * (0.62 + 0.08 * math.sin(i * 2.1)), -1.6 + math.sin(i * math.tau / n) * (0.85 + 0.1 * math.sin(i * 1.7)), 0.014) for i in range(n)],
          [(0, i + 1, (i + 1) % n + 1) for i in range(n)], "vidro", False)
    _bloco(2.2, 0.8, 0.9, -1.6, 2.55, "vaso")
    for i in range(2):
        _janelas(2.2, 0.8, -1.6, 2.55, 0.28 + i * 0.4, 7, 2, 0.22)
    caixa((0.45, 0.45, 1.5), (-0.3, 2.55, 0.75), "vaso", sem=("z-",))
    malha([(-0.3 + sx * 0.28, 2.55 + sy * 0.28, 1.5) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] + [(-0.3, 2.55, 2.05)],
          [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "calca", False)
    for x, y, t in ((0.8, 2.5, 1.7), (1.5, 2.8, 1.9), (2.2, 2.4, 1.7), (2.9, 2.8, 2.0), (3.5, 2.2, 1.7), (3.4, 1.3, 1.6), (2.9, 0.5, 1.3), (3.6, 0.2, 1.7), (-3.6, 2.5, 1.9), (-3.5, 1.4, 1.5), (-3.6, -2.2, 1.4), (-2.6, -2.35, 1.1), (1.9, -2.35, 1.1), (3.6, -2.5, 1.2)):
        _arvorezinha(x, y, t)
    _carro(-1.6, -3.0, "equipe_produto", 0.9)


# Lugares fora do campus: chão, plantas e construções que dizem onde se está.

def chao_neve():
    tampo(1, 1, (0, 0, 0), "cabelo_8")


def chao_areia():
    tampo(1, 1, (0, 0, 0), "caminho")


def chao_patio():
    """Pátio de concreto do polo industrial."""
    tampo(1, 1, (0, 0, 0), "piso_dc_linha")


def chao_mar():
    tampo(1, 1, (0, 0, 0), "vidro")


def _relevo(camadas, lados, fase=0.0):
    """Pedra facetada. camadas = [(altura, raio, cor até a próxima)]; cada quina
    entra ou sai um pouco, sempre do mesmo jeito."""
    verts, faces, cores = [], [], []
    for n, (z, r, _) in enumerate(camadas):
        for k in range(lados):
            t = math.tau * (k + 0.5 * (n % 2)) / lados
            q = r * (1 + 0.16 * math.sin(k * 2.7 + n * 1.9 + fase))
            verts.append((math.cos(t) * q, math.sin(t) * q, z + (0.05 * r * math.sin(k * 1.7 + n + fase) if 0 < n else 0)))
    for n in range(len(camadas) - 1):
        for k in range(lados):
            j, a, b = (k + 1) % lados, n * lados, (n + 1) * lados
            par = [(a + k, a + j, b + k), (a + j, b + j, b + k)] if n % 2 == 0 else [(a + k, a + j, b + j), (a + k, b + j, b + k)]
            faces += par
            cores += [camadas[n][2]] * 2
    topo = (len(camadas) - 1) * lados
    verts.append((0, 0, camadas[-1][0] + camadas[-1][1] * 0.6))
    for k in range(lados):
        faces.append((topo + k, topo + (k + 1) % lados, len(verts) - 1))
        cores.append(camadas[-1][2])
    malha(verts, faces, cores, False)


def montanha():
    """Pico de pedra com neve no alto."""
    _relevo([(-0.1, 7.0, "metal"), (2.6, 5.2, "metal"), (5.4, 3.5, "parede_topo"), (8.0, 1.9, "parede_topo"), (9.6, 0.8, "parede_topo")], 9)


def pinheiro():
    """Pinheiro com neve em cima de cada saia."""
    tubo([((0, 0, 0), 0.15), ((0, 0, 0.7), 0.11)], "tronco", 6)
    for z, r, alt in ((0.55, 0.95, 1.15), (1.25, 0.74, 1.05), (1.95, 0.5, 1.0)):
        tubo([((0, 0, z + 0.12), 0), ((0, 0, z), r), ((0, 0, z + alt * 0.55), r * 0.45), ((0, 0, z + alt), 0)], ["copa", "copa", "parede_topo"], 9)


def rocha():
    """Morro de topo chato do deserto, em faixas."""
    _relevo([(-0.1, 3.4, "terra_obra"), (1.1, 2.9, "piso"), (1.7, 2.7, "terra_obra"), (2.9, 2.4, "piso"), (3.3, 2.3, "terra_obra")], 8, 1.3)


def cacto():
    tubo([((0, 0, 0), 0.17), ((0, 0, 1.7), 0.17), ((0, 0, 1.86), 0.1), ((0, 0, 1.9), 0)], "copa", 8)
    for lado, z, alt in ((1, 0.75, 0.65), (-1, 1.0, 0.5)):
        x = 0.46 * lado
        tubo([((0, 0, z), 0.1), ((x * 0.8, 0, z), 0.11), ((x, 0, z + 0.14), 0.11), ((x, 0, z + alt), 0.1), ((x, 0, z + alt + 0.1), 0)], "copa_clara", 7)


def painel_solar():
    """Mesa de painéis inclinada para o sol."""
    giro = Matrix.Rotation(math.radians(28), 3, "X")
    for x in (-1.1, 1.1):
        caixa((0.1, 0.1, 0.62), (x, -0.25, 0.31), "metal", sem=("z-",))
        caixa((0.1, 0.1, 1.05), (x, 0.45, 0.52), "metal", sem=("z-",))
    caixa((3.2, 1.7, 0.07), (0, 0.1, 0.95), "parede", rot=giro)
    n = giro @ Vector((0, 0, 1))
    for i in range(4):
        for j in range(2):
            c = Vector((0, 0.1, 0.95)) + giro @ Vector((-1.17 + i * 0.78, -0.4 + j * 0.8, 0)) + n * 0.042
            x, y = giro @ Vector((0.36, 0, 0)), giro @ Vector((0, 0.37, 0))
            malha([c - x - y, c + x - y, c + x + y, c - x + y], [(0, 1, 2, 3)], "cabelo_6:sombra", False)


def galpao():
    """Galpão industrial de telhado em dente de serra."""
    caixa((9, 6, 3), (0, 0, 1.5), "parede", sem=("z-", "z+"))
    for i in range(3):
        x0, x1 = -4.5 + i * 3, -1.5 + i * 3
        v = [(x0, -3, 3), (x0, 3, 3), (x0, 3, 4.3), (x0, -3, 4.3), (x1, -3, 3), (x1, 3, 3)]
        malha(v, [(0, 3, 2, 1), (3, 4, 5, 2), (0, 4, 3), (1, 2, 5)], ["vidro", "calca", "parede", "parede"], False)
    placa(2.4, 2.2, (-2, -3.02, 1.1), "calca")
    for k in range(4):
        placa(2.3, 0.05, (-2, -3.03, 0.4 + k * 0.5), "metal")
    placa(0.9, 1.9, (1.6, -3.02, 0.95), "equipamento")
    for x in (-3.4, -0.6):
        caixa((0.18, 0.18, 0.7), (x, -3.35, 0.35), "obra", sem=("z-",))


def chamine():
    """Chaminé listrada de fábrica."""
    caixa((1.8, 1.8, 0.5), (0, 0, 0.25), "piso_dc", 0.05)
    tubo([((0, 0, 0.5), 0.62), ((0, 0, 4.4), 0.48), ((0, 0, 5.2), 0.46), ((0, 0, 6.0), 0.43), ((0, 0, 6.8), 0.41), ((0, 0, 6.8), 0.3), ((0, 0, 6.3), 0)],
         ["parede", "vaso", "parede", "vaso", "metal", "equipamento"], 12)


def torre_energia():
    """Torre de alta tensão: a rede que chega ao lugar."""
    def viga(a, b, r=0.05):
        tubo([(a, r), (b, r)], "metal", 4)
    base, topo, alto = 0.95, 0.24, 6.4
    niveis = [(0, base), (2.2, 0.68), (4.0, 0.46), (5.4, 0.3), (alto, topo)]
    cantos = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    for (z0, r0), (z1, r1) in zip(niveis, niveis[1:]):
        for i, (x, y) in enumerate(cantos):
            nx, ny = cantos[(i + 1) % 4]
            viga((x * r0, y * r0, z0), (x * r1, y * r1, z1), 0.06)
            viga((x * r0, y * r0, z0), (nx * r1, ny * r1, z1), 0.035)
    for z, larg in ((4.6, 1.9), (5.8, 1.5)):
        caixa((larg * 2, 0.14, 0.12), (0, 0, z), "metal")
        for lado in (-1, 1):
            viga((lado * larg, 0, z + 0.05), (lado * 0.25, 0, z + 0.55), 0.035)
            tubo([((lado * larg * 0.94, 0, z - 0.05), 0.05), ((lado * larg * 0.94, 0, z - 0.45), 0.09)], "vaso", 6)


def conteineres():
    """Pilha de contêineres do porto."""
    for x, y, z, cor in ((0, 0, 0, "terra_obra"), (0, 2.6, 0, "calca"), (0.3, 1.2, 2.3, "estofado")):
        caixa((5.6, 2.3, 2.25), (x, y, z + 1.125), cor, 0.04)
        for k in range(8):
            caixa((0.12, 2.36, 1.9), (x - 2.45 + k * 0.7, y, z + 1.125), cor, sem=("z-", "z+"))
        for lado in (-1, 1):
            caixa((0.1, 2.38, 2.28), (x + lado * 2.77, y, z + 1.14), "metal", sem=("z-",))


def palmeira():
    tubo([((0, 0, 0), 0.18), ((0.12, 0, 0.9), 0.13), ((0.34, 0, 1.9), 0.11), ((0.68, 0, 2.9), 0.1)], "tronco", 7)
    c = Vector((0.68, 0, 2.95))
    for k in range(8):
        a = math.tau * k / 8 + 0.2
        d, lado = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        # Folha dobrada no meio: nervura alta, bordas caídas.
        meio = [c, c + d * 0.7 + Vector((0, 0, 0.32)), c + d * 1.35 + Vector((0, 0, 0.1)), c + d * 1.75 + Vector((0, 0, -0.45))]
        for s in (-1, 1):
            borda = [c + lado * s * 0.06, meio[1] + lado * s * 0.3 - Vector((0, 0, 0.14)), meio[2] + lado * s * 0.26 - Vector((0, 0, 0.14)), meio[3]]
            faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 6)]
            v = meio[:4] + borda[:3]
            malha(v, faces if s > 0 else [tuple(reversed(f)) for f in faces], "copa" if k % 2 else "copa_clara", False)
            malha(v, [tuple(reversed(f)) for f in faces] if s > 0 else faces, "copa", False)
    for a in (0.5, 2.6, 4.6):
        esfera(0.11, c + Vector((math.cos(a) * 0.16, math.sin(a) * 0.16, -0.08)), "terra", 6, 4)


PECAS = [mesa, cadeira, rack, avatar_em_pe, avatar_sentado,
         rosto_redondo, rosto_oval, rosto_quadrado, rosto_fino,
         cabelo_curto, cabelo_coque, cabelo_longo, cabelo_raspado, cabelo_cacheado, cabelo_rabo, cabelo_topete, cabelo_franja, roupa_blazer, roupa_moletom, roupa_colete, barba,
         acess_oculos, acess_fone, acess_cachecol, refeicao, caneca, planta, arvore,
         parede, parede_baixa, parede_janela, coluna, coluna_baixa, quadro, piso_escritorio, piso_datacenter,
         chao_gramado, chao_caminho, chao_obra, antena, guindaste, placa_terreno, piso_apagado, parede_apagada, divisa_apagada, placa_aluga,
         aviso_grave, aviso_atencao, insignia_lider,
         mesa_dupla, estacao_pesquisa, estacao_agentes, mesa_supervisao, luminaria, sofa, copa, pebolim, aquario, quadro_pe, estante, mesa_reuniao,
         tapete, piso_carpete, celula_ok, celula_ruim, trofeu_equipe, trofeu_modelo, trofeu_receita, trofeu_gpu, trofeu_produto,
         trofeu_lider, sino, trofeu_paper, trofeu_globo, trofeu_foguete, trofeu_robo, trofeu_escudo, trofeu_garagem,
         emblema_nucleo, emblema_camadas, emblema_prisma, emblema_orbita, emblema_chip, emblema_broto,
         letreiro, base_escultura,
         dc_ar, dc_liquida, dc_switch, dc_transformador, dc_caixote, dc_gerador, dc_baterias, aviso_conserto, aviso_energia, poca, calor_frio, calor_morno, calor_quente, rede_ligada,
         divisoria, divisoria_poste, divisoria_porta, placa_simples, placa_pesquisa, placa_treino, placa_produto, placa_seguranca, placa_reuniao, placa_copa, ruido_medio, ruido_alto,
         mochila, balao_bom, balao_ruim, pensa_salario, pensa_ritmo, pensa_ruido, pensa_mesa, pensa_conforto, pensa_colega, pensa_equipe,
         pensa_lider, pensa_foco, pensa_robo, pensa_desejo, pensa_sala, pensa_cultura,
         celula_grade, celula_origem, seta_frente,
         predio_garagem, predio_andar, predio_comercial, predio_sede, predio_campus, predio_bairro, predio_avenida, predio_parque,
         chao_neve, chao_areia, chao_patio, chao_mar, montanha, pinheiro, rocha, cacto, painel_solar, galpao, chamine, torre_energia, conteineres, palmeira]


def main():
    global material
    args = sys.argv[sys.argv.index("--") + 1:]
    so = [a[5:].split(",") for a in args if a.startswith("--so=")]
    args = [a for a in args if not a.startswith("--so=")]
    pasta = os.path.abspath(args[0])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = criar_material(pasta)
    for peca in PECAS:
        if so and peca.__name__ not in so[0]:
            continue
        peca()
        terminar(peca.__name__, pasta)
    if len(args) > 1:
        for i, ob in enumerate(prontas):
            ob.hide_set(False)
            ob.location = ((i % 5) * 3.2, -(i // 5) * 3.0, 0)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args[1]))


main()
