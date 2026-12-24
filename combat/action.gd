extends RefCounted
## The shared hand coordinate system is fixed while parts turn about the
## actual pins, including the compound yoke/cylinder/cartridge transform.
const Arms=preload("res://combat/arms.gd")
const WheelHands=preload("res://combat/view/wheel_hands.gd")
const Magazine=preload("res://combat/view/magazine.gd")
const ReloadPace=preload("res://combat/view/reload_pace.gd")
const Loader=preload("res://combat/speed_loader.gd")
const CAPACITY:=[12,0,6]
const PERIOD:=[.116,0.,.333]
const WHEEL_END:=2.05
const AXLE:=Vector3(0.,.00857,-.05487134)
const HINGE:=Vector3(-.00344676,-.01995323,-.09741871)
const DRUM_STEP:=TAU/6.
const Guide=preload("res://combat/carrier.gd")
const SLIDE_TRAVEL:=Guide.SLIDE_TRAVEL
var carrier:Guide

var rounds:=PackedInt32Array(CAPACITY)
var loadout:Node
var _incoming:=0
var arms:Arms
var events:Node
var fragments:Node
var slide:Node3D
var magazine:MeshInstance3D
var box:=Magazine.new()
var crane:Node3D
var cylinder:Node3D
var extractor:Node3D
var lever:Node3D
var cartridges:Array[MeshInstance3D]=[]
var speed_loader:Loader
var triggers:Array[Node3D]=[]
var hammers:Array[Node3D]=[]
var trigger:=.0
var age:=1.
var dry:=false
var spent:=false
var fired_chambers:=0
var chamber:=0
var loading:=false
# Sampled seconds in the clip, shared by both hands and the mechanism.
var load_time:=.0
var previous:=.0
var handling:=.0
var reload_key:="Reload_easy"
# Game seconds for this particular reload, excluding pause.
var load_duration:=.0
var load_elapsed:=.0
var load_effort:=.0
var pace:=ReloadPace.new()
var locked:=false
var random:=RandomNumberGenerator.new()


func setup(stage:Node,pair:Arms) -> void:
    events=stage.get_node("Events")
    fragments=stage.get_node("Trauma").pieces
    attach(pair)


func attach(pair:Arms) -> void:
    arms=pair
    slide=arms.models[0].get_node("Slide")
    magazine=arms.models[0].get_node("Magazine")
    box.setup(magazine.mesh)
    crane=arms.models[2].get_node("Crane")
    cylinder=arms.models[2].get_node("Cylinder")
    extractor=arms.models[2].get_node("Extractor")
    lever=arms.models[2].get_node("Latch")
    for j in 6:
        cartridges.append(arms.models[2].get_node("Round%d"%j))
    speed_loader=Loader.new(cartridges,arms.steel if arms.displaying else null)
    arms.models[2].add_child(speed_loader)
    for model in arms.models:
        triggers.append(model.get_node_or_null("Trigger"))
        hammers.append(model.get_node_or_null("Hammer"))


static func pivot(axis:Vector3,angle:float,pin:Vector3) -> Transform3D:
    var basis:=Basis(axis,angle)
    return Transform3D(basis,pin-basis*pin)


func can_cycle(id:int) -> bool:
    return (id==0 or id==2) and not loading and age+.00001>=PERIOD[id]


func _ports(count:int) -> int:
    var mask:=0
    for i in count:mask|=1<<((chamber+i)%6)
    return mask


func show_rounds(id:int) -> void:
    if not loadout:return
    if id==0:
        magazine.mesh=box.payload(rounds[0])
    elif id==2:
        var occupied:=_ports(rounds[2])|fired_chambers
        for i in 6:cartridges[i].visible=bool(occupied&(1<<i))


func pull(id:int,at:Vector3) -> bool:
    if loadout and (id!=loadout.slot or not loadout.owns(id) or loading):return false
    age=.0
    trigger=1.
    _lockwork(id,.0 if not locked or id==2 else .8)
    dry=rounds[id]==0
    if dry:
        events.emit_at("dry",at)
        return false
    if loadout:
        if not loadout.spend_round(id):return false
    else:rounds[id]-=1
    if id==2:
        fired_chambers|=1<<chamber
        events.emit_at("magnum",at)
        events.after(.175,"ratchet",at,-.83)
    else:
        spent=true
        locked=rounds[0]==0
        if rounds[0]<Magazine.SHOWN:magazine.mesh=box.payload(rounds[0])
        events.emit_at("discharge",at)
        events.after(.044,"lock" if locked else "cycle",at)
    return true


