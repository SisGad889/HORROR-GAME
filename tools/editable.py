"""Generate an artist-facing, packed Blender armature from the runtime GLB.
The original local axes remain in the GLB. Here each edit bone points along
its anatomical chain for intuitive posing in Blender's local space.
"""
from pathlib import Path
import bpy
import math
from mathutils import Vector, Quaternion

ROOT=Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=str(ROOT/'assets/creature/Crawler.glb'),bone_heuristic='BLENDER')
rig=bpy.data.objects['FleshRig']
body=bpy.data.objects['Dermis']
for ob in list(bpy.data.objects):
    if ob!=rig and ob!=body: bpy.data.objects.remove(ob,do_unlink=True)
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active=rig
rig.select_set(True)
assert len(rig.data.bones)==len(body.vertex_groups)==315
rig.data.display_type='OCTAHEDRAL'
rig.show_in_front=True
rig.data.show_names=False
rig.data.show_axes=False
rig['Масштаб']='1 единица = 1 метр'
rig['Деформация']='Для осмотра весов и ручных правок. Процедурный решатель живёт в Godot.'
body['COLOR_0']='R — затенение, G — глубина пасти, B — влажная кожа'
body['UV2']='Проекция для потёков'
material=bpy.data.materials['Flesh']
nodes=material.node_tree.nodes
# COLOR_0 is packed data, so it must not multiply the albedo in Blender.
tex=next(n for n in nodes if n.type=='TEX_IMAGE' and n.image.name=='CrawlerSkin')
shader=next(n for n in nodes if n.type=='BSDF_PRINCIPLED')
material.node_tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
for n in list(nodes):
    if n.type in ('MIX','ATTRIBUTE'): nodes.remove(n)
tex.location=(-350.,450.)
shader.inputs['Coat Weight'].default_value=.31
shader.inputs['Coat Roughness'].default_value=.24
for ob in [body,rig]: ob.animation_data_clear()
bpy.ops.object.mode_set(mode='EDIT')
ed=rig.data.edit_bones
for b in ed:
    p=b.head.copy()
    name=b.name
    dst=None
    for ch in b.children:
        if ch.name.startswith('Tissue') or ch.name.endswith('Roll'):
            continue
        if name.startswith('Spine') and ch.name.startswith('Spine'):
            dst=ch
        if name.startswith('A') and ch.name.startswith('A') and '_D' not in name and '_D' not in ch.name:
            dst=ch
        if '_D' in name and ch.name.startswith(name.rsplit('_',1)[0]+'_'):
            dst=ch
    if name.startswith('Tissue'): b.tail=p+Vector((0,0,.063))
    elif name.startswith('A') and name.endswith('Roll'): b.tail=p+Vector((0,0,.073))
    elif name.startswith('A') and name.endswith('Palm'):
        b.tail=p.lerp(ed[name[:3]+'D2_0'].head,.88)
    elif dst and (dst.head-p).length>.007: b.tail=dst.head.copy()
    elif '_D' in name: b.tail=p+(p-b.parent.head).normalized()*.038
    elif name=='Neck': b.tail=ed['Skull'].head.copy()
    elif name=='Skull': b.tail=p+Vector((0,-.12,.54))
    elif name=='Jaw': b.tail=ed['Chin'].head.copy()
    elif name=='Tongue': b.tail=ed['TongueTip'].head.copy()
    elif name.startswith(('Eye','Lid')): b.tail=p+Vector((0,-.105,0))
    elif name=='Root': b.tail=p+Vector((0,0,.29))
    else: b.tail=p+Vector((0,-.085,.036))
bpy.ops.object.mode_set(mode='OBJECT')
roles={'Опора':('THEME04',True),'Голова и челюсть':('THEME03',True),
       'Взгляд и веки':('THEME09',False),'Складки и щёки':('THEME12',False),
       'Пальцы':('THEME05',True),'Скручивание':('THEME14',False),
       'Нижняя пара':('THEME02',True),'Присоски':('THEME07',True),'Верхняя пара':('THEME06',True)}
groups={name:rig.data.collections.new(name) for name in roles}
for b in rig.data.bones:
    n=b.name
    role='Голова и челюсть'
    if n.startswith(('Root','Spine')):role='Опора'
    if n.startswith(('Eye','Lid','Brow')):role='Взгляд и веки'
    if n.startswith('Tissue'):role='Складки и щёки'
    if n.startswith('A'):
        role=['Нижняя пара','Присоски','Верхняя пара'][int(n[1])//2]
        if '_D' in n:role='Пальцы'
        if n.endswith('Roll'):role='Скручивание'
    groups[role].assign(b)
    b.color.palette=roles[role][0]
for key,col in groups.items():col.is_visible=roles[key][1]
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type!='VIEW_3D':continue
        view=area.spaces.active
        view.region_3d.view_distance=5.1
        view.region_3d.view_location=(0,0,1.19)
        view.region_3d.view_rotation=Quaternion((1,0,0),math.radians(83))
        view.region_3d.view_perspective='ORTHO'
        view.shading.type='SOLID'
        view.shading.color_type='TEXTURE'
        view.overlay.show_floor=False
        view.overlay.show_extras=False
        view.overlay.show_cursor=False
        view.overlay.show_relationship_lines=False
rig.select_set(False)
body.select_set(True)
bpy.context.view_layer.objects.active=body
scene.unit_settings.system='METRIC'
scene.unit_settings.length_unit='METERS'
bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version=0
out=ROOT/'tools/source/Crawler.blend'
bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
print('Saved',out,len(rig.data.bones),len(body.data.vertices),'images',sum(bool(im.packed_file) for im in bpy.data.images))
