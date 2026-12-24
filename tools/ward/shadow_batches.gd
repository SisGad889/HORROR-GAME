extends RefCounted
## Pack the same opaque static faces into local, material-independent
## depth draws. Per-vertex normals are kept for positional shadow bias.

class Bin:
    var positions:=PackedVector3Array()
    var normals:=PackedVector3Array()
    var indices:=PackedInt32Array()
    var bounds:AABB
    var center:Vector3
    var extent:float
    var triangles:int
    var channels:=0

    func measure() -> void:
        bounds=AABB(positions[0],Vector3.ZERO)
        for p:Vector3 in positions:bounds=bounds.expand(p)
        center=bounds.get_center()
        extent=bounds.size.length_squared()
        triangles=indices.size()/3

    func append_instance(pos:PackedVector3Array,nor:PackedVector3Array,ids:PackedInt32Array,xf:Transform3D) -> void:
        var base:=positions.size()
        positions.append_array(xf*pos)
        var inverse_t:=xf.basis.inverse().transposed()
        for v:Vector3 in nor:normals.append((inverse_t*v).normalized())
        if xf.basis.determinant()<.0:
            for i in range(0,ids.size(),3):
                indices.append(base+ids[i])
                indices.append(base+ids[i+2])
                indices.append(base+ids[i+1])
        else:
            for i:int in ids:indices.append(base+i)

    func attach(parent:Node3D,scene:Node3D) -> void:
        var arrays:=[]
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX]=positions
        arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_INDEX]=indices
        var mesh:=ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        var node:=MeshInstance3D.new()
        node.name="Cell%d"%parent.get_child_count()
        node.mesh=mesh
        node.layers=channels
        node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
        node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
        parent.add_child(node)
        node.owner=scene


var _bins:Dictionary={}
var visibility:=preload("res://tools/ward/lamp_visibility.gd").new()
const SPAN:=.59
# Weight a draw like a small batch of triangles in the cube-face cost.
# This affects grouping only. Every triangle is included at full detail.
const DRAW_COST:=4000
var shadow_faces:=0
var shadow_calls:=0


func _cell(p:Vector3,size:=Vector3.ZERO) -> Bin:
    var cell:=Vector3i((p/SPAN).floor())
    var key:=Vector4i(cell.x,cell.y,cell.z,0)
    if size.length_squared()>1.4:
        # Keep long runs and slabs separate from the fixtures halfway
        # along them. Otherwise a single pipe can spoil a whole room.
        key.w=1+size.max_axis_index()
    if not _bins.has(key):_bins[key]=Bin.new()
    return _bins[key]


# Estimate the number of cube faces that can see the box. On each axis
# the furthest extent must reach both of the perpendicular intervals.
func _faces(box:AABB,layers:int) -> int:
    var answer:=0
    var c:=box.get_center()
    var h:=box.size*.5
    for light in visibility.lamps:
        if (layers&light.channel)==0:continue
        var d:=(light.center-c).abs()
        var near:=d-h
        if near[near.max_axis_index()]>light.influence:continue
        var far:=d+h
        var mx:=maxf(.0,maxf(near.y,near.z))
        var my:=maxf(.0,maxf(near.x,near.z))
        var mz:=maxf(.0,maxf(near.x,near.y))
        if far.x>=mx:answer+=1
        if -near.x>=mx:answer+=1
        if far.y>=my:answer+=1
        if -near.y>=my:answer+=1
        if far.z>=mz:answer+=1
        if -near.z>=mz:answer+=1
    return answer


