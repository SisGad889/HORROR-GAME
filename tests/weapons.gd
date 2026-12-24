extends SceneTree
## bash .work/head.sh tests/weapons.gd --combat
## 10 m target in camera space. The same seeds and trigger times are used
## for every stance. Check both the spring and the live Gallery separately.
const LAB=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const Recoil=preload("res://combat/recoil.gd")
var passed:=0
var failed:=0
var lab:Node3D
var rig:Rig
var eyes:Camera3D
var shots:=PackedVector3Array()
var emitted:=true
var last_origin:=Vector3.ZERO


func check(ok:bool,what:String) -> void:
    if ok:
        passed+=1
    else:
        failed+=1
        print("FAIL ",what)


func _initialize() -> void:
    await process_frame
    if not OS.get_cmdline_user_args().has("--combat"):
        print("Use -- --test --combat")
        quit(1)
        return
    check(_math(),"target simulation finished")
    check(await _live(),"Gallery simulation finished")
    if lab:
        var audio=lab.get_node("Acoustics")
        if audio.active_audio:await audio.stop_and_drain()
        lab.free()
    print("Weapons: %d passed, %d failed"%[passed,failed])
    quit(1 if failed>0 else 0)


func _series(seed_:int,period:float,hold:float,ads:float,pace:=.0,heavy:=false,hz:=120) -> Dictionary:
    var r:=Recoil.new()
    r.random.seed=seed_
    var dt:=1./hz
    var ticks:=roundi(period*hz)
    var count:=6 if heavy else 12
    var squared:=.0
    var peak:=.0
    var peak_roll:=.0
    var peak_travel:=.0
    var hits:=PackedVector2Array()
    for i in count:
        # Keep the time of the first round identical at 60/120/240 Hz.
        for j in (maxi(1,roundi(hz/60.)) if i==0 else ticks):
            r.tick(dt,hold,ads,pace,Vector2.ZERO,r.clock*8.46,.0)
            peak=maxf(peak,r.direction.z.angle_to(Vector3.BACK))
            peak_roll=maxf(peak_roll,absf(r.direction.get_euler().z))
            peak_travel=maxf(peak_travel,r.shift.length())
        var head:=Basis.from_euler(Vector3(r.head.x,r.head.y,.0))
        var ray:=head*r.shot()
        var hit:=Vector2(ray.x,ray.y)*(-10./ray.z)
        hits.append(hit)
        squared+=hit.length_squared()
        r.impulse(heavy)
    var early:=.0
    for j in hz:
        r.tick(dt,hold,ads,.0,Vector2.ZERO,.0,.0)
        if j==roundi(.17*hz)-1:early=r.direction.z.angle_to(Vector3.BACK)
    return {"rms":sqrt(squared/count),"peak":peak,"roll":peak_roll,"travel":peak_travel,
        "hits":hits,"early":early,"rest":r.direction.z.angle_to(Vector3.BACK)}


