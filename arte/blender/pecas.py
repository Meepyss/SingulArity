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
            uv.data[i].uv = UV[cor]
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


CABECA = 1.27


def _tronco(z0):
    """Do quadril ao pescoço, com crachá. z0 é a altura do quadril."""
    tubo([((0, 0, z0), 0), ((0, 0, z0), 0.2), ((0, 0, z0 + 0.07), 0.235), ((0, 0, z0 + 0.35), 0.2),
          ((0, 0, z0 + 0.54), 0.15), ((0, 0, z0 + 0.62), 0.07), ((0, 0, z0 + 0.68), 0.065)],
         ["roupa"] * 5 + ["pele"], 10, (1, 0.8))
    esfera(0.23, (0, 0, z0 + 0.86), "pele", 12, 8, (1, 0.96, 1))
    caixa((0.085, 0.02, 0.11), (0.09, -0.175, z0 + 0.32), "parede_topo", sem=("y+",))


def _braco(lado, pontos):
    """Ombro, cotovelo e pulso; a mão continua o tubo."""
    ombro, cotovelo, pulso = (Vector((lado * x, y, z)) for x, y, z in pontos)
    d = (pulso - cotovelo).normalized()
    tubo([(ombro + Vector((0, 0, 0.05)), 0), (ombro, 0.07), (cotovelo, 0.062), (pulso, 0.055),
          (pulso + d * 0.05, 0.055), (pulso + d * 0.1, 0)], ["roupa"] * 3 + ["pele"] * 2, 7)


def avatar_em_pe():
    for x in (-0.1, 0.1):
        tubo([((x, 0, 0.08), 0.075), ((x, 0, 0.46), 0.095)], "calca", 7)
        caixa((0.14, 0.24, 0.1), (x, -0.035, 0.05), "equipamento", 0.03)
    _tronco(CABECA - 0.86)
    for lado in (-1, 1):
        _braco(lado, ((0.175, 0, 0.93), (0.27, 0.01, 0.74), (0.285, -0.04, 0.57)))


def avatar_sentado():
    """Origem no centro da cadeira; as mãos chegam ao teclado da mesa."""
    for x in (-0.11, 0.11):
        tubo([((x, 0.05, 0.5), 0), ((x, 0.02, 0.5), 0.1), ((x, -0.3, 0.49), 0.09), ((x, -0.37, 0.43), 0.08),
              ((x, -0.37, 0.08), 0.07)], "calca", 7)
        caixa((0.14, 0.24, 0.1), (x, -0.41, 0.05), "equipamento", 0.03)
    _tronco(CABECA - 0.86 + 0.03)
    for lado in (-1, 1):
        _braco(lado, ((0.175, 0, 0.96), (0.27, -0.13, 0.78), (0.17, -0.38, 0.77)))


def _calota(nuca, testa, volume=0.25):
    """Cabelo: calota que desce até `nuca` atrás e até `testa` na frente (graus)."""
    lados, aneis = 12, 5
    c = Vector((0, 0, CABECA))
    verts = [c + Vector((0, 0, volume * 1.02))]
    for i in range(1, aneis + 2):
        for k in range(lados):
            t = math.tau * k / lados
            frente = (1 - math.sin(t)) / 2  # 1 na testa (-Y), 0 na nuca
            fim = math.radians(nuca + (testa - nuca) * frente ** 1.5)
            fi = fim * min(i, aneis) / aneis
            r = volume if i <= aneis else 0.215  # o último anel entra na cabeça
            verts.append(c + Vector((math.sin(fi) * math.cos(t), math.sin(fi) * math.sin(t) * 0.98, math.cos(fi))) * r)
    faces = [(0, 1 + k, 1 + (k + 1) % lados) for k in range(lados)]
    for i in range(aneis):
        a = 1 + i * lados
        for k in range(lados):
            j = (k + 1) % lados
            faces.append((a + k, a + lados + k, a + lados + j, a + j))
    return malha(verts, faces, "cabelo")


def cabelo_curto():
    _calota(112, 62)


def cabelo_coque():
    _calota(108, 58)
    esfera(0.1, (0, 0.13, CABECA + 0.25), "cabelo", 8, 5)


def cabelo_longo():
    _calota(120, 60, 0.255)
    tubo([((0, 0.09, CABECA + 0.02), 0.2), ((0, 0.13, CABECA - 0.18), 0.19), ((0, 0.14, CABECA - 0.38), 0.14),
          ((0, 0.14, CABECA - 0.4), 0)], "cabelo", 10, (1.1, 0.6))


# Fundador: camadas sobre o avatar comum, na mesma posição dele, como o cabelo.
# Servem nas duas poses: o jogo só sobe tudo um pouco quando a pessoa senta.

def cabelo_raspado():
    _calota(104, 56, 0.236)


