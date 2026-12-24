extends "res://tests/capture.gd"
## First-person chase with shooting. The recording supplies only player
## input and the normal encounter seed. The actor owns all attack timers.
const RANGE=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const TRIGGER:=[61,135,177,223,352,367,382,594,662,876,1064,1305,1386,1474]
var actor:CharacterBody3D
var pawn:CharacterBody3D
var rig:Rig
var affliction:Node
var frame:=0
var drift:=.0
var hit_count:=0
var shots:=0
var first_flow:=-1
var keep_low:=-1
var peak_flow:=.0
var visible_flow:=0
var release:=-1
var finish:=-1
var cleared:=false
var trough:=1.
var errors:=0
var previous:=Vector3.INF


func note(verb:String,extra:Variant="") -> void:
    print("ACT ",frame," ",verb," ",extra)


func _hit(report:Dictionary) -> void:
    var targets:=""
    shots+=1
    if not report.wounds.is_empty():hit_count+=1
    for hit:Dictionary in report.wounds:
        targets+=" %s"%(str(hit.zone)+("F" if affliction.facial(hit) else ""))
    print("SHOT ",frame," ",report.slot," ",targets," ",report.get("surface","")," hits ",affliction.face_hits)


func _flow(_strength:float) -> void:
    if first_flow<0:first_flow=frame
    keep_low=frame+101
    rig.sight(false)
    if affliction.face_hits<2:errors+=1
    note("HEAVE",affliction.face_hits)


func _signals(lab:Node) -> void:
    affliction.unlocked.connect(func():release=frame; note("SECOND_FACE"))
    lab.get_node("Ballistics").resolved.connect(_hit)
    actor.rush.started.connect(func(n,_gap):note("RUSH",[n,actor.rush.in_passage,actor.position]))
    actor.rage.started.connect(func(at):note("RAGE",at))
    actor.rage.stumbled.connect(func(at,k):note("STUMBLE",[at,k]))
    actor.frenzy.roared.connect(func(t):note("CRY",t))
    actor.frenzy.expulsion.connect(_flow)
    actor.frenzy.bark.connect(func(_v):note("SNAP"))
    actor.assault.launched.connect(func(_pt):note("LEAP"))
    actor.assault.landed.connect(func(_p,v):note("LAND",v))
    actor.assault.stretched.connect(func(i,m):note("REACH",[i,m]))
    actor.assault.hammer.slammed.connect(func(i,_p,_n,v,_r):note("SLAM",[i,v.length()]))
    actor.balance.braced.connect(func(i,_p,w):note("BRACE",[i,w]))
    actor.balance.bumped.connect(func(_p,_n,v):note("BUMP",v))
    actor.behavior.snapped.connect(func(b,_point):note("BITE",b))


func _controls(i:int) -> void:
    var eyes:Camera3D=pawn.camera
    var dt:=1./60.
    var age:=i*dt
    var pre:=eyes.rotation.x-rig._last_kick.x
    eyes.rotation.x=pre
    drive(pawn,actor,age+3.69)
    if actor.rage.is_active and (actor.motor.velocity.length()>2.07 or pawn.position.distance_to(actor.position)<3.89):
        pawn.test_sprint=true
        pawn.test_input*=.838
    else:pawn.test_sprint=false
    var tilt:float=atan2(actor.behavior.skull_position.y-1.433,maxf(1.233,actor.behavior.skull_position.distance_to(eyes.global_position)))
    var level:=clampf(tilt,-.202,.211)
    var ready:=smoothstep(.0,.82,age)
    var weight:=.31+.46*rig.aim
    var flow:float=actor.blood.flux_ml
    peak_flow=maxf(peak_flow,flow)
    if flow>1.:
        keep_low=maxi(keep_low,i+25)
        if rig.aim<.15:visible_flow+=1
    if i<keep_low:level-=.138
    var desired:=lerpf(eyes.rotation.x,level,weight*ready)
    eyes.rotation.x=lerpf(pre,desired,.173)+rig._last_kick.x
    # Aim at a shoulder on the second burst, then lift toward the temple.
    # Lower the sights to keep the ground visible while retreating.
    var track:=smoothstep(297.,357.,i)*(1.-smoothstep(392.,481.,i))
    var swing:=smoothstep(841.,870.,i)*(1.-smoothstep(880.,1024.,i))
    pawn.rotation.y+=.141*(.258*track-.191*swing)
    if i>=keep_low and i in [87,553,838,1024,1266]:rig.sight(true)
    if i in [252,402,691,911,1106,1500]:rig.sight(false)
    if i in [295,1213]:rig.brace(true)
    if i==708:rig.brace(false)
    if i==758:rig.select(2)
    if i==1127:rig.select(0)
    if i in TRIGGER:
        rig.squeeze(true)
        rig.squeeze(false)


func _initialize() -> void:
    await process_frame
    var lab:=RANGE.instantiate()
    root.add_child(lab)
    actor=lab.get_node("Hunter")
    pawn=lab.get_node("Player")
    rig=lab.get_node("Weapons")
    affliction=lab.get_node("Affliction")
    var debris=lab.get_node("Debris")
    var args:=OS.get_cmdline_user_args()
    var encounter:=411071
    if args.has("--seed"):encounter=int(args[args.find("--seed")+1])
    if not debris.enabled_here or not rig._active or pawn.mouse_control:
        push_error("Use -- --test --combat --props --breach")
        lab.free()
        quit(1)
        return
    rig.reseed(1934)
    actor.layers.choose_encounter(encounter)
    _signals(lab)
    for i in 2260:
        await physics_frame
        frame=i
        _controls(i)
        if i%120==0:
            print("FRAME ",i," player ",pawn.position," hunter ",actor.position," contact ",actor.contacts.valid_count)
        if i<2:continue
        var center:Vector3=actor.behavior.skull_position
        if not center.is_finite():errors+=1
        if previous.is_finite():drift=maxf(drift,previous.distance_to(center))
        previous=center
        trough=minf(trough,actor.tissue.min_ratio)
        if actor.position.x>13.7:cleared=true
        if actor.behavior.hits>pulses:
            pulses=actor.behavior.hits
            if actor.position.x>14.1 and finish<0:
                finish=i
                note("CAPTURE",actor.position)
        if finish>0 and i>=finish+136:break
    print("Flow hip frames ",visible_flow," max ",peak_flow)
    print("END frame ",frame," seed ",encounter," finish ",finish," player ",pawn.position," creature ",actor.position)
    print("METRICS shots ",shots," hits ",hit_count," face ",affliction.face_hits," unlock ",release," spit ",
        first_flow," episodes ",actor.frenzy.spits," roars ",actor.frenzy.roars," swipes ",actor.assault.swipes,
        " jumps ",actor.assault.lunges," rushes ",actor.rush.volleys," edge ",actor.contacts.corner_grabs,
        " braces ",actor.balance.catches," head bumps ",actor.balance.knocks," stepped ",debris.stepped,
        " wood ",debris.broken," drums ",debris.falling," skull step ",drift," cell ",trough)
    var ok:=cleared and finish>0 and pawn.position.x>=17.61 and errors==0 and drift<.195
    ok=ok and hit_count>=4 and release>0 and first_flow>release
    print("RAGE trips ",actor.rage.stumbles," narrow ",actor.rush.narrow_volleys," shocks ",actor.rage.shocks)
    actor.set_physics_process(false)
    pawn.set_physics_process(false)
    await lab.get_node("Acoustics").stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(0 if ok else 1)

