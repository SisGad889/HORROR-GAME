extends SceneTree
## Real Jolt contacts, a native floor film, and the same signal used by
## combat/events.gd. A terminal impact must not require a scene-wide scan.
const Pieces:=preload("res://combat/geometry/fragments.gd")
const Spall:=preload("res://combat/effects/spall.gd")

class Effects extends Node3D:
    var marks:=PackedVector3Array()
    var solver:=BloodField.new()

    func emit_jet(a:Vector3,b:Vector3,v:Vector3,ml:float,width:float,source:int) -> void:
        marks.append(a)
        solver.emit_stream(a,b,v,ml,width,source)

    func dust(_p,_n,_speed,_width,_count,_color) -> void:pass

var room:=Node3D.new()
var pieces:=Pieces.new()
var effects:=Effects.new()
var shape:=SphereShape3D.new()
var mesh:=BoxMesh.new()
var events:Dictionary[String,int]={}
var contacts:=PackedVector3Array()
var checks:=0
var failures:=0


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func solid(p:Vector3,size:Vector3) -> void:
    var body:=StaticBody3D.new()
    var box:=BoxShape3D.new()
    var hull:=CollisionShape3D.new()
    box.size=size
    hull.shape=box
    body.add_child(hull)
    room.add_child(body)
    body.position=p


func ticks(n:int) -> void:
    for i in n:await physics_frame


func spawn(label:String,p:Vector3,v:Vector3) -> RigidBody3D:
    return pieces._launch(label,p,v,.01,mesh,null,shape)


func inert(body:RigidBody3D) -> bool:
    return is_instance_valid(body) and body.sleeping and body.linear_velocity.is_zero_approx() and \
        body.angular_velocity.is_zero_approx() and not PhysicsServer3D.body_get_space(body.get_rid()).is_valid() and \
        body.get_child(0).shape==null and not body.can_process()


func lowest(body:RigidBody3D) -> float:
    var visual:=body.get_child(1) as MeshInstance3D
    var bottom:=INF
    for i in visual.mesh.get_surface_count():
        var points:PackedVector3Array=visual.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
        for p in points:bottom=minf(bottom,(visual.global_transform*p).y)
    return bottom


func flight() -> void:
    var surface:=mesh.get_mesh_arrays()
    var xf:=Transform3D(Basis.IDENTITY,Vector3(-.2,1.1,.2))
    var tooth:=pieces.release_tooth({"fragment":surface,"center":Vector3(.2,.82,-.1),
        "normal":Vector3.RIGHT,"entry":xf},null)
    tooth.linear_velocity=Vector3.RIGHT*7.
    tooth.angular_velocity=Vector3(18.,19.,42.)
    pieces.burst({"entry":xf},1,false)
    var clot:=pieces.debris[-1]
    clot.linear_velocity=Vector3.UP*5.
    await ticks(10)
    check(is_instance_valid(tooth) and tooth.linear_velocity.x<.0 and is_instance_valid(clot) and
        clot.linear_velocity.y<.0 and events.is_empty() and effects.marks.is_empty(),
        "A spinning tooth rebounds from a wall and a clot falls back from the ceiling without floor events")
    var chunk:={"surface":surface,"core":surface,"center":Vector3(.1,.24,.0),"anchor":0,
        "normal":Vector3.BACK,"area":.004,"depth":.021,"radius":.026,"rear":false}
    var hit:={"chunks":[chunk],"parts":[],"energy":1.,"method":0}
    pieces.prepare(hit)
    pieces.release_skin(hit,[],[xf])
    pieces.publish()
    var meat:=pieces.debris[-1]
    meat.linear_velocity=Vector3.DOWN*4.
    var surface_node:=meat.get_child(1) as MeshInstance3D
    for i in 12:
        await physics_frame
        if meat not in pieces.debris:break
    check(inert(meat) and is_instance_valid(surface_node) and surface_node.is_visible_in_tree() and
        surface_node.mesh!=null and pieces.trails.fibers.is_empty(),"Floor contact immediately releases the hull and filament, keeping the visible surface")
    check(is_instance_valid(meat) and lowest(meat)>=-.0001,"The visible torn edge stays above the floor")
    if is_instance_valid(meat):
        var resting:=meat.global_transform
        paused=true
        await ticks(10)
        paused=false
        await ticks(2)
        check(is_instance_valid(meat) and meat.global_transform.is_equal_approx(resting),"A pause stops the short visibility interval and no piece rolls")
    var wet_edges:=0
    for i in 52:
        await physics_frame
        if not (wet_edges&1) and is_instance_valid(tooth) and inert(tooth) and lowest(tooth)>=-.0001:wet_edges|=1
        if not (wet_edges&2) and is_instance_valid(clot) and inert(clot) and lowest(clot)>=-.0001:wet_edges|=2
    check(wet_edges==3,"Both the crown and the stretched clot clear the real floor during their final pose")
    check(not is_instance_valid(surface_node) and not is_instance_valid(meat) and not is_instance_valid(tooth)
        and not is_instance_valid(clot) and pieces.debris.is_empty() and not pieces.get_child_count(),"All small organic meshes and bodies have been freed")
    var floor_only:=true
    for point in contacts:floor_only=floor_only and absf(point.y)<.008
    for point in effects.marks:floor_only=floor_only and absf(point.y-.021)<.008
    check(floor_only and events=={"Tooth":1,"Clot":1,"Meat":1} and effects.marks.size()==3 and
        pieces.impacts==3,"One sound event and one stain per organic drop, all at the actual floor")
    for i in 18:effects.solver.step(1./60.,2)
    var film:=effects.solver.metrics(true)
    check(film.stored>.0 and absf(film.injected-film.stored)<.001 and film.particles==0,
        "The native film keeps %.2f ml after the bodies disappear"%film.stored)