func _math() -> bool:
    var totals:=PackedFloat64Array([.0,.0,.0,.0,.0,.0])
    var min_x:=.0
    var max_x:=.0
    var n:=24
    for i in n:
        var key:=203+7919*i
        var hip:=_series(key,.125,.0,.0)
        var pair:=_series(key,.125,1.,.0)
        var sight:=_series(key,.125,.0,1.)
        var both:=_series(key,.125,1.,1.)
        var slow:=_series(key,.5,.0,.0)
        var walk:=_series(key,.5,.0,.0,1.)
        var heavy:=_series(key,.35,.0,.0,.0,true)
        var sidearm:=_series(key,.35,.0,.0)
        var all:=[hip,pair,sight,both,slow,walk]
        for j in all.size():totals[j]+=all[j].rms*all[j].rms
        for hit:Vector2 in hip.hits:
            min_x=minf(min_x,hit.x)
            max_x=maxf(max_x,hit.x)
        check(hip.hits[0].length()<.151 and hip.hits[1].length()>.41,"first shot unaffected, next shot climbs")
        check(hip.rms>pair.rms*2.7 and hip.rms>sight.rms and both.rms<pair.rms,"bracing and ADS")
        check(hip.rms>slow.rms*6. and walk.rms>slow.rms,"cadence and gait matter")
        check(hip.early>pair.early and hip.rest<.021,"support settles faster and hip recovers")
        check(hip.peak>pair.peak and hip.roll>pair.roll and hip.travel>pair.travel,"visible kick reduced")
        check(heavy.peak>sidearm.peak*1.15 and heavy.travel>sidearm.travel*1.6,"heavy impulse")
    for j in totals.size():totals[j]=snappedf(sqrt(totals[j]/n),.001)
    print("10 m RMS / %d seeds [hip, paired, ADS, paired ADS, slow, slow walking] m "%n,totals)
    print("Lateral envelope %.3f to %.3f m"%[min_x,max_x])
    check(min_x<-.65 and max_x>.65,"horizontal kicks in both directions")
    var coarse:=_series(832,.15,.0,.0,.0,false,60)
    var fine:=_series(832,.15,.0,.0,.0,false,240)
    check(absf(coarse.rms-fine.rms)<.022,"consistent 60 vs 240 Hz")
    check(coarse.hits==_series(832,.15,.0,.0,.0,false,60).hits,"seeded repeat")
    var motion:=Recoil.new()
    for dt:float in [.0,-1.,INF,NAN]:motion.tick(dt,1.,1.,.0,Vector2.ZERO,.0,.0)
    check(motion.clock==.0 and motion.direction==Basis.IDENTITY,"reject invalid timestep")
    return true


func _record(id:int,origin:Vector3,direction:Vector3,muzzle:Transform3D,energy:float) -> void:
    var model:=rig.arms.models[id]
    emitted=emitted and id==rig.slot and origin.distance_to(muzzle.origin)<.00001
    emitted=emitted and direction.angle_to(-muzzle.basis.z)<=Recoil.BORE_DEVIATION+.00001
    emitted=emitted and direction.is_normalized() and is_equal_approx(energy,3.24 if id==2 else 1.)
    emitted=emitted and muzzle.origin.distance_to(model.to_global(Rig.TIPS[id]))<.00002
    emitted=emitted and muzzle.basis.z.angle_to(model.global_basis.z)<.0001
    last_origin=origin
    shots.append(direction)


func _ticks(n:int) -> void:
    for i in n:await physics_frame


func _reload_frame(marker:=INF) -> void:
    for frame in 360:
        if not rig.action.loading or rig.action.load_time>=marker:return
        await physics_frame
    check(false,"Reload must advance past marker %.3f"%marker)


func _click() -> void:
    rig.squeeze(true)
    rig.squeeze(false)


func _cases() -> int:
    var count:=0
    for part in rig.action.fragments.debris:
        if part.kind=="Case" and part.continuous_cd:count+=1
    return count


