extends SceneTree
## -- --test --props --audio-test [--stills]. The real contact planner
## chooses every plant, attack and recovery position in the chase.
const SCENE=preload("res://Main.tscn")
const FOLDER:="res://.work/paw/check/"
var lab:Node3D
var h:CharacterBody3D
var p:CharacterBody3D
var water:Node3D
var audio:Node
var tick:=0
var checks:=0
var failures:=0
var impacts:Array[Dictionary]=[]
var splashes:Array[Vector3]=[]
var located_sounds:=0
var preempted:=0
var mismatches:=0
var walls:=0
var slips:=0
var stills:=false
var screen:=false
var seen:Dictionary={}


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func _impact(index:int,at:Vector3,wet:bool,power:float) -> void:
    if wet!=(water.depth_at(at)>=.012):mismatches+=1
    if wet:
        if water.ejecta.sheets.is_empty() or water.ejecta.sheets[-1].frame.origin.distance_to(at)>.006:mismatches+=1
        if audio.active_audio:
            if splashes.has(at):located_sounds+=1
            # The mixer can prioritise a louder collision over a splash.
            elif audio.voices.all(func(voice:AudioStreamPlayer3D):return voice.playing):preempted+=1
            else:mismatches+=1
        var traced:=false
        for wave in water.waves:
            if wave.z<=.068 and Vector2(wave.x-at.x,wave.y-at.z).length()<.075:
                traced=true
                break
        if not traced:mismatches+=1
    elif water.dust.active.is_empty() or not water.dust.active[-1].origin.is_equal_approx(at):
        mismatches+=1
    impacts.append({"at":at,"tick":tick,"id":index,"wet":wet,"power":power})


func _placed(index:int,at:Vector3,pipe:bool) -> void:
    if not h.contacts.initialized:return
    var arm=h.contacts.arms[index]
    var floor_face:bool=water.floors.has(arm.hold.rid) and arm.hold.normal.y>.84
    if not floor_face:
        if pipe or arm.hold.normal.y<.5:walls+=1
        else:slips+=1
    var matched:=false
    for event in impacts:
        if event.tick==tick and event.id==index and event.at.distance_to(at)<.001:matched=true
    if matched!=(floor_face and not water.grate_at(at)):mismatches+=1


func _heard(sound:String,at:Vector3,_seconds:float) -> void:
    if sound=="splash":splashes.append(at)


func _place(start:float,distance:float) -> void:
    h.reset_at(Transform3D(Basis.IDENTITY,Vector3(.0,.0,start)))
    h.layers.enabled=false
    h.frenzy.next_roar=26.
    h.frenzy.next_burst=30.
    h.frenzy.next_spit=28.
    h.rush.next_rush=27.
    h.assault.next_grab=27.
    h.assault.next_jump=26.
    p.position=h.position+Vector3.BACK*distance
    p.reset_physics_interpolation()
    impacts.clear()
    splashes.clear()


func _chase(rage:bool) -> float:
    _place(-9.6,4.4)
    if rage:
        h.rage.armed=true
        h.rage._on_overflow(h.position)
        h.frenzy.next_roar=26.
        h.rush.next_rush=27.
    p.enabled=false
    p.camera.rotation.x=-.324
    p.camera.fov=61.
    var first:=true
    for i in 145:
        tick=i
        p.position=Vector3(.03,.002,h.position.z+4.4)
        p.reset_physics_interpolation()
        await physics_frame
        if first and h.contacts.initialized:
            check(impacts.is_empty(),"Initial supports do not kick up dust")
            first=false
        if screen and not impacts.is_empty():
            var event:=impacts.back() as Dictionary
            if tick-event.tick==5 and not seen.has(event.wet):
                seen[event.wet]=true
                await _picture(event)
    var dry:=0
    var wet:=0
    var sum:=.0
    var count:=0
    for e in impacts:
        if e.wet:wet+=1
        else:dry+=1
        if e.tick>30:
            sum+=e.power
            count+=1
    check(dry>=2 and wet>=2,"Chase rage=%s, %d dry, %d wet, mean strength %.3f"%[rage,dry,wet,sum/maxi(1,count)])
    check(count>4 and h.rage.is_active==rage,"Independent real strides in the intended gait")
    return sum/maxi(1,count)


func _attacks() -> void:
    _place(-11.4,4.93)
    var attack=h.assault
    var hammer=attack.hammer
    p.enabled=true
    hammer.probability=1.
    attack.next_grab=.644
    attack.last_hand=0
    attack.random.seed=86
    for i in 193:
        tick=i
        await physics_frame
        if hammer.impacts:break
    var slams:=0
    var strength:=.0
    for e in impacts:
        if e.tick==tick and e.id==hammer.impact_arm:
            slams+=1
            strength=e.power
    check(hammer.impacts==1 and slams==1 and strength>1.16,"One hammer landing and purchase, strength %.3f"%strength)
    _place(-11.4,5.37)
    attack.next_jump=1.041
    for i in 208:
        tick=i
        await physics_frame
        if attack.landings and attack.landing_shock<.041:break
    var trunks:=0
    var recovery:=0
    for e in impacts:
        if e.id==-1:trunks+=1
        elif trunks>0:recovery+=1
    check(attack.landings==1 and trunks==1 and recovery>0,"Body strikes the floor once before %d recovery palms"%recovery)


