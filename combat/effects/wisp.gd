extends Node3D
## A short vent from a hot bore after a burst. Airborne parcels have
## their own world-space lifetime, independent of the current weapon.
const Reflections=preload("res://combat/reflections.gd")
const MIST=preload("res://combat/effects/wisp.gdshader")
# The revolver's action alone takes a third of a second to cycle.
const PAUSE:=[.38,.0,.54]
const PULSE:=.204
const LIFE:=.46
const LIMIT:=96

class Parcel:
    var origin:Vector3
    var previous:Vector3
    var drawn:Vector3
    var velocity:Vector3
    var mass:float
    var age:=.0

@onready var rig:Node=get_parent().rig
var active:Array[Parcel]=[]
var heat:=.0
var burst:=0
var quiet:=.0
var source:=-1
var clock:=.0
var last_tip:=Vector3.ZERO
var batch:=MultiMesh.new()
var mist:=ShaderMaterial.new()


func _ready() -> void:
    process_physics_priority=8
    set_process(false)
    set_physics_process(false)
    if not rig._active:return
    rig.fired.connect(_fire)
    if not rig.arms.displaying:return
    top_level=true
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    mist.shader=MIST
    mist.set_shader_parameter("field",load("res://combat/effects/Vorticity.res"))
    mist.render_priority=1
    var quad:=QuadMesh.new()
    quad.size=Vector2(2.,2.)
    quad.material=mist
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.use_custom_data=true
    batch.mesh=quad
    batch.instance_count=LIMIT
    batch.visible_instance_count=0
    var smoke:=MultiMeshInstance3D.new()
    smoke.multimesh=batch
    smoke.layers=1|Reflections.VIEW_MODELS # Direct light and the bounce near the hands.
    smoke.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    smoke.extra_cull_margin=.14
    add_child(smoke)


func _fire(slot:int,_eye:Vector3,_aim:Vector3,_muzzle:Transform3D,_energy:float) -> void:
    if slot not in [0,2]:return
    # A new shot during a vent closes the source immediately. The next
    # pulse must earn its own second shot, even with gas still aloft.
    if source!=slot or quiet>=PAUSE[slot]:_close()
    source=slot
    burst+=1
    heat=minf(3.8,heat*exp(-quiet*1.76)+(1.46 if slot==2 else 1.))
    quiet=.0
    set_physics_process(true)


func _close() -> void:
    source=-1
    heat=.0
    burst=0
    quiet=.0


func _advance_source(dt:float) -> void:
    if rig.slot!=source or not rig._drawn():
        _close()
        return
    var delay:float=PAUSE[source]
    var before:=maxf(.0,quiet-delay)
    quiet+=dt
    if quiet<=delay:return
    if burst<2:
        _close()
        return
    # Integrate only the part of this tick inside the vent window.
    var end:=minf(PULSE,quiet-delay)
    var phase:=(before+end)*.5/PULSE
    var gun:Node3D=rig.arms.models[source]
    var tip:=gun.to_global(rig.TIPS[source])
    if before==.0:last_tip=tip
    var gas:=Parcel.new()
    gas.origin=tip
    gas.previous=last_tip if last_tip.distance_to(tip)<.112 else tip
    var motion:=(tip-gas.previous)/dt
    var flow:=(1.-smoothstep(.41,1.,phase))*(.67+.33*smoothstep(.0,.13,phase))
    gas.velocity=-gun.global_basis.z.normalized()*(.246+.052*heat)*flow+motion.limit_length(.73)*.23
    gas.mass=(.139+.040*heat)*flow*(end-before)*60.
    gas.mass*=1.+.119*sin(17.7*clock)+.083*cos(31.3*clock)
    if active.size()>=LIMIT:active.pop_front()
    active.append(gas)
    last_tip=tip
    if end>=PULSE:_close()
    if rig.arms.displaying and not is_processing():set_process(true)


func _physics_process(dt:float) -> void:
    if dt<=.0:return
    clock+=dt
    for i in range(active.size()-1,-1,-1):
        var gas:=active[i]
        gas.age+=dt
        if gas.age>=LIFE:
            active.remove_at(i)
            continue
        gas.previous=gas.origin
        gas.velocity*=exp(-dt*15.3)
        # Each velocity component depends on the other two coordinates,
        # so the rolling flow has zero divergence at both scales.
        var p:=gas.origin*59.+Vector3(1.71,-8.22,.91)*clock
        var flow:=Vector3(sin(p.y+sin(p.z)),sin(p.z+sin(p.x)),cos(p.x+sin(p.y)))
        flow+=Vector3(cos(p.z*2.7+p.y*2.1),sin(p.x*2.73),sin(p.y*2.39-p.x*1.63))*.54
        var velocity:=flow*Vector3(.151,.073,.105)*smoothstep(.0,.164,gas.age)
        velocity.y+=.433-.203*exp(-gas.age*23.)
        gas.origin+=(gas.velocity+velocity)*dt
    if source>=0:_advance_source(dt)
    if active.is_empty():
        if is_processing():
            batch.visible_instance_count=0
            set_process(false)
        if source<0:set_physics_process(false)


func _process(_dt:float) -> void:
    var f:=Engine.get_physics_interpolation_fraction()
    mist.set_shader_parameter("time",clock-(1.-f)/Engine.physics_ticks_per_second)
    for i in active.size():
        var gas:=active[i]
        gas.drawn=gas.previous.lerp(gas.origin,f)
        var r:=.0084+gas.age*(.0097+.074*gas.age)
        var mass:=gas.mass*pow(.0084/r,1.26)*(1.-smoothstep(.165,LIFE,gas.age))
        var delta:=Vector3.ZERO
        if i>0 and active[i-1].age-gas.age<1.5/Engine.physics_ticks_per_second:
            delta=(gas.drawn-active[i-1].drawn).limit_length(.036)
        batch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*r),gas.drawn))
        batch.set_instance_custom_data(i,Color(delta.x,delta.y,delta.z,mass))
    batch.visible_instance_count=active.size()
