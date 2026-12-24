extends "res://tools/peeling.gd"
## Reuse the plaster contour cutter, but build room-sized visibility
## groups. Each board uses the same world chart as the intact wall.
const CELL:=8.
const PAPERED:=["flat26","flat27","flat30","wrong"]
var bins:Dictionary={}
var total_faces:=0


func build(scene:Node3D,parent:Node3D,paint:ShaderMaterial,walls:Array[Dictionary]) -> void:
    var atlas:Texture2D=paint.get_shader_parameter("limewash")
    var image:=atlas.get_image()
    if image.is_compressed():image.decompress()
    bits.create_from_image_alpha(image,.32)
    var outlines:=bits.opaque_to_polygons(Rect2i(Vector2i.ZERO,bits.get_size()),2.125)
    var rims:Array[PackedVector2Array]=[]
    for contour in outlines:
        if contour.size()>=12:rims.append(contour)
    var mat:=paint.duplicate() as ShaderMaterial
    mat.set_shader_parameter("loose_edges",true)
    flakes=0
    rng.seed=177482
    for w:Dictionary in walls:
        if w.length<.51 or w.id in PAPERED or w.h<2.1:continue
        if w.t.has("e") and w.t.s.y!=w.t.e.y:continue
        var mid:Vector3=w.edge
        var key:=Vector2i(floori(mid.x/CELL),floori(mid.z/CELL))
        if not bins.has(key):bins[key]=[]
        bins[key].append(w)
    var groups:=0
    for list:Array in bins.values():
        tool=SurfaceTool.new()
        vertex_count=0
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        for w:Dictionary in list:
            var x:Vector3=w.n.cross(UP)
            origin=w.edge-x*w.length*.5
            var end:Vector3=w.edge+x*w.length*.5
            inward=-w.n
            chart_origin=chart(origin,inward)
            var far:=chart(end,inward)
            axis=(end-origin)/(far.x-chart_origin.x)
            var left:=minf(chart_origin.x,far.x)
            var right:=maxf(chart_origin.x,far.x)
            panel_bounds=Vector2(left,right)
            for column in range(floori((left+.01)/24.),floori((right-.01)/24.)+1):
                for contour in rims:
                    _walk(contour,left,right,column*24.)
        if vertex_count==0:continue
        var node:=MeshInstance3D.new()
        node.name="Peeling"
        node.mesh=tool.commit()
        node.material_override=mat
        node.visibility_range_end=13.46
        node.visibility_range_end_margin=2.
        parent.add_child(node,true)
        node.owner=scene
        total_faces+=node.mesh.surface_get_array_index_len(0)/3
        groups+=1
    print("Loose plaster / ",groups," groups / ",flakes," curled edges / ",total_faces," faces")

