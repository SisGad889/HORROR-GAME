extends SceneTree
## The player supplies stick direction, camera, stance and ordinary
## interaction events. All bodies, shots and gate travel run in game time.
const Map=preload("res://level/layout.gd")
const UP:=Vector3.UP
var stage:Node
var player:CharacterBody3D
var actor:CharacterBody3D
var kit:Node
var points:Node
var doors:Node
var weapon:Node
var checks:=0
var failures:=0
var clock:=0
var held:=false
var args:PackedStringArray
var stopped:=false
var seen:=false
var exposed:=false
var corridor:=false
var tight:=false
var want:=Vector3.INF
var turn_sensitivity:=.152
var timeout:=5200
var watched:=false
var health_low:=false
var past:=Vector3.ZERO
var pace:=.0
var traces:=PackedVector3Array()


func check(ok:bool,what:String) -> bool:
    checks+=1
    if not ok:
        print("FAIL ",clock," ",what)
        failures+=1
    return ok


func event(key:String,data:Variant="") -> void:
    print("CIRCUIT ",clock," ",key," ",data)


func direction(target:Vector3) -> void:
    var delta:Vector3=player.camera.global_position-target
    var yaw:=atan2(delta.x,delta.z)
    var pitch:=-asin(clampf(delta.normalized().y,-.941,.966))
    var old_yaw:=player.rotation.y
    var old_pitch:float=player.camera.rotation.x
    player.rotation.y+=clampf(angle_difference(old_yaw,yaw)*turn_sensitivity,-.085,.085)
    player.camera.rotation.x+=clampf(angle_difference(old_pitch,pitch)*turn_sensitivity,-.042,.042)
    player.last_motion=Vector2(angle_difference(player.rotation.y,old_yaw),angle_difference(player.camera.rotation.x,old_pitch))


func tick() -> void:
    if stopped:return
    await physics_frame
    clock+=1
    if want.is_finite():direction(want)
    if clock%150==0:
        print("AT ",clock," ",player.position," H ",actor.position," mode ",stage.control.state," goal ",stage.control.goal," hp ",stage.vitals.health)
    if actor.can_see_target:seen=true
    if actor.rage.is_active:exposed=true
    traces.append(player.position)
    if clock>timeout or stage.complete:
        stopped=true
        player.test_input=Vector2.ZERO


func wait_ticks(n:int) -> void:
    player.test_input=Vector2.ZERO
    for _i in n:
        if stopped:break
        await tick()


func walk(x:float,z:float,quick:=false,tolerance:=.123,focus:=Vector3.INF) -> void:
    if stopped:return
    var target:=Vector3(x,.0,z)
    var prev:=player.position
    var trapped:=0
    var length:=prev.distance_to(target)
    player.test_sprint=quick
    for k in ceili(138.+length*99.):
        if stopped:return
        var diff:Vector3=(target-player.position).slide(UP)
        var span:=diff.length()
        if span<tolerance:break
        if not focus.is_finite():
            want=player.position+diff.normalized()*maxf(2.16,span)+UP*(1.368-.508*player.crouch)
        else:want=focus
        var local:=player.global_basis.transposed()*diff.normalized()
        var speed:=4.32 if quick else 2.67
        var braking:=clampf(sqrt(29.*maxf(.0,span-.02))/speed,.175,1.)
        player.test_input=Vector2(local.x,local.z)*braking
        if prev.distance_squared_to(player.position)<.001:trapped+=1
        else:
            trapped=0
            prev=player.position
        if trapped>55:
            var what:=""
            if player.get_slide_collision_count()>0:what=str(player.get_slide_collision(0).get_collider())
            check(false,"stuck near %s on way to %s, obstacle %s"%[player.position,target,what])
            stopped=true
            return
        await tick()
    player.test_input=Vector2.ZERO
    if not stopped:check(player.position.distance_to(target)<tolerance+.033,"reached "+str(target))


func follow(path:Array,run:=false) -> void:
    for pt:Vector2 in path:
        await walk(pt.x,pt.y,run)


func use(kind:StringName,at:=Vector3.INF) -> void:
    if stopped:return
    var site=null
    var best:=INF
    for s in points.stations:
        if s.kind==kind and not s.taken:
            var distance:float=s.at.distance_to(player.position)
            if distance<best:
                site=s
                best=distance
    if not check(site!=null,"placed "+str(kind)):return
    want=site.at if not at.is_finite() else at
    var initial:int=points.total
    await wait_ticks(33)
    if not check(points.focus and points.focus.kind==kind,"focus %s near %s got %s"%[kind,player.position,points.prompt]):return
    event("USE",points.prompt)
    var press:=InputEventAction.new()
    press.action=&"interact"
    press.pressed=true
    Input.parse_input_event(press)
    await wait_ticks(2)
    var release:=InputEventAction.new()
    release.action=&"interact"
    release.pressed=false
    Input.parse_input_event(release)
    await wait_ticks(6)
    if not site.control:check(points.total>initial,"collected "+str(kind))


