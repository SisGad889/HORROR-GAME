extends "res://tests/ward/circuit.gd"
## --headless --fixed-fps 60 --script tests/ward/pickups.gd -- --test --shift --combat --props --breach
## Keep the hunter at the nest to isolate access from combat. All travel,
## door controls, item prompts and transfers use the chapter's normal nodes.
const EXPECTED:=22
var sites:Array=[]
var acquisitions:Array=[]
var capsule:=PhysicsShapeQueryParameters3D.new()
var spent:=PackedInt32Array([0,0,0])
var treatments:=0


func press_use() -> void:
    for down:bool in [true,false]:
        var key:=InputEventAction.new()
        key.action=&"interact"
        key.pressed=down
        Input.parse_input_event(key)
        await wait_ticks(3)


func standing() -> bool:
    capsule.transform=player.capsule.global_transform.translated(UP*.004)
    var room:=player.get_world_3d().direct_space_state
    return player.is_on_floor() and player.crouch==.0 and absf(player.camera.position.y-1.444)<.028 \
        and room.intersect_shape(capsule,1).is_empty()


func check_wall(index:int) -> void:
    if stopped:return
    var item=sites[index]
    want=item.at
    await wait_ticks(47)
    var origin:Vector3=player.camera.global_position
    var offset:Vector3=item.at-origin
    check(standing() and offset.length()<item.range_m and -player.camera.global_basis.z.dot(offset.normalized())>.999,
        "In range and aiming from the other side")
    var ray:=PhysicsRayQueryParameters3D.create(origin,item.at,points.SIGHT)
    var hit:=player.get_world_3d().direct_space_state.intersect_ray(ray)
    check(hit and hit.collider.name.begins_with("Wall"),"Physical wall blocks the sight line")
    var before:Dictionary=kit.snapshot()
    var count:=acquisitions.size()
    check(points.focus==null and points.prompt.is_empty(),"No prompt through wall")
    await press_use()
    check(kit.snapshot()==before and acquisitions.size()==count and not item.taken,"Cannot loot through wall")


func spend_and_reload(id:int,n:int) -> void:
    var target:=want
    want=player.camera.global_position+Vector3(.0,.824,-1.333)
    weapon.select(id)
    await wait_ticks(49)
    if not check(weapon.slot==id and weapon.ready_to_fire,"Ready weapon %d"%id):return
    var ammo:StringName=kit.AMMO[id]
    var reserve:int=kit.count_item(ammo)
    var rounds:int=kit.rounds[id]
    var fired:int=stage.vitals.shots
    for i in n:
        weapon.squeeze(true)
        await wait_ticks(2)
        weapon.squeeze(false)
        await wait_ticks(24 if id==2 else 11)
        if check(stage.vitals.shots==fired+i+1,"One discharge per trigger press"):spent[id]+=1
    check(kit.rounds[id]==rounds-n and kit.count_item(ammo)==reserve,"Spend loaded ammunition first")
    weapon.reload()
    check(weapon.action.loading and kit.count_item(ammo)==reserve,"Reserve until insertion")
    for _i in 420:
        if not weapon.action.loading or stopped:break
        await tick()
    check(not weapon.action.loading and kit.rounds[id]==rounds and kit.count_item(ammo)==reserve-n,
        "Reload transfers exact count")
    want=target
    await wait_ticks(48)


func make_room(site) -> void:
    var old:int=site.amount
    var before:Dictionary=kit.snapshot()
    var count:=acquisitions.size()
    await press_use()
    check(not site.taken and site.node.is_visible_in_tree() and site.amount==old,"Full pack leaves the remainder")
    check(kit.snapshot()==before and acquisitions.size()==count,"No transfer at capacity")
    if site.kind==&"medkit":
        check(not stage.heal() and kit.count_item(&"medkit")==3,"Full health preserves medicine")
        player.injured.emit(&"swipe",1.)
        check(stage.vitals.health<stage.vitals.HEALTH and stage.heal(),"Heal after an injury")
        check(stage.vitals.health==stage.vitals.HEALTH and kit.count_item(&"medkit")==2,"One treatment consumed")
        treatments+=1
    else:
        await spend_and_reload(0,kit.rounds[0] if spent[0]==0 else old)


func take(index:int) -> void:
    if stopped:return
    var site=sites[index]
    var kind:StringName=site.kind
    want=site.at
    await wait_ticks(45)
    if not check(points.focus==site and points.prompt.contains(points.NAMES[kind]),"Focus %d %s at %s, got %s"%[
            index,kind,player.position,points.prompt]):return
    var eye:Vector3=player.camera.global_position
    var toward:Vector3=site.at-eye
    var cover:Dictionary=stage.get_node("Ballistics").barrier(eye,toward.normalized(),toward.length()-.011)
    check(standing() and toward.length()<=site.range_m and cover.is_empty(),"Unobstructed standing pickup %d"%index)
    var initial:int=points.total
    var firearm:=kind==&"pistol" or kind==&"revolver"
    for _attempt in 2:
        var before:int=kit.count_item(kind)
        var amount:int=site.amount
        var expected:=1 if firearm else mini(amount,kit.LIMITS[kind]-before)
        if expected==0:
            await make_room(site)
            continue
        var count:=acquisitions.size()
        await press_use()
        check(acquisitions.size()==count+1 and acquisitions.back()==[kind,expected,site.at],"Pickup signal %d"%index)
        check(kit.count_item(kind)==before+expected,"Inventory gain %d"%index)
        if firearm:
            var id:int=kit.WEAPONS.find(kind)
            check(kit.rounds[id]==amount and kit.slot==id,"Loaded firearm selected")
        if site.taken:break
        check(site.amount==amount-expected and points.total==initial,"Partial transfer leaves true count on table")
        await make_room(site)
    check(site.taken and site.amount==0 and not site.node.is_visible_in_tree(),"Picked once %d"%index)
    check(points.total==initial+1 and points.focus!=site,"Cleared prompt and counted one stack %d"%index)
    print("PICK ",index," ",kind," feet ",player.position," eye ",eye.y," distance ",toward.length())


