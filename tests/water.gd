extends SceneTree
## -- --test --props [--stills]. The real saliva sweep, native blood solver,
## Jolt and the normal walking controller supply the impact positions.
const SCENE=preload("res://Main.tscn")
const GALLERY=preload("res://combat/Gallery.tscn")
const FOLDER:="res://.work/basin/water/"
const WET:=Vector3(.357,0.,-1.812)
const DRY:=Vector3(-1.27,0.,-1.81)
var failures:=0
var checks:=0
var stills:=false
var landing:=Vector3.INF


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func save(label:String) -> void:
    if not stills:return
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(FOLDER+label+".png")


func _paws(lab:Node3D) -> void:
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var water=lab.get_node("Water")
    p.enabled=false
    h.stop=false
    h.reset_at(Transform3D(Basis.IDENTITY,Vector3(.0,.0,-6.84)))
    h.frenzy.next_roar=26.
    h.frenzy.next_burst=30.
    h.frenzy.next_spit=28.
    h.rush.next_rush=27.
    h.assault.next_grab=27.
    h.assault.next_jump=26.
    h.set_physics_process(true)
    var first:int=water.claw_hits
    var traced:=false
    for i in 106:
        p.position=Vector3(.03,.002,h.position.z+4.4)
        p.reset_physics_interpolation()
        await physics_frame
        if not h.contacts.initialized:continue
        for arm in h.contacts.arms:
            if not arm.grounded():continue
            for f in arm.fingers:
                if not water.planted.has(f.get_instance_id()):continue
                for wave in water.waves:
                    var delta:=Vector2(f.tip.x-wave.x,f.tip.z-wave.y)
                    if wave.z<.034 and delta.length()<.001:traced=true
    check(water.claw_hits>first and traced,"A planted claw emits at the solved fingertip")
    h.set_physics_process(false)
    for i in 2:await physics_frame
    check(water.planted.is_empty(),"Suspending the contact solver releases its water contacts")


