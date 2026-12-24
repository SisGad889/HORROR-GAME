"""Blender source for the gallery's original view models.

blender --background --factory-startup --threads 6 --python tools/metalwork.py
Run tools/held_models.py afterwards to add the articulated gloves and pack GLB.
The labelled parts are visual shells in the camera coordinate system (+Y up).
"""
from pathlib import Path
from math import sin,cos,pi
import bpy
import bmesh
from mathutils import Vector, Matrix
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'.work'/'held'
OUT.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
names='blued steel brass tar wood ivory ember stamp hollow blade grind diamond copper satin oxide inlay'.split()
palette=[
 '484c51','989997','bf925e','262422','553021','d7d4a3','d85d27','c4b8a2',
 '191a19','838991','bbbbba','332724','95502e','6b7172','343432','b99a69'
]
colors={k:(np.array(list(bytes.fromhex(c)))/255.)**2.2 for k,c in zip(names,palette)}
modes={k:i for i,k in enumerate(names)}
items={}
next_name=''


def group(name):
    global next_name
    next_name=name
    items.setdefault(name,[])


def shift(points,center,rotation=None):
    raw=np.array(points,dtype=np.float64)
    if rotation is not None:
        m=Matrix.Rotation(rotation[0],3,rotation[1])
        raw=raw@np.array(m).T
    return raw+center


def blank(points,faces,closed=True):
    mesh=bpy.data.meshes.new('Blank')
    mesh.from_pydata(points,[],faces)
    mesh.update()
    bm=bmesh.new()
    bm.from_mesh(mesh)
    if closed:bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj=bpy.data.objects.new('Form',mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def shelf(cross,start,end,axis=2,center=(0,0,0),rotation=None):
    # The same polygonal profile extruded along any of the three axes.
    faces=[]
    n=len(cross)
    points=[]
    for depth in (start,end):
        for a,b in cross:
            v=[a,b]
            v.insert(axis,depth)
            points.append(v)
    faces.append(list(range(n))[::-1])
    faces.append(list(range(n,2*n)))
    for i in range(n):
        j=(i+1)%n
        faces.append((i,j,n+j,n+i))
    return blank(shift(points,center,rotation),faces)


def block(center,size,rotation=None):
    x,y,z=[s*.5 for s in size]
    return shelf([(-x,-y),(x,-y),(x,y),(-x,y)],-z,z,2,center,rotation)


def spindle(at,r,width,axis=2,n=32,rotation=None):
    ring=[(r*cos(2*pi*i/n),r*sin(2*pi*i/n)) for i in range(n)]
    return shelf(ring,-width*.5,width*.5,axis,at,rotation)


def hole(obj,*cutters):
    # Apply cuts on the evaluated mesh. Boolean operands are never exported.
    for cutter in cutters:
        tool=obj.modifiers.new('Pocket','BOOLEAN')
        tool.operation='DIFFERENCE'
        tool.object=cutter
        tool.solver='EXACT'
        bpy.context.view_layer.update()
        evaluated=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        old=obj.data
        obj.data=bpy.data.meshes.new_from_object(evaluated)
        obj.modifiers.remove(tool)
        bpy.data.meshes.remove(old)
        mesh=cutter.data
        bpy.data.objects.remove(cutter,do_unlink=True)
        bpy.data.meshes.remove(mesh)
    return obj


def output(obj,key,rounding=.0,segments=2,wear=.51,shade=1.,axis=-1,smooth=False):
    mesh=obj.data
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.0001)
    bm.normal_update()
    for f in bm.faces:
        f.smooth=smooth
        f.material_index=0
    if rounding>0.:
        bevel=[e for e in bm.edges if e.is_manifold and e.calc_face_angle(0.)>.44]
        if bevel:
            operation=bmesh.ops.bevel(bm,geom=bevel,offset=rounding,segments=segments,profile=.5,
                affect='EDGES',material=1,clamp_overlap=True,loop_slide=True)
            for f in operation['faces']:
                f.smooth=True
                f.material_index=1
        bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    mesh.calc_loop_triangles()
    rows=[]
    for tri in mesh.loop_triangles:
        if tri.area<.0000001:continue
        f=mesh.polygons[tri.polygon_index]
        bright=wear if f.material_index>0 else (.145 if rounding>0 else wear*.42)
        tint=colors[key]*shade
        major=axis if axis>=0 else int(np.argmax(np.abs(tri.normal)))
        ids=[[2,1],[0,2],[0,1]][major]
        for j in tri.loops:
            v=mesh.vertices[mesh.loops[j].vertex_index]
            position=np.array(v.co)
            normal=np.array(mesh.corner_normals[j].vector if f.use_smooth else f.normal)
            if np.linalg.norm(normal)<.88:normal=np.array(tri.normal)
            uv=position[ids]/81.3
            rows.append([*position,*normal,*tint,modes[key]/16.,bright,*uv])
    if not rows: raise RuntimeError(f'Empty part {next_name}: {key}')
    items[next_name].append(np.asarray(rows,dtype='f'))
    bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.meshes.remove(mesh)