# Evaluate candidate partitions along each axis and by size. Charge a
# draw for every intersecting cube face and one for the roaming beam.
func _pack(parts:Array,parent:Node3D,scene:Node3D) -> void:
    var first:Bin=parts[0]
    var box:=first.bounds
    var faces:=0
    var layers:=0
    for unit:Bin in parts:
        layers|=unit.channels
        box=box.merge(unit.bounds)
        faces+=unit.triangles
    var calls:=_faces(box,layers)
    var cost:=(calls+1)*(faces+DRAW_COST)
    var ordering:Array=[]
    var cut:=0
    var count:=parts.size()
    if count>1 and faces>DRAW_COST*.53:
        for axis in 4:
            if axis==3:parts.sort_custom(func(a:Bin,b:Bin)->bool:return a.extent<b.extent)
            else:parts.sort_custom(func(a:Bin,b:Bin)->bool:return a.center[axis]<b.center[axis])
            var right:Array[AABB]=[]
            right.resize(count)
            var right_mask:=PackedInt32Array()
            right_mask.resize(count)
            var active:=0
            var back:Bin=parts.back()
            var tail:=back.bounds
            for i in range(count-1,0,-1):
                var piece:Bin=parts[i]
                tail=tail.merge(piece.bounds)
                right[i]=tail
                active|=piece.channels
                right_mask[i]=active
            var front:Bin=parts[0]
            var left:=front.bounds
            var n:=0
            var bits:=0
            var jump:=maxi(1,count/14)
            for i in range(1,count):
                var piece:Bin=parts[i-1]
                left=left.merge(piece.bounds)
                n+=piece.triangles
                bits|=piece.channels
                if i%jump!=0:continue
                var estimate:=(_faces(left,bits)+1)*(n+DRAW_COST)+(_faces(right[i],right_mask[i])+1)*(faces-n+DRAW_COST)
                if estimate<cost:
                    cost=estimate
                    cut=i
                    ordering=parts.duplicate()
    if cut>0:
        _pack(ordering.slice(0,cut),parent,scene)
        _pack(ordering.slice(cut),parent,scene)
        return
    var merged:=Bin.new()
    for unit:Bin in parts:
        assert((unit.channels&layers)==unit.channels)
        var base:=merged.positions.size()
        merged.positions.append_array(unit.positions)
        merged.normals.append_array(unit.normals)
        for id:int in unit.indices:merged.indices.append(base+id)
    merged.channels=layers
    merged.attach(parent,scene)
    shadow_calls+=calls
    shadow_faces+=faces*calls


func _add_batch(node:MultiMeshInstance3D,instances:Array) -> void:
    var batch:=node.multimesh
    var a:=batch.mesh.surface_get_arrays(0)
    var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var bounds:=batch.mesh.get_aabb()
    assert(instances.size()==batch.instance_count)
    for local:Transform3D in instances:
        var xf:=node.transform*local
        var box:=xf*bounds
        var bucket:=_cell(box.get_center(),box.size)
        bucket.append_instance(verts,normals,indices,xf)
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_chips(node:MeshInstance3D,a:Array) -> void:
    assert(node.transform.is_equal_approx(Transform3D.IDENTITY))
    var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var nor:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var lookup:=PackedInt32Array()
    lookup.resize(pos.size())
    var owners:Array[Bin]=[]
    owners.resize(pos.size())
    for k in range(0,ids.size(),3):
        var bucket:=_cell(pos[ids[k]])
        for i in range(k,k+3):
            var old:=ids[i]
            if owners[old]!=bucket:
                owners[old]=bucket
                lookup[old]=bucket.positions.size()
                bucket.positions.append(pos[old])
                bucket.normals.append(nor[old])
            bucket.indices.append(lookup[old])
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func bake(scene:Node3D,batches:Dictionary,arrays:Dictionary) -> void:
    for node in scene.get_node("Surfaces").get_children():
        if node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:continue
        if node is MultiMeshInstance3D:_add_batch(node,batches[String(node.name)])
        elif arrays.has(node.name):_add_chips(node,arrays[node.name])
    var group:=Node3D.new()
    group.name="StaticCasters"
    scene.add_child(group)
    group.owner=scene
    var triangles:=0
    visibility.collect(scene)
    for bin_:Bin in _bins.values():
        bin_.measure()
        bin_.channels=visibility.activity(bin_.bounds)
        triangles+=bin_.indices.size()/3
    visibility.props(group,scene)
    _pack(_bins.values(),group,scene)
    print("Baked ",group.get_child_count()," shadow meshes. ",triangles," architectural faces, ",
        shadow_calls," possible cube draws, ",shadow_faces," projected faces.")
    _bins.clear()
