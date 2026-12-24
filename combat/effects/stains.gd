extends RefCounted
## High frequency impact marks. BloodField continues to move the liquid.
## A plane is opened only where a simulated particle touched the building.
const STAMP=preload("res://combat/effects/print.gdshader")
const ATLAS=preload("res://combat/effects/Spatter.png")
const GAS=preload("res://combat/effects/Gas.png")
const LIMIT:=1280
const SKIN_LIMIT:=24
const PERIOD:=.058

class Contact:
    var at:Vector3
    var normal:Vector3
    var velocity:Vector3
    var heat:=.0
    var volume:=.0
    var age:=.0
    var count:=0

var display:bool
var solver:BloodField
var stamps:=MultiMesh.new()
var paint:=ShaderMaterial.new()
var dermis:ShaderMaterial
var marks:=0
var reservations:=PackedFloat32Array()
var cursor:=0
var walls:=0
var floor_marks:=0
var skin_marks:=0
var left_wall:=0
var right_wall:=0
var elapsed:=.0
var centers:=PackedVector4Array()
var rows:=PackedVector4Array()
var columns:=PackedVector4Array()
var rng:=RandomNumberGenerator.new()
var impacts:Array[Contact]=[]
var actor:CharacterBody3D


func setup(host:Node3D,monster:CharacterBody3D,surface:Material) -> void:
    actor=monster
    solver=actor.blood.solver
    solver.record_contact(true)
    rng.seed=761681
    display=DisplayServer.get_name()!="headless"
    reservations.resize(LIMIT)
    centers.resize(SKIN_LIMIT)
    rows.resize(SKIN_LIMIT)
    columns.resize(SKIN_LIMIT)
    if not display:return
    dermis=surface
    dermis.set_shader_parameter("splatter",ATLAS)
    var tile:=QuadMesh.new()
    paint.shader=STAMP
    paint.set_shader_parameter("atlas",ATLAS)
    paint.set_shader_parameter("micro",GAS)
    tile.material=paint
    stamps.transform_format=MultiMesh.TRANSFORM_3D
    stamps.use_colors=true
    stamps.use_custom_data=true
    stamps.mesh=tile
    stamps.instance_count=LIMIT
    stamps.visible_instance_count=0
    var group:=MultiMeshInstance3D.new()
    group.multimesh=stamps
    group.name="Impressions"
    group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    group.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    host.add_child(group)
    group.top_level=true


func _skin(center:Vector3,across:Vector3,down:Vector3,size:Vector2,kind:int,strength:float) -> void:
    var index:=skin_marks%SKIN_LIMIT
    var radius:=size.length()*.524
    var u:=across/size.x
    var v:=down/size.y
    centers[index]=Vector4(center.x,center.y,center.z,radius*radius)
    rows[index]=Vector4(u.x,u.y,u.z,kind)
    columns[index]=Vector4(v.x,v.y,v.z,strength)
    skin_marks+=1


func wound(result:Dictionary) -> void:
    var n:Vector3=result.rest_normal
    if n.length_squared()<.48:n=Vector3.BACK
    var pos:Vector3=result.rest
    var down:=Vector3.DOWN.slide(n)
    if down.length_squared()<.038:down=Vector3.FORWARD.slide(n)
    down=down.normalized()
    var right:=n.cross(down).normalized()
    var angle:=rng.randf_range(-.37,.37)
    var u:=right.rotated(n,angle)
    var v:=down.rotated(n,angle)
    var size:=clampf(.23+sqrt(result.torn_area)*1.864,.281,1.08)
    if result.tooth:size=.216
    if result.method==1:size*=.71
    _skin(pos,u,v,Vector2(size,size*rng.randf_range(.8,1.16)),0,.915)
    var drift:float=1. if pos.x<.0 else -1.
    var sideways:=u*drift
    _skin(pos+sideways*size*.354,sideways,v,Vector2(1.14,.808)*size,1,.829)
    if result.method!=1 and not result.tooth:
        _skin(pos+u*size*.047+v*size*.13,-sideways,v,Vector2(1.61,1.21)*size,3,.761)
    if not display:return
    dermis.set_shader_parameter("spots",centers)
    dermis.set_shader_parameter("spot_u",rows)
    dermis.set_shader_parameter("spot_v",columns)
    dermis.set_shader_parameter("spots_active",mini(SKIN_LIMIT,skin_marks))


