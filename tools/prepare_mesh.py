"""Run in Blender 5.3 with --background --python tools/prepare_mesh.py.
Weld coincident positions, excise the strands baked into the scan and reduce
flat areas before weighting. Keep face-varying UVs on each side of a seam.
"""
from pathlib import Path
import bpy
import bmesh
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / '.work'
OUT.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(ROOT/'tools/source/BasementCrawler.glb'))
obj = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
mesh = obj.data
v = np.empty((len(mesh.vertices), 3), 'f')
mesh.vertices.foreach_get('co', v.ravel())
v = (v + np.array(obj.location))[:, [1, 2, 0]] * 3.9
# Positive Z points out of the mouth in the runtime coordinate system.
obj.location = (0, 0, 0)
coords = np.ascontiguousarray(v[:, [0,2,1]] * [1,-1,1], 'f')
mesh.vertices.foreach_set('co', coords.ravel())
mesh.update()
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=.00008)
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=.00006)
bm.verts.ensure_lookup_table()
q = np.array([a.co[:] for a in bm.verts])[:, [0,2,1]] * [1,1,-1]
x,y,z = q.T
# Thin solid connections between upper and lower teeth. Each entry describes
# two cuts along the strand and its local radius, measured in metres.
cuts = [
    (-.201,1.077,1.020, -.201,1.076,1.061,.020),
    (-.174,1.127,1.011, -.175,1.136,1.072,.020),
    (-.138,1.154,1.008, -.137,1.156,1.110,.021),
    (-.113,1.214,.987, -.123,1.211,1.126,.019),
    (-.079,1.241,.992, -.086,1.248,1.146,.020),
    (-.047,1.303,.984, -.037,1.317,1.188,.024),
    ( .181,1.261,.997,  .188,1.252,1.186,.020),
    ( .214,1.286,1.004, .217,1.295,1.177,.020),
    ( .225,1.199,1.026, .228,1.196,1.162,.017),
    ( .262,1.178,1.034, .266,1.186,1.149,.021),
    ( .272,1.137,1.033, .277,1.141,1.130,.020),
    ( .309,1.087,1.022, .312,1.104,1.101,.022),
    ( .353,1.031,1.043, .349,1.042,1.102,.021),
]
remove = np.zeros(len(x), bool)
for ax,az,ay,bx,bz,by,r in cuts:
    t = np.clip((y-ay)/(by-ay),0,1)
    remove |= ((x-ax-t*(bx-ax))**2+(z-az-t*(bz-az))**2 < r*r) & (y>ay) & (y<by)
bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.flatnonzero(remove)],context='VERTS')
# Keep only the connected skin; a few islands can remain at cut tips.
seed = min(bm.verts, key=lambda a:a.co.z)
stack = [seed]
seed.tag = True
while stack:
    p = stack.pop()
    for e in p.link_edges:
        other = e.other_vert(p)
        if not other.tag:
            other.tag = True
            stack.append(other)
bmesh.ops.delete(bm, geom=[a for a in bm.verts if not a.tag], context='VERTS')
# Restrict every boundary vertex to a single fan so holes never touch.
for _ in range(12):
    snag = [v for v in bm.verts if not v.is_manifold and (sum(e.is_boundary for e in v.link_edges)!=2 or any(len(e.link_faces)>2 for e in v.link_edges))]
    if not snag:
        break
    bmesh.ops.delete(bm,geom=snag,context='VERTS')
edges = [e for e in bm.edges if e.is_boundary]
boundary = list(set(v for e in edges for v in e.verts))
# Cap each loop with a fan. Assign a nearby patch of gum to new loops
# so the patch does not span a UV seam.
tex = bm.loops.layers.uv.active
pending = set(edges)
nc = 0
while pending:
    first = pending.pop()
    loop = first.link_loops[0]
    verts = [loop.link_loop_next.vert, loop.vert]
    while verts[-1] != verts[0]:
        linked = [e for e in verts[-1].link_edges if e in pending]
        if not linked:
            raise RuntimeError('Open mouth boundary')
        e = linked[0]
        verts.append(e.other_vert(verts[-1]))
        pending.remove(e)
    verts.pop()
    mid = bm.verts.new(sum((v.co for v in verts), verts[0].co*0)/len(verts))
    uv = loop[tex].uv.copy()
    for i, a in enumerate(verts):
        b = verts[(i+1)%len(verts)]
        face = bm.faces.new([a, b, mid])
        for corner in face.loops:
            d = corner.vert.co - mid.co
            corner[tex].uv = uv + .038*d.xy
    boundary.append(mid)
    nc += 1
print('Debridement:', remove.sum(), 'vertices, ', len(edges), 'edges, ',nc,'caps')
for _ in range(3):
    bmesh.ops.smooth_vert(bm, verts=boundary, factor=.46, use_axis_x=True, use_axis_y=True, use_axis_z=True)
print('Mesh non-manifold edges:', sum(not e.is_manifold for e in bm.edges))
for face in bm.faces:
    face.smooth = True
bm.normal_update()
bm.to_mesh(mesh)
bm.free()
mesh.update()
if mesh.has_custom_normals:
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
verts = np.empty((len(mesh.vertices),3),'f')
mesh.vertices.foreach_get('co',verts.ravel())
x,z,y=verts.T
z=-z
group = obj.vertex_groups.new(name='Preserve detail')
# Collapse weight is reduced in the articulation zones, face and hands.
fine = ((z>.88)&(y<1.98)) | ((abs(x)>1.24)&(y>1.0))
fine |= (abs(x)>.94)&(y>.44)&(z>.12)
high = (z>1.1)&(abs(x)<.57)&(y>.58)&(y<1.85)
high |= (abs(x)>1.39)&(y>.85) | ((z>1.19)&(abs(x)>.54))
group.add(np.flatnonzero(fine).tolist(), .51, 'REPLACE')
group.add(np.flatnonzero(high).tolist(), .93, 'REPLACE')
mod = obj.modifiers.new(name='Retain joint loops',type='DECIMATE')
mod.decimate_type='COLLAPSE'
mod.ratio=.52
mod.vertex_group = group.name
mod.invert_vertex_group=True
mod.vertex_group_factor=.68
mod.use_collapse_triangulate=True
bpy.ops.object.modifier_apply(modifier=mod.name)
print('Main LOD:',len(mesh.vertices),len(mesh.polygons))
mesh.calc_loop_triangles()
vertices = np.empty((len(mesh.vertices),3),'f')
normals = np.empty_like(vertices)
mesh.vertices.foreach_get('co',vertices.ravel())
mesh.vertices.foreach_get('normal',normals.ravel())
vertices=vertices[:,[0,2,1]]*[1,1,-1]
normals=normals[:,[0,2,1]]*[1,1,-1]
loops=np.empty(len(mesh.loops),'i')
uv=np.empty((len(mesh.loops),2),'f')
mesh.loops.foreach_get('vertex_index',loops)
mesh.uv_layers.active.data.foreach_get('uv',uv.ravel())
tri=np.empty((len(mesh.loop_triangles),3),'i')
mesh.loop_triangles.foreach_get('loops',tri.ravel())
uv[:,1]=1-uv[:,1]
np.savez(OUT/'body.npz',v=vertices,n=normals,fl=tri,l=loops,uv=uv)
