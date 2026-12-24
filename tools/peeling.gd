extends RefCounted
## Bake curled flakes along the actual paint-loss contours. The mesh belongs
## to the static corridor only. It adds no physics shapes or runtime jobs.

const PPM:=256.
const TOP:=2.92
const UP:=Vector3.UP
const SHEET:=Color(.0,.94,.0)
const EDGE:=Color(1.,.92,.0)
const BACK:=Color(1.,.56,.0)

var rng:=RandomNumberGenerator.new()
var bits:=BitMap.new()
var tool:=SurfaceTool.new()
var origin:Vector3
var axis:Vector3
var inward:Vector3
var chart_origin:Vector2
var flakes:=0
var vertex_count:=0


# Keep the axis convention in shaders/limewash.gdshaderinc. The horizontal
# axis is continuous across the slanted sections of the narrowing corridor.
static func chart(p:Vector3,n:Vector3) -> Vector2:
    var uv:Vector2
    if absf(n.x)>absf(n.z):
        uv=Vector2(9.50-p.z,.0) if n.x>.0 else Vector2(14.50+p.z,3.)
    else:
        uv=Vector2(2.17+p.x,.0) if n.z>.0 else Vector2(21.87-p.x,3.)
    return uv+Vector2(.0,TOP-p.y)


var panel_bounds:=Vector2(-INF,INF)

func bake(scene:Node3D,parent:Node3D,paint:ShaderMaterial,footings:PackedVector4Array,
        inwards:PackedVector3Array) -> MeshInstance3D:
    var atlas:Texture2D=paint.get_shader_parameter("limewash")
    var image:=atlas.get_image()
    bits.create_from_image_alpha(image,.32)
    var contours:=bits.opaque_to_polygons(Rect2i(Vector2i.ZERO,bits.get_size()),2.125)
    var rims:Array[PackedVector2Array]=[]
    for contour in contours:
        if contour.size()>=12:rims.append(contour)
    flakes=0
    vertex_count=0
    rng.seed=177482
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in footings.size():
        var edge:=footings[i]
        origin=Vector3(edge.x,.0,edge.y)
        var end:=Vector3(edge.z,.0,edge.w)
        inward=inwards[i]
        chart_origin=chart(origin,inward)
        var far:=chart(end,inward)
        axis=(end-origin)/(far.x-chart_origin.x)
        var left:=minf(chart_origin.x,far.x)
        var right:=maxf(chart_origin.x,far.x)
        # Extend the same 24 m panel across annexes and longer spans.
        for tile in range(floori((left+.01)/24.),floori((right-.01)/24.)+1):
            for rim in rims:
                _walk(rim,left,right,tile*24.)
        panel_bounds=Vector2(left,right)
        if absf(inward.x)>.99 and absf(origin.x)<2.:_plates()
    var instance:=MeshInstance3D.new()
    instance.name="Peeling"
    instance.mesh=tool.commit()
    instance.material_override=paint.duplicate()
    instance.material_override.set_shader_parameter("loose_edges",true)
    parent.add_child(instance)
    instance.owner=scene
    print("Baked ",flakes," loose flakes, ",instance.mesh.surface_get_array_len(0)," vertices.")
    return instance


func _walk(rim:PackedVector2Array,left:float,right:float,offset:float) -> void:
    var first:=rim[0]/PPM+Vector2(offset,.0)
    if first.x<left-1.6 or first.x>right+1.6:return
    if absf(chart_origin.y-1.37-first.y)>1.65:return
    var i:=rng.randi_range(0,83)
    while i<rim.size():
        var k:=i
        i+=rng.randi_range(48,154)
        var p:=rim[k]
        if p.x<9. or p.x>=bits.get_size().x-9. or p.y<9. or p.y>=bits.get_size().y-9.:continue
        var s:=p/PPM+Vector2(offset,.0)
        var h:=chart_origin.y-s.y
        if h<.13 or h>2.65 or s.x<left+.091 or s.x>right-.091:continue
        var along:=(rim[(k+1)%rim.size()]-rim[k-1]).normalized()
        if along.length_squared()<.9:continue
        var across:=along.orthogonal()
        # The attached end stays on paint. The free edge curls over bare
        # plaster. Reject tiny or ambiguous islands on a jagged contour.
        var a:=bits.get_bitv(Vector2i(p+across*3.4))
        var b:=bits.get_bitv(Vector2i(p-across*3.4))
        if a==b:continue
        if b:
            across=-across
            along=-along
        var wide:=bits.get_bitv(Vector2i(p+across*8.15))
        var span:=rng.randf_range(.018,.034)+(.034*pow(rng.randf(),1.19) if wide else .0)
        var lift:=rng.randf_range(.109,.246)*span
        _curl(s,along,across,span,lift)


