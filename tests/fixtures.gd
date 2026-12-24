extends SceneTree
## Validate the actual serialized meshes under the dummy renderer.
const CATALOG = preload("res://level/fixtures/catalog.gd")
const TOLERANCE := .0001
var checks := 0
var failures := 0
var shared:ShaderMaterial
var triangles := 0


func check(good:bool, message:String) -> void:
    checks+=1
    if not good:
        failures+=1
        printerr("FAIL ",message)


func worktop(a:Array, h:float) -> bool:
    # Fifteen probes over a patch wide enough to take the radio and its cable.
    var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var t:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    for x in [-.223,-.093,.0,.135,.223]:
        for z in [-.146,.0,.126]:
            var origin:=Vector3(x,h+.012,z)
            var found:=false
            for i in range(0,t.size(),3):
                var u:=p[t[i]]
                var v:=p[t[i+1]]
                var w:=p[t[i+2]]
                if minf(u.y,minf(v.y,w.y))<h-TOLERANCE:
                    continue
                if Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,u,v,w)!=null:
                    found=true
                    break
            if not found:
                return false
    return true


func paper_contact(a:Array) -> bool:
    # The upper bound is a folded tip. The papers need support across the pile.
    var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var contacts:=[0,0,0,0]
    var low:=0
    for v in p:
        if v.y<.003:low+=1
        if v.y<TOLERANCE and absf(v.x)>.04 and absf(v.z)>.02:
            var quadrant:=int(v.x>.0)+2*int(v.z>.0)
            contacts[quadrant]+=1
    return low>p.size()*.8 and contacts.min()>12


func geometry(a:Array, label:String) -> void:
    var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
    var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
    var modes:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
    var colour:PackedColorArray=a[Mesh.ARRAY_COLOR]
    var edges:PackedByteArray=a[Mesh.ARRAY_CUSTOM0]
    var t:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    check(t.size()>0 and t.size()%3==0,label+" triangle index count")
    var count:=p.size()
    var lengths:=count>0 and n.size()==count and tangents.size()==4*count and uv.size()==count \
            and modes.size()==count and colour.size()==count and edges.size()==8*count
    check(lengths,label+" attribute lengths")
    if not lengths:return
    var bad:=0
    for i in count:
        var tangent:=Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])
        if not (p[i].is_finite() and n[i].is_normalized() and uv[i].is_finite() \
                and modes[i].is_finite() and tangent.is_normalized() \
                and absf(n[i].dot(tangent))<.001 and absf(tangents[i*4+3])==1.0 \
                and colour[i].a>0):
            bad+=1
    check(bad==0,"%s invalid vertex data %d"%[label,bad])
    var reversed:=0
    var collapsed:=0
    for i in range(0,t.size(),3):
        var u:=t[i]
        var v:=t[i+1]
        var w:=t[i+2]
        if mini(u,mini(v,w))<0 or maxi(u,maxi(v,w))>=count:
            check(false,label+" out-of-bounds index")
            return
        var cross:=(p[v]-p[u]).cross(p[w]-p[u])
        if cross.length_squared()<1e-22:collapsed+=1
        if cross.dot(n[u]+n[v]+n[w])>.0001*cross.length():reversed+=1
    check(collapsed==0,"%s collapsed triangles %d"%[label,collapsed])
    check(reversed==0,"%s reversed triangles %d"%[label,reversed])
    var faces:=int(t.size()/3.)
    triangles+=faces
    print(label,"  ",count," vertices  ",faces," triangles")
func inspect(kind:StringName, staged:bool) -> void:
    var item:=CATALOG.create(kind) as MeshInstance3D
    var clone:=CATALOG.create(kind) as MeshInstance3D
    var label:=String(kind)
    check(item!=null and clone!=null,label+" construction")
    if item==null or clone==null:return
    check(item!=clone and item.mesh==clone.mesh,label+" unique instance, shared mesh")
    check(item.get_child_count()==0 and item.get_script()==null,label+" passive mesh only")
    check(item.transform==Transform3D.IDENTITY,label+" root transform")
    if staged:
        item.mesh=load("res://.work/furnish/pending/%s.res"%kind)
    var mesh:=item.mesh as ArrayMesh
    var expected:=2 if kind==&"iv" else 1
    check(mesh!=null and mesh.get_surface_count()==expected,label+" surface count")
    if mesh!=null and mesh.get_surface_count()==expected:
        var bounds:=mesh.get_aabb()
        var size:Vector3=CATALOG.SIZES[kind]
        check(bounds.size.distance_to(size)<TOLERANCE,label+" dimensions")
        check(bounds.get_center().distance_to(Vector3.UP*size.y*.5)<TOLERANCE,label+" floor pivot")
        var material:=mesh.surface_get_material(0) as ShaderMaterial
        if not shared:shared=material
        check(material!=null and shared==material,label+" shared shader material")
        var arrays:=mesh.surface_get_arrays(0)
        geometry(arrays,label)
        if kind in [&"cart",&"desk"]:
            check(worktop(arrays,size.y),label+" clear flat top at placement height")
        if kind==&"forms":
            check(paper_contact(arrays),"distributed paper contact")
        if kind==&"iv":
            var glass:=mesh.surface_get_material(1) as ShaderMaterial
            check(glass!=null and glass!=shared and glass.shader!=null,"separate bottle glass")
            geometry(mesh.surface_get_arrays(1),"iv_glass")
    item.free()
    clone.free()


func _initialize() -> void:
    var args:=OS.get_cmdline_user_args()
    var staged:=args.has("--stage")
    var subset:=args.size()>int(staged)
    for kind in CATALOG.SIZES:
        if not subset or args.has(kind):
            inspect(kind,staged)
    check(shared!=null,"at least one fixture")
    if shared:
        check(shared.shader!=null,"shared workshop shader")
        for map in [&"oxide",&"relief",&"inscriptions"]:
            var tex:=shared.get_shader_parameter(map) as Texture2D
            check(tex!=null and tex.get_width()>0 and tex.get_height()>0,"data sheet "+String(map))
    print("Fixture catalogue ",triangles," triangles, ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