func _live() -> bool:
    lab=LAB.instantiate()
    root.add_child(lab)
    rig=lab.get_node("Weapons")
    var player=lab.get_node("Player")
    eyes=player.camera
    # Keep the real scene and listeners. Place the test range in open space
    # so a hit or ejected case cannot affect a later creature encounter.
    player.enabled=false
    player.position.y=12.
    lab.get_node("Hunter").set_physics_process(false)
    rig.reseed(33)
    rig.fired.connect(_record)
    await _ticks(4)
    if rig.arms.active!=0:return false
    check(rig.ready_to_fire and rig.rounds==PackedInt32Array([12,0,6]),"initial inventory")
    var idle:=rig.arms.models[0].transform
    check((-idle.basis.z).angle_to(Rig.ZERO_POINT-idle.origin)<.007,"hip barrel converges at five metres")
    rig.select(-1)
    rig.select(3)
    rig.reload()
    await _ticks(2)
    check(rig.slot==0 and not rig.action.loading,"invalid slots and full magazine")
    rig.sight(true)
    await _ticks(18)
    var plane:Vector3=rig.arms.models[0].transform*Vector3(.0,Rig.SIGHTS[0],-.116523)
    check(rig.aim==1. and eyes.fov==Rig.FOCUS_FOV and Vector2(plane.x,plane.y).length()<.002,"pistol sight line")
    check(rig.arms.torch.lower>.4 and rig.arms.handshake==.0,"one handed ADS lowers lamp")
    rig.brace(true)
    await _ticks(23)
    check(rig.arms.handshake>.99 and rig.arms.torch.stow==1.,"lamp on chest")
    var arms:=rig.arms
    check(arms.avatar.current[28].origin.distance_to(arms.models[0].transform*arms.hold[28].origin)<.001,"support hand meets grip")
    check(absf(arms.assisting.elbow.distance_to(arms.assisting.wrist)-arms.FOREARM)<.0002,"offhand IK lengths")
    rig.squeeze(true)
    paused=true
    rig.select(1)
    rig.reload()
    _click()
    await process_frame
    paused=false
    await _ticks(12)
    check(shots.is_empty() and rig.slot==0 and rig.aim==.0,"no queued shot or ADS through pause")
    rig.brace(false)
    await _ticks(23)
    check(arms.handshake==.0 and arms.avatar.current[28].origin.distance_to(arms.torch.transform*arms.lamp[28].origin)<.001 and arms.torch.stow==.0 and eyes.fov==58.5,"reclaim lamp and FOV")
    check(await _pistol(),"pistol checks finished")
    check(await _revolver(),"revolver checks finished")
    check(await _knife(),"knife routing finished")
    check(await _wall(),"Jolt obstruction finished")
    check(await _controls(),"input checks finished")
    check(emitted,"normalized rays, world muzzle, energy and active slot")
    return true


func _pistol() -> bool:
    var a:=rig.action
    var look:=eyes.rotation
    var hand:=rig.arms.avatar
    var rest:=rig.arms.models[0].to_local(hand.tip(false,0))
    rig.squeeze(true)
    await _ticks(2)
    # The offset hand converges at the zero, so a good hip shot has a
    # nonzero angle to the eye. Check the aperture in metres at the zero.
    var target:=eyes.global_position+Basis.from_euler(look)*Rig.ZERO_POINT
    check(shots.size()==1 and (target-last_origin).slide(shots[0]).length()<.032,"aim before kick")
    check(a.slide.position.z>.028 and a.trigger>.93,"slide and trigger move")
    check(absf(eyes.rotation.x-look.x)>.003,"camera feels impulse")
    look.x+=.052
    eyes.rotation.x+=.052
    await _ticks(3)
    check(rig.arms.models[0].to_local(hand.tip(false,0)).distance_to(rest)>.004,"finger follows trigger")
    rig.squeeze(true)
    await _ticks(57)
    rig.squeeze(false)
    check(shots.size()==1 and rig.rounds[0]==11 and a.slide.position.z==.0,"no automatic fire")
    check(eyes.rotation.distance_to(look)<.0001,"returns without erasing mouse input")
    for i in 11:
        _click()
        await _ticks(1)
        if i==1:
            var bore:=-rig.arms.models[0].global_basis.z.normalized()
            check(shots.size()==3 and shots[2].y>shots[1].y+.04 and shots[2].angle_to(bore)<.015,
                "second rapid shot follows the displaced aim")
        await _ticks(6)
    check(shots.size()==12 and _cases()==12 and rig.fatigue>.68,"rapid press/release and brass")
    check(a.locked and a.slide.position.z>.03 and not rig.ready_to_fire,"empty slide lock")
    _click()
    await _ticks(8)
    check(a.events.amounts.get("dry",0)==1 and shots.size()==12 and a.slide.position.z>.03,"dry pull")
    rig.reload()
    await _reload_frame(.62)
    _click()
    check(a.magazine.position.length()>.12 and rig.arms.avatar.current[28].origin.distance_to(rig.arms.models[0].transform*rig.arms.hold[28].origin)<.001,"extract magazine")
    await _reload_frame(1.16)
    check(rig.rounds[0]==12 and a.magazine.position.is_zero_approx() and a.locked,"magazine seats before slide release")
    await _reload_frame()
    check(a.slide.position.z==.0 and not a.locked and rig.ready_to_fire and shots.size()==12,"recover after reload")
    check(a.events.amounts.get("magout",0)==1 and a.events.amounts.get("magin",0)==1,"follower sounds once")
    return true


