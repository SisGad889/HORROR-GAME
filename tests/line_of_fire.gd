extends SceneTree
## bash .work/head.sh tests/line_of_fire.gd --combat
## Run the real Gallery above the corridor. A thin plate alternates between
## the camera's ray and the bore. A second wall catches every passing round.
const GALLERY=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const Breach=preload("res://combat/breach.gd")
const BORE_LIMIT:=.00062

var lab:Node3D
var player:CharacterBody3D
var eyes:Camera3D
var rig:Rig
var ballistics:Node
var target:StaticBody3D
var failures:=0
var checks:=0
var shots:=0
var expected_shots:=0
var last:Dictionary={}
var tip_error:=.0
var bore_error:=.0


func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:failures+=1
    print("PASS " if ok else "FAIL ",label)


func ticks(count:int) -> void:
    for i in count:await physics_frame


func box(label:String,at:Vector3,size:Vector3,body:StaticBody3D=null) -> StaticBody3D:
    if body==null:
        body=StaticBody3D.new()
        body.name=label
        body.collision_layer=Breach.WALL
        body.collision_mask=0
        lab.add_child(body)
        body.global_position=at
    var shape:=BoxShape3D.new()
    shape.size=size
    var part:=CollisionShape3D.new()
    part.name=label
    part.shape=shape
    part.position=body.to_local(at)
    body.add_child(part)
    return body


func cast(a:Vector3,b:Vector3) -> Dictionary:
    var query:=PhysicsRayQueryParameters3D.create(a,b,Breach.WALL|Breach.RUBBLE)
    query.hit_from_inside=true
    return lab.get_world_3d().direct_space_state.intersect_ray(query)


func tip() -> Vector3:
    return rig.arms.models[rig.slot].to_global(Rig.TIPS[rig.slot])


func breech() -> Vector3:
    return rig.arms.models[rig.slot].to_global(Vector3(.0,Rig.TIPS[rig.slot].y,.0))


func axis() -> Vector3:
    return -rig.arms.models[rig.slot].global_basis.z.normalized()


func record(slot:int,origin:Vector3,ray:Vector3,muzzle:Transform3D,_energy:float) -> void:
    # Sample during the signal. Recoil and later animation can displace the
    # weapon before a test which inspects only the next pose.
    shots+=1
    var end:=tip()
    var bore:=axis()
    var eye:=eyes.global_position
    var view:=-eyes.global_basis.z
    tip_error=maxf(tip_error,maxf(origin.distance_to(end),muzzle.origin.distance_to(end)))
    bore_error=maxf(bore_error,ray.angle_to(bore))
    var impact:=cast(end,end+ray*30.)
    var report:Dictionary=ballistics.last
    var point:Vector3=report.get("point",Vector3.INF)
    var expected:Vector3=impact.get("position",Vector3.ZERO)
    last={
        "slot":slot,"tip":end,"bore":bore,"ray":ray,"point":point,
        "eye_angle":view.angle_to(ray),"body":impact.get("collider"),
        "view":cast(eye,eye+view*30.).get("collider"),
        "parallel":cast(eye,eye+ray*30.).get("collider"),
        "clear":cast(eye,end).is_empty() and cast(breech(),end).is_empty(),
        "valid":slot==rig.slot and ray.is_normalized() and ray.angle_to(bore)<BORE_LIMIT and
            muzzle.basis.z.angle_to(-bore)<.00001 and muzzle.origin.distance_to(end)<.00002 and
            origin.distance_to(end)<.00002 and report.origin.distance_to(end)<.00002 and
            report.direction.distance_to(ray)<.00001 and point.distance_to(expected)<.0002
    }


func press() -> void:
    rig.squeeze(true)
    rig.squeeze(false)


func fire(label:String,wall:StaticBody3D) -> bool:
    expected_shots+=1
    var total:=shots
    var ammo:=rig.rounds[rig.slot]
    press()
    await physics_frame
    var ok:bool=shots==total+1 and rig.rounds[rig.slot]==ammo-1 and last.valid and last.clear and last.body==wall
    check(ok,label)
    if not ok:print("  signals ",shots-total," expected ",wall.name," shot ",last)
    return ok


