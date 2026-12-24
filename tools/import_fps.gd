extends SceneTree
## godot --headless --script tools/import_fps.gd
const Data=preload("res://combat/view/fps_data.gd")
const PATH="res://.work/fps/build/fps"
const MODEL="res://combat/models/fps/Hands.res"
var file:FileAccess


func raw(loc:Array) -> PackedByteArray:
    file.seek(int(loc[0]))
    var data:=file.get_buffer(int(loc[1]))
    assert(data.size()==int(loc[1]))
    return data


func xyz(loc:Array) -> PackedVector3Array:
    var buffer:=raw(loc).to_float32_array()
    var points:=PackedVector3Array()
    points.resize(buffer.size()/3)
    for i in points.size():
        points[i]=Vector3(buffer[3*i],buffer[3*i+1],buffer[3*i+2])
    return points


func uv(loc:Array) -> PackedVector2Array:
    var buffer:=raw(loc).to_float32_array()
    var points:=PackedVector2Array()
    points.resize(buffer.size()/2)
    for i in points.size():
        points[i]=Vector2(buffer[2*i],buffer[2*i+1])
    return points


func read_pose(loc:Array) -> Array[Transform3D]:
    var cols:=xyz(loc)
    var poses:Array[Transform3D]=[]
    poses.resize(cols.size()/4)
    for i in poses.size():
        var j:=i*4
        var basis:=Basis(cols[j],cols[j+1],cols[j+2])
        assert(absf(basis.determinant()-1.)<.00015)
        poses[i]=Transform3D(basis.orthonormalized(),cols[j+3])
    return poses


func read_mesh(m:Dictionary,label:String) -> ArrayMesh:
    var result:=ArrayMesh.new()
    var a:=[]
    a.resize(Mesh.ARRAY_MAX)
    a[Mesh.ARRAY_VERTEX]=xyz(m.v)
    a[Mesh.ARRAY_NORMAL]=xyz(m.n)
    a[Mesh.ARRAY_TANGENT]=raw(m.t).to_float32_array()
    a[Mesh.ARRAY_TEX_UV]=uv(m.uv)
    a[Mesh.ARRAY_INDEX]=raw(m.indices).to_int32_array()
    if m.has("weights"):
        a[Mesh.ARRAY_BONES]=raw(m.joints).to_int32_array()
        a[Mesh.ARRAY_WEIGHTS]=raw(m.weights).to_float32_array()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
    result.surface_set_name(0,label)
    result.resource_name=label
    assert(result.surface_get_array_len(0)==int(m.vertices))
    assert(result.surface_get_array_index_len(0)==3*int(m.triangles))
    return result


func _initialize() -> void:
    var spec:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PATH+".json"))
    file=FileAccess.open(PATH+".bin",FileAccess.READ)
    var data:=Data.new()
    data.rate=spec.rate
    data.muzzle=Vector3(spec.tip[0],spec.tip[1],spec.tip[2])
    data.sight=spec.sight
    data.skin=Skin.new()
    var bindings:=read_pose(spec.bind)
    for row:Array in spec.hierarchy:
        var index:=data.nodes.size()
        data.nodes.append(int(row[0]))
        data.names.append(String(row[1]).replace(".","_"))
        data.parents.append(data.nodes.find(int(row[2])))
        data.skin.add_bind(index,bindings[index])
    for key:String in spec.mesh:
        data.parts[key]=read_mesh(spec.mesh[key],key)
    for key:String in spec.clips:
        var track:Array=spec.clips[key]
        var poses:=read_pose(track[1])
        assert(poses.size()==int(track[0])*(2 if key.begins_with("Solo_") else 90))
        data.tracks[key]=poses
        print(key,"  ",track[0]," samples, ",snappedf(data.duration(key),.0001),"s")
    file.close()
    var err:=ResourceSaver.save(data,MODEL,ResourceSaver.FLAG_COMPRESS)
    if err!=OK:
        push_error(error_string(err))
        quit(1)
        return
    var check:Data=ResourceLoader.load(MODEL,"",ResourceLoader.CACHE_MODE_IGNORE)
    assert(check.skin.get_bind_count()==81 and check.parts.size()==5)
    print("Imported ",check.parts.size()," meshes and ",check.skin.get_bind_count()," bindings to ",MODEL)
    quit(0)

