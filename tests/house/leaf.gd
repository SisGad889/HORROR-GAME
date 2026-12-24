extends SceneTree
## godot --headless --fixed-fps 60 --script res://tests/house/leaf.gd
const Leaf=preload("res://level/house/leaf.gd")
var checks:=0
var failures:=0
var room:Node3D
var leaf:Leaf
var heard:Array[StringName]=[]
var radii:Array[float]=[]
var changes:=0


func check(ok:bool,what:String) -> void:
    checks+=1
    if ok:return
    failures+=1
    if failures<12:print("FAIL ",what)


func _box(size:Vector3) -> BoxShape3D:
    var box:=BoxShape3D.new()
    box.size=size
    box.margin=.001
    return box


func _solid(layer:int,shape:Shape3D,pose:Transform3D) -> PhysicsBody3D:
    var part:PhysicsBody3D
    if layer in [4,8]:part=CharacterBody3D.new()
    elif layer==16:part=AnimatableBody3D.new()
    elif layer==64:
        var prop:=RigidBody3D.new()
        prop.gravity_scale=.0
        part=prop
    else:part=StaticBody3D.new()
    part.collision_layer=layer
    part.collision_mask=0
    var shell:=CollisionShape3D.new()
    shell.shape=shape
    part.add_child(shell)
    room.add_child(part)
    part.global_transform=pose
    return part


func _build(w:float,axis:Vector3,side:int,latch:=false,ajar:=.0) -> void:
    if room:room.free()
    room=Node3D.new()
    room.position=Vector3(2.,.4,1.)
    root.add_child(room)
    var base:=Vector3(3.1,-.43,4.7)
    var along:=axis.cross(Vector3.UP)
    var frame:=Basis(along,Vector3.UP,-axis)
    for sign_ in [-1,1]:
        _solid(1,_box(Vector3(.5,2.1,.24)),Transform3D(frame,base+along*(w*.5+.25)*sign_+Vector3.UP*1.05))
    for y in [-.125,2.225]:
        _solid(1,_box(Vector3(w+.2,.25,6.)),Transform3D(frame,base+Vector3.UP*y))
    leaf=Leaf.new()
    leaf.setup(&"apt27",base,axis,w,2.1,latch,side,ajar)
    room.add_child(leaf)
    heard.clear()
    radii.clear()
    changes=0
    leaf.noise.connect(func(_at:Vector3,r:float,k:StringName):heard.append(k);radii.append(r))
    leaf.changed.connect(func():changes+=1)
    await physics_frame
    await physics_frame


func _ray(at:Vector3,axis:Vector3) -> bool:
    var query:=PhysicsRayQueryParameters3D.create(at-axis*.17,at+axis*.17,1)
    var hit:=room.get_world_3d().direct_space_state.intersect_ray(query)
    return hit.get("collider")==leaf.body


func _finish() -> int:
    var ticks:=0
    while leaf.moving and ticks<340:
        await physics_frame
        ticks+=1
    check(not leaf.moving,"door stopped within time limit")
    return ticks


func _travel(w:float,axis:Vector3,side:int) -> void:
    await _build(w,axis,side,true)
    var middle:=leaf.center+Vector3.UP
    check(_ray(middle,axis),"closed panel blocks a ray")
    check(not leaf.command(middle-axis,false) and leaf.bolted,"barred from hall")
    check(leaf.command(middle+axis,false) and not leaf.bolted,"unbolt from inside")
    leaf.stop_slow()
    var pivot:=leaf.body.global_position+leaf.body.global_basis.x*(side*(w-.039)*.5)
    var size_ok:=true
    var live_ray:=true
    for i in 12:
        await physics_frame
        var now:=leaf.body.global_position+leaf.body.global_basis.x*(side*(w-.039)*.5)
        size_ok=size_ok and now.distance_to(pivot)<.00001
        live_ray=live_ray and _ray(leaf.body.global_position,leaf.body.global_basis.z)
    check(size_ok and leaf.aperture()>.0 and leaf.aperture()<.6,"progress around fixed hinge")
    check(live_ray,"moving collision follows the panel")
    await _finish()
    check(leaf.aperture()==1. and not _ray(middle,axis),"open through real jambs")
    check((leaf.body.global_position-pivot).dot(axis)>.45*w,"opens into room")
    check(leaf.command(middle-axis,false),"can return from outside")
    await _finish()
    check(leaf.aperture()==.0 and _ray(middle,axis) and not leaf.bolted,"closed and unlocked")
    check(heard.has(&"latch") and changes>=4,"signals on unlocking and both limits")


func _obstruction(layer:int) -> void:
    await _build(2.35,Vector3.FORWARD,1)
    var pos:=leaf.center+Vector3(.0,1.,-1.09)
    var shape:Shape3D=_box(Vector3(.022,.14,.012))
    var frame:=Basis.IDENTITY
    if layer in [4,8]:
        var capsule:=CapsuleShape3D.new()
        capsule.height=1.71 if layer==4 else 2.5864
        capsule.radius=.286 if layer==4 else .77698
        if layer==8:
            frame=Basis(Vector3.RIGHT,PI*.5)
            pos.z-=.68
        shape=capsule
    var obstacle:=_solid(layer,shape,Transform3D(frame,pos))
    await physics_frame
    await physics_frame
    leaf.command(leaf.center,false)
    await _finish()
    check(leaf.aperture()>.01 and leaf.aperture()<.49 and heard.back()==&"thud",
        "blocked by layer %d at %.5f"%[layer,leaf.aperture()])
    obstacle.queue_free()
    await physics_frame
    await physics_frame
    leaf.command(leaf.center,false)
    await _finish()
    check(leaf.aperture()==1.,"released obstruction %d"%layer)


func _initialize() -> void:
    await physics_frame
    await _travel(1.06,Vector3.FORWARD,-1)
    await _travel(2.35,Vector3.RIGHT,1)
    for layer:int in [4,8,16,64,2]:await _obstruction(layer)
    await _build(1.06,Vector3.BACK,1,false,.07)
    check(is_equal_approx(leaf.aperture(),.07),"ajar start")
    leaf.command(leaf.center,true)
    for i in 23:await physics_frame
    leaf.stop_slow()
    var peek:=leaf.aperture()
    for i in 9:await physics_frame
    check(peek>.07 and peek<.38 and leaf.aperture()==peek,"release holds a quiet gap")
    leaf.command(leaf.center,false)
    check(radii.back()>radii.front(),"ordinary opening is louder")
    await _finish()
    check(leaf.aperture()==1.,"open fully after peek")
    await _build(2.35,Vector3.LEFT,-1,true)
    var mark:=leaf.aim_point()
    check(not leaf.impact(mark+Vector3.FORWARD*4.,8.),"off-panel hit")
    for i in 2:check(not leaf.impact(mark,1.) and leaf.bolted,"withstands impact")
    check(leaf.impact(mark,1.) and leaf.broken and not leaf.bolted,"third hit breaks bolt and panel")
    check(not leaf.command(mark,false) and not leaf.impact(mark,1.),"break is permanent")
    check(heard.count(&"break")==1 and heard.count(&"thud")==2,"only real impacts audible")
    check(leaf.body.collision_layer==0 and not leaf.skin.visible and not _ray(mark,leaf.through),"no ghost on break")
    await physics_frame
    await physics_frame
    check(leaf.aperture()==1. and not _ray(mark,leaf.through),"no ghost after physics step")
    print("Leaf checks ",checks,", failures ",failures)
    room.free()
    quit(1 if failures else 0)