func parallax() -> void:
    var eye:=eyes.global_position
    var plate:=box("Plate",eye-eyes.global_basis.z*1.22,Vector3(.108,.71,.043))
    await ticks(3)
    if await fire("Camera obstruction does not stop the muzzle ray",target):
        check(last.view==plate and last.parallel==plate,"Both possible eye rays intersect the plate")
        print("  Muzzle offset ",eyes.to_local(last.tip)," view to shot ",rad_to_deg(last.eye_angle)," deg")
    await ticks(52)
    plate.global_position=tip()+axis()*.69
    await ticks(3)
    if await fire("Cover in the bore stops the shot in front of the backstop",plate):
        check(last.view==target,"The camera has a clear line around the plate")
    plate.free()
    await ticks(53)


func corner() -> void:
    var eye:=eyes.global_position
    var extended:=tip()
    var jamb:=box("Jamb",eye.lerp(extended,.64),Vector3(.063,.94,.055))
    await ticks(5)
    check(cast(eye,extended).get("collider")==jamb and cast(eye,tip()).is_empty(),
        "An offset jamb intercepts the reach and the live muzzle stays outside")
    check(cast(eye,eye-eyes.global_basis.z*12.).get("collider")==target,"The eye can see past this corner")
    var total:=shots
    var ammo:=rig.rounds[rig.slot]
    press()
    await ticks(2)
    check(shots==total and rig.rounds[rig.slot]==ammo,"No discharge through the obstructed corner")
    # Two distinct faces of a wall may share a body and RID in Jolt.
    box("Return",eye+axis()*.81,Vector3(.35,.47,.04),jamb)
    await ticks(3)
    var other:=cast(eye,eye+axis()*.90)
    check(other.get("collider")==jamb and other.shape!=cast(eye,extended).get("shape"),
        "A different face of the same body now intersects the eye ray")
    press()
    await physics_frame
    check(shots==total and rig.rounds[rig.slot]==ammo,"A second face cannot unlock the blocked reach")
    jamb.free()
    await ticks(6)
    check(shots==total and rig.ready_to_fire,"Clearing the corner discards the blocked trigger press")
    await ticks(26)


func side_corner() -> void:
    # With a long weapon, eye-to-tip can miss a jamb clipping the cylinder.
    # Place its inner edge 6 mm across the unimpeded bore.
    var rear:=breech()
    var end:=tip()
    var edge:=rear.lerp(end,.18)-Vector3.RIGHT*.006
    var slab:=box("SideCorner",edge+Vector3.RIGHT*.4,Vector3(.8,1.,.018))
    await ticks(5)
    check(cast(rear,end).get("collider")==slab and cast(eyes.global_position,end).is_empty(),
        "Only the actual barrel intersects the side jamb in the extended pose")
    var clear:=cast(breech(),tip()).is_empty()
    check(clear,"The live barrel clears the side jamb before firing")
    var total:=shots
    var ammo:=rig.rounds[rig.slot]
    press()
    await physics_frame
    # Retraction can fully clear this edge, or the rig may block the trigger.
    # A bullet must never start on the far side of an intersecting barrel.
    var ok:=shots==total and rig.rounds[rig.slot]==ammo
    if shots>total:
        expected_shots+=1
        ok=shots==total+1 and last.valid and last.clear and rig.rounds[rig.slot]==ammo-1
    check(ok,"A clipped revolver cannot launch a round from beyond the jamb")
    if not clear or not ok:
        print("  Breech ",eyes.to_local(breech())," tip ",eyes.to_local(tip()),
            " side edge ",eyes.to_local(edge)," rounds fired ",shots-total)
    slab.free()
    await ticks(58)