func entry(scavenge:=false) -> void:
    await wait_ticks(34)
    check(kit.slot==-1 and kit.rounds[0]==0 and kit.rounds[2]==0 and not kit.has_item(&"keycard"),"unarmed")
    check(actor.passive and not seen,"dormant")
    if scavenge:
        await walk(-12.116,6.018)
        await use(&"pistol_ammo")
    await follow([Vector2(-12.127,4.745),Vector2(-12.127,2.4),Vector2(-14.163,1.874),
        Vector2(-14.163,.095),Vector2(-13.807,-.808),Vector2(-12.789,-1.067)])
    await use(&"pistol")
    await use(&"keycard")
    check(kit.slot==0 and kit.rounds[0]==12 and kit.has_item(&"keycard"),"supplies")
    if scavenge:
        await walk(-11.234,-1.276)
        await use(&"pistol_ammo")
        await walk(-14.399,-.805)
        await use(&"pistol_ammo")
    await follow([Vector2(-14.152,-.422),Vector2(-14.152,2.406),Vector2(-3.597,2.522)],true)
    check(actor.passive,"footsteps behind the locked door are muffled")
    await use(&"entry",Map.GATE+UP*1.319)
    await wait_ticks(99)
    check(doors.access and doors.gate.travel>.99 and not actor.passive,"open and audible")
    await walk(.0,2.594)
    want=Vector3(.0,1.345,-6.23)
    await wait_ticks(119)


func route() -> void:
    await entry()
    await follow([Vector2(3.887,2.663),Vector2(4.088,-1.935),Vector2(10.47,-1.942),Vector2(10.513,-7.302),
        Vector2(12.49,-8.633),Vector2(12.49,-10.318),Vector2(12.14,-12.568)],true)
    await use(&"revolver")
    check(kit.has_item(&"revolver") and kit.rounds[2]==6,"loaded revolver")
    await follow([Vector2(13.946,-12.853),Vector2(16.112,-12.852),Vector2(18.731,-12.583)])
    await use(&"fuse")
    check(kit.has_item(&"fuse"),"found live cartridge")
    await follow([Vector2(20.165,-10.769),Vector2(20.165,-8.185),Vector2(20.316,-2.079),Vector2(20.746,-1.822)],true)
    await use(&"power")
    await wait_ticks(42)
    check(not kit.has_item(&"fuse") and doors.online,"power on")
    await follow([Vector2(19.664,2.856),Vector2(19.466,5.842),Vector2(19.693,7.475)],true)
    await wait_ticks(92)
    check(doors.ready_for_exit and doors.lift.travel>.99,"car arrived")
    await walk(24.213,7.492)
    await use(&"ride")
    await wait_ticks(198)
    check(stage.success and stage.complete,"escaped")
    check(seen,"detected")
    check(stage.get_node("Breach").broken,"wall broke")
    check(actor.rage.level==.0,"zero fire, no rage")


func _initialize() -> void:
    await process_frame
    args=OS.get_cmdline_user_args()
    var path:="res://.work/chapter/src.tscn" if args.has("--draft") else "res://level/Shift.tscn"
    stage=load(path).instantiate()
    root.add_child(stage)
    current_scene=stage
    player=stage.player
    actor=stage.actor
    kit=stage.inventory
    weapon=stage.get_node("Weapons")
    doors=stage.machinery
    points=stage.supplies
    stage.control.transition.connect(func(prev,to):event("MODE",[prev,to,actor.position]))
    stage.control.noticed.connect(func(at,k):event("HEARD",[k,at]))
    stage.vitals.damaged.connect(func(zone,dmg):event("HIT",[zone,dmg,stage.vitals.remaining]))
    stage.vitals.health_changed.connect(func(h,_maximum):event("HEALTH",h))
    stage.vitals.killed.connect(func(at):event("DOWN",at))
    actor.rage.started.connect(func(at):event("RAGE",at))
    await route()
    print("END frame ",clock," result ",stage.outcome," hunter ",actor.position," jams ",stage.control.recoveries)
    for i in (170 if args.has("--outro") else 66):await physics_frame
    print("CIRCUIT checks=%d failures=%d"%[checks,failures])
    paused=false
    await stage.get_node("Acoustics").stop_and_drain()
    current_scene=null
    stage.queue_free()
    for i in 3:await process_frame
    quit(1 if failures>0 else 0)

