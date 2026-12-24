extends "res://tests/ward/circuit.gd"
## Continuous run from a fresh inventory to the powered lift.
## Same steering and interaction inputs as circuit. No cuts, damage
## overrides, teleports, scripted creature poses or reset of pursuit.
var crossed:=false
var clear_at:=0
var visible_flow:=0
var peak:=.0
var yaw_speed:=.0
var nod_speed:=.0


func direction(target:Vector3) -> void:
    var eye:Camera3D=player.camera
    var delta:Vector3=eye.global_position-target
    var heading:=atan2(delta.x,delta.z)
    var elevation:=-asin(clampf(delta.normalized().y,-.941,.966))
    var recoil:float=weapon._last_kick.x
    var aim:float=weapon.aim
    var tilt:float=eye.rotation.x-recoil
    var steer:=angle_difference(player.rotation.y,heading)
    var speed:=lerpf(.134,.194,aim)
    yaw_speed=lerpf(yaw_speed,clampf(steer*speed,-.083,.083),.384)
    nod_speed=lerpf(nod_speed,clampf((elevation-tilt)*speed,-.045,.045),.421)
    player.rotation.y+=yaw_speed
    eye.rotation.x=clampf(tilt+nod_speed,-1.47,1.47)+recoil
    player.last_motion=-Vector2(yaw_speed,nod_speed)


func track(offset:float) -> void:
    want=actor.behavior.skull_position+actor.global_basis.z*.392+UP*offset


func squeeze() -> void:
    if weapon.action.loading:return
    if kit.rounds[weapon.slot]==0:
        if weapon.slot==0 and kit.count_item(&"pistol_ammo")>0:
            weapon.reload()
            event("RELOAD",kit.snapshot())
        return
    weapon.squeeze(true)
    weapon.squeeze(false)


func withdraw() -> void:
    weapon.brace(true)
    weapon.sight(true)
    var path:=[Vector2(.0,7.36),Vector2(5.36,7.51),Vector2(11.25,7.51),Vector2(19.516,7.48)]
    var next:=0
    var round_at:=24
    var intervals:=[23,16,19,32,14,18,28,21,20,23,19,24]
    var count:=0
    for k in 1310:
        if stopped or actor.dead:break
        var distance:=actor.position.distance_to(player.position)
        var at:Vector2=path[next]
        var dir:=(Vector3(at.x,.0,at.y)-player.position).slide(UP)
        if dir.length()<.453 and next<path.size()-1:next+=1
        var local:=player.global_basis.transposed()*dir.normalized()
        var speed:=smoothstep(6.31,4.412,distance)
        var x:=player.position.x
        var ahead:=x>.89 and actor.position.z<6.57
        var retreat:bool=weapon.action.loading or distance<4.96
        if x>11.:speed=maxf(speed,.826)
        player.test_sprint=retreat and dir.length()>.30
        player.test_input=Vector2(local.x,local.z)*speed*minf(1.,dir.length()*2.13)
        var flow:float=actor.blood.flux_ml
        peak=maxf(peak,flow)
        if flow>.87:
            clear_at=k+24
            if weapon.aim<.15:visible_flow+=1
        if k==96:weapon.brace(false)
        if k==247:weapon.brace(true)
        var low:bool=k<clear_at or ahead or weapon.action.loading
        weapon.sight(not low and (k<100 or k>249) and not crossed)
        track(-.316 if low else .057-.123*sin(k*.028))
        want+=actor.global_basis.x*(.092*cos(.039*k)+.078*sin(.023*k))
        if k>=round_at and not ahead and k>=clear_at and stage.vitals.shots<17:
            squeeze()
            round_at=k+intervals[count%intervals.size()]
            count+=1
        if x>11.68 and not crossed:
            crossed=true
            event("NARROW",[actor.position,player.position,stage.vitals.shots])
            weapon.sight(false)
        if x>18.11:
            break
        await tick()
    weapon.sight(false)
    event("TURN",[actor.position,player.position,stage.vitals.remaining,kit.snapshot()])
    print("GALLERY shots ",stage.vitals.shots," hits ",stage.vitals.hits," flow ",visible_flow," peak ",peak,
        " roars ",actor.frenzy.roars," stumbles ",actor.rage.stumbles," rush ",actor.rush.volleys," corners ",actor.contacts.corner_grabs)


func react() -> void:
    if stopped or actor.dead:return
    weapon.brace(true)
    weapon.sight(true)
    for k in 565:
        if stopped or actor.dead:break
        track(.013-.093*cos(k*.04))
        if actor.can_see_target and k>23 and k%32==0:squeeze()
        if weapon.slot==2 and kit.rounds[2]==0:weapon.select(0)
        await tick()
    weapon.sight(false)
    for k in 98:
        if stopped:break
        track(-.16)
        await tick()


func route() -> void:
    var seed_value:=411071
    if args.has("--seed"):seed_value=int(args[args.find("--seed")+1])
    weapon.reseed(1934)
    actor.layers.choose_encounter(seed_value)
    await entry(true)
    event("CHASE",seed_value)
    await withdraw()
    await walk(19.52,7.17,true,.33)
    await follow([Vector2(19.46,4.91),Vector2(19.67,-1.819),Vector2(20.165,-8.185),
        Vector2(20.165,-10.769),Vector2(18.731,-12.583)],true)
    await use(&"fuse")
    await follow([Vector2(16.112,-12.852),Vector2(13.946,-12.853),Vector2(12.14,-12.568)],true)
    await use(&"revolver")
    check(kit.has_item(&"revolver") and kit.rounds[2]==6,"loaded revolver")
    weapon.select(2)
    await walk(12.49,-10.318,true,.163)
    await walk(12.49,-8.633,true,.163)
    event("MAGNUM",[actor.position,player.position,kit.snapshot()])
    await react()
    await follow([Vector2(10.513,-7.302),Vector2(10.47,-1.94),Vector2(18.516,-1.942),Vector2(20.746,-1.822)],true)
    await use(&"power")
    await wait_ticks(42)
    check(not kit.has_item(&"fuse") and doors.online,"power on")
    await follow([Vector2(19.664,2.856),Vector2(19.466,5.842),Vector2(19.693,7.475)],true)
    want=Map.LIFT+UP*1.41
    await wait_ticks(87)
    check(doors.ready_for_exit and doors.lift.travel>.99,"car arrived")
    await walk(24.213,7.492)
    await use(&"ride")
    want=Vector3(19.578,1.215,7.48)
    await wait_ticks(200)
    check(stage.success and stage.complete,"escaped")
    check(visible_flow>10,"visible flow while running")
    check(seen and exposed and crossed,"saw chase, rage and narrow")
    check(stage.get_node("Breach").broken,"wall broke")
    check(stage.vitals.hits>=13,"bullets hit")
    check(actor.dead and stage.vitals.kills==1,"monster down")