# The broader shear failures in tools/limewash.py have partly detached
# sheets large enough to catch the grazing light from the player's beam.
func _plates() -> void:
    if inward.x<.0:
        _plate(7.628,1.562,-.619,.095,.023)
        _plate(7.797,1.597,2.38,.111,.029)
        _plate(7.803,1.758,-.612,.078,.021)
        _plate(8.026,1.919,2.36,.087,.026)
        _plate(8.174,2.179,2.21,.074,.021)
        _plate(8.056,1.743,-.731,.064,.029)
        _plate(9.158,2.094,1.994,.113,.025)
        _plate(9.309,1.925,2.247,.084,.023)
        _plate(9.643,1.357,-.49,.085,.025)
        _plate(9.851,1.477,2.543,.116,.031)
        _plate(10.121,1.648,-.837,.087,.021)
        _plate(10.338,1.604,2.818,.113,.033)
        _plate(10.568,1.944,-.720,.089,.024)
        _plate(14.532,1.655,2.71,.114,.032)
        _plate(14.711,1.913,-.631,.091,.022)
        _plate(14.909,1.665,2.24,.044,.027)
    else:
        _plate(10.041,1.588,-.51,.086,.026)
        _plate(10.226,1.782,-.39,.123,.032)
        _plate(10.406,1.754,2.49,.077,.023)
        _plate(12.671,.586,2.47,.097,.019)
        _plate(12.951,.425,-.37,.114,.028)
        _plate(13.097,.681,1.235,.108,.023)
        _plate(16.358,1.745,2.9,.104,.029)
        _plate(16.526,1.911,-.61,.089,.025)
        _plate(16.787,2.179,1.74,.073,.018)


func _plate(x:float,y:float,angle:float,radius:float,lift:float) -> void:
    # Snap the ridge onto the nearest boundary, facing the missing paint.
    var p:=Vector2(x,chart_origin.y-y)
    if panel_bounds.x+.03>x or x>panel_bounds.y-.03:return
    var along:=Vector2.from_angle(angle)
    var across:=along.orthogonal()
    var best:=-1.
    var anchor:Vector2
    var direction:Vector2
    for offset in range(-19,20):
        var q:=p+across*(offset/PPM)
        for side in [-1.,1.]:
            var n:Vector2=across*side
            if bits.get_bitv(Vector2i(q*PPM-n*1.5)):continue
            if not bits.get_bitv(Vector2i(q*PPM+n*1.5)):continue
            var score:=1.-absf(offset)*.034
            for f:float in [-.63,-.26,.0,.35,.72]:
                var mark:=q*PPM+along*(radius*f*PPM)
                if bits.get_bitv(Vector2i(mark+n*5.)):score+=.41
                if not bits.get_bitv(Vector2i(mark-n*6.)):score+=.53
            if score>best:
                best=score
                anchor=q
                direction=n
    if best>.0:_curl(anchor,-direction.orthogonal(),direction,radius,lift)


# Curved front, torn cross section, back. Share vertices along a rail but
# keep a hard normal and a separate material on each side of the torn tip.
func _curl(p:Vector2,t:Vector2,n:Vector2,radius:float,lift:float) -> void:
    var count:=rng.randi_range(5,7) if radius<.081 else 10
    var root:=radius*rng.randf_range(.24,.54)
    var under:=rng.randf_range(.001,.0021)+.019*radius
    var skew:=rng.randf_range(-.29,.29)
    var tint:=SHEET if rng.randf()>.129 else Color(.82,.93,.0)
    var toward:=(axis*n.x-UP*n.y).normalized()
    for k in count+1:
        var u:=float(k)/count
        var cut:=.07+.93*smoothstep(-.05,.37,u)*(1.-smoothstep(.675,1.05,u))
        var center:=p+t*radius*(2.*u-1.)+n*radius*(skew*(u-.5)+rng.randf_range(-.07,.07))
        var snap:=cut*rng.randf_range(.64,1.24)
        var height:=lift*cut*rng.randf_range(.85,1.18)
        var base:=center-n*root
        var bend:=center-n*root*.29
        var reach:=radius*snap*.49
        var tip:=center+n*reach
        var slope:=height/(reach+root)
        var raised:=(inward-toward*slope*.52).normalized()
        var curled:=(inward-toward*slope*1.52).normalized()
        var rim:=(toward+inward*slope*.34).normalized()
        var i:=vertex_count
        _vertex(base,-.00075,tint,inward)
        _vertex(bend,height*.22,tint,raised)
        _vertex(tip,height,tint,curled)
        _vertex(tip,height,EDGE,rim)
        _vertex(tip,height-under,EDGE,rim)
        _vertex(tip,height-under,BACK,-curled)
        _vertex(bend,height*.22-under,BACK,-raised)
        _vertex(base,-.00075-under,BACK,-inward)
        if k>0:
            for j in [0,1,3,5,6]:
                var a:int=i-8+j
                _triangle(a,a+1,a+9)
                _triangle(a,a+9,a+8)
        if k==0 or k==count:
            var reverse:=k==0
            _triangle(i,i+1,i+6,reverse)
            _triangle(i,i+6,i+7,reverse)
            _triangle(i+1,i+2,i+5,reverse)
            _triangle(i+1,i+5,i+6,reverse)
    flakes+=1


func _vertex(uv:Vector2,lift:float,tint:Color,normal:Vector3) -> void:
    var tangent:=axis.slide(normal)
    if tangent.length_squared()<.001:tangent=UP.slide(normal)
    tool.set_normal(normal)
    tool.set_tangent(Plane(tangent.normalized(),1.))
    tool.set_color(tint)
    tool.set_uv(uv)
    var base:=origin+axis*(uv.x-chart_origin.x)+UP*(chart_origin.y-uv.y)
    tool.add_vertex(base+inward*lift)
    vertex_count+=1


func _triangle(a:int,b:int,c:int,reverse:=false) -> void:
    tool.add_index(a)
    tool.add_index(c if reverse else b)
    tool.add_index(b if reverse else c)
