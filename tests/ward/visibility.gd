extends SceneTree
## Validate the saved map independent of the renderer. Compare sightlines
## against actual plaster triangles, including gaps and both sloped walls.
const Map=preload("res://level/layout.gd")
const NONE:=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ONLY:=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
var failed:=0
var checks:=0


func check(ok:bool,message:String) -> void:
    checks+=1
    if ok:return
    if failed<8:print("FAIL ",message)
    failed+=1


func faces(visual:GeometryInstance3D) -> int:
    var repeated:=visual is MultiMeshInstance3D
    var mesh:Mesh=visual.multimesh.mesh if repeated else visual.mesh
    var count:=0
    for i in mesh.get_surface_count():
        var arrays:=mesh.surface_get_arrays(i)
        var indices=arrays[Mesh.ARRAY_INDEX]
        count+=(indices.size() if indices!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
    return count*visual.multimesh.instance_count if repeated else count


func masks(hall:Node3D) -> void:
    var shadows:=hall.get_node("StaticCasters")
    var mobile:int=shadows.get_meta(&"mobile")
    var fixed:int=shadows.get_meta(&"fixed")
    check((mobile&fixed)==0 and ((mobile|fixed)&(3|(1<<13)|(1<<14)))==0,"reserved layers")
    for lamp:OmniLight3D in hall.get_node("Luminaires").get_children():
        if lamp.shadow_enabled:
            var bits:=lamp.shadow_caster_mask
            check((bits&3)==3 and (bits&fixed)!=0 and (bits&mobile)==0,"lamp "+String(lamp.name))
    var visible:=0
    for piece:GeometryInstance3D in hall.get_node("Surfaces").get_children():
        check((piece.layers&1)!=0 and piece.cast_shadow==NONE,"visible surface "+String(piece.name))
        if piece.name in [&"Enamel",&"Paint"]:continue
        if piece.name.begins_with("Talus") or piece.name.ends_with("_bulb"):continue
        visible+=faces(piece)
    var actual:=0
    for part:MeshInstance3D in shadows.get_children():
        check(part.cast_shadow==ONLY and (part.layers&mobile)!=0,"mobile light "+String(part.name))
        if part.name.begins_with("Fixed_"):
            var source:MeshInstance3D=hall.get_node("Equipment/"+String(part.name).trim_prefix("Fixed_"))
            check(source.mesh==part.mesh and source.transform==part.transform and (source.layers&1)!=0,
                "same fixture "+String(part.name))
        else:actual+=faces(part)
    check(actual==visible and actual>0,"shadow triangles %d of %d"%[actual,visible])
    check(hall.get_node("Surfaces/screed_block") is MultiMeshInstance3D,"shared water surface")


func rays(hall:Node3D) -> void:
    var plaster:MultiMesh=hall.get_node("Surfaces/plaster_block").multimesh
    var b:=plaster.buffer
    var wall:=PackedVector3Array()
    var faces_:PackedVector3Array=plaster.mesh.get_faces()
    var targets:=PackedVector3Array()
    for i in range(0,b.size(),12):
        var xf:=Transform3D(Vector3(b[i],b[i+4],b[i+8]),Vector3(b[i+1],b[i+5],b[i+9]),
                Vector3(b[i+2],b[i+6],b[i+10]),Vector3(b[i+3],b[i+7],b[i+11]))
        wall.append_array(xf*faces_)
        # Blood and impact marks in front of both sides, including the edges.
        for side:int in [-1,1]:
            for u:float in [-.49,.0,.49]:targets.append(xf*Vector3(u,.0,side*.511))
    for label in ["Enamel","Paint"]:
        var sign:MeshInstance3D=hall.get_node("Surfaces/"+label)
        var points:PackedVector3Array=sign.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for i in range(0,points.size(),12):targets.append(sign.transform*points[i])
    var shape:ArrayOccluder3D=hall.get_node("Masonry").occluder
    var vertices:=shape.vertices
    var blocker:=PackedVector3Array()
    for id:int in shape.indices:blocker.append(vertices[id])
    var walls:=TriangleMesh.new()
    var occluders:=TriangleMesh.new()
    check(walls.create_from_faces(wall) and occluders.create_from_faces(blocker),"map geometry")
    var stops:=[Map.SPAWN,Map.NEST,Map.HALL,Map.BOOTH,Map.GATE,Map.LIFT,Map.CRAWL,
        Map.CRAWL+Vector3.RIGHT*.61,Map.CRAWL+Vector3.LEFT*.61,
        Vector3(-12.72,0.,-1.11),Vector3(-3.64,0.,2.52),Vector3(.0,0.,2.59),
        Vector3(.0,0.,5.18),Vector3(4.09,.0,-3.11),Vector3(19.51,.0,-11.62)]
    for x:float in [.0,4.2,6.32,7.53,9.44,11.82,13.43,18.86,23.61]:
        stops.append(Vector3(x,.0,7.5))
    for p:Vector3 in stops:
        for x:float in [-.69,.0,.69]:targets.append(Vector3(p.x+x,.008,p.z))
    var clear:=0
    var rays_checked:=0
    for stop:Vector3 in stops:
        for height:float in [.87,1.444]:
            # A standing eye would be embedded in the lintel of the low hatch.
            if stop==Map.CRAWL and height>Map.CRAWL_HEIGHT:continue
            var eye:=stop+Vector3.UP*height
            for point:Vector3 in targets:
                rays_checked+=1
                var solid:=walls.intersect_segment(eye,point)
                var hidden:=occluders.intersect_segment(eye,point)
                if solid.is_empty():clear+=1
                check(hidden.is_empty() or (not solid.is_empty()
                    and eye.distance_to(hidden.position)>=eye.distance_to(solid.position)-.001),
                    "false occlusion")
    check(clear>100,"unobstructed test coverage")
    print("Visibility rays ",rays_checked," clear ",clear)


func _initialize() -> void:
    var draft:=OS.get_cmdline_user_args().has("--draft")
    var hall:Node3D=load("res://.work/chapter/ward.scn" if draft else "res://level/Ward.scn").instantiate()
    if hall.has_node("StaticCasters") and hall.has_node("Masonry"):
        masks(hall)
        rays(hall)
    else:check(false,"missing baked visibility data")
    hall.free()
    print("Chapter visibility checks ",checks-failed,"/",checks)
    quit(1 if failed>0 else 0)
