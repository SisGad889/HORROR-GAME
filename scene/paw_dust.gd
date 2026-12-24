extends RefCounted
## Low, expanding pockets of dust blown sideways by a moving palm.
## One bounded batch. No emitter follows the hand after contact.
const MATERIAL=preload("res://shaders/paw_dust.gdshader")
const LOBES:=8
const CAPACITY:=6

class Puff:
    var origin:Vector3
    var drift:Vector3
    var radius:float
    var power:float
    var phase:float
    var life:float
    var age:=.0
    var velocities:Array[Vector3]=[]
    var weights:=PackedFloat32Array()

var active:Array[Puff]=[]
var random:=RandomNumberGenerator.new()
var wisps:MultiMesh


func setup(source:Node3D,display:bool) -> void:
    random.seed=247738
    if not display:return
    var material:=ShaderMaterial.new()
    material.shader=MATERIAL
    material.set_shader_parameter("field",load("res://combat/effects/Vorticity.res"))
    var box:=BoxMesh.new()
    box.size=Vector3.ONE*2.
    wisps=MultiMesh.new()
    wisps.transform_format=MultiMesh.TRANSFORM_3D
    wisps.use_custom_data=true
    wisps.mesh=box
    wisps.instance_count=CAPACITY*LOBES
    wisps.visible_instance_count=0
    var node:=MultiMeshInstance3D.new()
    node.name="PawDust"
    node.material_override=material
    node.multimesh=wisps
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    source.add_child(node)


func kick(at:Vector3,drift:Vector3,power:float,radius:float) -> void:
    if active.size()>=CAPACITY:active.pop_front()
    var puff:=Puff.new()
    puff.origin=at
    puff.drift=drift
    puff.power=power
    puff.radius=radius
    puff.phase=random.randf()*TAU
    puff.life=.305+.096*power
    for i in LOBES:
        var a:=puff.phase+TAU*(i+random.randf_range(-.29,.29))/LOBES
        var speed:=(.844+.758*power)*random.randf_range(.65,1.37)
        puff.velocities.append(Vector3(cos(a),random.randf_range(.21,.57),sin(a))*speed)
        puff.weights.append(random.randf_range(.67,1.25))
    active.append(puff)


func advance(dt:float) -> void:
    for i in range(active.size()-1,-1,-1):
        active[i].age+=dt
        if active[i].age>=active[i].life:active.remove_at(i)


func draw(lag:float) -> void:
    if not wisps:return
    var index:=0
    for puff in active:
        var t:=maxf(.0,puff.age-lag)
        var travel:=(1.-exp(-7.23*t))/7.23
        var rise:=(1.-exp(-4.81*t))/4.81
        var base:=puff.origin+puff.drift*travel+Vector3.UP*.021
        var scale_:=.68+.32*puff.power
        var spread:=puff.radius*.646+scale_*(.057+1.51*rise)
        var height:=scale_*(.066+.838*rise)
        var envelope:=smoothstep(.0,.046,t)*(1.-smoothstep(.124,1.,t/puff.life))
        var weight:=(.119+.101*puff.power)*envelope
        for i in LOBES:
            var v:=puff.velocities[i]
            var radial:=v.slide(Vector3.UP).normalized()
            var at:=base+radial*puff.radius+v*travel
            at.y=base.y+v.y*rise
            var frame:=Basis(Vector3.UP.cross(radial),Vector3.UP,radial)
            frame=frame.scaled_local(Vector3(spread*1.27,height,spread))
            wisps.set_instance_transform(index,Transform3D(frame,at))
            wisps.set_instance_custom_data(index,Color(weight*puff.weights[i],puff.phase,t))
            index+=1
    if wisps.visible_instance_count!=index:wisps.visible_instance_count=index