def bar(k,center,xyz,b=.21,n=2,rot=None,**opts):
    output(block(center,xyz,rot),k,b,n,**opts)


def pin(k,center,r,thick,axis=2,b=.17,n=24,**opts):
    output(spindle(center,r,thick,axis,n),k,b,**opts)


def lateral(k,outline,half,b=.44,n=2,x=.0,**opts):
    # Profile in (z,y), seen from the left side in the camera.
    output(shelf([(y,z) for z,y in outline],x-half,x+half,0),k,b,n,**opts)


def screw(pos,r=2.1,angle=.38,axis=0,sign=1,kind='satin'):
    p=np.array(pos,dtype=float)
    pin('hollow',p,r+.26,.31,axis,b=.07,n=16)
    p[axis]+=.17*sign
    shape=spindle(p,r,.51,axis,24)
    p[axis]+=.29*sign
    rot=(angle,'XYZ'[axis])
    slot=[r*.23,r*1.72]
    slot.insert(axis,.425)
    hole(shape,block(p,slot,rot))
    output(shape,kind,.069,2,.858,shade=.85)
    p[axis]-=.219*sign
    bar('hollow',p,slot[:axis]+[.075]+slot[axis+1:],.015,1,rot)


def marking(body,at,size,mode='top'):
    curve=bpy.data.curves.new('Stamp',type='FONT')
    font=ROOT/'ui/fonts/JetBrainsMono-Medium.ttf'
    curve.font=bpy.data.fonts.load(str(font),check_existing=True)
    curve.body=body
    curve.size=size
    curve.space_character=1.097
    curve.resolution_u=3
    curve.align_x='CENTER'
    curve.align_y='CENTER'
    curve.extrude=.016
    obj=bpy.data.objects.new('Stamp',curve)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.update()
    evaluated=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh=bpy.data.meshes.new_from_object(evaluated)
    out=bpy.data.objects.new('印',mesh)
    bpy.context.collection.objects.link(out)
    for v in mesh.vertices:
        x,y,z=v.co
        shape={'top':(x,z,-y),'side':(-z,y,x),'end':(x,y,z),'inside':(x,y,z)}[mode]
        v.co=Vector(shape)+Vector(at)
    output(out,'stamp' if mode!='inside' else 'oxide',.0,wear=.18)
    bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.curves.remove(curve)


def export(label):
    output_data={}
    totals=[0,0]
    for name,batches in items.items():
        rows=np.concatenate(batches,axis=0)
        assert np.isfinite(rows).all()
        v,indices=np.unique(np.round(rows,6),axis=0,return_inverse=True)
        tri=indices.ravel().reshape(-1,3).astype(np.int32)
        coords=v[tri,:3]
        delta=coords[:,1:]-coords[:,:1]
        areas=np.linalg.norm(np.cross(delta[:,0],delta[:,1]),axis=1)
        tri=tri[areas>1.e-6]
        v[:,3:6]/=np.maximum(.00001,np.linalg.norm(v[:,3:6],axis=1,keepdims=True))
        output_data[name+'_v']=v
        output_data[name+'_f']=tri
        totals[0]+=len(v)
        totals[1]+=len(tri)
        print('%s %s verts %d faces %d'%(label,name,len(v),len(tri)),flush=True)
    np.savez(OUT/f'{label}.npz',**output_data)
    print('MODEL',label,*totals,flush=True)
    items.clear()


