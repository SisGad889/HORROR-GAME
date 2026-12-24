extends SceneTree
## Deterministic tracking pass. Only the camera and button presses are
## directed. All rounds leave through the same Weapons.fired path as play.
const GALLERY=preload("res://combat/Gallery.tscn")
var window:=0
var count:=0
var area:=.0
var ejected:=0
var real_hits:=0
var frames:=[72,108,121,176,191,209,309,380,454,498,560]
var targets:=[
    Vector3(-.14,1.806,1.322),Vector3(-.398,1.351,1.239),Vector3(-.28,1.348,1.181),
    Vector3(.375,1.351,1.264),Vector3(.302,1.43,1.276),Vector3(.289,1.589,1.319),
    Vector3(.378,1.854,1.264),Vector3(.289,1.604,1.357),Vector3(.209,1.87,1.254),
    Vector3(.374,1.416,1.329),Vector3(.141,1.459,1.322)]


func _event(report:Dictionary) -> void:
    count+=1
    if report.wounds.is_empty():
        print("Miss ",window," ",report.get("surface","empty"))
        return
    real_hits+=1
    var w:Dictionary=report.wounds[0]
    area+=w.torn_area
    ejected+=w.chunks.size()
    print("Shot ",window," slot ",report.slot," zone ",w.zone," position ",w.rest," area ",snappedf(w.torn_area,.001)," pieces ",w.chunks.size())


func _initialize() -> void:
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var rig=lab.get_node("Weapons")
    var combat=lab.get_node("Ballistics")
    var d=lab.get_node("Trauma")
    var a=lab.get_node("Acoustics")
    combat.resolved.connect(_event)
    rig.reseed(1934)
    h.frenzy.next_spit=22.
    h.frenzy.next_roar=2.1
    h.frenzy.double_chance=1.
    h.frenzy.next_burst=29.
    h.rush.next_rush=19.
    h.assault.next_grab=19.
    h.assault.next_jump=19.
    p.set_physics_process(false)
    p.set_lamp(true)
    var eye:Camera3D=p.camera
    var focus:=Vector3.ZERO
    var index:=0
    var yaw:=Basis.IDENTITY
    var max_step:=.0
    var previous:=Vector3.ZERO
    for i in 644:
        await physics_frame
        window=i
        var age:=i/60.
        var depth:=4.58-.945*smoothstep(.12,3.8,age)+.21*smoothstep(4.9,9.76,age)
        p.position=Vector3(sin(age*1.63)*.173,.0,minf(8.884,h.position.z+depth))
        p.phase=age*7.37
        p.speed_fraction=.549
        eye.position=Vector3(.019*sin(p.phase),1.465+.016*cos(2.*p.phase),.0)
        var mat:Transform3D=h.pose.frames[h.pose.ids[&"Skull"]]
        var local:Vector3=h.to_local(mat*Vector3(.048,1.518,1.112))
        if i>11:max_step=maxf(max_step,local.distance_to(previous))
        previous=local
        if index+1<targets.size() and i>frames[index]+5:index+=1
        var aim:Vector3=mat*targets[index]
        if i<4:focus=aim
        focus=focus.lerp(aim,.238)
        var to:=Basis.looking_at(focus-eye.global_position,Vector3.UP)
        yaw=yaw.slerp(to,.39 if i>4 else 1.)
        eye.global_basis=yaw*Basis.from_euler(Vector3(rig._last_kick.x,rig._last_kick.y,.006*sin(p.phase)+rig.motion.roll))
        if i==139:rig.brace(true)
        if i==154:rig.sight(true)
        if i==221:rig.sight(false)
        if i==247:rig.select(2)
        if i==337:rig.sight(true)
        if i==407:rig.sight(false)
        if i==526:rig.brace(false)
        if i in frames:
            rig.squeeze(true)
            rig.squeeze(false)
        if i%120==0:print("Tracking ",i," ",h.position," to ",p.position)
    print("Volleys ",count," impacts ",real_hits," pieces ",ejected," area ",area," flash ",combat.powder.detonations," ejections ml ",d.blood_ml," decals ",d.paint.walls," skin ",d.paint.skin_marks," skull delta ",max_step)
    h.set_physics_process(false)
    p.set_physics_process(false)
    await a.stop_and_drain()
    for i in 12:await physics_frame
    var pass_=count==frames.size() and real_hits>=8 and ejected>=6 and d.paint.walls>5
    lab.free()
    quit(0 if pass_ else 1)