def cabelo_cacheado():
    """Volume feito de bolas: lê como cacho sem precisar de textura."""
    _calota(112, 60, 0.26)
    for i in range(8):  # coroa em volta, aberta no rosto
        a = math.radians(-25 + i * 230 / 7)
        esfera(0.105, (math.cos(a) * 0.225, math.sin(a) * 0.215, CABECA + 0.06 + 0.03 * (i % 2)), "cabelo", 6, 4)
    for x, y in ((-0.13, -0.09), (0.0, -0.13), (0.13, -0.09), (-0.09, 0.1), (0.09, 0.1)):
        esfera(0.11, (x, y, CABECA + 0.215), "cabelo", 6, 4)


def cabelo_rabo():
    _calota(106, 58)
    tubo([((0, 0.2, CABECA + 0.13), 0), ((0, 0.23, CABECA + 0.13), 0.05), ((0, 0.33, CABECA + 0.08), 0.085),
          ((0, 0.36, CABECA - 0.12), 0.075), ((0, 0.31, CABECA - 0.34), 0)], "cabelo", 8)


Q = CABECA - 0.86  # altura do quadril do avatar em pé


def _casca(perfil, cor, abertura, lados=14, folga=0.012):
    """Roupa por cima do tronco, aberta na frente. perfil = [(altura, raio)]; abertura em graus."""
    verts, faces = [], []
    meio = math.radians(abertura) / 2
    for z, r in perfil:
        for k in range(lados + 1):
            t = -math.pi / 2 + meio + (math.tau - 2 * meio) * k / lados
            verts.append((math.cos(t) * (r + folga), math.sin(t) * (r * 0.8 + folga), z))
    n = lados + 1
    for i in range(len(perfil) - 1):
        for k in range(lados):
            faces.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
    return malha(verts, faces, cor)


def _frente(pontos, cor, folga=0.0):
    """Recorte colado na frente do tronco. pontos = [(x, altura)] em sentido anti-horário visto de frente."""
    def fundo(x, z):
        trechos = [(Q + 0.07, 0.235), (Q + 0.35, 0.2), (Q + 0.54, 0.15), (Q + 0.62, 0.07)]
        r = trechos[-1][1]
        for (z0, r0), (z1, r1) in zip(trechos, trechos[1:]):
            if z <= z1:
                r = r0 + (r1 - r0) * max(0.0, z - z0) / (z1 - z0)
                break
        return -0.8 * math.sqrt(max(r * r - x * x, 0.0)) - 0.012 - folga
    return malha([(x, fundo(x, z), z) for x, z in pontos], [tuple(range(len(pontos)))], cor, False)


def roupa_blazer():
    """Camisa clara no decote, gravata e lapelas; a manga é a do avatar."""
    _frente([(0, Q + 0.2), (0.075, Q + 0.42), (0.06, Q + 0.57), (-0.06, Q + 0.57), (-0.075, Q + 0.42)], "parede_topo", 0.016)
    _frente([(0, Q + 0.23), (0.028, Q + 0.32), (0.013, Q + 0.52), (-0.013, Q + 0.52), (-0.028, Q + 0.32)], "equipamento", 0.024)
    for lado in (-1, 1):
        pts = [(0, Q + 0.18), (lado * 0.135, Q + 0.41), (lado * 0.1, Q + 0.46), (lado * 0.075, Q + 0.57), (lado * 0.062, Q + 0.42)]
        _frente(pts if lado > 0 else pts[::-1], "roupa", 0.034)
    for z in (0.09, 0.15):
        esfera(0.012, (0.02, -0.2, Q + z), "equipamento", 5, 3)
    tubo([((0, 0.02, Q + 0.55), 0.1), ((0, 0.01, Q + 0.63), 0.085)], "roupa", 10, (1, 0.9))


def roupa_moletom():
    """Capuz nas costas, bolso e cordões."""
    tubo([((0, 0.02, Q + 0.5), 0.15), ((0, 0.03, Q + 0.57), 0.155), ((0, 0.02, Q + 0.62), 0.12), ((0, 0.02, Q + 0.57), 0.08)],
         "roupa", 12, (1, 0.9))
    esfera(0.14, (0, 0.13, Q + 0.5), "roupa", 9, 6, (1.05, 0.7, 0.85))
    _frente([(-0.13, Q + 0.09), (0.13, Q + 0.09), (0.09, Q + 0.22), (-0.09, Q + 0.22)], "estofado", 0.012)
    for x in (-0.05, 0.05):
        caixa((0.014, 0.014, 0.16), (x, -0.155, Q + 0.42), "parede_topo", rot=Matrix.Rotation(-0.25, 3, "X"))


def roupa_colete():
    """Colete acolchoado aberto, por cima da camiseta."""
    gomos = [(Q + 0.05, 0.235), (Q + 0.1, 0.262), (Q + 0.16, 0.245), (Q + 0.22, 0.25), (Q + 0.28, 0.222),
             (Q + 0.34, 0.226), (Q + 0.4, 0.2), (Q + 0.46, 0.196), (Q + 0.52, 0.17), (Q + 0.58, 0.12), (Q + 0.64, 0.115)]
    _casca(gomos, "equipamento", 62)


