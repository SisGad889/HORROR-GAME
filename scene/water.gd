extends Node3D
## The slabs share one world-space waterline. Impacts change the surface
## normal of the original concrete so fog, shadows, SSR and decals still work.
const CAPACITY:=20
const Arm=preload("res://creature/limb.gd")

signal ground_impact(index:int,at:Vector3,wet:bool,strength:float)

@onready var player:CharacterBody3D=$"../Player"
@onready var hunter:CharacterBody3D=$"../Hunter"
@onready var audio:Node=$"../Acoustics"
@onready var ground:MultiMeshInstance3D=$"../Corridor/Surfaces/screed_block"
var simulate_without_display:=false
var active:=false
var bed:=ScreedBed.new()
var water_level:=.452
var turn:=7.5
var drain_end:=20.
var floor_ids:=PackedInt32Array()
var floors:Dictionary[RID,bool]={}
var slabs:Array[Rect2]=[]
var waves:=PackedVector4Array()
var ejecta:=preload("res://scene/impact_spray.gd").new()
var dust:=preload("res://scene/paw_dust.gd").new()
var last_slam:Dictionary[int,int]={}
var wet_hits:=0
var previous_count:=0
var step_index:=0
var wet_steps:=0
var collisions:=0
var splashes:=0
var claw_hits:=0
var fragment_hits:=0
var planted:Dictionary[int,Vector3]={}
var last_debris:=Vector3.INF
var debris_tick:=-1


func _ready() -> void:
    var display:=DisplayServer.get_name()!="headless"
    active=display or simulate_without_display
    set_process(display)
    set_physics_process(active)
    _channel()
    if not active:return
    var slab:=ground.material_override as ShaderMaterial
    var mask:=slab.get_shader_parameter("erosion") as Texture2D
    water_level=slab.get_shader_parameter("water_level")
    turn=slab.get_shader_parameter("elbow_z")
    for body in hunter.blood.collision_shapes:
        if body.name.begins_with("Floor"):
            floors[body.get_rid()]=true
            floor_ids.append_array(hunter.blood.collision_shapes[body])
            var collision:=body.get_node("Shape") as CollisionShape3D
            var half:Vector3=collision.shape.size*.5
            var low:=collision.global_position-half
            slabs.append(Rect2(low.x,low.z,2.*half.x,2.*half.z).grow(.0002))
    bed.setup(mask.get_image(),slabs)
    $"../Debris".noise.connect(_on_debris)
    hunter.contacts.placed.connect(_placed)
    hunter.assault.hammer.slammed.connect(_slammed)
    hunter.assault.landed.connect(_landed)
    ejecta.setup(self,display)
    dust.setup(self,display)
    # Share the static room captures when present. The flashlight and moving
    # actors still use the ordinary direct light and screen-space passes.
    if display:
        get_parent().ready.connect(_bind_channel,CONNECT_ONE_SHOT)
        if has_node("../Reflections"):ground.layers|=2


func _channel() -> void:
    var corridor:=get_node_or_null("../Corridor")
    if corridor:drain_end=corridor.get_meta(&"drain_end",20.)


func _bind_channel() -> void:
    # The root now owns its local copy of the ground material.
    ground.material_override.set_shader_parameter("drain_end",drain_end)


# The metal covers sit on top of the continuous floor collider.
func grate_at(at:Vector3,margin:=.0) -> bool:
    return bed.grate(at,turn,drain_end,margin)


# Match the screed shader's sampled bed. Require a little depth before
# accepting an impulse so subpixel damp grit cannot create a new wave.
func depth_at(at:Vector3) -> float:
    if not active or absf(at.y)>.018 or grate_at(at):return -.5
    return bed.depth(Vector2(at.x,at.z),water_level,turn,drain_end)


func ripple_at(at:Vector3,width:float) -> bool:
    if not active or width<=.0 or depth_at(at)<.012:return false
    return _packet(at,width)


func _packet(at:Vector3,width:float) -> bool:
    var size:=clampf(width,.20,1.72)
    var source:=Vector4(at.x,at.z,.0,size)
    var weakest:=-1
    var weight:=size
    for i in waves.size():
        var wave:=waves[i]
        # An atomised drop can reach the same patch in many parcels.
        if wave.z<.068 and Vector2(wave.x-at.x,wave.y-at.z).length_squared()<.0056:
            if size>wave.w:waves[i]=source
            return true
        if waves.size()==CAPACITY:
            # Use the same attenuation as the rendered packet. A fresh
            # bead can displace an old crest even during a heavy spill.
            var phase:=wave.z/(.42+.59*wave.w)
            var energy:=wave.w*(1.-smoothstep(.29,1.,phase))/(1.+phase*1.67)
            if energy<weight:
                weakest=i
                weight=energy
    if waves.size()<CAPACITY:waves.append(source)
    elif weakest>=0:waves[weakest]=source
    else:return false
    return true


