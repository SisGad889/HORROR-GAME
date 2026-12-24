extends Node
## Filaments follow exactly the same four bone weights as their anchors on
## the gum mesh. Broken strands retract, and detached beads keep momentum.

const Pose = preload("res://creature/pose.gd")
const Query = preload("res://creature/solid_queries.gd")
const SEGMENTS := 10
const SIDES := 6
const G := Vector3.DOWN*9.81
const MAX_DROPS := 384

@export_group("Mucus")
@export_range(.4,2.,.01) var thread_thickness := 1.
@export_range(1.01,2.1,.01) var fracture_stretch := 1.52
@export_range(.12,1.,.01) var viscosity := .946
@export_range(.3,2.6,.01) var drip_rate := 1.
@export_range(1,8) var constraint_passes := 4
@export_range(.045,.31,.005) var recoil_time := .158

@export_group("Breath spray")
@export_range(0.,260.,1.) var spray_rate:=168.
@export_range(.01,2.,.01) var spray_speed:=1.
@onready var frenzy: Node=$"../Frenzy"
@onready var water: Node=get_node_or_null("../../Water")

class Anchor:
    var bind: Vector3
    var bones := PackedInt32Array()
    var weight := PackedFloat32Array()

    func _init(pin: Array,pose: Pose) -> void:
        bind=Vector3(pin[0][0],pin[0][1],pin[0][2])
        for i in 4:
            if pin[2][i]>.0000001:
                bones.append(pose.ids[pin[1][i]])
                weight.append(pin[2][i])

    func world(pose: Pose) -> Vector3:
        var p:=Vector3.ZERO
        for i in bones.size():
            p+=(pose.frames[bones[i]]*bind)*weight[i]
        return p

class Filament:
    var top: Anchor
    var bottom: Anchor
    var radius: float
    var rest: float
    var threshold: float
    var reserve: float
    var slack: float
    var travel: float
    var fatigue:=.0
    var active := false
    var timer := .0
    var age := .0
    var span := .0
    var p := PackedVector3Array()
    var old := PackedVector3Array()
    var previous := PackedVector3Array()
    var drawn := PackedVector3Array()
    var bead := .0
    var broken_at := -1
    var recoil := .0
    var drainage := 1.

var strands: Array[Filament] = []
var drops: Array[SalivaDrop] = []
var thread_mesh := ArrayMesh.new()
var filaments := SalivaFilaments.new()
var drop_mesh := MultiMesh.new()
var film := ShaderMaterial.new()
var solid := Query.new()
var spray_due:=.0
var sprayed:=0
var spraying:=false
var bite_mist:=.0
var snaps:=0
var air:=Vector3.ZERO
var jaw_speed:=.0
var old_angle:=.0
var previous_lips:=Vector3.INF
var mist:=RandomNumberGenerator.new()
var random := RandomNumberGenerator.new()
var ring := PackedVector2Array()
var has_display := false
var breaks := 0
var drips := 0
var landings := 0
var intact := 0
var max_stretch := .0
signal landed(point: Vector3,radius: float)


func _ready() -> void:
    # A bead intercepted by loose timber or a drum never reaches the pool.
    solid.ray.collision_mask=1|2|64|128
    $"../Behavior".teeth_closed.connect(_snap)
    has_display=DisplayServer.get_name()!="headless"
    if not has_display:
        return
    film.shader=preload("res://shaders/fluid.gdshader")
    var ribbon:=MeshInstance3D.new()
    ribbon.mesh=thread_mesh
    _render_node(ribbon,"Threads")
    var bead:=SphereMesh.new()
    bead.radius=1.
    bead.height=2.
    bead.radial_segments=12
    bead.rings=7
    bead.material=film
    _create_batch(drop_mesh,bead,MAX_DROPS+24,"Beads")
    for j in SIDES+1:
        ring.append(Vector2.from_angle(j*TAU/SIDES))


func _render_node(instance: GeometryInstance3D,label: String) -> void:
    instance.name=label
    add_child(instance)
    instance.top_level=true
    instance.global_transform=Transform3D.IDENTITY
    instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF


func _create_batch(batch: MultiMesh,shape: Mesh,count: int,label: String) -> void:
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.use_custom_data=true
    batch.mesh=shape
    batch.instance_count=count
    batch.visible_instance_count=0
    var cloud:=MultiMeshInstance3D.new()
    cloud.multimesh=batch
    _render_node(cloud,label)


