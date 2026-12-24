extends RefCounted
## Room-sized drawing bounds. Never cull against the floor or against
## breakable masonry, open gratings, furniture, movable doors or hatches.

const INSET:=.014
const LARGE_BATCH:=12000

static func bake(scene:Node3D,batches:Dictionary,arrays:Dictionary) -> void:
    preload("res://tools/ward/shadow_batches.gd").new().bake(scene,batches,arrays)
    for node in scene.get_node("Surfaces").get_children():
        if node is MultiMeshInstance3D:_split_batch(scene,node,batches[String(node.name)])
        elif arrays.has(node.name):_split_mesh(scene,node,arrays[node.name])
    _walls(scene)


static func _walls(scene:Node3D) -> void:
    var positions:=PackedVector3Array()
    var indices:=PackedInt32Array()
    var box:=BoxMesh.new()
    var cube:=box.surface_get_arrays(0)
    var corners:PackedVector3Array=cube[Mesh.ARRAY_VERTEX]
    var faces:PackedInt32Array=cube[Mesh.ARRAY_INDEX]
    for body:StaticBody3D in scene.get_node("Collision").get_children():
        if String(body.name).rstrip("0123456789")!="Wall":continue
        var shape:CollisionShape3D=body.get_node("Shape")
        if not shape.shape is BoxShape3D:continue
        var size:Vector3=shape.shape.size-Vector3.ONE*2.*INSET
        if size[size.min_axis_index()]<=.0:continue
        var xf:=body.transform*shape.transform
        var start:=positions.size()
        for v:Vector3 in corners:positions.append(xf*(size*v))
        for index:int in faces:indices.append(start+index)
    if positions.is_empty():return
    var shell:=ArrayOccluder3D.new()
    shell.set_arrays(positions,indices)
    var proxy:=OccluderInstance3D.new()
    proxy.name="Masonry"
    proxy.occluder=shell
    scene.add_child(proxy)
    proxy.owner=scene


# Bound groups at the major dividers, the narrow gallery and the pump
# banks. Positions, indices, room openings and physics bodies stay intact.
static func _cell(p:Vector3) -> int:
    if p.x< -1.96:
        if p.z<.94:return 0 if p.x< -9.5 else 1
        if p.z<4.1:return 2 if p.x< -9.5 else 3
        return 4 if p.x< -10.55 else 5
    if p.z>=5.54:
        if p.x<4.65:return 6
        if p.x<13.7:return 7
        return 8
    if p.x<1.96:
        if p.z< -7.33:return 9
        return 10 if p.z< -1. else 11
    if p.z< -9.46:
        if p.x<9.4:return 12
        return 13 if p.x<15.1 else 14
    return 15+(2 if p.z> -1.86 else 0)+(1 if p.x>10.62 else 0)


static func _split_batch(scene:Node3D,node:MultiMeshInstance3D,instances:Array) -> void:
    var original:=node.multimesh
    var count:=original.instance_count
    var cost:int=original.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
    if cost*count<LARGE_BATCH:return
    assert(instances.size()==count and original.visible_instance_count==-1)
    var sectors:Dictionary={}
    for xf:Transform3D in instances:
        var cell:=_cell(xf.origin)
        if xf.basis.y.length_squared()>36.:cell=19
        if not sectors.has(cell):sectors[cell]=[]
        sectors[cell].append(xf)
    if sectors.size()<2:return
    # Impact classification reads the material prefix and pebble suffix.
    var suffix:=String(node.name).get_slice("_",1)
    var prefix:=String(node.name).get_slice("_",0)
    var n:=0
    var target:=node
    for cell:int in sectors:
        var subset:Array=sectors[cell]
        var local:=MultiMesh.new()
        local.mesh=original.mesh
        local.transform_format=MultiMesh.TRANSFORM_3D
        local.instance_count=subset.size()
        # Store the 3x4 rows explicitly. The same buffer supplies the
        # CPU triangle tree even on a headless rendering server.
        var rows:=PackedFloat32Array()
        for xf:Transform3D in subset:
            for axis in 3:
                rows.append(xf.basis.x[axis])
                rows.append(xf.basis.y[axis])
                rows.append(xf.basis.z[axis])
                rows.append(xf.origin[axis])
        local.buffer=rows
        if n>0:
            target=node.duplicate()
            target.name="%s_%d_%s"%[prefix,cell,suffix]
            node.get_parent().add_child(target)
            target.owner=scene
        target.multimesh=local
        n+=local.instance_count
    assert(n==count)


static func _slice(input:Array,source:PackedInt32Array) -> ArrayMesh:
    var points:PackedVector3Array=input[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=input[Mesh.ARRAY_NORMAL]
    var has_frame:=input[Mesh.ARRAY_TANGENT]!=null
    var tangents:PackedFloat32Array=input[Mesh.ARRAY_TANGENT] if has_frame else PackedFloat32Array()
    var uv:PackedVector2Array=input[Mesh.ARRAY_TEX_UV]
    var tinted:=input[Mesh.ARRAY_COLOR]!=null
    var colors:PackedColorArray=input[Mesh.ARRAY_COLOR] if tinted else PackedColorArray()
    var verts:=PackedVector3Array()
    var shades:=PackedVector3Array()
    var frames:=PackedFloat32Array()
    var coords:=PackedVector2Array()
    var palette:=PackedColorArray()
    var ids:=PackedInt32Array()
    var local:=PackedInt32Array()
    local.resize(points.size())
    for i:int in source:
        if local[i]==0:
            verts.append(points[i])
            shades.append(normals[i])
            coords.append(uv[i])
            if tinted:palette.append(colors[i])
            if has_frame:
                for k in 4:frames.append(tangents[4*i+k])
            local[i]=verts.size()
        ids.append(local[i]-1)
    var data:Array=[]
    data.resize(Mesh.ARRAY_MAX)
    data[Mesh.ARRAY_VERTEX]=verts
    data[Mesh.ARRAY_NORMAL]=shades
    if has_frame:data[Mesh.ARRAY_TANGENT]=frames
    data[Mesh.ARRAY_TEX_UV]=coords
    if tinted:data[Mesh.ARRAY_COLOR]=palette
    data[Mesh.ARRAY_INDEX]=ids
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
    return mesh


static func _split_mesh(scene:Node3D,node:MeshInstance3D,arrays:Array) -> void:
    var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
    var sectors:Dictionary={}
    for k in range(0,indices.size(),3):
        var cell:=_cell(positions[indices[k]])
        if not sectors.has(cell):sectors[cell]=PackedInt32Array()
        sectors[cell].append(indices[k])
        sectors[cell].append(indices[k+1])
        sectors[cell].append(indices[k+2])
    var n:=0
    var target:=node
    for cell:int in sectors:
        var subset:PackedInt32Array=sectors[cell]
        if n>0:
            target=node.duplicate()
            target.name="%s_%d"%[node.name,cell]
            node.get_parent().add_child(target)
            target.owner=scene
        target.mesh=_slice(arrays,subset)
        n+=subset.size()
    assert(n==indices.size())