def slide():
    group('Slide')
    # Stamped steel with sloping shoulders and front bevels. Most detail
    # lives on the back of the object, visible when the sights line up.
    body=shelf([(-14.65,-14.1),(14.65,-14.1),(15.48,-12.1),
        (15.48,5.5),(13.65,8.4),(9.6,12.25),(6.75,13.23),(-6.75,13.23),
        (-9.6,12.25),(-13.65,8.4),(-15.48,5.5),(-15.48,-12.1)],-151,39)
    hole(body,
        spindle((0,0,-145),9.35,22,2,48),
        block((0,-.7,37.6),(14.6,22.6,5.4)),
        block((7,13.,-52.6),(30,24,36)),
        block((0,17.4,39.12),(44,12,17),(.69,'X')))
    for sign in (-1,1):
        for i in range(10):
            hole(body,block((sign*15.51,-3.3,1.52+3.46*i),(2.34,21.,1.645),(-.227,'X')))
        for i in range(6):
            hole(body,block((sign*15.36,-6.61,-140.+4.13*i),(2.13,13.3,2.1),(.411,'X')))
    output(body,'blued',.42,3,.971)
    # File marks in the anti-glare strip, with a scratched inventory number.
    bar('oxide',(0,13.32,-103.),(11.25,.36,52.4),.15,2)
    for i in range(26):
        bar('blued',(0,13.48,-78.6-i*1.95),(10.91,.307,.69),.122,1,wear=.64)
    bar('hollow',(0,13.316,-6.),(10.21,.38,26.8),.137)
    bar('satin',(0,13.47,-5.7),(9.71,.318,25.9),.139,2,wear=.8,shade=.561)
    marking('04',(0,13.65,-11.2),5.24)
    marking('86',(0,13.65,-3.1),5.24)
    for z in (-22.,11.1):
        screw((0.,13.24,z),1.87,z*.24,1)
    marking('ВХ     04 86',( -15.524,-3.29,-68.5),4.3,'side')
    marking('КС  /  9',(-15.524,-3.29,-97.3),3.7,'side')
    for s in (-1,1):
        bar('hollow',(s*15.46,-10.67,-67.23),(.31,.52,94.),.115,1)
        bar('satin',(s*15.46,-11.46,-67.23),(.28,.341,93.71),.09,1,wear=.62,shade=.743)
        bar('blued',(s*15.53,2.72,-81),(.31,.451,71.16),.14,2)
        for z in (-114.6,-23.25):
            pin('oxide',(s*15.49,-4.41,z),1.77,.36,0,b=.14,n=16)
            pin('hollow',(s*15.52,-4.41,z),.971,.46,0,b=.09,n=16)
    # Rear shield and its inset pin.
    plate=shelf([(-6.95,-11.67),(6.95,-11.67),(6.95,6.11),
                 (5.8,8.94),(4.16,10.2),(-4.16,10.2),(-5.8,8.94),(-6.95,6.11)],35.,39.4)
    output(plate,'oxide',.675,3,.88,shade=1.04)
    pin('hollow',(0,.0,39.41),4.06,.425,2,b=.17,n=32)
    pin('satin',(0,.0,39.716),3.067,.613,2,b=.218,n=32,wear=.88)
    pin('hollow',(0,.0,40.021),1.86,.19,2,b=.071,n=18)
    pin('steel',(0,.0,40.186),1.247,.268,2,b=.112,n=22)
    for s in (-1,1):
        for y in range(8):
            bar('oxide',(s*11.05,-10.32+2.01*y,39.06),(6.,.73,.455),.141,1,wear=.59)
    bar('hollow',(0.,-12.47,39.),(10.71,1.,.51),.21,2)
    # Recessed rear notch. Two dim phosphor spots and an amber front post.
    bar('blued',(0.,13.91,22.46),(25.32,3.98,14.22),1.13,3,wear=.91)
    sight=shelf([(-12.,14.16),(12.,14.16),(12.,19.91),(10.,22.46),(3.,22.46),
                 (2.92,16.84),(-2.92,16.84),(-3.,22.46),(-10.,22.46),(-12.,19.91)],19.5,30.15)
    output(sight,'oxide',.42,3,.697)
    for s in (-1,1):
        for i in range(6):
            bar('hollow',(s*7.31,16.04+.975*i,30.03),(7.94,.37,.467),.106,1,wear=.24)
        pin('hollow',(s*7.16,19.81,30.28),1.976,.393,2,b=.147,n=22)
        pin('ivory',(s*7.16,19.81,30.463),1.144,.188,2,b=.07,n=20)
        screw((s*6.811,22.44,25.5),1.34,.291,1)
    bar('oxide',(0,13.677,-141.92),(11.74,2.161,12.51),.792,3,wear=.93)
    lateral('oxide',[(-147.5,14),(-143.2,22.3),(-137.12,22.3),(-136.62,14)],1.9,.386,3)
    pin('hollow',(0,19.92,-136.85),1.692,.47,2,b=.156,n=22)
    pin('ember',(0,19.92,-136.52),1.322,.29,2,b=.11,n=22)
    # The upper lip flashes in the player's view as the slide comes back.
    bar('satin',(4.01,12.94,-71.14),(16.76,.412,.83),.169,1,wear=.76)
    bar('oxide',(15.36,-.14,-33.95),(.87,4.27,8.94),.34,3)