func reset(pose: Pose) -> void:
    strands.clear()
    drops.clear()
    random.seed=102572
    mist.seed=338083
    bite_mist=.0
    snaps=0
    old_angle=.0
    jaw_speed=.0
    air=Vector3.ZERO
    breaks=0
    drips=0
    landings=0
    max_stretch=.0
    sprayed=0
    spraying=false
    previous_lips=Vector3.INF
    spray_due=.0
    for data in pose.SPEC.data.pins:
        var line:=Filament.new()
        strands.append(line)
        line.top=Anchor.new(data[0],pose)
        line.radius=random.randf_range(.00256,.00466)
        line.drainage=random.randf_range(.72,1.28)
        if data.size()>1:
            line.bottom=Anchor.new(data[1],pose)
            line.rest=line.top.bind.distance_to(line.bottom.bind)*random.randf_range(.965,1.132)
            # Mucin at the gum feeds a few tough bridges through the first
            # opening. Thin films in the centre fracture much earlier.
            var tenacious:=strands.size() in [1,3,6,8,10,12,14,16]
            line.reserve=random.randf_range(.057,.097) if tenacious else random.randf_range(.026,.066)
            line.threshold=random.randf_range(1.235,1.411) if tenacious else random.randf_range(.804,1.061)
            if tenacious:line.radius*=1.23
            if strands.size() in [2,6,9]:line.timer=.067*strands.size()
        else:
            line.rest=random.randf_range(.088,.226)
            line.radius*=1.24
        line.p.resize(SEGMENTS+1)
        line.old.resize(SEGMENTS+1)
        line.previous.resize(SEGMENTS+1)
        line.drawn.resize(SEGMENTS+1)


# A filament attached to a separated crown cannot remain floating in its
# former socket. Detach the thread including the free beads in world space.
func disconnect_crown(pose:Pose,center:Vector3,fragment:PackedVector3Array) -> int:
    var count:=0
    for i in range(strands.size()-1,-1,-1):
        var strand:=strands[i]
        var top:=strand.top.world(pose)-center
        var bottom:=strand.bottom.world(pose)-center if strand.bottom else Vector3.INF
        var attached:=false
        for v in fragment:
            if minf(top.distance_squared_to(v),bottom.distance_squared_to(v))<.000324:
                attached=true
                break
        if not attached:continue
        if strand.active:
            for j in range(1,SEGMENTS,2):
                _spawn(strand.p[j],(strand.p[j]-strand.old[j])*60.,strand.radius*1.31)
            breaks+=1
        strands.remove_at(i)
        count+=1
    return count


func release_threads() -> void:
    for s in strands:
        if not s.active:continue
        for j in range(1,SEGMENTS,3):
            _spawn(s.p[j],(s.p[j]-s.old[j])*Engine.physics_ticks_per_second,s.radius*1.28)
        breaks+=1
    strands.clear()
    intact=0


func _spawn(p: Vector3,velocity: Vector3,r: float) -> void:
    if drops.size()>=MAX_DROPS:
        return
    var d:=SalivaDrop.new()
    var v:=velocity.limit_length(4.7)+Vector3(random.randfn(.0,.084),-.10,random.randfn(.0,.084))
    d.launch(p,v,r,false)
    drops.append(d)
    drips+=1


func _restart(s: Filament,a: Vector3,b: Vector3) -> void:
    s.active=true
    s.age=.0
    s.fatigue=.0
    s.slack=s.reserve*.36
    s.travel=a.distance_to(b)
    s.broken_at=-1
    s.recoil=.0
    s.bead=random.randf_range(.04,.77)
    for j in SEGMENTS+1:
        var p:=a.lerp(b,float(j)/SEGMENTS)
        s.p[j]=p
        s.old[j]=p
        s.previous[j]=p
        s.drawn[j]=p


func _retract(s: Filament,a: Vector3,b: Vector3,dt: float) -> void:
    # Each loose end keeps its own momentum. Surface tension shortens the
    # two disconnected pieces independently until only the drops remain.
    s.recoil+=dt*s.drainage/recoil_time
    if s.recoil>=1.:
        s.active=false
        return
    s.previous=s.p.duplicate()
    var arc:=s.rest/SEGMENTS*maxf(.023,(1.-s.recoil)*(1.-s.recoil))
    s.p[0]=a
    s.p[-1]=b
    for direction in [1,-1]:
        var start:=0 if direction>0 else SEGMENTS
        var through:=s.broken_at+1 if direction>0 else s.broken_at
        for i in range(start+direction,through,direction):
            var last:=s.p[i]
            var free:=last+(last-s.old[i])*.89+G*dt*dt
            var point:=s.p[i-direction]
            s.p[i]=point+(free-point).limit_length(arc)
            s.old[i]=last