func route() -> void:
    timeout=8100
    if not check(weapon._active and stage.get_node("Trauma").ready_for_hits,"Chapter combat ready"):return
    weapon.reseed(21571)
    actor.set_physics_process(false)
    stage.control.set_physics_process(false)
    capsule.shape=player.capsule.shape
    capsule.collision_mask=player.collision_mask|64|256
    capsule.exclude=[player.get_rid()]
    points.picked.connect(func(kind:StringName,n:int,at:Vector3):acquisitions.append([kind,n,at]))
    await wait_ticks(18)
    for item in points.stations:
        if item.control:continue
        sites.append(item)
        check(item.node.is_visible_in_tree() and not item.taken and item.amount>0,"Visible "+String(item.kind))
        var foot:Vector3=item.node.global_position
        var top:Dictionary=stage.get_node("Ballistics").barrier(foot+UP*.059,-UP,.123)
        check(top and top.normal.y>.95 and absf(foot.y-top.position.y)<.009,"Supported item at "+str(foot))
    if not check(sites.size()==EXPECTED and points.total==0,"All 22 supplies present"):return

    await walk(-12.116,6.018)
    await take(0)
    await follow([Vector2(-12.127,4.745),Vector2(-12.127,2.4),Vector2(-14.163,1.874),
        Vector2(-14.163,.095),Vector2(-14.336,-.665)])
    await take(3)
    await walk(-12.789,-1.067)
    await take(1)
    await take(2)
    await walk(-11.234,-1.276)
    await take(4)
    await follow([Vector2(-11.203,-3.734),Vector2(-5.641,-3.768)])
    await take(5)
    await walk(-3.591,-3.661)
    await take(6)
    await follow([Vector2(-11.211,-3.735),Vector2(-11.23,-1.276),Vector2(-14.152,-.422),
        Vector2(-14.152,2.406),Vector2(-4.014,2.962)],true)
    await check_wall(9)
    await follow([Vector2(-6.928,2.434),Vector2(-6.914,4.841),Vector2(-5.105,5.104)])
    await take(9)
    await follow([Vector2(-8.674,5.298),Vector2(-8.556,7.654)])
    await take(7)
    await take(8)
    await follow([Vector2(-8.674,5.298),Vector2(-6.914,4.841),Vector2(-6.928,2.434),
        Vector2(-3.597,2.522)])
    await use(&"entry",Map.GATE+UP*1.319)
    await wait_ticks(99)
    check(doors.access and doors.gate.travel>.99 and kit.has_item(&"keycard"),"Card opens door and is retained")

    await follow([Vector2(.0,2.594),Vector2(3.887,2.663),Vector2(3.716,.425)])
    await take(12)
    await follow([Vector2(4.008,-1.935),Vector2(5.075,-8.742),Vector2(5.073,-10.613),Vector2(4.32,-12.7)],true)
    await take(11)
    await walk(7.66,-12.65)
    await take(10)
    await follow([Vector2(5.06,-12.),Vector2(5.1,-10.5),Vector2(5.1,-8.451),Vector2(12.49,-8.35),
        Vector2(12.49,-10.47),Vector2(11.912,-12.583)],true)
    await take(13)
    await take(14)
    await walk(13.76,-11.873)
    await take(15)
    await follow([Vector2(13.964,-12.843),Vector2(16.152,-12.849),Vector2(16.54,-11.511)])
    await take(17)
    await walk(18.731,-12.583)
    await take(16)
    await walk(20.235,-11.28)
    await take(18)
    await follow([Vector2(20.165,-10.769),Vector2(20.165,-8.185),Vector2(20.316,-2.079),Vector2(20.746,-1.822)],true)
    await use(&"power")
    await wait_ticks(42)
    check(doors.online and not kit.has_item(&"fuse"),"Fuse consumed once")
    await follow([Vector2(20.246,1.561),Vector2(20.412,3.487)])
    await take(19)
    await follow([Vector2(19.446,5.831),Vector2(19.639,7.556),Vector2(16.532,7.637)],true)
    await take(20)
    await take(21)
    if not check(not stopped and points.total==EXPECTED,"Reached and collected every item"):return
    await spend_and_reload(2,3)
    var snapshot:Dictionary=kit.snapshot()
    check(stage.vitals.shots==18 and acquisitions.size()==24,"Eighteen shots and two partially collected stacks")
    check(snapshot.pistol_ammo+snapshot.pistol_loaded+spent[0]==75,"Conserved 9 mm cartridges")
    check(snapshot.revolver_ammo+snapshot.revolver_loaded+spent[2]==27,"Conserved .357 cartridges")
    check(snapshot.medkit==3 and treatments==2,"Replenished two treatments")
    print("LOOT ",points.total," picked, ",spent," spent, ",treatments," healed, ",snapshot)