func _revolver() -> bool:
    rig.select(2)
    await _ticks(27)
    var a:=rig.action
    check(rig.slot==2 and rig.ready_to_fire,"revolver drawn")
    rig.sight(true)
    await _ticks(18)
    var post:Vector3=rig.arms.models[2].transform*Vector3(.0,Rig.SIGHTS[2],-.216215)
    check(Vector2(post.x,post.y).length()<.002,"revolver sight line")
    rig.sight(false)
    await _ticks(14)
    var initial:=shots.size()
    for i in 6:
        var bore:=Vector3(.0,Rig.TIPS[2].y,.0)
        var p:=Vector3(sin(i*TAU/6.),cos(i*TAU/6.)-1.,.0)*.01343+bore
        check(a.chamber==i and (a.cartridges[i].transform*p).distance_to(bore)<.0001,"aligned chamber %d"%i)
        _click()
        await _ticks(6)
        _click()
        await _ticks(6)
        check(a.cylinder.transform==a.cartridges[0].transform and a.cylinder.rotation.z!=.0,"cartridge rotation")
        await _ticks(8)
    check(shots.size()==initial+6 and a.rounds[2]==0 and a.fired_chambers==63,"slower heavy cadence")
    var cases:=_cases()
    rig.reload()
    await _reload_frame(.60)
    check(a.crane.rotation.z>1.8 and (a.cylinder.transform*Rig.Action.AXLE).x<-.034,"crane swings clear")
    await _reload_frame(.885)
    check(not a.cartridges[0].visible and _cases()==cases+6,"six rigid ejected cases")
    await _reload_frame(1.233)
    check(a.cartridges[0].visible and a.cartridges[0].position.z>.04,"fresh cartridges in hand")
    await _reload_frame()
    check(rig.ready_to_fire and rig.rounds[2]==6 and a.crane.transform.is_equal_approx(Transform3D.IDENTITY),"reloaded drum closes")
    check(a.events.amounts.get("empty",0)==1 and a.events.amounts.get("loadsix",0)==1,"revolver sound events")
    _click()
    await _ticks(8)
    rig.reload()
    await _reload_frame()
    check(rig.rounds[2]==6 and a.fired_chambers==0 and _cases()==cases+12,"partial reload clears live and spent")
    return true


class Blade:
    var reach:=.51
    var tension:=.83
    var active:=false
    var presses:=0
    var cancelled:=false
    func tick(_dt:float,idle:Transform3D,_arms,enabled:bool) -> Transform3D:
        active=enabled
        return idle
    func stab(held:bool) -> void:presses|=1 if held else 2
    func slice(held:bool) -> void:presses|=4 if held else 8
    func cancel() -> void:cancelled=true


func _knife() -> bool:
    var real=rig.knife
    var blade:=Blade.new()
    rig.knife=blade
    rig.select(1)
    await _ticks(27)
    var count:=shots.size()
    _click()
    rig.sight(true)
    rig.sight(false)
    rig.reload()
    check(blade.active and blade.presses==15 and shots.size()==count and not rig.action.loading,"stab and slice transitions")
    rig.select(0)
    await _ticks(29)
    check(blade.cancelled and not blade.active and rig.slot==0,"knife cancelled when holstered")
    rig.knife=real
    return true


