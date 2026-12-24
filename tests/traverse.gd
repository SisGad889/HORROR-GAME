extends SceneTree
## Recorded inputs on the normal player controller, with live steps and
## gun physics. The view tracks the corridor, never the projected hit.
const LAB=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const PRESS:=[153,162,171,180,189,198,429,438,447,456,465,474]
const PICTURES:=[34,58,77,85,91,99,106,110,121,126,133,141,148,151,154,158,168,173,184,
    195,202,213,225,249,267,287,304,327,353,372,386,401,423,432,441,459,469,482,504]
var fired:=0
var hits:=0
var stats:=PackedFloat32Array()
var frame:=0
var grip_error:=.0
var in_frame:=0
var visible:=0
var goal:=Basis.IDENTITY
var out:=""
var seed_:=67236


func record(_slot:int,_origin:Vector3,direction:Vector3,_muzzle:Transform3D,_energy:float) -> void:
    var angle:=rad_to_deg(direction.angle_to(-goal.z))
    stats.append(angle)
    print("Shot ",frame," displacement %.2f deg"%angle," ",goal.transposed()*direction)
    fired+=1


func input(p:CharacterBody3D,rig:Rig) -> void:
    var t:=frame/60.
    var forward:=1.-smoothstep(2.07,2.24,t)
    var retreat:=smoothstep(2.43,2.75,t)*(1.-smoothstep(3.43,3.98,t)*.53)
    retreat*=1.-smoothstep(6.93,7.17,t)
    var cross:=.54*sin(t*3.67+.55)*smoothstep(2.4,3.,t)
    cross+=.48*(1.-smoothstep(.0,.83,t))
    p.test_input=Vector2(cross,retreat-forward).limit_length(1.)
    p.test_sprint=frame>=64 and frame<132
    var yaw:=.296*(1.-smoothstep(.43,1.14,t))
    yaw+=.074*smoothstep(1.47,2.08,t)+.065*sin(t*2.15)-.029
    yaw-=.163*smoothstep(3.56,4.27,t)*(1.-smoothstep(5.1,5.78,t))
    yaw+=.073*smoothstep(6.09,6.53,t)
    var pitch:=-.109+.116*smoothstep(1.28,2.34,t)+.048*sin(2.02*t)
    pitch-=.107*smoothstep(3.37,4.1,t)*(1.-smoothstep(4.78,5.47,t))
    goal=Basis.from_euler(Vector3(pitch,yaw,.0))
    p.rotation.y=yaw
    p.camera.rotation.x=pitch+rig._last_kick.x
    if frame==130:rig.sight(true)
    if frame==205:rig.sight(false)
    if frame==218:rig.reload()
    if frame==330:rig.brace(true)
    if frame==405:rig.sight(true)
    if frame==490:rig.sight(false)
    if frame in PRESS:
        rig.squeeze(true)
        rig.squeeze(false)


func _initialize() -> void:
    await process_frame
    var lab:=LAB.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var rig:Rig=lab.get_node("Weapons")
    var args:=OS.get_cmdline_user_args()
    if args.has("--stills"):
        out="res://.work/move/"+args[args.find("--stills")+1]+"/"
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
    if args.has("--seed"):seed_=int(args[args.find("--seed")+1])
    rig.reseed(seed_)
    lab.get_node("Ballistics").resolved.connect(func(info:Dictionary):
        if not info.wounds.is_empty():hits+=1)
    rig.fired.connect(record)
    h.frenzy.next_spit=24.
    h.frenzy.next_roar=1.97
    h.frenzy.next_burst=29.
    h.rush.next_rush=19.
    h.assault.next_grab=19.
    h.assault.next_jump=19.
    p.position=Vector3(-.25,.04,5.13)
    p.set_lamp(true)
    h.position.z=-10.89
    for i in 560:
        await physics_frame
        frame=i
        input(p,rig)
        var gun:=rig.arms.models[0]
        if i>0:
            var point:Vector3=gun.transform*Vector3(.0,Rig.SIGHTS[0],.0)
            var screen:=.5+.5*point.y/(point.z*tan(deg_to_rad(p.camera.fov)*.5))
            if i>=40 and i<131:
                visible+=1
                if screen>.0 and screen<1.:in_frame+=1
            if i%30==0 or i in PICTURES:
                print("Tracking ",i," z %.2f/%.2f sight %.3f speed %.2f ADS %.2f reload %.3f "%[
                    p.position.z,h.position.z,screen,p.get_real_velocity().length(),rig.aim,rig.action.load_time])
            if rig.arms.handshake>.999:
                var grip:Vector3=gun.transform*rig.arms.hold[28].origin
                grip_error=maxf(grip_error,rig.arms.assisting.wrist.distance_to(grip))
            if out!="" and i in PICTURES:
                await RenderingServer.frame_post_draw
                root.get_texture().get_image().save_png(out+"v%03d.png"%i)
    h.set_physics_process(false)
    p.set_physics_process(false)
    await lab.get_node("Acoustics").stop_and_drain()
    for i in 12:await physics_frame
    print("Traverse ",fired," shots ",hits," hits, max support error %.4f mm, rear sight %d/%d"%[
        grip_error*1000.,in_frame,visible])
    lab.free()
    quit(0 if fired==PRESS.size() and grip_error<.001 and in_frame>.86*visible else 1)