func materials() -> void:
    var spall:=Spall.new()
    room.add_child(spall)
    spall.setup(pieces,effects)
    var part:=spawn("Limb",Vector3(.0,.13,.0),Vector3.DOWN)
    part.set_meta(&"part","jaw")
    var crown:=spawn("Tooth",Vector3(.1,.13,.0),Vector3.DOWN)
    crown.set_meta(&"part","skin")
    var hull:=crown.get_child(0)
    var cartridge:=spawn("Case",Vector3(.0,.38,.0),Vector3.DOWN*2.)
    var magazine:=spawn("Magazine",Vector3(.2,.08,.2),Vector3.DOWN)
    spall.fracture(room,Vector3.ZERO,Vector3.UP,Vector3.DOWN,1.,Spall.Surface.MASONRY)
    var stone:=pieces.debris[-1].physics_material_override
    spall.fracture(room,Vector3.ZERO,Vector3.UP,Vector3.DOWN,1.,Spall.Surface.TIMBER)
    var wood:=pieces.debris[-1].physics_material_override
    check(stone!=wood and is_equal_approx(stone.bounce,.231) and is_equal_approx(wood.bounce,.137)
        and is_equal_approx(part.physics_material_override.bounce,.067) and is_equal_approx(magazine.physics_material_override.bounce,.067)
        and is_equal_approx(cartridge.physics_material_override.bounce,.32) and is_equal_approx(crown.physics_material_override.bounce,.376),
        "Stone, timber and earlier fragments retain separate coefficients")
    var bounced:=false
    for i in 110:
        await physics_frame
        if cartridge.linear_velocity.y>.18:bounced=true
    check(bounced and events.get("Case",0)==2 and events.get("Magazine",0)>=1 and inert(cartridge) and inert(magazine),
        "Ejected brass rebounds once and both magazine and casing leave Jolt asleep")
    check(lowest(cartridge)>=-.0001 and lowest(magazine)>=-.0001,"Resting brass has no visible vertex below the plane")
    check(is_instance_valid(hull) and hull.shape==shape and part in pieces.debris and crown in pieces.debris and
        pieces.debris.size()==4 and pieces.get_child_count()==4,"Whole severed sections, including those named Tooth, retain their hulls")
    check(events.get("Stone",0)==spall.chips and events.get("Sliver",0)==spall.splinters and spall.landings==spall.chips,
        "Every masonry and timber fragment reaches the floor and retires once")
    var stable:=contacts.size()
    await ticks(24)
    check(stable==contacts.size(),"Resting objects issue no further contact events")


