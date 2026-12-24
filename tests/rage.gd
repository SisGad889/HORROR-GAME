extends "res://tests/capture.gd"
## Same course and seed, with/without an injury. In the baseline and the
## wounded run the first retch is identical. The player runs when pressed.

var before:Dictionary
var after:Dictionary
var errors:=0
var count:=0
var plants:=0
var front:=0
var overflows:=0
var ramp:=0
var onset:=-1.
var now:=.0
var frames:=0
var jolts:=0


func check(good:bool,what:String) -> void:
    count+=1
    if not good:
        errors+=1
        print("FAIL ",what)


func plant(i:int,_at:Vector3,_pipe:bool) -> void:
    plants+=1
    if i<2:front+=1


func _spilled(_at:Vector3) -> void:
    overflows+=1


func _on_start(_at:Vector3) -> void:
    ramp+=1
    onset=now


func sprint(p:CharacterBody3D,h:CharacterBody3D) -> void:
    var s:=progress(p.position)
    var aim:Vector3=path(s+.485)-p.position
    aim.y=.0
    var distance:=p.position.distance_to(h.position)
    var cmd:=p.global_basis.transposed()*aim.normalized()
    p.test_sprint=distance<5.762
    var speed:=3.726 if p.test_sprint else 2.322
    var target:=clampf(2.26+(6.934-distance)*.909,.0,speed)
    target*=1.-smoothstep(17.671,18.55,p.position.x)
    p.test_input=Vector2(cmd.x,cmd.z)*target/speed
    var delta:=p.position-h.position
    var view:=atan2(delta.x,delta.z)
    p.rotation.y=lerp_angle(p.rotation.y,view,.22)


func run(hurt:bool,seed_value:int,narrow:bool) -> Dictionary:
    var lab:=SCENE.instantiate()
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    if narrow:
        h.transform=Transform3D(Basis(Vector3.UP,PI*.5),Vector3(7.43,0.,7.53))
        p.position=Vector3(16.,.02,7.53)
        p.rotation.y=PI*.5
    root.add_child(lab)
    h.layers.choose_encounter(seed_value)
    h.rage.armed=hurt
    h.contacts.placed.connect(plant)
    h.rage.started.connect(_on_start)
    h.blood.overflow.connect(_spilled)
    h.frenzy.next_spit=.121
    var active_time:=.0
    var speed_sum:=.0
    var straight:=.0
    var top:=.0
    var peak:=.0
    var roll:=.0
    var shakes:=.0
    var peak_change:=.0
    var prev:=Vector3.INF
    var traveled:=.0
    var timeline:=[]
    plants=0
    front=0
    overflows=0
    ramp=0
    onset=-1.
    for i in (780 if narrow else 2620):
        await physics_frame
        now=i/60.
        sprint(p,h)
        var at:Vector3=h.global_position
        var distance:=progress(at)
        if i%120==0:
            timeline.append("%.1f /%.1f"%[distance,h.motor.velocity.length()])
        if i>5 and prev.is_finite():peak_change=maxf(peak_change,prev.distance_to(h.behavior.skull_position))
        prev=h.behavior.skull_position
        if overflows==0:
            check(not h.rage.is_active,"no sprint during first heave")
        if i>60:
            active_time+=1./60.
            traveled=distance
            var speed:float=h.motor.velocity.length()
            if at.z<5. or (at.x>2.65 and at.x<5.72) or at.x>13.7:
                straight+=1./60.
                speed_sum+=speed/60.
            top=maxf(top,speed)
            peak=maxf(peak,absf(h.balance.tilt))
            roll+=h.balance.tilt*h.balance.tilt/60.
            shakes=maxf(shakes,p.tremor.length())
        if at.x>15.51:break
    var result:={"course":now,"reach":traveled,"straight":speed_sum/maxf(.01,straight),"peak":top,
        "max_roll":rad_to_deg(peak),"rms_roll":rad_to_deg(sqrt(roll/maxf(.001,active_time))),
        "hands":float(plants)/now,"feet":float(front)/now,"trip":h.rage.stumbles,
        "bumps":h.balance.knocks,"spits":h.frenzy.spits,"cries":h.frenzy.roars,
        "rush":h.rush.volleys,"tight":h.rush.narrow_volleys,"shake":shakes,"start":onset,
        "skull_delta":peak_change,"steps":timeline}
    print("RAGE_RUN ",seed_value," ",hurt," ",JSON.stringify(result))
    check(h.rage.is_active==hurt and overflows>0,"first spill latches precisely once")
    check(ramp==int(hurt),"no retriggering")
    check(at_end(h),"complete the course")
    check(peak_change<.195,"no teleport")
    if hurt:
        check(h.rage.level>.999,"full onset")
        check(shakes>.0001 and shakes<.105,"bounded camera response")
    h.set_physics_process(false)
    p.set_physics_process(false)
    await lab.get_node("Acoustics").stop_and_drain()
    lab.free()
    await process_frame
    return result


func at_end(h:Node3D) -> bool:
    return h.position.x>15.41


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    var seed_value:=415666
    if args.has("--seed"):seed_value=int(args[args.find("--seed")+1])
    if args.has("--narrow"):
        var room:=await run(true,seed_value,true)
        check(room.tight>=1,"bite rush under compression")
    else:
        if not args.has("--hot"):before=await run(false,seed_value,false)
        after=await run(true,seed_value,false)
        if before:
            check(after.straight>before.straight*1.25,"faster straight")
            check(after.course<before.course*.92 and after.course>before.course*.46,"effective pace")
            check(after.hands>before.hands*1.12,"faster hands")
            check(after.rms_roll>before.rms_roll*1.11,"unstable")
            check(after.trip>=1,"stumbled")
    print("RAGE checks=%d failures=%d"%[count,errors])
    quit(1 if errors>0 else 0)