func reload(id:int,fatigue:=.0,movement:=.0,stress:=.0) -> void:
    if (id!=0 and id!=2) or loading or rounds[id]==CAPACITY[id]:return
    if loadout:
        _incoming=loadout.begin_reload(id)
        if _incoming<=0:return
    loading=true
    reload_key="Reload_full" if locked or rounds[0]==0 else "Reload_easy"
    load_elapsed=.0
    load_effort=clampf(.46*fatigue+.32*movement+.36*stress,.0,1.)
    var end:=WHEEL_END if id==2 else Arms.LIB.duration(reload_key)
    pace.start(end,id==2,reload_key=="Reload_full",load_effort,random)
    load_duration=pace.duration
    previous=.0
    load_time=.0


func advance(dt:float,id:int,held:bool) -> void:
    if id<0 or id==1:return
    var before:=age
    age+=dt
    if id==2 and before<.271 and age>=.271:chamber=(chamber+1)%6
    var down:=not loading and (held or age<.042)
    trigger=move_toward(trigger,1. if down else .0,dt*22.)
    if not loading:
        trigger=arms.squeeze(id,trigger,age)
        return
    previous=load_time
    load_elapsed=minf(load_elapsed+dt,load_duration)
    load_time=pace.sample(load_elapsed)
    handling=smoothstep(.0,.30,load_time)*smoothstep(.0,.29,pace.source_end-load_time)
    loading=load_elapsed<load_duration
    if not loading:
        load_effort=.0
        if loadout:
            # A large fixed step can cross the insertion key and the end
            # of the clip at once. seat() consumes a reservation only once.
            loadout.seat(id)
            show_rounds(id)
            if id==0:
                locked=false
                carrier.caught=false
                magazine.show()
            else:
                speed_loader.hide()


func reload_pose(id:int) -> Transform3D:
    if id==0:
        return Transform3D(Basis.from_euler(Vector3(.026,.05,-.08)),Vector3(.076,.036,-.456))
    var dump:=smoothstep(.34,.635,load_time)*(1.-smoothstep(.82,1.14,load_time))
    var tilt:=Vector3(.108,.519,.487).lerp(Vector3(.847,.555,-.47),dump)
    return Transform3D(Basis.from_euler(tilt),Vector3(.074,-.028,-.51)+Vector3(.026,.008,.039)*dump)


func drive(id:int,pose:Transform3D) -> void:
    if id==1:return
    var model:=arms.models[id]
    if id==0:
        if spent and carrier.peak_slide>=SLIDE_TRAVEL*.78:
            spent=false
            var point:=model.global_transform*Vector3(.017,.006,-.049)
            var velocity:=Vector3(random.randf_range(1.63,2.44),random.randf_range(.851,1.46),.454)
            _eject(point,model.global_basis,velocity)
        slide.position.z=carrier.slide
        if loading:
            _magazine()
        else:
            magazine.transform=Transform3D.IDENTITY
        _lockwork(id,.0)
    else:
        var turn:=float(chamber)
        if age<.271:turn+=smoothstep(.103,.271,age)
        var cock:=smoothstep(.085,.254,age)
        if rounds[2]==0:cock=.0
        if loading:
            _revolver(pose,turn)
            cock=cock*(1.-smoothstep(.08,.27,load_time))+smoothstep(1.682,1.844,load_time)
        else:
            _drum(turn,.0,Vector3.ZERO)
        _lockwork(id,.814*cock)


func _lockwork(id:int,cock:float) -> void:
    if id==0:
        triggers[0].transform=pivot(Vector3.RIGHT,-.18*trigger,Vector3(-.0004,-.034,-.1021))
        return
    triggers[id].transform=pivot(Vector3.RIGHT,-.12*trigger,Vector3(.0,-.021755,-.044536))
    hammers[id].transform=pivot(Vector3.RIGHT,cock,Vector3(.0,.002132,-.004387))


func _at(t:float) -> bool:
    return previous<t and load_time>=t


func _magazine() -> void:
    # Contact markers share the 60 Hz authoring timeline with the left
    # wrist, magazine and slide. A partial reload never opens the action.
    var drift:=pace.correction(load_time,arms.hold[2].origin)
    Magazine.align(arms.hold,load_time*60.,reload_key=="Reload_full",drift)
    magazine.transform=arms.hold[2] if load_time<66./60. else Transform3D.IDENTITY
    box.apply(magazine,fragments,rounds[0],previous,load_time,load_elapsed,_incoming if loadout else -1)
    if _at(16./60.):events.emit_at("magout",magazine.global_position)
    if _at(Magazine.OUT) and not loadout:rounds[0]=0
    if _at(34./60.):_pouch(0)
    if _at(pace.mag_sound):events.emit_at("magin",magazine.global_position)
    if _at(66./60.):
        if loadout:loadout.seat(0)
        else:rounds[0]=CAPACITY[0]
    if reload_key=="Reload_full":
        slide.position.z=clampf(arms.hold[1].origin.z/.05,.0,1.)*SLIDE_TRAVEL
        if _at(79./60.):events.emit_at("cycle",slide.global_position)
        if _at(80./60.):
            carrier.caught=false
            locked=false


