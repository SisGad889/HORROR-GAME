extends SceneTree
## The runtime loads a native, position-only shadow mesh including skinning.
func _initialize() -> void:
    var input:=FileAccess.open("res://.work/occluder.bin",FileAccess.READ)
    if not input:
        push_error("Run tools/occluder.py first")
        quit(1)
        return
    var m:=ArrayMesh.new()
    var arrays: Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=input.get_buffer(input.get_32()).to_vector3_array()
    arrays[Mesh.ARRAY_NORMAL]=input.get_buffer(input.get_32()).to_vector3_array()
    arrays[Mesh.ARRAY_BONES]=input.get_buffer(input.get_32()).to_int32_array()
    arrays[Mesh.ARRAY_WEIGHTS]=input.get_buffer(input.get_32()).to_float32_array()
    arrays[Mesh.ARRAY_INDEX]=input.get_buffer(input.get_32()).to_int32_array()
    input.close()
    m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    if m.get_surface_count()!=1:
        push_error("Failed to build skinned occluder")
        quit(1)
        return
    var result:=ResourceSaver.save(m,"res://assets/creature/Occluder.res",ResourceSaver.FLAG_COMPRESS)
    print("Occluder ",m.surface_get_array_len(0)," vertices, ",m.surface_get_array_index_len(0)/3," triangles, ",error_string(result))
    quit(result)