func _on_debris(kind:String,at:Vector3,energy:float) -> void:
    # A loose stone emits both cues. A block released from the wall emits
    # just "rock", at its own Jolt contact.
    if kind!="concrete" and kind!="rock":return
    var tick:=Engine.get_physics_frames()
    if debris_tick==tick and at==last_debris:return
    last_debris=at
    debris_tick=tick
    if ripple_at(at,.31+.82*smoothstep(.57,5.6,energy)):
        collisions+=1
        if energy>1.3:ejecta.eject(at,Vector3.ZERO,.38+.53*smoothstep(1.3,5.6,energy),7)


func shot(at:Vector3,direction:Vector3,energy:float) -> bool:
    if not active:return false
    var depth:=depth_at(at)
    if depth<.012:return false
    # A saturated ring buffer must not turn a wet impact into dry dust.
    var load:=sqrt(energy)
    var fill:=smoothstep(.0,.109,depth)
    var lift:=clampf((.79+.68*load)*(.58+.42*fill),.48,1.98)
    _packet(at,(.87+.34*load)*(.74+.26*fill))
    ejecta.eject(at,direction.slide(Vector3.UP)*(.46*load),lift,roundi(12.+22.*lift),true)
    audio.spatial_cue("splash",at,-9.6+2.6*load,1.23-.13*load,&"Water")
    wet_hits+=1
    return true


func fragment_landed(kind:String,at:Vector3,speed:float) -> void:
    var scale_:=.39 if kind=="Stone" else .23 if kind=="Case" else .31
    if ripple_at(at,.21+scale_*smoothstep(.72,5.6,speed)):fragment_hits+=1


func _placed(index:int,at:Vector3,pipe:bool) -> void:
    if pipe or hunter.dead or hunter.passive or not hunter.contacts.initialized:return
    if last_slam.get(index,-1)==Engine.get_physics_frames():return
    var arm:Arm=hunter.contacts.arms[index]
    if not arm or not arm.planted() or arm.hold.deck or arm.hold.brace_wall:return
    if not arm.grounded() and not arm.hold.brace_floor:return
    if not floors.has(arm.hold.rid) or arm.hold.normal.y<.84:return
    # At t=1 the transfer's smoothstep has no slope. The normal component
    # of its sine arc still closes at pi * height / transfer time.
    var down:=PI*maxf(.0,arm.arc.dot(arm.hold.normal))/maxf(.04,arm.duration)
    var motion:Vector3=hunter.motor.velocity.slide(arm.hold.normal)
    var effort:=.226*down+.097*motion.length()
    # The first purchase after a leap has very little arc left.
    effort+=1.46*hunter.assault.landing_shock
    var power:=clampf(effort,.36,1.57)*minf(1.,arm.palm_size/.205)
    _strike(index,at,power,arm.palm_size,motion*.103)


func _slammed(index:int,at:Vector3,normal:Vector3,v:Vector3,rid:RID) -> void:
    # A successful hammer hit calls _plant immediately afterwards.
    last_slam[index]=Engine.get_physics_frames()
    if not floors.has(rid) or normal.y<.84 or hunter.dead or hunter.passive:return
    var arm:Arm=hunter.contacts.arms[index]
    if not arm:return
    var power:=clampf(-v.dot(normal)*.144,.47,1.88)
    _strike(index,at,power,arm.palm_size,v.slide(normal).limit_length(4.)*.126)


func _landed(at:Vector3,speed:float) -> void:
    if hunter.passive:return
    # The trunk's landing precedes the two palm placements. Check the
    # actual load-bearing object below it, including movable props.
    var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.43,at+Vector3.DOWN*.12,1|2|64|128|256)
    ray.hit_from_inside=true
    var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
    if not hit or not floors.has(hit.rid) or hit.normal.y<.84:return
    if grate_at(hit.position):
        # A torso is wider than the central channel. Test the load-bearing
        # side of the chest as well, never the metal itself.
        var side:=hunter.global_basis.x.slide(Vector3.UP).normalized()
        var offset:=side*(.244 if hunter.balance.tilt>.0 else -.244)
        ray.from+=offset
        ray.to+=offset
        hit=get_world_3d().direct_space_state.intersect_ray(ray)
        if not hit or not floors.has(hit.rid) or hit.normal.y<.84:return
    var motion:Vector3=hunter.motor.velocity.slide(Vector3.UP)
    _strike(-1,hit.position,clampf(speed*.81,.61,1.86),.332,motion*.141)


