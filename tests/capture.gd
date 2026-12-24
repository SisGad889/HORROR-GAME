extends SceneTree
## Video harness. The Player receives a direction in local input space each
## tick and must walk the route using its regular acceleration and collisions.
## No path, transform, command or animation is fed to the hunter.
const SCENE=preload("res://Main.tscn")
const TURN:=1.52
const CORNER:=7.5-TURN
const ARC:=PI*.5*TURN
var guided_speed:=.0
var previous_yaw:=.0
var closest:=20.
var farthest:=.0
var far_x:=.0
var pulses:=0

static func progress(p: Vector3) -> float:
    if p.x>=TURN: return CORNER+ARC+(p.x-TURN)
    if p.z<CORNER: return p.z
    return CORNER+TURN*atan2(p.z-CORNER,TURN-p.x)


static func path(s: float) -> Vector3:
    if s<CORNER: return Vector3(.0,.0,s)
    if s>=CORNER+ARC: return Vector3(s-CORNER-ARC+TURN,.0,7.5)
    var theta:=(s-CORNER)/TURN
    return Vector3(TURN*(1.-cos(theta)),.0,CORNER+TURN*sin(theta))


func drive(p,h,t: float) -> void:
    var eye: Vector3=p.global_position
    var back: Vector3=eye-h.global_position
    var d:=back.length()
    var enter:=smoothstep(5.96,6.45,t)
    var s:=progress(eye)
    var desired:=4.46-.61*smoothstep(13.,19.,s)
    var v: float=h.motor.velocity.length()
    var speed:=clampf(v+(desired-d)*1.03,.0,2.65)*enter
    if eye.x>17.61: speed*=1.-smoothstep(17.61,18.48,eye.x)
    guided_speed=move_toward(guided_speed,speed,.053)
    var aim: Vector3=path(s+.31)-eye
    aim.y=0.
    var input: Vector3=p.global_basis.transposed()*aim.normalized()*guided_speed/p.walk_speed
    p.test_input=Vector2(input.x,input.z)
    var desired_yaw:=atan2(back.x,back.z)+.018*sin(t*1.72)+.009*sin(t*2.15)
    var old_yaw: float=p.rotation.y
    p.rotation.y=lerp_angle(old_yaw,desired_yaw,.141)
    var tilt: float=atan2(-.221,d)+.019*sin(t*1.266)+.011*cos(t*2.34)
    p.camera.rotation.x=lerpf(p.camera.rotation.x,tilt,.154)
    p.last_motion=Vector2(old_yaw-p.rotation.y,(p.camera.rotation.x-tilt)*.1)
    closest=minf(closest,d)
    if enter>.998: farthest=maxf(farthest,d)
    far_x=maxf(far_x,h.position.x)


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    var stills:=args.has("--stills") and DisplayServer.get_name()!="headless"
    var steps:=150 if args.has("--short") else 2220
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    var sound=lab.get_node("Acoustics")
    if p.mouse_control:
        push_error("Use -- --test for deterministic input")
        quit(1)
        return
    var dir:="res://.work/capture/"
    if stills: DirAccess.make_dir_recursive_absolute(dir)
    var first_hit:=0
    var last_hit:=0
    for i in steps:
        await physics_frame
        var t:=i/60.
        if i==56 or i==89: p.set_lamp(not p.lamp_on)
        drive(p,h,t)
        if i%90==0 or h.behavior.hits>pulses:
            var delta: Vector3=p.position-h.position
            print("  %4d t%5.2f player %.2f %.2f hunter %.2f %.2f yaw %3d dist %.2f speed %.2f hits%d"%[i,t,p.position.x,p.position.z,h.position.x,h.position.z,rad_to_deg(h.rotation.y),delta.length(),h.motor.velocity.length(),h.behavior.hits])
            if h.behavior.hits>pulses:
                if pulses==0: first_hit=i
                last_hit=i
            pulses=h.behavior.hits
        if stills and i in [3,20,69,117,185,221,248,260,271,309,332,349,358,366,373,389,401,419,486,611,662,678,701,722,759,782,807,846,938,1020,1079,1129,1162,1232,1280,1346,1400,1490,1560,1634,1711,1801,1870,1903,1918,1933,1951,1980,2037]:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(dir+"camera_%04d.png"%i)
        if i>1930 and last_hit>1800 and i>last_hit+76:
            break
    print("Capture x=%.2f min distance %.2f, max retreat %.2f, hits %d at ticks %d..%d, sound events %d"%[far_x,closest,farthest,pulses,first_hit,last_hit,sound.event_count])
    var passed: bool=steps<500 or (far_x>15.8 and pulses>=2 and first_hit<550 and last_hit>1700)
    if args.has("--audio-test"):
        sound.silence()
        h.set_physics_process(false)
        p.set_physics_process(false)
        for i in 12: await physics_frame
    lab.free()
    quit(0 if passed else 1)