func _simulate_thread(s: Filament,pose: Pose,dt: float) -> void:
    if not s.active:
        s.timer-=dt
        if s.timer>.0:return
    var a:=s.top.world(pose)
    var paired:=s.bottom!=null
    var b:=s.bottom.world(pose) if paired else a+Vector3.DOWN*s.rest*.26
    var gap:=a.distance_to(b)
    if s.active and s.broken_at>=0:
        _retract(s,a,b,dt)
        return
    if not s.active:
        if paired and gap>s.rest*minf(1.233,fracture_stretch*s.threshold*.919):
            return
        _restart(s,a,b)
    s.age+=dt
    s.bead+=dt*drip_rate*s.drainage*(.421 if paired else .883)
    s.span=gap/s.rest
    if not paired:
        s.span=clampf(pow(s.bead,2.),.11,1.)
    else:
        max_stretch=maxf(max_stretch,s.span)
    var limit:=fracture_stretch*s.threshold
    if paired:
        # Creep is cumulative under load. A closing jaw lets fluid pool
        # on the gum again, without recreating a web across an open mouth.
        var stress:=smoothstep(.72,1.,s.span/limit)
        s.fatigue=clampf(s.fatigue+dt*(stress*.279*s.drainage-.064),.0,.22)
    if paired and s.span>limit*(1.-s.fatigue):
        var i:=random.randi_range(2,SEGMENTS-2)
        _spawn(s.p[i],(s.p[i]-s.old[i])/dt,s.radius*1.96)
        _spawn(s.p[i+1],(s.p[i+1]-s.old[i+1])/dt,s.radius*1.24)
        s.broken_at=i
        s.recoil=.0
        s.timer=random.randf_range(.09,.51)
        breaks+=1
        return
    if not paired and s.bead>=1.:
        _spawn(s.p[-1],(s.p[-1]-s.old[-1])/dt,s.radius*1.95)
        s.active=false
        s.timer=random.randf_range(.038,.314)
        return
    if paired:
        intact+=1
        if s.bead>=1.:
            s.bead=.0
    # Surface tension contracts a slack strand between closing lips.
    var length:=s.rest*s.span
    if paired:
        var draw:=smoothstep(.84,limit,s.span)
        s.slack=lerpf(s.slack,s.reserve*(1.-.83*draw),1.-exp(-dt*(6.+5.*draw)))
        # Reservoirs absorb the unused length as the teeth close. A
        # stretched strand can pull, a slack strand cannot push sideways.
        length=gap+minf(s.slack,gap*.327)
    # Keep the last shape for visual interpolation. The native solver
    # updates both moving and historical nodes in one pass per strand.
    var tension:=.0
    var squeeze:=.0
    if paired:
        tension=.014+.082*smoothstep(.72,1.,s.span/limit)
        squeeze=smoothstep(.0,.072,s.travel-gap)
        s.travel=gap
    s.previous=s.p
    var state:=filaments.solve(s.p,s.old,a,b,paired,length/SEGMENTS,constraint_passes,
            air,s.drainage,viscosity,dt,.356+squeeze*.45,tension+squeeze*.078)
    s.p=state[0]
    s.old=state[1]


func ripple_at(p: Vector3, width: float) -> void:
    if water:water.ripple_at(p,width)


# A roar atomises the strands caught between the teeth. Use the same
# skinned attachment points as the mucus. A small string of droplets from
# one anchor shares an initial velocity before drag separates the beads.
func _snap(_point:Vector3,force:float) -> void:
    bite_mist=maxf(bite_mist,clampf(force,.4,1.2))