func _shooting() -> void:
    var lab:=GALLERY.instantiate()
    var water=lab.get_node("Water")
    water.simulate_without_display=true
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var b=lab.get_node("Ballistics")
    var events=lab.get_node("Events")
    p.enabled=false
    p.position=Vector3(.17,.002,-.27)
    p.camera.position.y=.621
    p.camera.look_at(WET)
    p.reset_physics_interpolation()
    for i in 12:await physics_frame
    h.set_physics_process(false)
    h.saliva.drops.clear()
    water.waves.clear()
    var start:=WET+Vector3.UP*.61
    b._shot(1,start,Vector3.DOWN,Transform3D(Basis(Vector3.RIGHT,-PI*.5),start),1.)
    check(b.last.get("surface")=="concrete" and b.last.get("wet",false) and water.wet_hits==1,"Wet concrete identified on the resolved ray")
    check(water.ejecta.sheets.size()==1 and water.ejecta.drops.size()>12,"The strike throws a sheet and separate beads")
    var chips:int=b.spall.chips
    for i in 100:
        await physics_frame
        if i in [3,8,16,39]:await save("08_splash_%02d"%i)
    check(events.amounts.get("dust",0)==0 and chips>0,"Submerged masonry still chips without a dry dust cue")
    check(water.fragment_hits>0 and water.ejecta.returns>0,"Stone and falling beads disturb the surface on actual contact")
    check(water.ejecta.drops.is_empty() and water.ejecta.sheets.is_empty(),"The splash clears its airborne slots")
    start=DRY+Vector3.UP*.61
    b._shot(1,start,Vector3.DOWN,Transform3D(Basis(Vector3.RIGHT,-PI*.5),start),1.)
    for i in 15:await physics_frame
    check(b.last.get("surface")=="concrete" and not b.last.get("wet",true) and events.amounts.get("dust",0)==1,"Dry concrete keeps the ordinary response")
    for point:Vector3 in [Vector3(.132,.0,-2.16),Vector3(-.69,.0,-12.1),Vector3(.65,.0,5.3),Vector3(15.,.0,8.18),Vector3(3.21,.0,7.5)]:
        var ray:Dictionary=b.barrier(point+Vector3.UP*.25,Vector3.DOWN,.4)
        var steel:bool=not ray.is_empty() and b.strike(ray,Vector3.DOWN,1.)=="steel"
        check(steel and not b.last_wet and water.wet_hits==1,"Metal cover at %s"%point)
    water.waves.clear()
    for i in 156:water.ripple_at(Vector3(-.46,.0,-13.+i*.117),1.72)
    check(water.waves.size()==water.CAPACITY and not water.ripple_at(WET,.25),"A small packet cannot evict a fresh, stronger crest")
    check(water.shot(WET,Vector3.DOWN,.75) and water.wet_hits==2,"A full ripple pool still identifies and splashes wet shots")
    for i in 8:water.ejecta.eject(WET,Vector3.FORWARD*.3,1.51,40,true)
    check(water.ejecta.sheets.size()==water.ejecta.MAX_SHEETS and water.ejecta.drops.size()==water.ejecta.MAX_DROPS,"Rapid impacts stay within both spray budgets")
    # A stone from the dry shot may roll into a pool seconds later. Start
    # the full wave lifetime again at every real contact.
    var quiet:=0
    var prior:=-1
    var lifetime:=ceili(1.48*Engine.physics_ticks_per_second)
    for i in 6*Engine.physics_ticks_per_second:
        await physics_frame
        var hits:int=water.fragment_hits+water.collisions+water.splashes+water.ejecta.returns
        quiet=quiet+1 if hits==prior and water.ejecta.drops.is_empty() else 0
        prior=hits
        if quiet>=lifetime:break
    check(quiet>=lifetime and water.waves.is_empty(),"Secondary waves settle after the last contact")
    await lab.get_node("Acoustics").stop_and_drain()
    lab.free()


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    var water=lab.get_node("Water")
    water.simulate_without_display=true
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var d=lab.get_node("Debris")
    var display:=DisplayServer.get_name()!="headless"
    stills=display and OS.get_cmdline_user_args().has("--stills")
    if stills:DirAccess.make_dir_recursive_absolute(FOLDER)
    h.stop=true
    p.camera.rotation.x=-.58
    for i in 12:await physics_frame
    h.set_physics_process(false)
    h.saliva.drops.clear()
    water.waves.clear()
    check(water.floor_ids.size()==2,"Both physical slabs registered")
    check(water.depth_at(WET)>.06 and water.depth_at(DRY)<-.03,"Wet and dry points in the flashlight cone")
    var seam:=Vector3(1.86,.0,7.83)
    check(absf(water.depth_at(seam+Vector3.RIGHT*.0002)-water.depth_at(seam-Vector3.RIGHT*.0002))<.035,"Continuous waterline across the corner seam")
    check(water.depth_at(seam)>.012,"No one-point gap on the exact shared boundary")
    check(not water.ripple_at(Vector3(.119,.0,-1.81),1.) and not water.ripple_at(Vector3(.65,.0,5.3),1.),"Metal grates do not emit water waves")
    check(not water.ripple_at(DRY,.92) and not water.ripple_at(WET+Vector3.UP*.11,.7),"Dry screed and elevated objects stay still")
    water.spray(PackedVector3Array([WET,Vector3(3.,4.,-1),DRY,Vector3(8.,8.,water.floor_ids[0])]))
    check(water.waves.is_empty(),"Wall and dry impacts rejected")
    var across:=Vector3(2.19,0.,7.813)
    water.spray(PackedVector3Array([WET,Vector3(2.,2.,water.floor_ids[0]),across,Vector3(3.,4.,water.floor_ids[1])]))
    check(water.waves.size()==2,"Simultaneous hits in separated pools do not merge")
    water.waves.clear()
    water.splashes=0
    await save("01_still")
    h.saliva.landed.connect(func(at:Vector3,_r:float):landing=at)
    h.saliva._spawn(WET+Vector3.UP*.29,Vector3.DOWN,.009)
    for i in 50:
        await physics_frame
        h.saliva.solid.space=h.get_world_3d().direct_space_state
        h.saliva._drops(1./60.)
        if i==3:check(water.waves.is_empty(),"No wave while the bead is airborne")
        if i==12:
            var origin:=Vector3.INF
            if water.waves.size()==1:origin=Vector3(water.waves[0].x,.0,water.waves[0].y)
            check(landing.is_finite() and origin.distance_to(landing)<.001,"Saliva wave at the measured floor contact")
        if i==19:await save("02_bead")
    check(water.waves.is_empty(),"Bead dissipated")
    if d.enabled_here:
        var board:=d.get_node("Lath") as RigidBody3D
        var rest:=board.global_transform
        board.freeze=true
        board.global_transform=Transform3D(Basis.IDENTITY,WET+Vector3.UP*.37)
        board.reset_physics_interpolation()
        landing=Vector3.INF
        h.saliva._spawn(WET+Vector3.UP*.58,Vector3.DOWN,.009)
        for i in 18:
            await physics_frame
            h.saliva.solid.space=h.get_world_3d().direct_space_state
            h.saliva._drops(1./60.)
        check(landing.is_finite() and landing.y>.36 and water.waves.is_empty(),"A board intercepts the bead above the water")
        board.global_transform=rest
        board.freeze=false
        board.reset_physics_interpolation()
    h.saliva.ripple_at(WET,.85)
    h.saliva.ripple_at(WET+Vector3.RIGHT*.022,.27)
    check(water.waves.size()==1 and water.waves[0].w>.8,"A cluster retains the largest impulse")
    h.saliva.ripple_at(WET+Vector3(.19,0.,-.145),.47)
    check(water.waves.size()==2,"Crossing crests have independent origins")
    for i in 68:
        await physics_frame
        if i in [3,9,16,24,36,67]:await save("03_wave_%02d"%i)
    check(water.waves.is_empty(),"No standing ripples after a palm lifts")
    if display:
        check(water.ground.material_override.get_shader_parameter("wave_count")==0,"Shader returns to its static path")
    if d.enabled_here:
        var stone:=d.get_node("Chip60") as RigidBody3D
        stone.global_transform=Transform3D(Basis.IDENTITY,WET+Vector3.UP*.83)
        stone.linear_velocity=Vector3.DOWN*.54
        stone.angular_velocity=Vector3.ZERO
        stone.reset_physics_interpolation()
        stone.sleeping=false
        var hits:int=water.collisions
        for i in 60:
            await physics_frame
            if i==9:check(water.collisions==hits,"No impact from a falling object before contact")
            if i==36:await save("04_stone")
        check(water.collisions>hits,"Jolt debris contact enters the water")
    var pos:=WET+Vector3(-.14,.443,-.16)
    h.blood.solver.emit_stream(pos,pos+Vector3.UP*.01,Vector3.DOWN*2.7,9.,.31,1)
    for i in 40:
        await physics_frame
        if i==17:await save("05_blood")
    check(water.splashes>0,"BloodField parcels reaching a submerged floor launch waves")
    p.camera.rotation.x=-1.24
    p.test_input=Vector2(0.,1.)
    for i in 83:
        await physics_frame
        if i in [38,61,79]:await save("06_step_%02d"%i)
    check(water.wet_steps>0,"Walking the actual controller crosses a puddle")
    p.test_input=Vector2.ZERO
    for i in 30:await physics_frame
    var count:int=water.wet_steps
    for i in 120:await physics_frame
    check(count==water.wet_steps and water.waves.is_empty(),"Standing still does not inject waves")
    p.position=Vector3(.46,.002,1.57)
    p.reset_physics_interpolation()
    p.test_sprint=true
    p.test_input=Vector2(0.,-1.)
    for i in 62:await physics_frame
    check(water.wet_steps>count and water.step_index==p.feet.count,"Sprinting follows the support feet")
    p.test_input=Vector2.ZERO
    p.test_sprint=false
    for i in 96:await physics_frame
    for i in 210:
        water.ripple_at(Vector3(.29,.0,-3.15+i*.097),.31+.02*(i%13))
    check(water.waves.size()==water.CAPACITY,"Bounded storm of impacts")
    for i in 19:await physics_frame
    check(water.ripple_at(WET,.29) and water.waves.size()==water.CAPACITY,"New droplets replace fading crests under load")
    for i in 85:await physics_frame
    check(water.waves.is_empty(),"All wave slots are released")
    if stills:
        p.enabled=false
        p.global_position=Vector3(.32,.01,7.53)
        p.rotation.y=-PI/2.
        p.camera.rotation.x=-.553
        p.reset_physics_interpolation()
        var env:Environment=lab.get_node("World").environment
        var ssr:=env.ssr_enabled
        var fog:=env.volumetric_fog_enabled
        var scale:=root.scaling_3d_scale
        for quality in ["lit","low"]:
            if quality=="low":
                env.ssr_enabled=false
                env.volumetric_fog_enabled=false
                root.scaling_3d_scale=.65
            for i in 82:
                await physics_frame
                if i==17:water.ripple_at(across,.94)
                if i in [16,28,40,81]:await save("07_%s_%02d"%[quality,i])
        env.ssr_enabled=ssr
        env.volumetric_fog_enabled=fog
        root.scaling_3d_scale=scale
    await _paws(lab)
    print("Wet steps %d, debris %d, blood %d, claws %d"%[water.wet_steps,water.collisions,water.splashes,water.claw_hits])
    await lab.get_node("Acoustics").stop_and_drain()
    lab.free()
    await _shooting()
    print("Water %d/%d"%[checks-failures,checks])
    quit(1 if failures>0 else 0)