func _strike(index:int,at:Vector3,power:float,radius:float,drift:Vector3) -> void:
    var depth:=depth_at(at)
    if depth<=-.5:return
    var wet:=depth>=.012
    if wet:
        var fill:=smoothstep(.0,.121,depth)
        var lift:=(.677+.68*power)*(.835+.165*fill)
        _packet(at,.59+.72*power)
        ejecta.eject(at,drift,lift,roundi(27.+33.*power),true,radius)
        audio.spatial_cue("splash",at,-17.8+4.16*power+1.5*fill,1.11-.166*power,&"Water")
    else:
        dust.kick(at,drift,power,radius)
    ground_impact.emit(index,at,wet,power)


# Follow only the live end effectors. A raised palm, a claw pinning a board
# and a limb removed from the contact solver cannot displace the floor film.
func _claws() -> void:
    if not hunter.is_physics_processing() or not hunter.contacts.initialized:
        planted.clear()
        return
    var current:Dictionary[int,Vector3]={}
    for arm in hunter.contacts.arms:
        if not arm or not arm.grounded() or not floors.has(arm.hold.rid):continue
        for finger in arm.fingers:
            if not finger or not finger.surface or not finger.locked or finger.normal.y<.84:continue
            var tip:Vector3=finger.tip
            if tip.y>.034:continue
            tip.y-=finger.support(finger.last_terminal.transposed()*Vector3.DOWN)
            if tip.y>.011 or tip.y<-.018:continue
            var id:int=finger.get_instance_id()
            var landing:=not planted.has(id)
            if not landing and planted[id].distance_squared_to(tip)<.0036:
                current[id]=planted[id]
                continue
            current[id]=tip
            var pressure:=.46+.218*clampf(arm.load,.0,1.)+.101*smoothstep(.2,2.,hunter.motor.velocity.length())
            var size:=pressure if landing else .294
            if ripple_at(tip,size):
                claw_hits+=1
                if landing and arm.placements>1 and not hunter.passive and not hunter.dead:
                    var out:Vector3=(tip-arm.hold.point).slide(Vector3.UP).normalized()
                    var kick:=.53+.136*minf(4.,hunter.motor.velocity.length())
                    ejecta.eject(tip,out*kick,kick,5,false,.048)
    planted=current


# BloodField reports pairs of position and (normal speed, ml, collider).
# Keep the strongest physical contact in each patch. A centroid between
# two splashes might itself lie on a dry stone.
func spray(events:PackedVector3Array) -> void:
    if not active:return
    for i in bed.wet_hits(events,floor_ids,water_level,turn,drain_end):
        var momentum:=events[i+1].x*events[i+1].y
        if _packet(events[i],.25+.41*smoothstep(.5,11.,momentum)):splashes+=1


func _physics_process(dt:float) -> void:
    for i in range(waves.size()-1,-1,-1):
        var wave:=waves[i]
        wave.z+=dt
        if wave.z>=.42+.59*wave.w:waves.remove_at(i)
        else:waves[i]=wave
    ejecta.advance(dt)
    dust.advance(dt)
    _claws()
    if step_index==player.feet.count:return
    step_index=player.feet.count
    var weight:float=player.feet.weight
    if ripple_at(player.feet.contact,.32+.458*weight):
        wet_steps+=1
        audio.spatial_cue("slosh",player.feet.contact,-20.4+3.1*weight,1.08-.092*weight,&"Water")
        ejecta.eject(player.feet.contact,player.velocity.slide(Vector3.UP)*.061,.31+.238*weight,6)


func _process(_dt:float) -> void:
    var lag:=(1.-Engine.get_physics_interpolation_fraction())/Engine.physics_ticks_per_second
    ejecta.draw(lag)
    dust.draw(lag)
    if waves.is_empty() and previous_count==0:return
    # The scene root localises this material in its _ready, after ours.
    var slab:=ground.material_override as ShaderMaterial
    if waves.size()!=previous_count:
        previous_count=waves.size()
        slab.set_shader_parameter("wave_count",previous_count)
    if waves.is_empty():return
    var samples:=waves.duplicate()
    for i in samples.size():samples[i].z=maxf(.0,samples[i].z-lag)
    samples.resize(CAPACITY)
    slab.set_shader_parameter("waves",samples)
