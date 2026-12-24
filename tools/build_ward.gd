extends "res://tools/ward/details.gd"
## Run this with the rendering server, then tools/bake_radiance.gd -- --ward.
## Drafts never replace the shipping map.

func _initialize() -> void:
    draft=OS.get_cmdline_user_args().has("--draft")
    if DisplayServer.get_name()=="headless":
        push_error("Geometry baking requires a rendering device.")
        quit(1)
        return
    rng.seed=63457
    scene.name="Corridor"
    solids.name="Collision"
    fittings.name="Surfaces"
    lights.name="Luminaires"
    for parent:Node in [solids,fittings,lights]:
        scene.add_child(parent)
        parent.owner=scene
    _materials()
    var paint:ShaderMaterial=materials.pipe.duplicate()
    paint.set_shader_parameter("tint",Color(1.63,.456,.276))
    materials.valve=paint
    scene.set_meta("captures",_captures())
    _shell()
    _plumbing()
    _drain()
    _lamps()
    _occupy()
    _finish()
    if preload("res://tools/ward/signage.gd").new().bake(self)!=OK:
        scene.free()
        quit(1)
        return
    _edge_field()
    var talus:=_footings()
    var stones:=preload("res://tools/spoil.gd").new()
    stones.bake(fittings,scene,footings,inwards)
    var peel:=preload("res://tools/peeling.gd").new()
    peel.bake(scene,fittings,materials.plaster,footings,inwards)
    _batch()
    # Split the source arrays before the packed mesh quantizes the normals.
    var arrays:={
        &"Talus":talus.commit_to_arrays(),
        &"FallenMortar":stones.mesh.commit_to_arrays(),
        &"Peeling":peel.tool.commit_to_arrays()}
    preload("res://tools/ward/sections.gd").bake(scene,batches,arrays)
    var pack:=PackedScene.new()
    var result:=pack.pack(scene)
    if not missing.is_empty():
        print("Unbaked fixtures ",missing.keys())
        if not draft:result=ERR_FILE_MISSING_DEPENDENCIES
    if result==OK:
        var file:="res://.work/chapter/ward.scn" if draft else "res://level/Ward.scn"
        var pending:=file.get_base_dir().path_join(".next.scn")
        result=ResourceSaver.save(pack,pending,ResourceSaver.FLAG_COMPRESS)
        if result==OK:result=DirAccess.rename_absolute(pending,file)
    print("Baked ",fittings.get_child_count()," batches, ",solids.get_child_count()," bodies, ",
        lights.get_child_count()," lights, ",furniture.get_child_count()," furnishings. ",error_string(result))
    scene.free()
    quit(result)


func _captures() -> Array[AABB]:
    var spots:Array[AABB]=[]
    for room:Array in Map.ROOMS:
        var r:Rect2=room[0]
        if r.size.x>18.:
            for x:float in [2.,11.87]:
                spots.append(AABB(Vector3(x,-.1,-9.41),Vector3(10.27,5.,14.98)))
        elif r.position.y>5. and r.size.x>16.:
            spots.append(AABB(Vector3(-2.,-.1,5.49),Vector3(7.44,2.96,3.98)))
            spots.append(AABB(Vector3(4.32,-.1,6.11),Vector3(10.78,2.96,2.79)))
        else:
            spots.append(AABB(Vector3(r.position.x,-.1,r.position.y),Vector3(r.size.x,2.96,r.size.y)))
    return spots
