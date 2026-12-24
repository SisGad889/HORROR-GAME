extends SceneTree
## Shoot the same sequence twice. Set --paired for the second take.
## Movement, point of view before recoil, timestamps and seed are identical.
const GALLERY=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const PRESS:=[146,185,193,201,209,217,225,477,500,521,542]
var rig:Rig
var now:=0
var count:=0
var hits:=0
var total:=.0
var peak:=.0
var aim_basis:=Basis.IDENTITY
var pos:=Vector3.ZERO
var alignment:=0


func record(slot:int,origin:Vector3,direction:Vector3,muzzle:Transform3D,_energy:float) -> void:
    var angle:=rad_to_deg(direction.angle_to(-aim_basis.z))
    count+=1
    if slot==0 and now>155:
        total+=angle*angle
        peak=maxf(peak,angle)
    print("Trigger ",now," slot ",slot," angle ",snappedf(angle,.001)," direction ",direction,
        " behind ",snappedf(origin.distance_to(pos),.001)," error ",muzzle.origin.distance_to(origin))


func _impact(report:Dictionary) -> void:
    if not report.wounds.is_empty():hits+=1


func _move(t:float) -> Vector3:
    # Step into the corridor, plant both feet and start backing up.
    var x:=.177*sin(2.4*t)+.196*(1.-smoothstep(1.,2.,t))
    var z:=2.04-2.67*minf(1.12,t)
    var u:=maxf(.0,t-1.42)
    z+=1.46*(u-.21*(1.-exp(-u/.21)))
    return Vector3(x,.0,minf(z,8.61))


func _initialize() -> void:
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    rig=lab.get_node("Weapons")
    rig.reseed(1934)
    var a=lab.get_node("Acoustics")
    lab.get_node("Ballistics").resolved.connect(_impact)
    rig.fired.connect(record)
    var paired:=OS.get_cmdline_user_args().has("--paired")
    p.position=_move(.0)
    p.set_lamp(true)
    h.frenzy.next_spit=24.
    h.frenzy.next_roar=2.2
    h.frenzy.double_chance=1.
    h.frenzy.next_burst=29.
    h.rush.next_rush=19.
    h.assault.next_grab=19.
    h.assault.next_jump=19.
    var eye:Camera3D=p.camera
    var low:=.0
    var ready:=.0
    var wall:=.0
    for i in 629:
        await physics_frame
        now=i
        var t:=i/60.
        var travel:Vector3=(_move(t+.111)-p.position)/.111
        p.test_input=(Vector2(travel.x,travel.z)/p.walk_speed).limit_length(1.)
        var yaw:=.352*(1.-smoothstep(.59,1.135,t))+.019*sin(t*2.52)
        yaw+=.266*smoothstep(4.85,5.27,t)*(1.-smoothstep(5.33,5.79,t))
        var pitch:float=-.071+.108*smoothstep(.71,1.33,t)-.032*smoothstep(3.9,5.67,t)
        pitch+=.017*sin(t*3.94)
        aim_basis=Basis.from_euler(Vector3(pitch,yaw,.0))
        eye.rotation=Vector3(pitch+rig._last_kick.x,yaw+rig._last_kick.y,eye.rotation.z)
        pos=eye.global_position
        if i==1:rig.brace(paired)
        if i==59:rig.sight(true)
        if i==241:rig.sight(false)
        if i==261:rig.reload()
        if i==449:rig.select(2)
        if i==486:rig.sight(true)
        if i==576:rig.sight(false)
        if i in PRESS:
            rig.squeeze(true)
            rig.squeeze(false)
        if i>3 and i<165:
            var model:=rig.arms.models[0]
            var point:=model.global_transform*Vector3(.0,Rig.SIGHTS[0],.0)
            var screen:Vector2=eye.unproject_position(point)/eye.get_viewport().get_visible_rect().size
            print("Track ",i," ",screen," ",rig.aim," ",rig.motion.roll)
            if i>=40 and i<=61:low=maxf(low,screen.y)
            if i>=124 and i<=143:ready+=screen.y*.05
            if i>=66 and i<=98:wall=maxf(wall,absf(screen.x-.5))
        if i>=157 and i<=187 and rig.aim==1.:alignment+=1
    print("Handling pass paired ",paired," shots ",count," hits ",hits," rms degrees ",sqrt(total/6.),
        " peak ",peak," low ",low," sight ",ready," sweep ",wall)
    h.set_physics_process(false)
    p.set_physics_process(false)
    await a.stop_and_drain()
    for i in 12:await physics_frame
    var ok:=count==PRESS.size() and hits>=2 and alignment==31 and rig.paired==paired
    lab.free()
    quit(0 if ok else 1)

