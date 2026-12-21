"""Peças 3D do SingulArity, modeladas por script no Blender.

Este arquivo é a fonte: mudou uma peça aqui, rode de novo e versione o .glb.
Cada peça vira uma malha só, com um material só. A cor não está no material:
cada face aponta para um quadradinho da paleta (paleta.png), e o shader
peca.gdshader troca roupa, pele, cabelo e luzes por instância. É isso que deixa
200 avatares ou 2.000 racks caberem em uma chamada de desenho por tipo.

Uso, na raiz do repositório:
    blender -b --factory-startup --python-exit-code 1 -P arte/blender/pecas.py -- assets/modelos [pecas.blend]
O segundo argumento é opcional e salva um .blend com tudo lado a lado, para olhar.

Convenções: 1 unidade = 1 m, origem no chão, frente da peça em -Y (vira +Z no
Godot). Testado no Blender 4.0.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

# --- Paleta ------------------------------------------------------------------
# Linhas 0 e 1: cor fixa. Linha 2: trocada por instância (aqui vai um exemplo,
# para a peça aparecer colorida fora do jogo). Linhas 3 e 4: opções da troca.
# Linha 5: cor fixa que não recebe luz. Linha 6: cor fixa do terreno. O shader depende desta ordem.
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
     ("livre_1", "ff00ff"), ("livre_2", "ff00ff"), ("livre_3", "ff00ff"), ("livre_4", "ff00ff")],
    [("gramado", "93ad72"), ("caminho", "d9cfb8"), ("terra_obra", "b08f6a"), ("obra", "d9784f"),
     ("livre_5", "ff00ff"), ("livre_6", "ff00ff"), ("livre_7", "ff00ff"), ("livre_8", "ff00ff")],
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
    caixa((1, 0.2, alt - 0.05), (0, 0, (alt - 0.05) / 2), "parede", sem=("z-", "z+", "x-", "x+"))
    caixa((1, 0.2, 0.05), (0, 0, alt - 0.025), "parede_topo", sem=("z-", "x-", "x+"))


def parede():
    _parede(1.4)


def parede_baixa():
    _parede(0.35)


def parede_janela():
    caixa((1, 0.2, 0.45), (0, 0, 0.225), "parede", sem=("z-", "x-", "x+"))
    caixa((1, 0.2, 0.2), (0, 0, 1.25), "parede", sem=("z+", "x-", "x+"))
    caixa((1, 0.2, 0.05), (0, 0, 1.375), "parede_topo", sem=("z-", "x-", "x+"))
    caixa((1, 0.04, 0.7), (0, 0, 0.8), "vidro", sem=("z-", "z+", "x-", "x+"))
    for x in (-0.48, 0.48):
        caixa((0.04, 0.2, 0.7), (x, 0, 0.8), "parede_topo", sem=("z-", "z+"))
    caixa((1, 0.26, 0.04), (0, 0, 0.46), "parede_topo", sem=("x-", "x+"))


def coluna():
    """Fecha o encontro de duas paredes altas."""
    caixa((0.22, 0.22, 1.36), (0, 0, 0.68), "parede", sem=("z-", "z+"))
    caixa((0.22, 0.22, 0.05), (0, 0, 1.385), "parede_topo", sem=("z-",))


def coluna_baixa():
    caixa((0.22, 0.22, 0.31), (0, 0, 0.155), "parede", sem=("z-", "z+"))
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


PECAS = [mesa, cadeira, rack, avatar_em_pe, avatar_sentado, cabelo_curto, cabelo_coque, cabelo_longo, planta, arvore,
         parede, parede_baixa, parede_janela, coluna, coluna_baixa, quadro, piso_escritorio, piso_datacenter,
         chao_gramado, chao_caminho, chao_obra, antena, guindaste, placa_terreno,
         aviso_grave, aviso_atencao]


def main():
    global material
    args = sys.argv[sys.argv.index("--") + 1:]
    pasta = os.path.abspath(args[0])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = criar_material(pasta)
    for peca in PECAS:
        peca()
        terminar(peca.__name__, pasta)
    if len(args) > 1:
        for i, ob in enumerate(prontas):
            ob.hide_set(False)
            ob.location = ((i % 5) * 3.2, -(i // 5) * 3.0, 0)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args[1]))


main()