func _spray(pose: Pose,dt: float) -> void:
    var jaw:=pose.joint(pose.ids[&"LipInferior"])
    var lip:=pose.joint(pose.ids[&"LipSuperior"])
    var mouth:=lip.lerp(jaw,.48)
    var motion:=(mouth-previous_lips)/dt if previous_lips.is_finite() else Vector3.ZERO
    previous_lips=mouth
    var head:=pose.frames[pose.ids[&"Skull"]].basis
    var angle:float=get_parent().behavior.jaw_angle
    jaw_speed=lerpf(jaw_speed,(angle-old_angle)/dt,.56)
    old_angle=angle
    var breath:float=frenzy.roar_strength if frenzy.enabled else .0
    var intensity:=breath*smoothstep(-.046,.237,angle)
    var fresh:=intensity>.0 and not spraying
    var snap:=bite_mist
    bite_mist=.0
    if snap>.0:
        spray_due+=22.*snap
        snaps+=1
    var pressure:=breath*(12.+5.*sin(frenzy.phase))+snap*35.+absf(jaw_speed)*.86
    air=air.lerp(head.z*pressure-motion.limit_length(5.)*1.17,1.-exp(-dt*21.))
    spraying=intensity>.0 or snap>.0
    if not spraying or strands.is_empty():
        spray_due=.0
        return
    if fresh:spray_due+=19.
    var pulse:=1.+.39*sin(frenzy.phase)*sin(frenzy.phase)+.28*cos(frenzy.age*25.6)
    spray_due+=dt*spray_rate*intensity*pulse
    while spray_due>=1.:
        spray_due-=1.
        if drops.size()>=MAX_DROPS-14:continue
        var tether: Filament=strands[mist.randi_range(0,strands.size()-1)]
        if not tether.bottom and tether.top.bind.y<.9:continue
        var source:=tether.top.world(pose)
        if tether.bottom and mist.randf()<.53: source=tether.bottom.world(pose)
        var lateral:=clampf((source-mouth).dot(head.x)*2.1,-.74,.74)
        var spreading:=mist.randf_range(.34,.693)+snap*.31
        var axis:=head*Vector3(lateral+mist.randfn(.0,spreading),mist.randfn(.083,.287),1.).normalized()
        var speed:=mist.randf_range(2.94,6.65)*spray_speed
        var v:=motion.limit_length(3.)*.66+axis*speed
        var point:=source+head.z*.071+v*mist.randf_range(.0,dt)
        var heavy:=mist.randf()<.226
        var thickness:=mist.randf_range(.0075,.0133) if heavy else mist.randf_range(.0029,.0067)
        for k in (mist.randi_range(2,4) if heavy else 1):
            var bead:=SalivaDrop.new()
            bead.launch(point-axis*k*.014,v*(1.-k*.064),thickness/(1.+k*.52),true)
            drops.append(bead)
            sprayed+=1
            drips+=1


func _land(point: Vector3,normal: Vector3,collider: Object,radius: float) -> void:
    landings+=1
    if normal.y>.84 and collider.collision_layer&1:
        ripple_at(point,.268+radius*11.)
    landed.emit(point,radius)


func _drops(dt: float) -> void:
    if not drops.is_empty():
        filaments.advance(drops,solid.space,solid.ray,dt,_land)


func simulate(space: PhysicsDirectSpaceState3D,pose: Pose,dt: float) -> void:
    solid.space=space
    intact=0
    _drops(dt)
    if strands.is_empty():return
    _spray(pose,dt)
    for s in strands:
        _simulate_thread(s,pose,dt)


func _tube(s: Filament,alpha: float) -> void:
    var thickness:=s.radius*thread_thickness/sqrt(maxf(1.,s.span))
    thickness*=1.-smoothstep(.42,.99,s.recoil)
    var neck:=1.-.48*smoothstep(1.02,maxf(1.08,fracture_stretch*s.threshold),s.span) if s.bottom else 1.
    s.drawn=filaments.strand(s.previous,s.p,alpha,s.broken_at,ring,thickness,neck,s.age)


func _process(_dt: float) -> void:
    if not has_display:
        return
    var alpha:=Engine.get_physics_interpolation_fraction()
    for s in strands:
        if not s.active:continue
        _tube(s,alpha)
        if s.broken_at>=0:continue
        if not s.bottom:
            filaments.bead(s.drawn[-1],s.drawn[-1]-s.drawn[-2],s.radius*(1.+s.bead)*thread_thickness,1.36,false)
        else:
            var k:=clampi(floori(SEGMENTS*s.bead),0,SEGMENTS-1)
            var p:=s.drawn[k].lerp(s.drawn[k+1],fposmod(SEGMENTS*s.bead,1.))
            filaments.bead(p,s.drawn[k+1]-s.drawn[k],s.radius*1.59*thread_thickness,1.68,false)
    filaments.publish(thread_mesh,film)
    var lag:=(1.-alpha)/Engine.physics_ticks_per_second
    filaments.spray(drops,lag,thread_thickness)
    var buffer:=filaments.bead_buffer()
    var count:=buffer.size()>>4
    if count>drop_mesh.instance_count:drop_mesh.instance_count=nearest_po2(count)
    drop_mesh.visible_instance_count=count
    if count:
        buffer.resize(drop_mesh.instance_count*16)
        drop_mesh.buffer=buffer
