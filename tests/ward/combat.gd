extends "res://tests/ward/circuit.gd"
## Play through the same gate, using the actual loadout. No actor state
## or target/body coordinates are written. Shoot on sight, backing up.

func fire(step:int) -> void:
    if weapon.action.loading:return
    var round_count:int=kit.rounds[0]
    if round_count==0:
        if kit.count_item(&"pistol_ammo")>0:
            weapon.reload()
            event("RELOAD",kit.snapshot())
        return
    if step%16==0:
        weapon.squeeze(true)
        weapon.squeeze(false)


func route() -> void:
    weapon.reseed(1934)
    actor.layers.choose_encounter(411071)
    var stand:=args.has("--stand")
    await entry(not stand)
    if stand:
        want=Vector3(0.,1.211,-4.7)
        await wait_ticks(1540)
        check(stage.complete and not stage.success,"player death")
        check(stage.vitals.health==0 and not stage.vitals.loss.is_empty(),"cause")
        return
    check(kit.count_item(&"pistol_ammo")==23,"found three spare boxes")
    weapon.brace(true)
    weapon.sight(true)
    var next:=0
    var targets:=[Vector2(.0,7.31),Vector2(5.36,7.51),Vector2(11.25,7.51),Vector2(18.731,7.5)]
    for k in 1620:
        if stopped or actor.dead:break
        var position:Vector3=actor.behavior.skull_position
        var face:=actor.global_basis.z
        want=position+face*.392+UP*(.036 if k<192 else -.122)
        fire(k)
        var at:Vector2=targets[next]
        var dir:=Vector3(at.x,.0,at.y)-player.position
        dir.y=.0
        if dir.length()<.415 and next<targets.size()-1:next+=1
        var local:=player.global_basis.transposed()*dir.normalized()
        var lead:=actor.position.distance_to(player.position)
        var speed:=smoothstep(6.39,3.8,lead)
        player.test_sprint=(lead<4.64 or weapon.action.loading) and dir.length()>.30
        player.test_input=Vector2(local.x,local.z)*speed*minf(1.,dir.length()*2.13)
        await tick()
    weapon.sight(false)
    player.test_input=Vector2.ZERO
    await wait_ticks(222)
    check(stage.vitals.hits>=18,"fire at moving body")
    check(actor.dead and stage.vitals.kills==1,"monster down")
    check(actor.rage.is_active and exposed,"spill and rage")
    if actor.dead:
        check(actor.collapse.finished,"settled")
        var count:int=stage.vitals.taken
        await walk(18.314,7.48)
        check(stage.vitals.taken==count,"no ghost attacks")
        check(stage.vitals.shots<=35,"finite reserves")
        check(stage.vitals.shots+kit.rounds[0]+kit.count_item(&"pistol_ammo")==35,"conservation")
    event("BATTLE",[stage.vitals.shots,stage.vitals.hits,stage.vitals.remaining,kit.snapshot()])