func _slot(wall:bool,heat:float) -> int:
    # Preserve the largest wall impressions longer than fine floor spray.
    var id:=marks
    if marks>=LIMIT:
        id=cursor
        for offset in 37:
            var sample_id:=(cursor+offset)%LIMIT
            if reservations[sample_id]<reservations[id]:id=sample_id
        cursor=(cursor+37)%LIMIT
    reservations[id]=elapsed+minf(43.,sqrt(heat)*2.6)+(38. if wall else .0)
    return id


func _print(mark:Contact) -> void:
    var n:=mark.normal
    var wall:=absf(n.y)<.58
    if mark.heat<(2.1 if wall else 11.) or mark.volume<(.416 if wall else 2.71):return
    if wall:
        walls+=1
        if n.x>.9:left_wall+=1
        if n.x<-.9:right_wall+=1
    else:floor_marks+=1
    var id:=_slot(wall,mark.heat)
    marks+=1
    var where:=mark.at
    var speed:=mark.velocity
    var normal_speed:=absf(speed.dot(n))
    var skim:=speed.slide(n)
    var glancing:bool=skim.length()>normal_speed*.731
    var kind:=1 if glancing else 0
    if not glancing and wall and mark.volume>2.12 and rng.randf()<.446:kind=2
    if mark.heat<14.83 or rng.randf()<.187:kind=3
    var width:=clampf(.039+.031*sqrt(mark.heat),.099,1.043)
    if kind==3:width*=1.38
    var x:=Vector3.UP.cross(n).normalized() if wall else Vector3.RIGHT.slide(n).normalized()
    var mirror:=false
    if kind==2:
        mirror=rng.randf()<.5
    elif kind==1:
        x=skim.normalized()
    else:x=x.rotated(n,rng.randf()*TAU)
    var y:=n.cross(x).normalized()
    var sx:=width*rng.randf_range(.816,1.134)
    var sy:=width*rng.randf_range(.791,1.27)
    if kind==1:
        sx*=1.54
        where+=x*sx*.36
        sy*=.783
    if kind==2:
        sy*=1.264
        where-=y*sy*.166
    var height:=rng.randf_range(.00201,.00343)
    var opacity:=rng.randf_range(.917,.997)
    var pattern:=Color(rng.randf(),rng.randf(),1. if mirror else .0,1.)
    if not display:return
    stamps.set_instance_transform(id,Transform3D(Basis(x*sx,y*sy,n),where+n*height))
    stamps.set_instance_custom_data(id,Color(kind,opacity,elapsed,.0))
    stamps.set_instance_color(id,pattern)
    stamps.visible_instance_count=mini(marks,LIMIT)


func collect(dt:float) -> void:
    elapsed+=dt
    var buffer:=solver.take_prints()
    # Coalesce the simultaneous beads of a single fan, never opposite surfaces.
    for i in range(0,buffer.size(),3):
        var point:Vector3=buffer[i]
        var ml:=buffer[i+1].length()
        var n:=buffer[i+1]/ml
        var velocity:Vector3=buffer[i+2]
        var heat:=absf(n.dot(velocity))*ml
        var target:Contact
        var limit:=.0331 if absf(n.y)<.68 else .059
        for other in impacts:
            if point.distance_squared_to(other.at)>limit or n.dot(other.normal)<.994:continue
            if absf(n.dot(point-other.at))>.003:continue
            target=other
            break
        if not target:
            if impacts.size()>=116:continue
            target=Contact.new()
            target.at=point
            target.normal=n
            impacts.append(target)
        target.volume+=ml
        target.heat+=heat
        target.at=target.at.lerp(point,ml/target.volume)
        target.velocity=target.velocity.lerp(velocity,ml/target.volume)
        target.count+=1
    for i in range(impacts.size()-1,-1,-1):
        impacts[i].age+=dt
        if impacts[i].age<PERIOD:continue
        _print(impacts[i])
        impacts.remove_at(i)
    if display:paint.set_shader_parameter("time",elapsed)

