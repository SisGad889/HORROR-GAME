extends RefCounted
## Follow the open hand to the pouch and guide the magazine into the well.
## Distances are in weapon space, using the original 60 Hz authoring keys.
const AXIS:=Vector3(-.021,-1.,.244)
const CENTER:=Vector3(.002,-.092,-.033)
const ROUND_INDICES:=864*3
const SHOWN:=4
const OUT:=21.25/60.
const IN_HAND:=36./60.
const GRIP:=Vector3(.26529,-.14457,-.18957)
# Wrist translation corrections in millimetres, frames 54 through 66.
# The two clips release the thumb at different points during insertion.
const SEAT:=[
    Vector3(24,-28,27),Vector3(3.2,-26.8,20),Vector3(-12,-27,13),Vector3(-19,-32,6),
    Vector3(-20.5,-42.2,7.4),Vector3(-19.5,-44,3.8),Vector3(-11,-42.6,4.7),Vector3(-6,-35.6,3.7),
    Vector3(-3.7,-32.5,1.4),Vector3(-2.5,-30.4,.4),Vector3(-1.3,-28.3,.3),Vector3(0,-25,0),Vector3(0,-23,0)]
const SEAT_FULL:=[
    Vector3(35,-33,27),Vector3(8.5,-26.2,16),Vector3(-7.3,-30,9),Vector3(-18.3,-42,6),
    Vector3(-18,-49,5),Vector3(-12,-52,2),Vector3(-8.3,-39.2,4.2),Vector3(-5.3,-29.3,2.2),
    Vector3(-1,-25,0),Vector3(2,-22,0),Vector3(2,-21,-1),Vector3(2,-22,0),Vector3(0,-23,0)]
var _mesh:Dictionary={}
var _shell:ConvexPolygonShape3D
var _last:=Vector3.ZERO
var _time:=.0


func setup(source:Mesh) -> void:
    _mesh[SHOWN]=source
    var arrays:=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
    var samples:=PackedVector3Array()
    for i in range(ROUND_INDICES*SHOWN,indices.size(),12):
        samples.append(vertices[indices[i]]-CENTER)
    _shell=ConvexPolygonShape3D.new()
    _shell.points=samples
    _shell.margin=.00055
    # The first four groups are cartridges, followed by the box and
    # floorplate. Build every load from this one readback during setup.
    var shell:=indices.slice(ROUND_INDICES*SHOWN)
    for count in SHOWN:
        arrays[Mesh.ARRAY_INDEX]=indices.slice(0,ROUND_INDICES*count)+shell
        var variant:=ArrayMesh.new()
        variant.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        _mesh[count]=variant


func payload(count:int) -> Mesh:
    return _mesh[clampi(count,0,SHOWN)]


func _drop(part:MeshInstance3D,fragments:Node,count:int,dt:float) -> void:
    var at:=part.to_global(CENTER)
    var velocity:=(at-_last)/maxf(dt,.001)
    var body:RigidBody3D=fragments._launch("Magazine",at,velocity.limit_length(5.62),.088+.0116*count,
        part.mesh,part.material_override,_shell)
    body.global_basis=part.global_basis.orthonormalized()
    body.angular_velocity*=.28
    var visual:=body.get_child(1) as MeshInstance3D
    visual.layers=part.layers
    visual.position=-CENTER
    body.reset_physics_interpolation()


func apply(part:MeshInstance3D,fragments:Node,count:int,previous:float,t:float,elapsed:float,incoming:=-1) -> void:
    if t<OUT:
        part.mesh=payload(count)
        _last=part.to_global(CENTER)
        _time=elapsed
    elif previous<OUT:
        # Campaign reloads retain the ammunition. Only an empty housing
        # can become a loose prop when those rounds are carried forward.
        if incoming>=0:
            count=0
            part.mesh=payload(0)
        _drop(part,fragments,count,elapsed-_time)
    part.visible=t<OUT or t>=IN_HAND
    if t>=IN_HAND:
        part.mesh=payload(SHOWN if incoming<0 else incoming)
        if previous<IN_HAND:part.reset_physics_interpolation()


static func _seating(frame:float,full:bool) -> Vector3:
    var curve:=SEAT_FULL if full else SEAT
    if frame<66.:
        var k:=clampi(int(frame)-54,0,11)
        return curve[k].lerp(curve[k+1],frame-float(k+54))*.001
    if full:
        var side:=smoothstep(66.,70.,frame)*(1.-smoothstep(86.,98.,frame))
        var follow:=smoothstep(86.,91.,frame)*(1.-smoothstep(91.,98.,frame))
        var avoid:=smoothstep(66.,68.,frame)*(1.-smoothstep(68.,70.,frame))
        var tap:=smoothstep(77.,80.,frame)*(1.-smoothstep(83.,87.,frame))
        var sweep:=Vector3(-.0285+.0025*tap,.001,-.002)*side
        return sweep+Vector3.DOWN*(.023*(1.-smoothstep(69.,73.,frame))+.005*avoid)+Vector3(-.001,-.0107,-.0064)*follow
    var around:=smoothstep(69.,74.,frame)*(1.-smoothstep(74.,78.,frame))
    return Vector3(-.009*around,-.023*(1.-smoothstep(69.,78.,frame)),.0)


static func align(hold:Array[Transform3D],frame:float,full:bool,drift:Transform3D) -> void:
    var original:=hold[2]
    var depth:=maxf(.0,-original.origin.y)
    if frame<30.:
        hold[2]=Transform3D(Basis.IDENTITY,AXIS*depth)
        return
    depth+=.030*smoothstep(49.,54.,frame)*(1.-smoothstep(54.,66.,frame))
    var guide:=Transform3D(Basis.IDENTITY,AXIS*depth)
    hold[2]=original.interpolate_with(guide,smoothstep(49.,54.,frame))
    # Fit the loaded magazine into the glove in its own local frame.
    var fit:=Transform3D(Basis(GRIP.normalized(),GRIP.length()),Vector3(.007345,-.003674,.011751))
    var correction:=hold[2]*fit*original.affine_inverse()
    var wrist:=hold[28]
    var next:=wrist.interpolate_with(correction*wrist,smoothstep(30.,36.,frame))
    if frame>54.:
        var free:=wrist.translated(_seating(frame,full))
        next.origin=next.origin.lerp(free.origin,smoothstep(54.,55.,frame))
        next.basis=next.basis.slerp(free.basis,smoothstep(54.,57.,frame))
    # Ease the thumb clear of the lips before pushing the floorplate up.
    if frame>54. and frame<57.:
        var unhook:=smoothstep(54.,54.79,frame)*(1.-smoothstep(54.79,55.55,frame))
        var dip:=smoothstep(54.,54.94,frame)*(1.-smoothstep(55.39,57.,frame))
        var down:=Vector3.DOWN*.0072*dip
        next.origin+=down+(Vector3(.0003,.003,-.0007) if full else Vector3(.0014,.0063,-.0012))*unhook
        hold[2].origin+=down
    # The sleeve twists and wrist share a rigid transform. Finger joints
    # stay exactly as sampled from the clip.
    var shift:=drift*next*wrist.affine_inverse()
    hold[2]=drift*hold[2]
    hold[28]=drift*next
    for i in range(11,18):hold[i]=shift*hold[i]
