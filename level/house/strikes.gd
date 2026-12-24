extends RefCounted
## Entrance 3. Cache the static furnishings in the same small cells as the
## renderer. Repeated pipe, cage and grating pieces share unit geometry.
const S=preload("res://combat/effects/spall.gd").Surface
const CELL:=4.
const METAL:=["iron","steel","bracket","pipe","wire","valve","oxide","red","lag","charcoal","pale"]
# tools/house/kit.gd STYLES, indexed by floor(UV2.x). A negative entry
# discards a printed sheet, wall marking, carpet or thin film.
const MATERIAL:=[S.MASONRY,S.METAL,S.TIMBER,S.SOFT,S.CERAMIC,S.SOFT,S.METAL,-1,
    S.CERAMIC,S.SOFT,-1,-1,S.TIMBER,S.CERAMIC,-1,S.SOFT,-1,S.MASONRY,S.SOFT,S.MASONRY,S.TIMBER]

class Shape:
    var tree:TriangleMesh
    var finish:=PackedByteArray()
    var box:AABB

class Part:
    var shape:Shape
    var default_surface:=S.METAL
    var anchor:Node3D
    var body:CollisionObject3D
    var bounds:AABB
    var local:Transform3D

class Cell:
    var parts:Array[Part]=[]
    var bounds:AABB

var cells:Array[Cell]=[]
var moving:Array[Part]=[]
var _water:Node
var _grid:Dictionary[Vector2i,Cell]={}
var _shapes:Dictionary[Mesh,Shape]={}


func _plain(mesh:Mesh) -> Shape:
    if _shapes.has(mesh):return _shapes[mesh]
    var shape:=Shape.new()
    shape.tree=mesh.generate_triangle_mesh()
    shape.box=mesh.get_aabb()
    _shapes[mesh]=shape
    return shape