func contact() -> void:
    rig.sight(true)
    await ticks(30)
    var eye:=eyes.global_position
    var wall:=box("Contact",eye+Vector3(.0,.0,-.35),Vector3(1.7,1.4,.064))
    await ticks(4)
    var face:=wall.global_position.z+.032
    check(rig.aim>.99 and tip().z>face+.012,"Aiming against a wall keeps the muzzle on the near side")
    if await fire("A direct shot into cover hits its front face",wall):
        check(absf(last.point.z-face)<.0002 and last.tip.z>face,"The shot ends before the far face")
    await ticks(45)
    wall.free()
    if await fire("First free tick launches from the still retracted muzzle",target):
        var gun:=rig.arms.models[rig.slot]
        var sight:=gun.to_global(Vector3(.0,Rig.SIGHTS[rig.slot],.0))
        var drift:=(sight-eyes.global_position).slide(last.bore).length()
        print("  Retracted muzzle ",eyes.to_local(last.tip),", eye to sight line %.3f mm"%(drift*1000.))
    await ticks(41)
    var chip:=box("Masonry",eye+Vector3(.0,-.02,-.40),Vector3(.39,.25,.107))
    chip.collision_layer=Breach.RUBBLE
    await ticks(4)
    check(tip().z>chip.global_position.z+.0535,"Detached masonry still shortens the reach")
    await fire("A round cannot start beyond the detached block",chip)
    chip.free()
    rig.sight(false)
    await ticks(55)


func turn(aimed:bool,paired:=false) -> void:
    rig.brace(paired)
    rig.sight(aimed)
    await ticks(29)
    var gun:=rig.arms.models[rig.slot]
    var rest:=-gun.transform.basis.z.normalized()
    var yaw:=.51 if aimed else -.51
    var pitch:=.094
    player.rotate_y(yaw)
    eyes.rotation.x+=pitch
    await physics_frame
    var lag:=-gun.transform.basis.z.normalized()
    var error:=lag.angle_to(rest)
    var settle:=1
    var hz:=Engine.physics_ticks_per_second
    for i in range(2,ceili(.7*hz)+1):
        await physics_frame
        if (-gun.transform.basis.z).angle_to(rest)>.012:settle=i
    print("  Slot ",rig.slot," ADS ",aimed," paired ",paired," initial lag %.2f deg, settled by %.3f s"%[
        rad_to_deg(error),(settle+1.)/hz])
    check((lag.x-rest.x)*yaw>.0 and error>.02 and error<absf(yaw),"The bore trails the camera after a quick turn")
    check((settle+1.)/hz<=.6,"The wrist reacquires its original alignment without persistent drift")
    var previous:=tip()
    player.rotate_y(-yaw)
    eyes.rotation.x-=pitch
    player.position.x+=.043
    if await fire("Trigger during the return turn follows this tick's moving bore",target):
        check(last.tip.distance_to(previous)>.045 and last.eye_angle>.02,
            "The moving shot differs from the old pose and from the eye ray")
    rig.sight(false)
    rig.brace(false)
    await ticks(52)


func run() -> bool:
    lab=GALLERY.instantiate()
    root.add_child(lab)
    player=lab.get_node("Player")
    eyes=player.get_node("Eyes")
    rig=lab.get_node("Weapons")
    ballistics=lab.get_node("Ballistics")
    lab.get_node("Hunter").set_physics_process(false)
    player.set_physics_process(false)
    player.position=Vector3(.0,12.,.0)
    eyes.rotation=Vector3.ZERO
    rig.reseed(1567)
    rig.fired.connect(record)
    target=box("Backstop",eyes.global_position+Vector3(.0,.0,-7.05),Vector3(25.,14.,.10))
    await ticks(20)
    await parallax()
    await corner()
    await contact()
    await turn(false)
    await turn(true,true)
    rig.select(2)
    await ticks(37)
    check(rig.slot==2 and rig.ready_to_fire,"Revolver is drawn")
    await parallax()
    await side_corner()
    await turn(true)
    await turn(false,true)
    print("  Shots ",shots," maximum offset %.4f mm, angular error %.7f rad"%[tip_error*1000.,bore_error])
    check(shots==expected_shots and ballistics.shots==shots and tip_error<.00002 and bore_error<BORE_LIMIT,
        "Every resolved shot originated at the current tip and followed the bore")
    return true


func _initialize() -> void:
    if not OS.get_cmdline_user_args().has("--combat"):
        push_error("Use --combat to enable the weapon rig")
        quit(2)
        return
    await process_frame
    check(await run(),"The complete range exercise ran")
    print("Line of fire ",checks-failures,"/",checks)
    if lab:
        await lab.get_node("Acoustics").stop_and_drain()
        for i in 12:await physics_frame
        lab.free()
    quit(1 if failures>0 else 0)