def receiver():
    group('Frame')
    # Outer silhouette and a blind visual recess at the muzzle.
    tube=spindle((0.,0.,-129.),8.943,50.445,2,48)
    hole(tube,spindle((0.,0.,-154.26),5.79,18.,2,40))
    output(tube,'satin',.453,3,.92)
    pin('hollow',(0,0,-147.46),5.79,2.,2,n=36)
    pin('oxide',(0,-10.16,-151.4),2.627,1.87,2,n=28)
    bar('oxide',(0.,-2.,-57.),(22.,16.8,75.61),3.94,3)
    bar('satin',(0.,4.51,-53.01),(23.16,14.74,37.91),2.453,4,wear=.9)
    bar('hollow',(0.,11.88,-55.65),(10.,.341,16.7),.135,1)
    for z in [-60.6,-57.7,-54.4,-51.2]:
        bar('satin',(0.,12.11,z),(8.44,.218,1.82),.085,1,shade=.784)
    # Visible glint in the port before ejection.
    pin('brass',(9.04,4.94,-45.416),4.14,15.46,n=24)
    profile=[(-147.3,-14.49),(-147.1,-19.94),(-139.66,-24.26),(-83.1,-24.26),
             (-74.6,-26.44),(-25.5,-26.44),(-17.2,-28.61),(-14.1,-38.5),
             (-10.79,-47.98),(8.75,-119.74),(11.4,-122.6),(55.92,-122.6),
             (59.6,-118.34),(56.4,-97.5),(48.05,-76.8),(38.37,-42.86),
             (38.37,-33.84),(42.93,-29.65),(56.81,-26.14),(59.18,-21.5),
             (54.65,-18.68),(38.31,-19.87),(35.55,-14.49)]
    lateral('oxide',profile,14.211,.98,3,wear=.673)
    bar('hollow',(0.,-14.34,-51.34),(27.24,1.43,181.6),.61,3,wear=.469)
    for sign in (-1,1):
        lateral('blued',[(-129.4,-19.63),(-124.14,-17.35),(-29.,-17.35),
                         (-25.,-19.04),(-29.1,-20.56),(-124.,-20.56)],.72,.372,2,x=sign*14.15)
        lateral('hollow',[(-119.4,-18.68),(-113.02,-18.27),(-36.,-18.27),(-34.39,-19.39),
                          (-110.,-19.39)],.125,.083,1,x=sign*14.86)
        side=[(-9.45,-46.61),(-3.1,-37.42),(19.6,-36.79),(29.42,-42.33),
              (49.1,-114.15),(46.19,-119.28),(15.07,-119.28),(10.65,-116.91)]
        lateral('wood',side,1.958,1.42,3,x=sign*14.74)
        lateral('diamond',[(-4.4,-47.5),(2.61,-42.71),(21.,-43.34),(43.61,-110.46),
                           (39.65,-115.67),(17.65,-115.67)],1.412,.79,2,x=sign*15.58,axis=0)
        for z,y in ((8.81,-49.74),(30.75,-106.14)):
            screw((sign*17.09,y,z),3.42,-1.23+z*.0145,0,sign)
        for z,y,r in ((-17.96,-20.591,2.94),(22.58,-21.36,2.35),(6.141,-28.23,1.63)):
            pin('hollow',(sign*14.31,y,z),r,.46,0,n=22)
            pin('satin',(sign*14.55,y,z),r*.69,.51,0,n=22)
    # Worn backstrap, ridges and a left-side latch.
    for j in range(19):
        bar('tar',(0,-48.3-j*3.26,40.41+j*1.046),(21.,1.81,2.796),.57,2,rot=(-.32,'X'))
    lateral('blued',[(-13.,-17.67),(-9.68,-23.44),(12.71,-23.28),(18.1,-20.49),(13.53,-16.88)],
            2.118,.726,2,x=-15.664)
    for j in range(7):
        bar('satin',(-17.819,-19.99,1.18+2.01*j),(.83,4.08,.87),.275,2,shade=.62)
    pin('oxide',(-16.24,-35.13,-6.4),4.67,4.51,0,n=33)
    pin('blued',(-18.51,-35.13,-6.4),3.67,1.,0,n=32)
    pin('ember',(-14.446,-19.58,24.27),1.576,.412,0,n=22)
    lateral('oxide',[(19.,-19.46),(23.23,-21.72),(36.47,-15.86),(35.29,-11.81),(29.15,-11.81)],
            1.92,.76,2,x=-15.134)
    # Rounded continuous trigger bow.
    lateral('blued',[(-73.6,-23.6),(-70.9,-41.41),(-67.4,-51.83),(-62.4,-56.02),
            (-52.78,-58.56),(-26.61,-58.62),(-16.,-59.7),(-8.97,-66.71),(-4.54,-54.48),
            (-13.2,-50.73),(-23.56,-53.28),(-50.25,-53.31),(-58.42,-51.46),
            (-63.3,-46.8),(-66.88,-23.5)],6.69,1.41,3,wear=.885)
    for j in range(5):bar('oxide',(0,-35.6-j*2.9,-72.78+j*.57),(11.4,1.24,1.694),.42,2,rot=(-.2,'X'))
    group('Trigger')
    lateral('satin',[(-35.,-25.93),(-37.01,-32.),(-34.91,-37.83),(-34.28,-43.1),
            (-35.97,-47.61),(-40.11,-51.1),(-36.52,-51.1),(-30.82,-46.7),
            (-27.7,-41.5),(-27.43,-24.93)],4.13,.91,3)
    group('Hammer')
    cock=shelf([(-19,34.4),(-13.12,34.6),(-4.8,42.19),(2.31,49.29),(2.41,58.8),
                (-.3,62.12),(-6.1,62.1),(-11.,58.9),(-12.2,50.14),(-20.1,44.36)],-5.,5.,0)
    hole(cock,spindle((0.,-4.61,54.27),3.54,15.219,0,28))
    output(cock,'satin',.73,3,.994,shade=.8)
    for j in range(6):
        bar('oxide',(0,1.901-j*.29,60.-1.89*j),(9.1,1.366,1.07),.41,2,rot=(-.185,'X'))
    group('Magazine')
    bar('oxide',(0.,-89.4,25.04),(19.41,68.64,29.24),1.2,3,rot=(-.272,'X'))
    bar('tar',(0.,-124.531,34.04),(33.27,6.43,53.01),1.624,3,wear=.51)
    bar('blued',(0.,-127.65,34.06),(30.1,1.37,48.32),.58,2,wear=.81)
    pin('brass',(0.,-55.,15.),4.071,16.53,n=22)