func _detail(mesh:Mesh) -> Shape:
    if _shapes.has(mesh):return _shapes[mesh]
    var shape:=Shape.new()
    var faces:=PackedVector3Array()
    var materials:=PackedByteArray()
    for surface in mesh.get_surface_count():
        var data:=mesh.surface_get_arrays(surface)
        if not data[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:return _plain(mesh)
        var index:PackedInt32Array=data[Mesh.ARRAY_INDEX]
        var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
        var tags:PackedVector2Array=data[Mesh.ARRAY_TEX_UV2]
        var colors:PackedColorArray=data[Mesh.ARRAY_COLOR]
        var dst:=faces.size()
        var face:=materials.size()
        faces.resize(dst+index.size())
        materials.resize(face+index.size()/3)
        for i in range(0,index.size(),3):
            var first:=index[i]
            var style:=floori(tags[first].x)
            var material:int=MATERIAL[style] if style<MATERIAL.size() else S.MASONRY
            if material<0:continue
            # Burlap backing and fringe of the thin mats in the doorway.
            if style==18 and vertices[first].y<.025:continue
            if style==0 and colors[first].a>.19:material=S.METAL
            faces[dst]=vertices[first]
            faces[dst+1]=vertices[index[i+1]]
            faces[dst+2]=vertices[index[i+2]]
            materials[face]=material
            dst+=3
            face+=1
        faces.resize(dst)
        materials.resize(face)
    if not faces.is_empty():
        shape.tree=TriangleMesh.new()
        shape.tree.create_from_faces(faces)
        shape.finish=materials
        shape.box=mesh.get_aabb()
    _shapes[mesh]=shape
    return shape


func _insert(node:Node3D,shape:Shape,xf:Transform3D,surface:=S.METAL) -> void:
    if not shape.tree:return
    var part:=Part.new()
    part.anchor=node
    part.default_surface=surface
    part.shape=shape
    part.local=xf.affine_inverse()
    part.bounds=(xf*shape.box).grow(.001)
    var point:=part.bounds.get_center()
    var key:=Vector2i(floori(point.x/CELL),floori(point.z/CELL))
    var cell:Cell=_grid.get(key)
    if not cell:
        cell=Cell.new()
        _grid[key]=cell
        cells.append(cell)
        cell.bounds=part.bounds
    else:
        # A long run may reach several cells away from its midpoint.
        cell.bounds=cell.bounds.merge(part.bounds)
    cell.parts.append(part)


func _runs(root:Node) -> void:
    for node in root.get_children():
        if not node is MultiMeshInstance3D:continue
        var label:=String(node.name).get_slice("_",0)
        if label!="sump" and label not in METAL:continue
        var surface:=S.MASONRY if label=="sump" else S.METAL
        var batch:MultiMesh=node.multimesh
        if not batch.instance_count:continue
        var shape:=_plain(batch.mesh)
        # Packed rows work with the dummy renderer too. Resolve every
        # static transform here so firing never asks the GPU for buffers.
        var rows:=batch.buffer
        var stride:=rows.size()/batch.instance_count
        var root_xf:Transform3D=node.global_transform
        for i in batch.instance_count:
            var j:=i*stride
            var xf:=Transform3D(Vector3(rows[j],rows[j+4],rows[j+8]),
                Vector3(rows[j+1],rows[j+5],rows[j+9]),
                Vector3(rows[j+2],rows[j+6],rows[j+10]),
                Vector3(rows[j+3],rows[j+7],rows[j+11]))
            _insert(node,shape,root_xf*xf,surface)


func _mobile(root:Node,ignored:Array[RID],body:CollisionObject3D=null) -> void:
    if root is CollisionObject3D:body=root
    if root is MeshInstance3D and root.mesh:
        var piece:=Part.new()
        piece.anchor=root
        piece.body=body
        piece.shape=_detail(root.mesh) if root.mesh is ArrayMesh else _plain(root.mesh)
        if piece.shape.tree:
            moving.append(piece)
            if body and not ignored.has(body.get_rid()):ignored.append(body.get_rid())
    # Bolts live below a moving mesh. Their own transform changes on unlatch.
    for child in root.get_children():_mobile(child,ignored,body)


func setup(stage:Node,ignored:Array[RID]) -> void:
    var hall:=stage.get_node("Corridor")
    _water=stage.get_node_or_null("Water")
    for node in hall.get_node("Detail").get_children():
        if not node is MeshInstance3D:continue
        if node.name in [&"SkewWall",&"Vault"]:
            _insert(node,_plain(node.mesh),node.global_transform,S.MASONRY)
            continue
        if not String(node.name).begins_with("Interiors"):continue
        if node.material_override is ShaderMaterial and node.material_override.shader==preload("res://level/house/ink.gdshader"):
            continue
        _insert(node,_detail(node.mesh),node.global_transform)
    _runs(hall.get_node("Surfaces"))
    for lamp in hall.get_node("Luminaires").get_children():
        var bulb:=lamp.get_node_or_null("Bulb") as MeshInstance3D
        if bulb and bulb.visible:_insert(bulb,_plain(bulb.mesh),bulb.global_transform,S.CERAMIC)
    for root in [stage.get_node_or_null("Machines"),hall.get_node_or_null("Rattles"),hall.get_node_or_null("Switches")]:
        if root:_mobile(root,ignored)
    for body:StaticBody3D in hall.get_node("Collision").get_children():
        var label:=String(body.name).rstrip("0123456789")
        # These hulls exist for movement. A projectile can pass through
        # the empty shelf, the bicycle spokes or the air under a table.
        if label.begins_with("Equipment") or label in ["Pipe","Cage","Postal","Radiator",
                "Bucket","Hooks","Landing","Skew","Recess","Manifold"]:
            ignored.append(body.get_rid())
    _grid.clear()
    _shapes.clear()


func _trace(part:Part,start:Vector3,end:Vector3) -> Dictionary:
    var inv:=part.local
    var info:=part.shape.tree.intersect_segment(inv*start,inv*end)
    if info.is_empty():return info
    var n:Vector3=(inv.basis.transposed()*info.normal).normalized()
    info.normal=-n if n.dot(end-start)>.0 else n
    info.position=inv.affine_inverse()*info.position
    info.collider=part.body if part.body and part.anchor.get_parent()==part.body else part.anchor
    var finish:=part.shape.finish
    info.substance=part.default_surface if finish.is_empty() else finish[info.face_index]
    return info


func nearest(start:Vector3,to:Vector3,hit:Dictionary) -> Dictionary:
    if hit and hit.collider.get_meta(&"timber",false):hit.substance=S.TIMBER
    var end:Vector3=hit.get("position",to)
    var flooded:=false
    if _water and hit and end.y>to.y and String(hit.collider.name).begins_with("Floor"):
        flooded=_water.wet(end)
        if not flooded and _water.grate_at(end):
            # A walkable slab spans the channel. The actual steel bars,
            # sides and trough bed are all included in the static cells.
            end=end.lerp(to,minf(1.,.32/(end.y-to.y)))
            hit={}
        else:
            hit.substance=S.MASONRY
    for cell in cells:
        if cell.bounds.intersects_segment(start,end)==null:continue
        for part in cell.parts:
            if flooded and part.bounds.end.y<.03:continue
            if part.bounds.intersects_segment(start,end)==null:continue
            var contact:=_trace(part,start,end)
            if not contact.is_empty():
                hit=contact
                end=contact.position
    for part in moving:
        if part.body and not part.body.collision_layer:continue
        var xf:=part.anchor.global_transform
        if (xf*part.shape.box).intersects_segment(start,end)==null:continue
        if not part.anchor.is_visible_in_tree():continue
        part.local=xf.affine_inverse()
        var contact:=_trace(part,start,end)
        if not contact.is_empty():
            hit=contact
            end=contact.position
    return hit