func _reject() -> void:
    h.set_physics_process(false)
    p.enabled=false
    var d:=lab.get_node("Debris")
    var at:=Vector3(.357,.0,-1.812)
    var slab:=lab.get_node("Corridor/Collision/Floor") as StaticBody3D
    impacts.clear()
    water._slammed(0,at,Vector3.RIGHT,Vector3.LEFT*7.,slab.get_rid())
    water._slammed(0,at+Vector3.UP*.13,Vector3.UP,Vector3.DOWN*7.,slab.get_rid())
    water._slammed(0,Vector3(0.,0.,-2.),Vector3.UP,Vector3.DOWN*7.,slab.get_rid())
    check(impacts.is_empty(),"Wall, elevated support and metal cover rejected")
    if d.enabled_here:
        var board:=d.get_node("Lath") as RigidBody3D
        board.freeze=true
        board.global_transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.177)
        for i in 3:await physics_frame
        water._slammed(0,at,Vector3.UP,Vector3.DOWN*9.,board.get_rid())
        water._landed(at,2.)
        check(impacts.is_empty(),"A board between a landing and a puddle blocks the impact")
    for i in 56:await physics_frame
    check(water.dust.active.is_empty() and water.ejecta.drops.is_empty() and water.ejecta.sheets.is_empty(),"No gas or spray remains after motion stops")
    if screen:
        check(water.dust.wisps.visible_instance_count==0 and water.ejecta.beads.visible_instance_count==0,"No orphaned GPU instances")
    check(water.grate_at(Vector3(19.99,.0,7.5)) and not water.grate_at(Vector3(20.1,.0,7.5)),
        "Channel stops at the last steel panel")
    if screen:
        var channel:float=water.ground.material_override.get_shader_parameter("drain_end")
        check(absf(channel-water.drain_end)<.001,"Wave shader uses the same channel")
    var dry:=Vector3(-1.27,.0,-1.81)
    for i in 12:
        water._slammed(0,dry,Vector3.UP,Vector3.DOWN*9.,slab.get_rid())
    check(water.dust.active.size()==water.dust.CAPACITY and water.ejecta.drops.is_empty(),"Many dry impacts stay in the dust budget")
    for i in 7:await physics_frame
    check(not water.dust.active.is_empty(),"A dry impact lingers briefly as the paw lifts")
    for i in 22:await physics_frame
    check(water.dust.active.is_empty(),"Fast dust clears in under half a second")


func _picture(event:Dictionary) -> void:
    # Keep the actual articulated hand, ripple pass, optics and lights.
    # The only change between the paired frames is the airborne material.
    await RenderingServer.frame_post_draw
    paused=true
    var label:="water" if event.wet else "dust"
    await _pair(event,label)
    if stills:
        var environment:Environment=lab.get_node("World").environment
        var fog:=environment.volumetric_fog_enabled
        var ssr:=environment.ssr_enabled
        environment.volumetric_fog_enabled=false
        environment.ssr_enabled=false
        await _pair(event,label+"-low")
        environment.volumetric_fog_enabled=fog
        environment.ssr_enabled=ssr
    paused=false


func _pair(event:Dictionary,label:String) -> void:
    var effects:=["Crowns","Spray"] if event.wet else ["PawDust"]
    var at:Vector2=p.camera.unproject_position(event.at)/root.get_visible_rect().size
    var before:Image
    var after:Image
    for on in [false,true]:
        for node in effects:water.get_node(node).visible=on
        for frame in 8:await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        if stills:image.save_png(FOLDER+label+("-on.png" if on else "-off.png"))
        if on:after=image
        else:before=image
    var side:=after.get_height()
    var extent:=Vector2i(Vector2(.216,.124)*side)
    var center:=Vector2i(at*Vector2(after.get_size()))
    var region:=Rect2i(center-extent,extent*2).intersection(Rect2i(Vector2i.ZERO,after.get_size()))
    var visible:=0
    var total:=.0
    for y in range(region.position.y,region.end.y):
        for x in range(region.position.x,region.end.x):
            var delta:=absf(after.get_pixel(x,y).get_luminance()-before.get_pixel(x,y).get_luminance())
            total+=delta
            if delta>14./255.:visible+=1
    var fraction:=float(visible)/maxi(1,region.get_area())
    check(fraction>(.0026 if event.wet else .017),
        "%s at %s, %d changed pixels (>14/255), %.2f%% of contact window, mean difference %.2f/255"%[
            label,center,visible,fraction*100.,255.*total/maxi(1,region.get_area())])


func _initialize() -> void:
    await process_frame
    screen=DisplayServer.get_name()!="headless"
    stills=screen and OS.get_cmdline_user_args().has("--stills")
    if stills:DirAccess.make_dir_recursive_absolute(FOLDER)
    lab=SCENE.instantiate()
    water=lab.get_node("Water")
    water.simulate_without_display=true
    root.add_child(lab)
    h=lab.get_node("Hunter")
    p=lab.get_node("Player")
    audio=lab.get_node("Acoustics")
    water.ground_impact.connect(_impact)
    audio.heard.connect(_heard)
    h.contacts.placed.connect(_placed)
    var walk:=await _chase(false)
    var run:=await _chase(true)
    if screen:check(seen.size()==2,"Both impact surfaces reached the viewing frustum")
    check(run>walk*1.14,"Faster footfalls transfer more energy")
    if OS.get_cmdline_user_args().has("--audio-test"):
        check(audio.active_audio and located_sounds>=4,"%d spatial splashes, %d lower priority contacts in a full mixer"%[located_sounds,preempted])
    await _attacks()
    check(walls>2,"No impact from %d wall and pipe supports, %d contacts on objects"%[walls,slips])
    check(mismatches==0,"All cues match contact, surface, sound and wave, %d discrepancies"%mismatches)
    await _reject()
    await audio.stop_and_drain()
    lab.free()
    print("Paws %d/%d"%[checks-failures,checks])
    quit(1 if failures>0 else 0)
