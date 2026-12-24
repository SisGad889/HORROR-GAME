extends SceneTree
## Exact Jolt vs. shared arm/tissue prefilter, including compound shapes,
## boundary probes, changed scenes, unsupported layers and overflow.
const Direct=preload("res://creature/solid_queries.gd")
var exact:=Direct.new()
var local:=Direct.new()
var zone:=MotionQueries.new()
var arena:=Node3D.new()
var rng:=RandomNumberGenerator.new()
var checks:=0
var failures:=0


func check(ok:bool,label:String) -> void:
    checks+=1
    if ok:return
    if failures<5:print("FAIL ",label," at ",checks)
    failures+=1


func shape(body:StaticBody3D,geometry:Shape3D,position:Vector3,rotation:=Basis.IDENTITY) -> void:
    var node:=CollisionShape3D.new()
    node.shape=geometry
    node.transform=Transform3D(rotation,position)
    body.add_child(node)


func body_at(at:Vector3,layer:int) -> StaticBody3D:
    var body:=StaticBody3D.new()
    body.position=at
    body.collision_layer=layer
    arena.add_child(body)
    return body


func random_point(r:float) -> Vector3:
    return Vector3(rng.randf_range(-r,r),rng.randf_range(-r,r),rng.randf_range(-r,r))


func sample(n:int) -> void:
    for i in n:
        var mask:int=[1,3,64,67,128,199,512][i%7]
        var p:=random_point(2.84)
        var q:=p+random_point(.56)
        var radius:=rng.randf_range(.012,.311)
        for solver in [exact,local]:
            solver.ray.collision_mask=mask
            solver.ball_query.collision_mask=mask
            solver.link_query.collision_mask=mask
        var a:=exact.trace(p,q)
        var b:=local.trace(p,q)
        check(a==b,"ray")
        check(exact.sphere_push(p,radius)==local.sphere_push(p,radius),"sphere")
        check(exact.capsule_push(p,q,radius)==local.capsule_push(p,q,radius),"capsule")


func local_poses() -> void:
    var sk:=Skeleton3D.new()
    var basis:=Basis(Vector3.UP,.27)
    var base:=Transform3D(basis,Vector3(1.,.2,0.))
    var frames:Array[Transform3D]=[base,Transform3D(Basis(Vector3.RIGHT,.63),Vector3(-1.,1.,.2))]
    var rest:=PackedVector3Array([Vector3.ZERO,Vector3.UP])
    var parents:=PackedInt32Array([-1,0])
    sk.add_bone("Root")
    sk.add_bone("Elbow")
    sk.set_bone_parent(1,0)
    arena.add_child(sk)
    var solver:=RigTransforms.new()
    check(solver.submit(sk,base,frames,rest,parents)==2,"initial publication")
    check(solver.submit(sk,base,frames,rest,parents)==0,"unchanged local poses")
    frames[1].origin.y+=.003
    check(solver.submit(sk,base,frames,rest,parents)==1,"one moved bone")
    var before:=sk.get_bone_pose(1)
    sk.reset_bone_poses()
    solver.reset()
    check(solver.submit(sk,base,frames,rest,parents)==2 and sk.get_bone_pose(1)==before,"reseed after restart")


func _initialize() -> void:
    rng.seed=23177
    await process_frame
    root.add_child(arena)
    local_poses()
    var floor_body:=body_at(Vector3(0,-1.3,0),1)
    var floor_box:=BoxShape3D.new()
    floor_box.size=Vector3(14.,.21,17.)
    shape(floor_body,floor_box,Vector3.ZERO)
    var rail:=body_at(Vector3(1.38,.03,-.21),2)
    rail.rotation=Vector3(.34,-.6,.19)
    shape(rail,CylinderShape3D.new(),Vector3.ZERO)
    shape(rail,CapsuleShape3D.new(),Vector3(-1.64,.32,.08),Basis(Vector3.RIGHT,.63))
    shape(body_at(Vector3(-.6,.07,.63),64),SphereShape3D.new(),Vector3.ZERO)
    var hull:=ConvexPolygonShape3D.new()
    hull.points=PackedVector3Array([Vector3(-.8,0,0),Vector3(-.7,.3,0),Vector3(.5,.4,.3),Vector3(.4,.1,-.9)])
    shape(body_at(Vector3(.1,-.06,-.34),128),hull,Vector3.ZERO)
    shape(body_at(Vector3(-2.01,.26,.1),512),BoxShape3D.new(),Vector3.ZERO)
    await physics_frame
    await physics_frame
    exact.space=arena.get_world_3d().direct_space_state
    local.space=exact.space
    local.zone=zone
    zone.capture(exact.space,Vector3.ZERO)
    sample(3000)
    var counters:=zone.statistics()
    check(counters[3]>0 and counters[4]>0 and counters[5]>0,"empty space rejected")
    zone.close()
    shape(body_at(Vector3(0.,2.,0.),1),BoxShape3D.new(),Vector3.ZERO)
    await physics_frame
    check(local.sphere_push(Vector3(0.,1.5,0.),.21)!=Vector3.ZERO,"new body after close")
    var rack:=body_at(Vector3.ZERO,64)
    var small:=BoxShape3D.new()
    small.size=Vector3.ONE*.069
    for i in 300:shape(rack,small,random_point(1.46))
    await physics_frame
    await physics_frame
    zone.capture(exact.space,Vector3.ZERO)
    sample(400)
    counters=zone.statistics()
    check(counters[6]>=256 and counters[3]+counters[4]+counters[5]==0,"saturated scan falls back to Jolt")
    zone.close()
    arena.queue_free()
    await process_frame
    print("MOTION QUERIES ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
