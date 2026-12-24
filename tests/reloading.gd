extends SceneTree
## bash .work/head.sh tests/reloading.gd --combat
## Check the pace independently of rendering, then follow the moving parts
## and actual sound events in Gallery through a pause and repeated inputs.
const LAB=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const Action=Rig.Action
const LIB=Rig.Arms.LIB
var rig:Rig
var player:CharacterBody3D
var passed:=0
var failed:=0
var cues:Array[String]=[]
var times:Dictionary={}
var grip_error:=.0
var travel:=.0
var grip:=Transform3D.IDENTITY
var contacts:=0


func check(ok:bool,what:String) -> void:
    if ok:
        passed+=1
        return
    failed+=1
    print("FAIL ",what)


func profile(id:int,empty:bool,seed_:int,strain:=Vector3.ZERO) -> Action:
    var a:=Action.new()
    a.random.seed=seed_
    a.rounds[id]=0 if empty else 2
    a.reload(id,strain.x,strain.y,strain.z)
    return a


func clocks(id:int,empty:bool) -> void:
    var a:=profile(id,empty,451)
    var key:="Wheel" if id==2 else a.reload_key
    var length:=2.05 if id==2 else LIB.duration(key)
    var fast:=INF
    var slow:=.0
    var sync:=true
    for seed_ in 32:
        var normal:=profile(id,empty,seed_)
        var tired:=profile(id,empty,seed_,Vector3.ONE)
        fast=minf(fast,normal.load_duration)
        slow=maxf(slow,normal.load_duration)
        sync=sync and normal.load_duration<tired.load_duration and tired.load_duration<5.5
        var motion:=tired.pace
        # A spring and a free rigid body must not follow the hands' tempo.
        if id==2:
            sync=sync and absf(motion.elapsed(1.542)-motion.elapsed(1.423)-.119)<.00001
        elif empty:
            sync=sync and absf(motion.elapsed(81./60.)-motion.elapsed(79./60.)-2./60.)<.00001
    print("%s 32 rested seeds %.3f–%.3f s, strained %.3f s"%[
        key,fast,slow,profile(id,empty,451,Vector3.ONE).load_duration])
    check(sync and fast>length*1.52 and slow-fast>.08,key+" deliberate, variable tempo")
    for effort in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
        check(profile(id,empty,451,effort).load_duration>a.load_duration,key+" fatigue, motion and stress")
    for hz:int in [30,60,120]:
        var test:=profile(id,empty,451)
        var dt:=1./hz
        var good:=true
        for i in 6*hz:
            if not test.loading:break
            var old:=test.load_time
            test.advance(dt,id,false)
            good=good and test.previous==old and old<test.load_time and test.load_time-old<dt+.00001
            good=good and absf(a.pace.elapsed(test.load_time)-test.load_elapsed)<.00001
        check(good and not test.loading and test.load_time==length and test.handling==.0,
            "%s steady clock at %d Hz"%[key,hz])


func record(label:String,_at:Vector3) -> void:
    if not rig.action.loading:return
    if label in ["unlock","empty","sheath","loadsix","close","ratchet","magout","magin","cycle"]:
        cues.append(label)
        times[label]=rig.action.load_elapsed


func ticks(n:int) -> void:
    for i in n:await physics_frame


func hold_still() -> void:
    var a:=rig.action
    var item:Node3D=a.speed_loader if rig.slot==2 else a.magazine
    var before:=[a.load_elapsed,a.load_time,item.global_transform,rig.arms.avatar.current[28],
        a.rounds[rig.slot],cues.size()]
    paused=true
    rig.reload()
    rig.squeeze(true)
    await process_frame
    await process_frame
    check(before==[a.load_elapsed,a.load_time,item.global_transform,rig.arms.avatar.current[28],
        a.rounds[rig.slot],cues.size()],"Pause freezes gesture, gear, ammo and cues")
    paused=false


func pistol_state(a:Action,t:float,initial:int) -> bool:
    var empty:=initial==0
    var count:=initial if t<21.25/60. else (0 if t<66./60. else 12)
    if a.rounds[0]!=count or a.locked!=(empty and t<80./60.):return false
    if a.magazine.visible!=(t<21.25/60. or t>=36./60.):return false
    if t>=66./60. and a.magazine.transform!=Transform3D.IDENTITY:return false
    var key:=a.reload_key
    var slide:=clampf(LIB.frame(key,t,1).origin.z/.05,.0,1.)*Action.SLIDE_TRAVEL
    if absf(slide-a.slide.position.z)>.00001:return false
    if t>37./60. and t<54./60.:
        var mag:=LIB.frame(key,t,2)
        var actual:=a.magazine.transform.affine_inverse()*a.arms.hold[28]
        travel=maxf(travel,a.magazine.position.distance_to(mag.origin))
        if grip==Transform3D.IDENTITY:grip=actual
        return grip.origin.distance_to(actual.origin)<.001 and grip.basis.z.angle_to(actual.basis.z)<.002
    return true


func wheel_state(a:Action,t:float,initial:int) -> bool:
    var count:=initial if t<.741 else (0 if t<1.423 else 6)
    if a.rounds[2]!=count or a.speed_loader.visible!=(t>=.965 and t<1.446):return false
    for part in a.cartridges:
        if part.visible!=(t<.741 or t>=.965):return false
        if t>=.965 and t<1.423:
            var boss:=part.transform.translated_local(Action.Loader.FACE)
            if not boss.is_equal_approx(a.speed_loader.transform):return false
    if t>=.965 and t<1.423:
        var span:=LIB.frame("WheelLoader",.0,28).origin.distance_to(Action.Loader.FACE)
        var actual:=a.arms.hold[28].origin.distance_to(a.speed_loader.position)
        travel=maxf(travel,a.speed_loader.basis.x.angle_to(a.cylinder.basis.x))
        if absf(span-actual)>.00001:return false
    return true


