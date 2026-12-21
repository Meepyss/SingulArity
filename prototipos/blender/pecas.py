"""Teste do pipeline Blender -> glTF -> Godot: mesa, cadeira, rack e avatar.

Modela por script, exporta um .glb por peça e imprime a contagem de triângulos.
As cores vêm da paleta do Campus diurno (docs/guia-visual.md).

Uso: blender -b --factory-startup --python-exit-code 1 -P pecas.py -- PASTA_DE_SAIDA
Feito no Blender 4.0; do 4.1 em diante use_auto_smooth deixou de existir.
"""
import bpy, math, sys

OUT=sys.argv[-1]
def lin(h):
    f=lambda c:c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
    return [f(int(h[i:i+2],16)/255) for i in (0,2,4)]+[1]
M={}
def mat(n,h,luz=False):
    if n in M: return M[n]
    m=bpy.data.materials.new(n); m.use_nodes=True; t=m.node_tree
    if luz:   # vira KHR_materials_unlit no glTF
        t.nodes.clear(); e=t.nodes.new('ShaderNodeBackground'); o=t.nodes.new('ShaderNodeOutputMaterial')
        e.inputs[0].default_value=lin(h); t.links.new(e.outputs[0],o.inputs[0])
    else:
        b=t.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=lin(h); b.inputs['Roughness'].default_value=1
    M[n]=m; return m
MAD=lambda:mat('madeira','e2c795'); MET=lambda:mat('metal','8d958f'); EQ=lambda:mat('equipamento','2c3230'); TELA=lambda:mat('tela','ffb000',True)
P=[]
def fim(o,m,bev=0,seg=2):
    o.data.materials.append(m)
    if bev:
        d=o.modifiers.new('b','BEVEL'); d.width=bev; d.segments=seg; d.limit_method='ANGLE'
    bpy.context.view_layer.objects.active=o
    for x in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=x.name)
    bpy.ops.object.shade_smooth(); o.data.use_auto_smooth=True; o.data.auto_smooth_angle=math.radians(35)
    P.append(o); return o
def cx(t,p,m,b=.02,rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p,rotation=rot); o=bpy.context.object; o.scale=t
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); return fim(o,m,b)
def cil(r1,r2,h,p,m,b=.01,rot=(0,0,0),v=20):
    bpy.ops.mesh.primitive_cone_add(vertices=v,radius1=r1,radius2=r2,depth=h,location=p,rotation=rot); return fim(bpy.context.object,m,b)
def esf(r,p,m,s=(1,1,1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12,radius=r,location=p); o=bpy.context.object; o.scale=s
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); return fim(o,m)
def salvar(nome):
    bpy.ops.object.select_all(action='DESELECT')
    for o in P:o.select_set(True)
    bpy.context.view_layer.objects.active=P[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=nome; o.data.name=nome
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    o.data.calc_loop_triangles(); print('PECA',nome,len(o.data.loop_triangles),'tri',len(o.data.materials),'mat')
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{nome}.glb',use_selection=True,export_format='GLB'); bpy.ops.object.delete(); P.clear()
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete()
# mesa: frente (pessoa) em -Y
cx((1.8,.85,.07),(0,0,.735),MAD(),.03)
for x in(-.82,.82):
    cx((.07,.7,.05),(x,0,.03),MET(),.015); cx((.07,.09,.68),(x,.12,.36),MET(),.015)
cx((1.6,.03,.3),(0,.3,.53),MET(),.01)
cx((.38,.55,.44),(.55,.02,.46),mat('gaveta','e6e0d2'),.02)
for z in(.36,.56): cx((.16,.03,.025),(.55,-.26,z),MET(),.008)
cil(.13,.12,.025,(-.1,.17,.782),EQ()); cil(.025,.025,.2,(-.1,.2,.88),EQ())
cx((.8,.05,.48),(-.1,.17,1.12),EQ(),.022); cx((.73,.012,.41),(-.1,.141,1.125),TELA(),0)
cx((.52,.17,.025),(-.12,-.18,.782),EQ(),.01); cx((.07,.11,.03),(.26,-.18,.785),EQ(),.012)
cil(.04,.045,.1,(-.68,-.1,.82),mat('caneca','d9784f'))
salvar('mesa')
cx((.5,.48,.09),(0,0,.47),MET(),.04); cx((.46,.07,.5),(0,-.25,.8),MET(),.03,(.12,0,0))
cil(.03,.03,.3,(0,0,.28),EQ())
for i in range(5):
    a=i*math.tau/5; cx((.26,.045,.035),(math.cos(a)*.13,math.sin(a)*.13,.11),EQ(),.01,(0,0,a)); esf(.04,(math.cos(a)*.25,math.sin(a)*.25,.045),EQ())
salvar('cadeira')
# rack: frente em -Y
cx((.92,.92,1.95),(0,.02,1.03),EQ(),.04); cx((.86,.86,.06),(0,.02,2.01),MET(),.02)
for x in(-.41,.41): cx((.05,.05,1.8),(x,-.45,1.03),MET(),.012)
for i in range(8):
    z=.27+i*.215; cx((.74,.04,.17),(0,-.45,z),mat('servidor','414a47'),.012)
    cx((.4,.012,.028),(-.13,-.475,z+.03),TELA(),0); cx((.05,.012,.028),(.28,-.475,z+.03),mat('led_ok','8be36b',True),0)
    cx((.5,.012,.014),(-.08,-.473,z-.04),EQ(),0)
for x in(-.38,.38):
    for y in(-.34,.38): cil(.05,.04,.06,(x,y,.03),MET())
salvar('rack')
# avatar em pé, frente em -Y
R=mat('roupa','d9568f'); C=mat('calca','4a5560'); PE=mat('pele','c68e63'); H=mat('cabelo','2a2019')
for x in(-.1,.1): cil(.085,.1,.42,(x,0,.27),C,.02); cx((.15,.24,.1),(x,-.03,.05),EQ(),.035)
cil(.25,.17,.6,(0,0,.74),R,.05)
for s in(-1,1): cil(.055,.07,.44,(s*.25,-.01,.8),R,.03,(0,-s*.22,0)); esf(.062,(s*.305,-.01,.56),PE)
cil(.07,.07,.1,(0,0,1.06),PE,0); esf(.23,(0,0,1.27),PE,(1,.96,1))
esf(.25,(0,.035,1.335),H,(1,.95,.82)); esf(.09,(0,.2,1.45),H)
salvar('avatar')