def casing():
    # Spent visual casing, origin at its centre of mass.
    group('Brass')
    shell=spindle((0,0,.0),4.56,17.3,2,26)
    hole(shell,spindle((0,0,-6.36),4.12,11.31,2,26))
    output(shell,'brass',.122,2,.75)
    pin('copper',(0,0,8.25),4.246,.92,2,n=28)
    pin('brass',(0,0,9.34),4.756,1.46,2,n=28)
    pin('satin',(0,0,10.08),2.211,.29,2,n=16)
    pin('hollow',(0,0,10.26),.65,.32,2,n=12)
    export('Case')


def pistol():
    receiver()
    slide()
    export('Pistol')
    casing()


def revolver():
    """Large, battered six-chamber service sidearm. The cylinder, yoke,
    individual cartridge props and action can all move independently."""
    group('Frame')
    # The raised barrel rib frames the centre of the sight picture.
    flats=[(-9.67,-12.1),(-12.2,-7.65),(-12.2,6.91),(-8.14,10.76),
           (8.14,10.76),(12.2,6.91),(12.2,-7.65),(9.67,-12.1)]
    tube=shelf(flats,-213.66,-50.01)
    hole(tube,spindle((0,0,-212.5),9.81,10.15,2,48))
    output(tube,'satin',.781,3,.94,shade=.689)
    lip=spindle((0.,0.,-213.28),9.72,10.12,2,56)
    hole(lip,spindle((0.,0.,-217.25),6.592,12.78,2,44))
    output(lip,'oxide',.42,3,.82)
    pin('hollow',(0.,0.,-212.73),6.657,1.34,n=38)
    pin('steel',(0.,0.,-212.52),6.622,.58,n=36)
    pin('hollow',(0.,0.,-213.),6.026,.61,n=32)
    shroud=[(-213.,-8.98),(-213.,-11.82),(-208.,-16.64),(-163.,-16.64),(-155.,-21.),
            (-74.,-21.26),(-67.,-26.5),(-49.,-26.55),(-49.,-9.17)]
    lateral('blued',shroud,8.29,1.34,3,wear=.691)
    # A scalloped vented sight rail and three dark lightening slots.
    bar('oxide',(0.,12.142,-131.6),(14.31,5.,161.06),1.028,3,wear=.73)
    for z in (-190.,-135.,-80.):
        lateral('satin',[(z-11.,14.32),(z-8.12,17.1),(z+8.8,17.1),(z+13.,14.32)],5.38,.432,2,wear=.72)
    bar('blued',(0.,17.134,-132.),(12.54,2.1,151.62),.65,3,wear=.61)
    for sign in (-1,1):
        for j in range(5):
            z=-207.31+j*4.83
            lateral('hollow',[(z,6.6),(z+1.86,6.61),(z+2.59,6.2),(z+3.23,1.31),(z+2.78,.74),(z+1.53,.74),(z+1.04,1.31)],.091,.056,1,x=12.19*sign)
        lateral('oxide',[(-171.42,-.33),(-168.94,3.54),(-76.69,3.54),(-72.13,-.83),
                         (-75.,-4.91),(-167.,-4.91)],.313,.17,2,x=12.19*sign,shade=.836)
        pin('steel',(sign*9.34,-15.86,-102.),2.643,94.,b=.432,n=24,shade=.78)
        for j in range(7):
            pin('oxide',(sign*9.35,-15.865,-145.+j*1.697),2.893,.861,b=.191,n=16)
    marking('0432',(12.53,-.637,-88.),3.61,'side')
    for j in range(54):
        bar('tar',(0,18.186,-184.8+j*2.173),(9.4,.332,1.14),.125,1,wear=.47)
    # Low frame bridge behind the rib, with notched rear sight.
    lateral('satin',[(-69.,-25.),(-68.,6.1),(-64.,12.31),(-58.1,15.8),(15.8,15.8),
                      (22.5,10.51),(26.42,-18.31),(6.,-19.),(6.,9.67),(-50.,9.67),(-50.,-26.41)],
            10.96,1.291,3,wear=.918,shade=.794)
    bar('blued',(0.,16.71,-21.59),(17.16,4.14,73.),.921,3,wear=.75)
    for z in [-42.6,-21.5,1.91]:
        screw((0.,18.85,z),2.42,.75+z*.078,1,1,'blued')
    for j in range(12):
        bar('oxide',(0.,18.77,-37.+j*1.046),(8.44,.285,.568),.096,1)
    lateral('blued',[(-209.3,17.9),(-207.87,20.23),(-207.11,24.84),(-201.61,24.84),
                     (-189.61,21.04),(-189.61,17.92)],2.182,.329,2)
    bar('ember',(0.,23.61,-190.77),(3.31,3.38,.713),.342,2,rot=(-.697,'X'))
    pin('ivory',(0.,23.98,-190.21),.979,.52,n=16,b=.102)
    bar('oxide',(0.,17.73,14.23),(27.,5.92,10.1),1.29,3)
    for s in (-1,1):
        bar('blued',(s*8.46,22.17,16.3),(9.75,7.013,5.17),.816,3)
        pin('ivory',(s*7.04,23.72,18.96),1.034,.264,b=.057,n=22)
        screw((s*13.39,17.93,15.21),1.81,-.98,0,s)
        for j in range(4):
            bar('oxide',(s*8.61,19.+1.78*j,18.88),(8.535,.478,.459),.17,2)
    body=[(-49.,-29.58),(2.3,-29.58),(2.3,-8.1),(4.31,4.9),(9.29,10.84),
          (17.77,10.84),(25.2,7.09),(28.13,.91),(31.38,-5.7),(38.17,-14.5),
          (51.37,-20.3),(54.6,-25.1),(48.33,-30.9),(42.41,-33.1),
          (40.1,-43.1),(47.62,-66.42),(57.,-91.24),(60.1,-109.34),
          (56.2,-119.1),(47.,-125.4),(32.42,-128.04),(14.3,-126.73),
          (4.38,-119.52),(2.14,-109.),(.68,-91.4),(-5.3,-66.4),
          (-13.74,-55.04),(-18.27,-45.2),(-23.3,-36.79),(-49.,-35.1)]
    lateral('oxide',body,13.43,1.71,4,wear=.843)
    # Rear recoil shield and the side release latch.
    shield=spindle((0.,-11.17,6.32),22.163,7.81,2,48)
    hole(shield,block((0.,-29.,14.44),(6.32,18.55,19.5)))
    output(shield,'satin',1.31,3,.843,shade=.712)
    for s in (-1,1):
        lateral('satin',[(3.,-28.),(2.84,2.81),(9.,8.21),(18.12,5.27),(24.4,-5.33),(40.1,-19.94),
                         (39.14,-25.16),(26.1,-29.32)],1.26,.551,3,x=13.1*s,wear=.78,shade=.69)
        for z,y in [(15.,-3.63),(33.27,-20.14),(-6.,-37.3)]:
            screw((s*14.535,y,z),2.961,z*.041-.811,0,s)
        profile=[(-11.21,-57.4),(-7.02,-43.42),(.76,-39.81),(16.64,-39.18),(28.92,-43.61),
                 (39.2,-57.42),(58.,-100.1),(60.,-111.5),(55.,-122.2),(35.,-128.33),
                 (16.1,-127.6),(6.4,-121.4),(4.96,-113.21),(1.,-91.3)]
        lateral('wood',profile,3.71,2.54,4,x=s*13.094,wear=.672,shade=1.38)
        lateral('diamond',[(-6.47,-56.7),(1.4,-46.4),(16.,-46.42),(29.24,-56.78),
                             (48.31,-114.22),(35.,-122.6),(15.67,-119.52)],.661,.475,2,x=s*16.627)
        pin('brass',(s*17.6,-64.,14.8),6.143,.632,0,n=28)
        pin('oxide',(s*17.98,-64.,14.8),5.231,.627,0,n=28)
        screw((s*18.3,-64.,14.8),2.54,-1.28,0,s,'brass')
        screw((s*17.65,-108.31,30.),2.75,.514,0,s)
    bar('blued',(-17.5,-11.4,15.34),(7.,10.8,16.78),2.437,4)
    for j in range(7):
        bar('satin',(-21.11,-11.,9.91+j*1.91),(.892,8.44,.973),.31,2,shade=.714)
    pin('brass',(0,-123.6,44.),5.277,3.,1,b=.4,n=20)
    # Single continuous trigger guard.
    lateral('satin',[(-56.11,-31.41),(-56.14,-42.66),(-53.5,-52.87),(-46.7,-58.48),
                     (-32.,-61.43),(-19.84,-61.43),(-10.,-59.81),(-5.,-55.13),(-7.44,-50.33),
                     (-15.71,-55.72),(-27.4,-57.37),(-42.12,-56.41),(-49.72,-51.87),
                     (-52.61,-43.54),(-51.43,-30.12)],6.328,1.72,3,wear=.768,shade=.714)
    group('Trigger')
    lateral('satin',[(-36.18,-29.64),(-34.74,-35.85),(-34.2,-42.92),(-35.47,-48.2),(-39.,-51.76),
                     (-36.,-52.72),(-29.31,-46.47),(-27.3,-37.99),(-29.46,-30.21)],4.714,.83,3)
    group('Hammer')
    lateral('blued',[(22.8,-13.6),(24.62,3.44),(30.61,8.77),(36.,7.14),(47.52,4.17),
                     (55.07,5.18),(58.16,1.51),(57.72,-2.36),(42.16,-3.07),(34.59,-12.21)],5.62,1.33,3)
    for j in range(9):
        bar('satin',(0.,4.46-j*.126,55.89-j*1.59),(11.3,1.35,1.085),.413,2,shade=.788)
    group('Crane')
    lateral('blued',[(-71.,-12.14),(-49.15,-7.83),(-48.,-25.82),(-16.46,-28.8),
                  (-18.,-35.37),(-61.,-35.37),(-67.5,-30.41)],6.133,.868,3,x=-6.325)
    screw((-12.63,-25.37,-58.),3.42,-.98,0,-1,'steel')
    pin('satin',(0.,-13.43,-65.91),4.279,37.18,n=32)
    group('Cylinder')
    cyl=spindle((0.,-13.43,-23.72),22.05,48.,2,72)
    for j in range(6):
        a=j*pi/3
        b=a+pi/6
        hole(cyl,spindle((sin(a)*13.43,cos(a)*13.43-13.43,-23.6),5.97,52.,2,28),
                 spindle((sin(b)*28.06,cos(b)*28.06-13.43,-33.73),8.79,37.22,2,28))
    output(cyl,'satin',.665,3,.871,shade=.774,smooth=True)
    for j in range(6):
        a=j*pi/3
        c=cos(a);s=sin(a)
        x,y=s*13.43,c*13.43-13.43
        # The dark pockets remain visible when the extractor clears the cases.
        group('Cylinder')
        pin('hollow',(x,y,-46.08),5.963,1.11,n=24)
        pin('hollow',(x,y,-7.41),5.969,1.02,n=24)
        bar('oxide',(s*22.02,c*22.02-13.43,-7.23),(4.74,.682,5.46),.226,2,rot=(-a,'Z'))
        for direction in [-1,1]:
            bar('oxide',(s*22.08,c*22.08-13.43,-2.119+direction*.584),(10.17,.23,.293),.084,1,rot=(-a,'Z'))
        group('Round%d'%j)
        pin('brass',(x,y,-19.21),5.762,40.22,n=24)
        pin('brass',(x,y,1.26),6.154,1.13,n=28,wear=.863)
        pin('steel',(x,y,1.871),2.139,.298,n=20,wear=.599)
        pin('copper',(x,y,-42.86),5.241,9.3,n=24,wear=.863)
    group('Cylinder')
    pin('blued',(0.,-13.43,-23.93),5.5,52.041,n=24)
    pin('satin',(0.,-13.43,2.18),3.833,1.09,n=24)
    pin('hollow',(0.,-13.43,2.95),1.51,.64,n=16)
    export('Revolver')



