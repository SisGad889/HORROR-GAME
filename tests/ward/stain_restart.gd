extends "res://tests/ward/combat.gd"
## Pause after a wet physics step and before the render-time atlas read.
## The menu owns teardown and reload. Never manually stop the old workers.
const CHAPTER:="res://level/Shift.tscn"


func fight() -> bool:
    stage=current_scene
    player=stage.player
    actor=stage.actor
    kit=stage.inventory
    weapon=stage.get_node("Weapons")
    doors=stage.machinery
    points=stage.supplies
    weapon.reseed(1934)
    actor.layers.choose_encounter(411071)
    await entry(true)
    weapon.brace(true)
    weapon.sight(true)
    var trauma:=stage.get_node("Trauma")
    for k in 166:
        if stopped:break
        want=actor.behavior.skull_position+actor.global_basis.z*.392+UP*.036
        player.test_input=Vector2(0.,smoothstep(6.39,3.8,actor.position.distance_to(player.position)))
        fire(k)
        await tick()
        # Read the previous tick, then let one more complete unobserved.
        if k%16!=9 or stage.vitals.hits<3:continue
        var state:Dictionary=trauma.mesh.census()
        if state.attached<64 or state.fluid_pixels<512:continue
        print("LIVE hits=",stage.vitals.hits," attached=",state.attached," texels=",state.fluid_pixels)
        await process_frame
        return true
    return false


func _initialize() -> void:
    await process_frame
    args=OS.get_cmdline_user_args()
    if not args.has("--test") or not args.has("--shift") or not args.has("--combat"):
        print("Use -- --test --props --shift --combat --breach --ui-test --audio-test")
        quit(2)
        return
    root.get_node("Options").storage=""
    if change_scene_to_file(CHAPTER)!=OK:
        quit(2)
        return
    await scene_changed
    var live:=await fight()
    if not check(live,"shots produced a flowing wound"):
        quit(1)
        return
    var old:=current_scene.get_instance_id()
    var mask:WeakRef=weakref(current_scene.get_node("Trauma").mesh)
    var liquid:WeakRef=weakref(actor.blood.solver)
    var menu:=current_scene.get_node("Interface")
    var event:=InputEventKey.new()
    event.keycode=KEY_ESCAPE
    event.physical_keycode=KEY_ESCAPE
    event.pressed=true
    root.push_input(event,true)
    event.pressed=false
    root.push_input(event,true)
    if not check(paused and menu.active and menu.resume.has_focus(),"Escape pauses between physics and rendering"):
        quit(1)
        return
    if args.has("--quit-wet"):
        print("EXIT DURING PAINT failures=",failures)
        if failures:quit(1)
        else:menu._finish_session(false)
        return
    menu.restart.pressed.emit()
    var until:=Time.get_ticks_msec()+60000
    while Time.get_ticks_msec()<until:
        await process_frame
        if current_scene and current_scene.get_instance_id()!=old:break
    if not check(current_scene!=null and current_scene.get_instance_id()!=old and not paused,"pause button reloaded the chapter"):
        quit(1)
        return
    await process_frame
    check(mask.get_ref()==null and liquid.get_ref()==null,"previous skin and liquid workers released")
    var fresh:=current_scene.get_node("Trauma")
    var state:Dictionary=fresh.mesh.census()
    check(fresh.mesh.take_stain().is_empty() and state.attached==0 and state.wet_pixels==0,"no stain survived reload")
    check(current_scene.actor.blood.solver.metrics(true).injected==0.,"no old drops in the room")
    check(current_scene.vitals.shots==0 and current_scene.inventory.slot==-1,"unarmed after reload")
    await current_scene.get_node("Acoustics").stop_and_drain()
    print("STAIN RESTART checks=%d failures=%d"%[checks,failures])
    quit(1 if failures>0 else 0)
