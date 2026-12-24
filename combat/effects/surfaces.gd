extends RefCounted
## Movement uses boxes and cylinders. A shot also tests the rendered faces of
## equipment, doors and pipework so open shelves and grilles stay open.
const Spall=preload("res://combat/effects/spall.gd")
const House=preload("res://level/house/strikes.gd")
const STEEL:=[&"iron",&"steel",&"bracket",&"pipe",&"valve",&"wire",&"charcoal",&"pale"]
# UV2.x in level/fixtures/workshop.gdshader, in tools/fixtures/forms.py order.
const FINISH:=[
    Spall.Surface.METAL,Spall.Surface.METAL,Spall.Surface.METAL,Spall.Surface.SOFT,
    Spall.Surface.TIMBER,Spall.Surface.SOFT,Spall.Surface.SOFT,Spall.Surface.SOFT,
    Spall.Surface.CERAMIC,Spall.Surface.METAL,Spall.Surface.METAL,Spall.Surface.SOFT,
    Spall.Surface.TIMBER,Spall.Surface.CERAMIC]

class Target:
    var anchor:Node3D
    var body:CollisionObject3D
    var tree:TriangleMesh
    var finishes:PackedByteArray
    var material:=Spall.Surface.METAL
    var bounds:AABB
    var local:Transform3D
    var moving:=false

var targets:Array[Target]=[]
var ignored:Array[RID]=[]
var house:House


func _finishes(mesh:Mesh) -> PackedByteArray:
    var result:=PackedByteArray()
    for surface in mesh.get_surface_count():
        var arrays:=mesh.surface_get_arrays(surface)
        var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
        var finish:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
        for i in range(0,indices.size(),3):
            var tag:=roundi(finish[indices[i]].x)
            result.append(FINISH[tag])
    return result


func _target(node:Node3D,tree:TriangleMesh,box:AABB) -> Target:
    var part:=Target.new()
    part.anchor=node
    part.tree=tree
    part.bounds=(node.global_transform*box).grow(.001)
    part.local=node.global_transform.affine_inverse()
    targets.append(part)
    return part


func _equipment(root:Node) -> Dictionary:
    var registered:Dictionary={}
    var lookup:Dictionary={}
    for visual:MeshInstance3D in root.get_children():
        var mesh:=visual.mesh
        var kind:=StringName(mesh.resource_name)
        registered[visual.name]=true
        registered[kind]=true
        # Loose sheets and the drip stand must not screen a target behind them.
        if kind in [&"forms",&"iv"]:continue
        if not lookup.has(mesh):lookup[mesh]=_finishes(mesh)
        var item:=_target(visual,mesh.generate_triangle_mesh(),mesh.get_aabb())
        item.finishes=lookup[mesh]
    return registered


func _mechanisms(root:Node) -> void:
    for child in root.get_children():
        if child is Light3D:continue
        if child is MeshInstance3D:
            var visual:=child as MeshInstance3D
            var part:=_target(visual,visual.mesh.generate_triangle_mesh(),visual.get_aabb())
            part.moving=true
            if root is CollisionObject3D and root.get_meta(&"steel",false):
                part.body=root
                ignored.append(root.get_rid())
        else:
            _mechanisms(child)


func _steelwork(root:Node3D) -> void:
    # One acceleration structure for all static fittings. No extra physics
    # bodies, rendering layers or per-instance queries during play.
    var faces:=PackedVector3Array()
    for child in root.get_children():
        if not child is MultiMeshInstance3D:continue
        var label:=String(child.name)
        if label.ends_with("_pebble") or StringName(label.get_slice("_",0)) not in STEEL:continue
        var batch:MultiMesh=child.multimesh
        var vertices:=batch.mesh.get_faces()
        # The dummy renderer keeps the packed rows but returns the identity
        # from get_instance_transform(). Read the same 3x4 rows in both modes.
        var values:=batch.buffer
        if not batch.instance_count:continue
        var stride:=values.size()/batch.instance_count
        for i in batch.instance_count:
            var j:=i*stride
            var xf:Transform3D=child.transform*Transform3D(
                Vector3(values[j],values[j+4],values[j+8]),
                Vector3(values[j+1],values[j+5],values[j+9]),
                Vector3(values[j+2],values[j+6],values[j+10]),
                Vector3(values[j+3],values[j+7],values[j+11]))
            faces.append_array(xf*vertices)
    if faces.is_empty():return
    var tree:=TriangleMesh.new()
    if tree.create_from_faces(faces):
        var part:=_target(root,tree,AABB())
        part.moving=true # The batch spans the entire map. Always test its tree.


func setup(stage:Node) -> void:
    var hall:=stage.get_node("Corridor")
    if hall.has_meta(&"blockout") and hall.has_node("Detail"):
        house=House.new()
        house.setup(stage,ignored)
        return
    var fixtures:Dictionary={}
    if hall.has_node("Equipment"):fixtures=_equipment(hall.get_node("Equipment"))
    if stage.has_node("Machines"):_mechanisms(stage.get_node("Machines"))
    _steelwork(hall.get_node("Surfaces"))
    for lamp in hall.get_node("Luminaires").get_children():
        var bulb:=lamp.get_node_or_null("Bulb") as MeshInstance3D
        if not bulb:continue
        var part:=_target(bulb,bulb.mesh.generate_triangle_mesh(),bulb.get_aabb())
        part.material=Spall.Surface.CERAMIC
    for body:StaticBody3D in hall.get_node("Collision").get_children():
        var label:=String(body.name).rstrip("0123456789")
        var key:StringName=body.get_meta(&"fixture",StringName(label.to_lower()))
        if fixtures.has(key) or label in ["Pipe","Cage"]:ignored.append(body.get_rid())


func nearest(from:Vector3,to:Vector3,hit:Dictionary) -> Dictionary:
    if house:return house.nearest(from,to,hit)
    var end:Vector3=hit.get("position",to)
    for part in targets:
        if part.moving:
            if part.body and not part.body.collision_layer:continue
            if not part.anchor.is_visible_in_tree():continue
            part.local=part.anchor.global_transform.affine_inverse()
        elif part.bounds.intersects_segment(from,end)==null:continue
        var contact:=part.tree.intersect_segment(part.local*from,part.local*end)
        if contact.is_empty():continue
        var normal:Vector3=(part.local.basis.transposed()*contact.normal).normalized()
        end=part.anchor.global_transform*contact.position
        contact.position=end
        contact.normal=normal if normal.dot(to-from)<.0 else -normal
        contact.collider=part.body if part.body else part.anchor
        contact.substance=part.material if part.finishes.is_empty() else part.finishes[contact.face_index]
        hit=contact
    return hit