def knife():
    group('Blade')
    # Slight drop point, convex cutting belly, directional grind and fuller.
    # Sections are continuous all the way to the small rounded tip.
    rows=[(4.,15.88,-14.5,2.77),(-8.,15.88,-14.52,2.74),(-16.,15.89,-14.58,2.74),
          (-23.5,15.87,-13.76,2.71),(-25.8,15.87,-15.86,2.69),
          (-36.,15.82,-17.16,2.65),(-68.,15.71,-17.56,2.61),
          (-112.,15.67,-17.48,2.68),(-132.,15.66,-17.06,2.67),
          (-143.,15.65,-16.53,2.53),(-152.,15.28,-15.68,2.46),
          (-164.,14.41,-14.1,2.26),(-177.,12.94,-11.72,2.06),
          (-188.,11.42,-9.09,1.66),(-198.,9.67,-6.14,1.32),
          (-207.,7.91,-2.61,.91),(-214.,6.15,.84,.57),
          (-217.,5.11,2.56,.31),(-219.,4.47,4.14,.073)]
    sections=[]
    for z,high,low,t in rows:
        dy=high-low
        ridge=1. if z>-140 else max(.52,1.-(-z-140)*.0081)
        sections.append([(t*.83,high,z),(t,high-.029*dy,z),
                         (t,high-.122*dy,z),(t*.92,high-.162*dy,z),
                         (t*.894,high-.287*dy,z),(t,high-.319*dy,z),
                         (t*ridge,high-.502*dy,z),(t*.248,low+.087*dy,z),
                         (t*.083,low+.023*dy,z),(.0,low,z)])
    for sign in (-1,1):
        for j,k in enumerate(['grind','blade','satin','blued','satin','blade','blade','satin','grind']):
            p=[(x*sign,y,z) for row in sections for x,y,z in row[j:j+2]]
            f=[]
            for n in range(0,len(p)-2,2):
                loop=[n,n+2,n+3,n+1]
                if sign==1:loop.reverse()
                f.append(loop)
            scale=[.811,.744,.76,.53,.664,.79,1.12,1.141,1.472][j]
            output(blank(p,f,False),k,0,wear=.31 if k=='blade' else .75,shade=scale,smooth=True,axis=0)
    p=[]
    for row in sections:
        x,y,z=row[0]
        p.extend([(-x,y,z),(x,y,z)])
    output(blank(p,[(j,j+1,j+3,j+2) for j in range(0,len(p)-2,2)],False),'satin',wear=.65,axis=1)
    # Embossed inventory mark is visible on the flat of the blade.
    marking('04.86',(-2.732,1.73,-17.16),3.7,'side')
    # Crossguard, ferrules and riveted walnut scales.
    group('Handle')
    cross=block((0,0.,0),(22.91,61.76,7.1))
    hole(cross,spindle((0,24.,.0),4.61,12.,2,30))
    output(cross,'satin',1.31,4,.86)
    for y in [-28.8,28.8]:
        bar('oxide',(.0,y,1.),(21.,4.5,8.6),1.53,3)
    bar('brass',(0.,-1.,5.44),(22.,42.,3.37),1.36,3)
    bar('oxide',(0.,-.56,8.41),(21.72,41.02,3.8),1.29,3)
    profile=[(8.,18.),(26.,15.74),(45.,16.12),(68.,17.69),(87.,18.87),(109.,17.16),
        (120.,16.91),(128.,20.21),(136.4,18.75),(142.,15.41),(142.,-14.47),(139.4,-20.3),
        (132.6,-21.76),(122.4,-20.24),(105.,-16.94),(78.,-18.21),(29.,-16.49),(23.,-15.31),
        (15.,-18.67),(8.,-19.32)]
    lateral('satin',profile,3.77,.91,2)
    for sign in (-1,1):
        lateral('wood',profile,4.56,2.43,4,x=7.951*sign,wear=.52)
        lateral('diamond',[(34.,9.7),(68.,12.1),(95.,11.4),(113.85,9.7),(109.,-9.76),
                           (78.,-13.),(36.,-11.)],.66,.515,3,x=12.16*sign,wear=.68)
        for z,y in ((23.,1.),(79.,-1.),(123.1,1.01)):
            pin('brass',(sign*12.761,y,z),4.38,.67,0,n=31)
            screw((sign*13.087,y,z),3.028,-.597+z*.023,0,sign,'oxide')
    for j in range(7):
        bar('oxide',(0.,16.12,-.57-j*2.88),(5.14,2.,1.053),.321,2)
    pommel=block((0.,-1.,139.59),(23.46,35.6,14.2))
    hole(pommel,spindle((0,-5.,139.94),3.68,48.,0,n=27))
    output(pommel,'blued',2.76,3,.83)
    pin('brass',(0,0,146.47),5.24,.67,2,n=29)
    pin('oxide',(0.,.0,146.73),4.38,.77,2,n=28)
    export('Knife')



if __name__=='__main__':
    pistol()
    revolver()
    knife()