func lost_support() -> void:
    for layer in [64,128,256]:
        var platform:PhysicsBody3D=StaticBody3D.new() if layer==128 else RigidBody3D.new()
        if platform is RigidBody3D:platform.freeze=true
        platform.collision_layer=layer
        var box:=BoxShape3D.new()
        box.size=Vector3(1.14,.1,1.2)
        var surface:=CollisionShape3D.new()
        surface.shape=box
        platform.add_child(surface)
        room.add_child(platform)
        platform.position=Vector3(.0,.37,.0)
        var casing:=spawn("Case",Vector3(-.2,.68,.0),Vector3.DOWN)
        var magazine:=spawn("Magazine",Vector3(.14,.66,.0),Vector3.DOWN)
        casing.angular_velocity=Vector3.ZERO
        magazine.angular_velocity=Vector3.ZERO
        var hits:=contacts.size()
        await ticks(52)
        check(not is_instance_valid(casing) and not is_instance_valid(magazine) and contacts.size()>hits+1
            and absf(contacts[-1].y-.42)<.008,"Both items finish audibly on removable layer %d without a suspended mesh"%layer)
        casing=spawn("Case",Vector3(-.2,.68,.0),Vector3.DOWN)
        magazine=spawn("Magazine",Vector3(.14,.68,.0),Vector3.DOWN)
        casing.angular_velocity=Vector3.ZERO
        magazine.angular_velocity=Vector3.ZERO
        hits=contacts.size()
        for i in 20:
            await physics_frame
            if contacts.size()>hits:break
        check(is_instance_valid(casing) and is_instance_valid(magazine) and contacts.size()>hits and
            absf(contacts[-1].y-.42)<.008,"Both objects survive the first contact with layer %d"%layer)
        platform.queue_free()
        await ticks(57)
        check(inert(casing) and inert(magazine) and casing.position.y<.04 and magazine.position.y<.04 and
            lowest(casing)>=-.0001 and lowest(magazine)>=-.0001,
            "After removing layer %d neither case nor magazine floats or penetrates the floor"%layer)


func refill() -> void:
    var first:=events.get("Stone",0) as int
    for batch in 3:
        for i in 96:
            spawn("Stone",Vector3(-.2,.09,.0),Vector3.DOWN*2.)
        check(pieces.debris.size()==98,"Shared resources refill the 98 positions, keeping both marked sections")
        await ticks(20)
        check(pieces.debris.size()==2 and pieces.get_child_count()==2 and pieces.debris[0].has_meta(&"part")
            and pieces.debris[1].has_meta(&"part"),"Burst %d leaves zero transient bodies or meshes"%(batch+1))
    check(events.get("Stone",0)==first+288 and not pieces.is_processing() and not pieces.is_physics_processing(),
        "No stale callbacks, skipped landings or idle maintenance after reusing the pool")
    spawn("Stone",Vector3(.0,.04,.0),Vector3.DOWN*2.)
    await ticks(4)
    room.free()
    await ticks(12)
    check(not is_instance_valid(pieces),"Restart during the short final pose releases the entire subtree")


func _initialize() -> void:
    await process_frame
    root.add_child(room)
    room.add_child(pieces)
    room.add_child(effects)
    effects.solver.configure(512,.58,.21,116)
    effects.solver.add_shape(Transform3D(Basis.IDENTITY,Vector3(0.,-.1,0.)),Vector3(20.,.2,20.),false)
    pieces.trails.setup(pieces,effects,false)
    pieces.landed.connect(func(kind:String,p:Vector3,_speed:float):
        events[kind]=events.get(kind,0)+1
        contacts.append(p))
    shape.radius=.018
    mesh.size=Vector3.ONE*.033
    solid(Vector3(0.,-.1,0.),Vector3(20.,.2,20.))
    solid(Vector3(.74,.8,.0),Vector3(.2,2.,5.))
    solid(Vector3(.0,1.55,.0),Vector3(5.,.2,5.))
    check(ProjectSettings.get_setting("physics/3d/physics_engine")=="Jolt Physics","Jolt contact backend")
    await flight()
    await materials()
    await lost_support()
    await refill()
    print("FRAGMENT LIFETIME checks=%d failures=%d contact events="%[checks,failures],events)
    quit(1 if failures else 0)