def barba():
    """Meia calota na parte de baixo do rosto, com a boca livre."""
    c = Vector((0, 0, CABECA))
    lados, aneis, r = 10, 4, 0.242
    verts = []
    for i in range(aneis + 1):
        for k in range(lados + 1):
            t = math.radians(-172 + 164 * k / lados)
            meio = math.sin(math.pi * k / lados)
            alto = 88 + 20 * meio  # sobe na costeleta, desce no meio
            fi = math.radians(alto + (150 - alto) * i / aneis)
            verts.append(c + Vector((math.sin(fi) * math.cos(t), math.sin(fi) * math.sin(t) * 0.97, math.cos(fi))) * r)
    n = lados + 1
    malha(verts, [(i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1) for i in range(aneis) for k in range(lados)], "cabelo")


def _aro(centro, raio, cor, lados=10, grosso=0.012):
    c = Vector(centro)
    anel = [c + Vector((math.cos(math.tau * k / lados) * raio, 0, math.sin(math.tau * k / lados) * raio)) for k in range(lados)]
    for k in range(lados):
        a, b = anel[k], anel[(k + 1) % lados]
        d = (a + b) / 2 - c
        ang = math.atan2(d.z, d.x)
        caixa(((b - a).length * 0.32, 0.016, (b - a).length * 1.08), (a + b) / 2, cor, sem=("z-", "z+", "y+"),
              rot=Matrix.Rotation(-ang, 3, "Y"))


def acess_oculos():
    for x in (-0.085, 0.085):
        _aro((x, -0.222, CABECA + 0.01), 0.062, "equipamento")
        malha([(x + math.cos(math.tau * k / 10) * 0.056, -0.222, CABECA + 0.01 + math.sin(math.tau * k / 10) * 0.056) for k in range(10)],
              [tuple(range(10))], "vidro", False)
    caixa((0.05, 0.014, 0.014), (0, -0.23, CABECA + 0.02), "equipamento")
    for x in (-1, 1):
        for (x0, y0), (x1, y1) in (((0.145, -0.222), (0.205, -0.15)), ((0.205, -0.15), (0.24, 0.0))):
            a, b = Vector((x * x0, y0, CABECA + 0.02)), Vector((x * x1, y1, CABECA + 0.02))
            tubo([(a, 0.009), (b, 0.009)], "equipamento", 4)


def acess_fone():
    pts = [Vector((math.cos(math.radians(a)) * 0.275, 0, CABECA + 0.02 + math.sin(math.radians(a)) * 0.285)) for a in range(0, 181, 20)]
    tubo([(p, 0.02) for p in pts], "equipamento", 6)
    for x in (-1, 1):
        esfera(0.085, (x * 0.262, 0, CABECA), "equipamento", 8, 5, (0.5, 1, 1))
        esfera(0.055, (x * 0.29, 0, CABECA), "vaso", 6, 4, (0.45, 1, 1))


def acess_cachecol():
    tubo([((0, 0, Q + 0.52), 0.13), ((0, 0, Q + 0.55), 0.175), ((0, 0, Q + 0.62), 0.17), ((0, 0, Q + 0.66), 0.1)], "vaso", 12, (1, 0.9))
    caixa((0.09, 0.03, 0.3), (0.07, -0.185, Q + 0.41), "vaso", 0.01, rot=Matrix.Rotation(-0.17, 3, "X"))
    caixa((0.09, 0.012, 0.03), (0.07, -0.222, Q + 0.29), "parede_topo", rot=Matrix.Rotation(-0.17, 3, "X"))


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


def piso_carpete():
    tampo(1, 1, (0, 0, 0), "marca")
    tampo(0.985, 0.985, (0, 0, 0.004), "marca_clara")


def celula_ok():
    """Marcador do modo construção: a célula serve."""
    tampo(0.92, 0.92, (0, 0, 0.03), "celula_ok")


def celula_ruim():
    tampo(0.92, 0.92, (0, 0, 0.03), "celula_ruim")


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


def base_escultura():
    caixa((1.8, 1.8, 0.16), (0, 0, 0.08), "piso_dc", 0.03)
    caixa((1.3, 1.3, 0.24), (0, 0, 0.28), "parede_topo", 0.03)


PECAS = [mesa, cadeira, rack, avatar_em_pe, avatar_sentado, cabelo_curto, cabelo_coque, cabelo_longo,
         cabelo_raspado, cabelo_cacheado, cabelo_rabo, roupa_blazer, roupa_moletom, roupa_colete, barba,
         acess_oculos, acess_fone, acess_cachecol, planta, arvore,
         parede, parede_baixa, parede_janela, coluna, coluna_baixa, quadro, piso_escritorio, piso_datacenter,
         chao_gramado, chao_caminho, chao_obra, antena, guindaste, placa_terreno,
         aviso_grave, aviso_atencao, insignia_lider,
         mesa_dupla, estacao_pesquisa, luminaria, sofa, copa, pebolim, aquario, quadro_pe, estante, mesa_reuniao,
         tapete, piso_carpete, celula_ok, celula_ruim, trofeu_equipe, trofeu_modelo, trofeu_receita, trofeu_gpu, trofeu_produto,
         trofeu_lider, sino, emblema_nucleo, emblema_camadas, emblema_prisma, emblema_orbita, emblema_chip, emblema_broto,
         letreiro, base_escultura]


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