func _pouch(id:int) -> void:
    events.emit_at("sheath",arms.models[id].to_global(arms.hold[28].origin),-4.9,.881)


func _drum(turn:float,opening:float,extract:Vector3) -> void:
    crane.transform=pivot(Vector3.BACK,2.033*opening,HINGE).translated(Vector3.LEFT*.006*opening)
    cylinder.transform=crane.transform*pivot(Vector3.BACK,turn*DRUM_STEP,AXLE)
    var pull:=smoothstep(.621,.742,load_time)*(1.-smoothstep(.756,.926,load_time)) if loading else .0
    extractor.transform=cylinder.transform.translated(Vector3.BACK*(pull*.0071))
    lever.position.z=.00319*smoothstep(.252,.291,load_time)*(1.-smoothstep(.326,.492,load_time)) if loading else .0
    for part in cartridges:
        part.transform=cylinder.transform.translated(extract)


func _revolver(pose:Transform3D,turn:float) -> void:
    var t:=load_time
    var swing:=smoothstep(.288,.524,t)*(1.-smoothstep(1.542,1.743,t))
    var ejection:=smoothstep(.621,.742,t)
    var insert:=smoothstep(1.219,1.426,t)
    var approach:=smoothstep(.965,1.226,t)
    var gap:=Vector3(-.167,-.326,.048)*(1.-approach)
    gap.x-=.066*(4.*approach*(1.-approach))
    var lift:=Vector3.BACK*(.057*(1.-insert))+pose.basis.inverse()*gap
    var extract:=Vector3.BACK*.041*ejection if t<.964 else lift
    _drum(turn,swing,extract)
    # On a partial reload, keep unspent rounds in their original chambers.
    # The loader brings only enough cartridges to fill the available ports.
    var retained:=_ports(rounds[2]) if loadout else 0
    if retained:
        for i in 6:
            if retained&(1<<i):cartridges[i].transform=cylinder.transform
    var face:=cylinder.transform*Loader.FACE
    var travel:=lift+Vector3(-.012,-.006,.021)*smoothstep(1.423,1.464,t)
    WheelHands.apply_reload(t,arms.hold,face,travel,ejection)
    var drift:=pace.correction(t,face+travel)
    if drift!=Transform3D.IDENTITY:
        arms.hold[28]=drift*arms.hold[28]
        if t>=.965:
            for i in 6:
                if not retained&(1<<i):cartridges[i].transform=drift*cartridges[i].transform
    if speed_loader and t>=.965 and previous<1.446:
        speed_loader.transform=drift*Transform3D(cylinder.basis,face+travel)
        if _at(.965):
            speed_loader.show()
            speed_loader.reset_physics_interpolation()
        if _at(1.446):speed_loader.drop(fragments)
    var center:=cylinder.global_transform*AXLE
    if _at(.288):events.emit_at("unlock",center)
    if _at(.741):
        events.emit_at("empty",center)
        for i in 6:
            if loadout and not fired_chambers&(1<<i):continue
            var port:=cartridges[i]
            var base:=port.get_aabb().get_center()
            var kick:=Vector3(random.randf_range(-.37,.37),random.randf_range(-.26,.26),random.randf_range(.81,1.53))
            var live:=(fired_chambers & (1<<i))==0
            _eject(port.global_transform*base,port.global_basis,kick,port.mesh if live else null,true)
            port.hide()
        if not loadout:rounds[2]=0
        fired_chambers=0
    if _at(.953):_pouch(2)
    if _at(.965):
        var fill:=_ports(_incoming) if loadout else 63
        for i in 6:
            if fill&(1<<i):
                cartridges[i].show()
                cartridges[i].reset_physics_interpolation()
    if _at(1.423):
        if loadout:loadout.seat(2)
        else:rounds[2]=CAPACITY[2]
        events.emit_at("loadsix",center)
    if _at(1.724):events.emit_at("close",center)
    if _at(1.805):events.emit_at("ratchet",center,-2.14)


func _eject(point:Vector3,axis:Basis,velocity:Vector3,live:Mesh=null,heavy:=false) -> void:
    # Live rounds from a partial reload retain their original mesh. Its
    # origin is the gun, so shift its vertices back over the Jolt shape.
    var scale_:=Vector3(1.27,1.27,2.12) if heavy and not live else Vector3.ONE
    var shape:=BoxShape3D.new()
    shape.size=live.get_aabb().size if live else Vector3(.009,.009,.019)*scale_
    shape.margin=.0005
    axis=axis.orthonormalized()
    var shell:RigidBody3D=fragments._launch("Case",point,axis*velocity,.016 if live else .006,
        live if live else arms.case_mesh,(arms.live_round if live else arms.steel) if arms.displaying else null,shape,scale_)
    shell.global_basis=axis
    var visual:=shell.get_child(1) as MeshInstance3D
    visual.layers=2
    if live:visual.position=-live.get_aabb().get_center()
    shell.reset_physics_interpolation()