func magazines() -> Array[RigidBody3D]:
    var items:Array[RigidBody3D]=[]
    for body:RigidBody3D in rig.action.fragments.debris:
        if body.kind=="Magazine":items.append(body)
    return items


func landed(kind:String,_point:Vector3,speed:float) -> void:
    if kind=="Magazine" and speed>.0:contacts+=1


func cycle(id:int,empty:bool,paired:bool) -> void:
    rig.select(id)
    await ticks(35)
    rig.brace(paired)
    await ticks(24)
    var a:=rig.action
    # Fire the last shot normally, exercising the slide catch and drum.
    if empty:
        a.rounds[id]=1
        if id==2:a.fired_chambers=63^(1<<a.chamber)
    rig.squeeze(true)
    rig.squeeze(false)
    await ticks(22)
    var initial:=a.rounds[id]
    check(initial==(0 if empty else Action.CAPACITY[id]-1),"Shot sets up the intended reload")
    var before:=magazines().size()
    var hits:=contacts
    var noises:=int(a.events.amounts.get("lock",0))
    grip=Transform3D.IDENTITY
    cues.clear()
    times.clear()
    travel=.0
    player.speed_fraction=.91 if empty else .0
    player.velocity=Vector3(1.,.0,-2.)*player.speed_fraction
    rig.reload()
    var key:="Wheel" if id==2 else a.reload_key
    var length:=a.load_duration
    var valid:=a.loading and (not empty or a.load_effort>.25)
    var frozen:=false
    for frame in 360:
        player.phase+=player.speed_fraction*8.46/60.
        await physics_frame
        if not a.loading:break
        var t:=a.load_time
        if not frozen and t>(1.079 if id==2 else .808):
            frozen=true
            await hold_still()
            rig.reload()
            rig.squeeze(true)
            rig.squeeze(false)
        valid=valid and length==a.load_duration and not rig.ready_to_fire and not a.can_cycle(id)
        valid=valid and (pistol_state(a,t,initial) if id==0 else wheel_state(a,t,initial))
        if a.handling>.999:
            var wrist:=a.arms.models[id].transform*a.arms.hold[28]
            grip_error=maxf(grip_error,wrist.origin.distance_to(a.arms.avatar.current[28].origin))
    print("%s paired %s %.3f s "%[key,paired,length],cues)
    check(frozen and valid and travel>.001,key+" grip, moving parts, blocked trigger and ammo")
    var drops:=magazines()
    check(drops.size()==before+1,key+" drops one item")
    if drops.size()==before+1:
        var body:=drops[-1]
        var mesh:ArrayMesh=body.get_child(1).mesh
        if id==0:
            var size:=mesh.surface_get_array_index_len(0)
            var all_rounds:int=LIB.parts.Magazine.surface_get_array_index_len(0)
            check(size==(all_rounds-4*864*3 if empty else all_rounds),key+" discarded cartridge count")
        else:check(mesh==a.speed_loader.mesh,key+" empty loader goes free")
        if id==0:
            await ticks(48)
            check(contacts>hits and int(a.events.amounts.get("lock",0))>noises,key+" impact cue on landing")
            check(body.sleeping,key+" spent magazine can sleep")
    if id==0:
        var expected:=["magout","sheath","magin"]
        if empty:expected.append("cycle")
        check(cues==expected,key+" one cue per action")
        var delay:=a.pace.elapsed(66./60.)-float(times.get("magin",-1.))
        check(absf(delay-.081)<.018,key+" latch transient on seating")
    else:
        check(cues==["unlock","empty","sheath","loadsix","close","ratchet"],key+" one cue per action")
        check(absf(float(times.get("ratchet",-1.))-a.pace.elapsed(1.805))<.018,key+" ratchet follows closure")
    check(not a.loading and a.load_elapsed==length and rig.ready_to_fire and
        a.rounds[id]==Action.CAPACITY[id],key+" recovers cleanly")
    player.speed_fraction=.0
    player.velocity=Vector3.ZERO


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    if not args.has("--test") or not args.has("--combat"):
        print("Use -- --test --combat")
        quit(1)
        return
    clocks(0,false)
    clocks(0,true)
    clocks(2,true)
    var lab:=LAB.instantiate()
    root.add_child(lab)
    rig=lab.get_node("Weapons")
    player=lab.get_node("Player")
    player.enabled=false
    player.position.y=15.
    lab.get_node("Hunter").set_physics_process(false)
    rig.reseed(293)
    rig.action.events.contact.connect(record)
    rig.action.fragments.landed.connect(landed)
    await cycle(0,false,false)
    await cycle(0,true,true)
    await cycle(2,false,true)
    await cycle(2,true,false)
    check(grip_error<.001,"Grip stays within one millimetre of the item")
    print("Max support error %.4f mm"%[1000.*grip_error])
    var audio=lab.get_node("Acoustics")
    if audio.active_audio:await audio.stop_and_drain()
    lab.free()
    print("Reloading %d passed, %d failed"%[passed,failed])
    quit(1 if failed>0 else 0)
