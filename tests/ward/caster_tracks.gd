extends SceneTree
## godot --headless --script tests/ward/caster_tracks.gd -- --test --props --shift --combat --breach
## Headless builds omit decorative meshes. Put one opaque mesh on each
## real pallet shape and follow its new parent through Debris._separate().
const Casters=preload("res://level/casters.gd")
const Part=preload("res://scene/loose_body.gd")
var checks:=0
var failures:=0


func check(ok:bool,what:String) -> void:
    checks+=1
    if ok:return
    if failures<5:print("FAIL ",what)
    failures+=1


func _initialize() -> void:
    await process_frame
    var stage:Node=load("res://level/Shift.tscn").instantiate()
    var blocks:=stage.get_node("Corridor/StaticCasters")
    var mobile:int=blocks.get_meta(&"mobile")
    var masks:=Casters.new()
    if not masks.setup(stage,blocks,mobile):
        print("FAIL lamp coverage")
        stage.free()
        masks.free()
        quit(1)
        return
    root.add_child(stage)
    var debris:=stage.get_node("Debris")
    var old_bodies:Array[Part]=[]
    var pieces:Array[MeshInstance3D]=[]
    for body:Part in debris.bodies:
        if body.kind!=Part.Kind.PALLET:continue
        old_bodies.append(body)
        for shape:CollisionShape3D in body.members:
            var mesh:=BoxMesh.new()
            mesh.size=shape.shape.size
            var visual:=MeshInstance3D.new()
            visual.mesh=mesh
            visual.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
            shape.add_child(visual)
            pieces.append(visual)
    check(old_bodies.size()==4 and pieces.size()==48,"all pallets present")
    masks._process(.0)
    for piece in pieces:
        check(masks.watched.has(piece) and (piece.layers&mobile)!=0,"initial registration")
    for body in old_bodies:
        body.stress=debris.nail_strength*2.
        body.loaded_at=body.global_position
        debris._separate(body)
    for item in pieces:
        check(masks.watched.has(item),"lost "+String(item.get_path()))
    for at:Vector3 in [Vector3(0.,.5,-4.),Vector3(0.,.5,2.),Vector3(6.,.5,7.5),Vector3(15.,.5,6.)]:
        for piece in pieces:piece.global_position=at
        masks._process(.0)
        for piece in pieces:
            var bounds:=piece.get_global_transform_interpolated()*piece.get_aabb()
            check(piece.layers==masks.reach.layers(bounds),"stale mask at "+str(at))
    # A cached box can outlive external layer changes. Shape changes
    # without body motion and hidden pieces coming back also need updates.
    var first:=pieces.front() as MeshInstance3D
    var lamps:=first.layers
    first.layers=1
    masks._process(.0)
    check(first.layers==lamps,"restore cached layers")
    first.hide()
    first.global_position=Vector3(.0,.5,-4.)
    masks._process(.0)
    check(first.layers==lamps,"hidden mesh")
    first.show()
    masks._process(.0)
    var xf:=first.get_global_transform_interpolated()
    check(first.layers!=lamps and first.layers==masks.reach.layers(xf*first.get_aabb()),"visible again")
    lamps=first.layers
    var panel:=first.mesh as BoxMesh
    panel.size=Vector3(10.,1.,10.)
    masks._process(.0)
    check(first.layers!=lamps and first.layers==masks.reach.layers(xf*first.get_aabb()),"stationary deformation")
    for piece in pieces:piece.free()
    check(masks.watched.is_empty(),"dangling registrations")
    print("CASTER TRACKS ",checks," checks, ",failures," failures")
    await stage.get_node("Acoustics").stop_and_drain()
    stage.queue_free()
    for i in 3:await process_frame
    quit(1 if failures>0 else 0)
