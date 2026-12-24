extends RefCounted
## Low-frequency powder fog remains in the passage after the fast eddies
## detach. Air volumes are pooled. An active cloud has no camera parent.
const MIST=preload("res://combat/effects/smoke.gdshader")
const LIMIT:=18

class Cloud:
    var node:FogVolume
    var material:ShaderMaterial
    var basis:Basis
    var origin:Vector3
    var span:Vector3
    var phase:Vector3
    var drift:Vector3
    var velocity:Vector3
    var age:=.0
    var mass:=.0
    var life:=.0
    var density:=.0
    var size:=Vector3.ZERO
    var jet:=false

var active:Array[Cloud]=[]
var free_list:Array[Cloud]=[]
var random:=RandomNumberGenerator.new()
var host:Node3D
var display:=false
var texture:Texture3D
var sweep:=PhysicsRayQueryParameters3D.new()
var mass:=.0
var peak:=.0
var overlap:=0
var shots:=0
var last_center:=Vector3.ZERO


func setup(parent:Node3D,render:bool) -> void:
    host=parent
    display=render
    random.seed=808374
    sweep.collision_mask=1|2|64|128
    if display:
        texture=load("res://combat/effects/Vorticity.res")
        # Create the first volume during load, before any shot is fired.
        var first:=_take()
        first.node.hide()
        free_list.append(first)


func _take() -> Cloud:
    if active.size()>=LIMIT:
        var least:=0
        for i in active.size():
            if active[i].density<active[least].density:least=i
        free_list.append(active.pop_at(least))
    if not free_list.is_empty():return free_list.pop_back()
    var c:=Cloud.new()
    if display:
        c.node=FogVolume.new()
        c.node.name="Smoke%d"%active.size()
        c.node.shape=RenderingServer.FOG_VOLUME_SHAPE_BOX
        c.node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        c.material=ShaderMaterial.new()
        c.material.shader=MIST
        c.material.set_shader_parameter("field",texture)
        c.node.material=c.material
        host.add_child(c.node)
    return c


func _new(at:Vector3,axes:Basis,source:Vector3,v:Vector3,quantity:float,seconds:float,main:bool) -> void:
    var c:=_take()
    c.age=.0
    c.jet=main
    c.origin=at
    c.basis=axes
    c.span=source
    c.density=.0
    c.mass=quantity
    c.life=seconds
    c.phase=Vector3(random.randf(),random.randf(),random.randf())
    c.drift=Vector3(.087*(c.phase.x-.36),.111+.073*c.phase.y,.077*(c.phase.z-.51))
    c.velocity=v
    if display:
        c.material.set_shader_parameter("phase",c.phase)
        c.node.global_transform=Transform3D(axes,at)
        c.node.show()
    active.append(c)


func ignite(muzzle:Transform3D,heavy:bool) -> void:
    shots+=1
    var p:=muzzle.origin
    var axes:=muzzle.basis.orthonormalized()
    var forward:=-axes.z
    var potency:=random.randf_range(.914,1.119)
    var extent:=1.52 if heavy else 1.08
    sweep.from=p
    sweep.to=p+forward*extent
    var hit:=host.get_world_3d().direct_space_state.intersect_ray(sweep)
    var reach:=p.distance_to(hit.position) if hit else extent
    var advance:=minf(.154,reach*.25)
    var speed:=minf(4.21,(reach-advance)*3.27)
    var gust:=forward*speed+(cubic_drift()*.27)
    if hit:gust+=Vector3.UP*(1.-reach/extent)
    var lifetime:=random.randf_range(6.7,8.1) if heavy else random.randf_range(4.1,5.46)
    var initial:=Vector3(.422,.391,.654) if heavy else Vector3(.30,.29,.514)
    _new(p+forward*advance,axes,initial,gust,potency*(1.793 if heavy else .97),lifetime,true)
    if heavy:
        var release:=p-forward*.141
        _new(release,axes,Vector3(.593,.306,.274),forward*.842+Vector3.UP*.503,
            potency*1.117,lifetime*.79,false)


func cubic_drift() -> Vector3:
    return Vector3(random.randf_range(-1.,1.),random.randf_range(.0,1.),random.randf_range(-.63,.69))


func advance(dt:float) -> void:
    mass=.0
    for i in range(active.size()-1,-1,-1):
        var c:=active[i]
        c.age+=dt
        if c.age>=c.life:
            if display:c.node.hide()
            active.remove_at(i)
            free_list.append(c)
            continue
        var f:=c.age/c.life
        # The ballistic core loses momentum rapidly. Smoke that reaches
        # the ceiling continues to diffuse along the corridor.
        c.velocity*=exp(-(3.47 if c.jet else 2.91)*dt)
        var velocity:=c.velocity+c.drift*(1.-exp(-3.1*c.age))
        velocity.x+=.048*sin(c.age*2.74+c.phase.z*6.28)
        if c.origin.y>2.42:velocity.y=minf(.0,velocity.y)
        c.origin+=velocity*dt
        var growth:=sqrt(c.age+.023)-.151
        var opening:=1.-exp(-c.age*4.2)
        var billow:=Vector3(.981,1.08,1.097) if c.jet else Vector3(1.11,1.07,.96)
        c.size=c.span+billow*(growth*.824+opening*.473)
        c.size.z+=opening*.683 if c.jet else .0
        c.density=c.mass*(.101+.91*exp(-growth*2.24))*(1.-smoothstep(.45,1.,f))
        c.density*=smoothstep(.0,.061,c.age)
        mass+=c.density*c.size.x*c.size.y*c.size.z
        last_center=c.origin
        if display:
            c.node.global_position=c.origin
            c.node.size=c.size
            c.material.set_shader_parameter("time",c.age)
            c.material.set_shader_parameter("weight",c.density)
    peak=maxf(peak,mass)
    overlap=maxi(overlap,active.size())

