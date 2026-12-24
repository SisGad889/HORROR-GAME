extends SceneTree
## Run with --fixed-fps 30 and 60, both with -- --test --combat.
## Headless checks the timing curve. Vulkan also exercises the real gun rig.
const Powder=preload("res://combat/effects/powder.gd")
var checks:=0
var failures:=0


func check(ok:bool,message:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL ",message)


func timing() -> void:
    for fps:int in [30,60]:
        var ticks:=60/fps
        for phase in ticks:
            var elapsed:=.0
            for frame in 6:
                var age:=.0
                for tick in ticks:
                    if frame==0 and tick<phase:continue
                    age=Powder.flash_age(elapsed,7,7+frame)
                    elapsed+=1./60.
                var expected:=.0 if frame==0 else elapsed-1./60.
                check(is_equal_approx(age,expected),"Flash age at %d Hz, phase %d, frame %d"%[fps,phase,frame])
    check(Powder.flash_age(1.,7,7)==1.,"No stale flash after a suspended window")


func visible_guns() -> void:
    var stage:Node=load("res://combat/Gallery.tscn").instantiate()
    root.add_child(stage)
    var player:=stage.get_node("Player")
    player.set_physics_process(false)
    player.position=Vector3(.17,.0,-1.91)
    stage.get_node("Hunter").set_physics_process(false)
    player.camera.look_at(Vector3(1.86,1.301,-3.18))
    var rig:=stage.get_node("Weapons")
    rig.reseed(21571)
    var shots:=stage.get_node("Ballistics")
    var fx:Node=shots.powder
    for slot:int in [0,2]:
        rig.select(slot)
        for _i in 49:await physics_frame
        for phase in 2:
            for _i in 23:await physics_frame
            await RenderingServer.frame_post_draw
            for _i in phase+1:await physics_frame
            var before:int=shots.shots
            rig.squeeze(true)
            rig.squeeze(false)
            await RenderingServer.frame_post_draw
            var id:="slot %d phase %d"%[slot,phase]
            check(shots.shots==before+1 and shots.last.slot==slot,"Fired "+id)
            check(fx.lamp.visible and is_equal_approx(fx.peak,fx.lamp.light_energy),"First peak "+id)
            check(fx.flashes[0].visible and fx.flashes[1].visible==(slot==2),"Visible jets "+id)
            print("Pulse ",id," first draw after ",roundi(fx.age*60.)," ticks, energy ",fx.lamp.light_energy,"/",fx.peak)
            var start:=Engine.get_physics_frames()
            await RenderingServer.frame_post_draw
            if Engine.get_physics_frames()>start:
                check(not fx.lamp.visible or fx.lamp.light_energy<fx.peak,"Peak fades "+id)
            for _i in 6:await physics_frame
            check(not fx.lamp.visible and not fx.flashes[0].visible,"Short pulse "+id)
    await stage.get_node("Acoustics").stop_and_drain()
    stage.free()


func _initialize() -> void:
    await process_frame
    timing()
    if DisplayServer.get_name()!="headless":await visible_guns()
    print("Muzzle checks ",checks-failures,"/",checks)
    quit(1 if failures else 0)