func _wall() -> bool:
    var wall:=StaticBody3D.new()
    wall.collision_layer=128
    var shape:=BoxShape3D.new()
    shape.size=Vector3(.054,1.,.05)
    var box:=CollisionShape3D.new()
    box.shape=shape
    wall.add_child(box)
    lab.add_child(wall)
    wall.global_position=eyes.to_global(Vector3(.08,-.06,-.34))
    await _ticks(5)
    var point:=rig.arms.models[0].to_global(Rig.TIPS[0])
    check(eyes.to_local(point).z>-.32 and not rig.ready_to_fire,"muzzle stays clear")
    var count:=shots.size()
    _click()
    await _ticks(9)
    check(shots.size()==count and rig.rounds[0]==12,"cannot fire past an obstructed barrel")
    wall.global_position=eyes.to_global(Vector3(.0,-.02,-.325))
    rig.sight(true)
    await _ticks(18)
    var gun:=rig.arms.models[0]
    var post:=Vector3(.0,Rig.SIGHTS[0],-.116523)
    var direction:=rig.motion.direction*Vector3.FORWARD
    var bore:=-gun.transform.basis.z.normalized()
    check(rig.aim==1. and bore.angle_to(direction)<.001 and (gun.transform*post).slide(bore).length()<.001 and
        (gun.transform*Rig.TIPS[0]).z>-.3,"close wall keeps sights centred within a millimetre")
    var axis:=gun.global_basis
    var speed:=Vector3(1.84,1.08,.41)
    rig.action._eject(gun.global_position,axis,speed)
    var shell:RigidBody3D=rig.action.fragments.debris[-1]
    check(axis.get_scale().is_equal_approx(Vector3.ONE) and shell.global_basis.is_equal_approx(axis.orthonormalized()) and
        is_equal_approx(shell.linear_velocity.length(),speed.length()),"rigid grip and case retain size at contact")
    wall.free()
    _click()
    await _ticks(1)
    var notch:=Vector3(.0,Rig.SIGHTS[0],.025)
    var sight_ray:=gun.to_global(post)-gun.to_global(notch)
    check(shots.size()==count+1 and rig.rounds[0]==11 and rig.aim==1. and
        sight_ray.angle_to(shots[-1])<Recoil.BORE_DEVIATION+.00001,"first free tick follows the physical sight line")
    await _ticks(12)
    var axis_recovery:Vector3=gun.transform.basis.orthonormalized()*Vector3.FORWARD
    check(axis_recovery.angle_to(rig.motion.direction*Vector3.FORWARD)<.001,
        "barrel follows the simulated wrist throughout recovery")
    rig.sight(false)
    await _ticks(12)
    return true


func _key(code:Key,pressed:=true,echo:=false) -> void:
    var event:=InputEventKey.new()
    event.physical_keycode=code
    event.pressed=pressed
    event.echo=echo
    root.push_input(event,true)


func _mouse(button:MouseButton,pressed:=true) -> void:
    var event:=InputEventMouseButton.new()
    event.button_index=button
    event.pressed=pressed
    event.position=root.size*.5
    root.push_input(event,true)


func _controls() -> bool:
    var player=lab.get_node("Player")
    player.mouse_control=true
    var count:=shots.size()
    var panel:=Control.new()
    root.add_child(panel)
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    panel.mouse_filter=Control.MOUSE_FILTER_STOP
    _mouse(MOUSE_BUTTON_LEFT)
    _mouse(MOUSE_BUTTON_LEFT,false)
    await _ticks(2)
    check(count==shots.size(),"GUI consumes gameplay clicks")
    panel.free()
    _key(KEY_Q)
    _key(KEY_Q,true,true)
    _key(KEY_Q,false)
    check(rig.paired,"Q toggles once")
    _key(KEY_X)
    await _ticks(21)
    _mouse(MOUSE_BUTTON_LEFT)
    _mouse(MOUSE_BUTTON_LEFT,false)
    await _ticks(2)
    check(eyes.fov==39. and shots.size()==count,"inspection blocks firing")
    _key(KEY_X,false)
    _key(KEY_2)
    await _ticks(25)
    check(rig.slot==1,"key 2 selects blade")
    _mouse(MOUSE_BUTTON_WHEEL_DOWN)
    await _ticks(24)
    check(rig.slot==2,"wheel selects revolver")
    _key(KEY_1)
    await _ticks(25)
    _mouse(MOUSE_BUTTON_RIGHT)
    await _ticks(18)
    check(rig.aim==1. and rig.slot==0,"mouse sights pistol")
    _mouse(MOUSE_BUTTON_LEFT)
    _mouse(MOUSE_BUTTON_LEFT,false)
    await _ticks(3)
    _mouse(MOUSE_BUTTON_RIGHT,false)
    _key(KEY_R)
    check(shots.size()==count+1 and rig.action.loading,"mouse press/release and R reload")
    player.mouse_control=false
    await _reload_frame()
    return true
