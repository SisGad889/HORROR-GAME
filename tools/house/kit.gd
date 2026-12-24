extends RefCounted
## Bake the small fittings directly into compact local geometry. One
## material describes the finishes. A screw is never a scene node.
const Plan=preload("res://level/house/plan.gd")
const UP:=Vector3.UP
const Z:=Vector3.BACK
const X:=Vector3.RIGHT
const STEP:=6.0
const STYLES:=["plain","patina","wood","cloth","ceramic","leather","brass","paper","glowing",
    "rosecloth","wallpaper","rug","quilt","scale","mark","tar","dirt","mortar","canvas","chisel","boards"]
var plan:Plan
var parts:Dictionary={}
var stock:Dictionary={}
var piles:Dictionary={}
var cache:Dictionary={}
var material:ShaderMaterial
var decal:=ShaderMaterial.new()
var compact:=false
var section:=Vector3i.ZERO
var triangles:=0
var low_detail:=false
var _salt:=0
var _mat:Vector2
var _tint:Color
var _tool:SurfaceTool
var _center:Vector3
var _local:=false


func setup(source:Plan,objects:Dictionary,local_space:=false) -> void:
    plan=source
    parts=objects
    _local=local_space
    material=ShaderMaterial.new()
    material.shader=preload("res://level/house/finish.gdshader")
    material.set_shader_parameter("corrosion",preload("res://assets/basement/iron.jpg"))
    material.set_shader_parameter("oxide",preload("res://assets/basement/iron_arm.jpg"))
    material.set_shader_parameter("grain",preload("res://assets/basement/iron_normal.jpg"))
    material.set_shader_parameter("pore",preload("res://assets/basement/plaster_mask.jpg"))
    material.set_shader_parameter("chips",preload("res://assets/basement/screed_mask.jpg"))
    material.set_shader_parameter("loam",preload("res://assets/basement/screed.jpg"))
    material.set_shader_parameter("patterns",load("res://level/house/Weave.png"))
    decal.shader=preload("res://level/house/ink.gdshader")
    decal.set_shader_parameter("chips",preload("res://assets/basement/screed_mask.jpg"))
    decal.set_shader_parameter("pores",preload("res://assets/basement/plaster_normal.jpg"))
    decal.set_shader_parameter("lettering",load("res://level/house/Lettering.png"))
    material.set_shader_parameter("local_space",local_space)
    finish("rosecloth",Color("e9d29d"),.87,.0,"rosecloth")
    finish("wallpaper",Color("c5a77e"),.88,.0,"wallpaper")
    finish("rug",Color("b6604c"),.93,.0,"rug")
    finish("iron",Color("423a31"),.52,.47)
    finish("steel",Color("65625a"),.43,.68)
    finish("zinc",Color("959085"),.52,.59)
    finish("fork",Color("6c4a34"),.52,.43,"patina",1.46)
    finish("brass",Color("ba8645"),.42,.65,"brass")
    finish("copper",Color("78462a"),.56,.63,"brass")
    finish("tin",Color("8f8775"),.56,.47)
    finish("void",Color("080805"),.96,.0,"plain")
    finish("tar",Color("201e18"),.77,.04,"tar")
    finish("cable",Color("272222"),.66,.08,"plain")
    finish("walnut",Color("70462d"),.63,.02,"wood")
    finish("pine",Color("a97d54"),.76,.0,"wood")
    finish("door",Color("334938"),.634,.033,"boards")
    finish("plank",Color("322f29"),.82,.0,"wood")
    finish("paint",Color("43594a"),.57,.14,"patina")
    finish("red",Color("973125"),.53,.39,"patina")
    finish("umber",Color("5b2a1c"),.68,.31,"patina")
    finish("umberwood",Color("592926"),.77,.0,"wood")
    finish("burgundy",Color("642c29"),.49,.0,"leather")
    finish("boot",Color("3c2820"),.59,.0,"leather")
    finish("stuffing",Color("9e8059"),.83,.0,"cloth")
    finish("sack",Color("897a61"),.91,.0,"canvas")
    finish("mat",Color("6d5842"),.88,.0,"canvas")
    finish("mortar",Color("756d60"),.82,.0,"mortar")
    finish("concrete",Color("6c655b"),.81,.0,"mortar",.63)
    finish("ash",Color("3f3c38"),.85,.0,"mortar")
    finish("leak",Color("191510"),.36,.0,"dirt")
    finish("bone",Color("b8ad99"),.74,.01,"plain")
    finish("lamp",Color("ffe2b7"),.54,.0,"glowing")
    finish("rag",Color("d4c197"),.92,.0,"cloth")
    finish("crumb",Color("978a74"),.81,.0,"mortar",1.28)
    finish("news",Color("b8ab85"),.89,.0,"paper")
    finish("cream",Color("c3b699"),.43,.07,"ceramic")
    finish("back",Color("604835"),.82,.02,"patina")
    finish("darkred",Color("410a09"),.33,.0,"dirt")
    finish("injury",Color("480e0a"),.438,.0,"mark")
    finish("scar",Color("39322b"),.91,.0,"mark")
    finish("stencil",Color("d6cfbb"),.801,.0,"mark")
    finish("faint",Color("b3aa95"),.811,.0,"mark")
    finish("signal",Color("a33320"),.623,.0,"mark")
    finish("graphite",Color("28241a"),.812,.0,"mark")
    finish("marker",Color("d4a976"),.71,.0,"mark")
    finish("moss",Color("324135"),.782,.0,"mark")


func finish(key:String,base_color:Color,roughness:=.6,metallic:=.0,pattern:="patina",scale:=1.) -> void:
    var type:=STYLES.find(pattern)
    assert(type>=0,pattern)
    stock[key]=[Color(base_color.r,base_color.g,base_color.b,metallic),Vector2(float(type)+clampf(roughness,.02,.99)*.85,scale)]


func _pick(key:String,p:Vector3,reach:float=1.) -> void:
    var params:Array=stock[key]
    _tint=params[0]
    _mat=params[1]
    var lod:=0
    if not _local and _mat.x<14.:
        lod=2 if reach<.043 else (1 if reach<.195 else 0)
    if floori(_mat.x)==14:lod=3
    var id:=Vector3i(0,lod,0) if _local else Vector3i(floori(p.x/STEP),lod,floori(p.z/STEP))
    if id!=section or not _tool:
        if not piles.has(id):
            var mesh:=SurfaceTool.new()
            mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
            piles[id]=mesh
        _tool=piles[id]
        section=id
        _center=Vector3.ZERO if _local else Vector3((id.x+.5)*STEP,.0,(id.z+.5)*STEP)
    _tool.set_color(_tint)
    _tool.set_uv2(_mat)


func _vertex(p:Vector3,n:Vector3,st:Vector2) -> void:
    _tool.set_normal(n)
    _tool.set_uv(st)
    _tool.add_vertex(p-_center)


func _tri(a:Vector3,b:Vector3,c:Vector3,n:Vector3,ua:Vector2,ub:Vector2,uc:Vector2) -> void:
    _vertex(a,n,ua)
    if (b-a).cross(c-a).dot(n)>.0:
        _vertex(c,n,uc)
        _vertex(b,n,ub)
    else:
        _vertex(b,n,ub)
        _vertex(c,n,uc)
    triangles+=1


func tri(key:String,a:Vector3,b:Vector3,c:Vector3,n:Vector3,ua:=Vector2.ZERO,ub:=Vector2.RIGHT,uc:=Vector2.DOWN) -> void:
    _pick(key,(a+b+c)/3.)
    _tri(a,b,c,n.normalized(),ua,ub,uc)


func quad(key:String,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,uv:=Rect2(.0,.0,1.,1.)) -> void:
    _pick(key,(a+b+c+d)*.25)
    var ab:=Vector2(uv.end.x,uv.position.y)
    var ad:=Vector2(uv.position.x,uv.end.y)
    _tri(a,b,c,n,uv.position,ab,uv.end)
    _tri(a,c,d,n,uv.position,uv.end,ad)


func _primitive(id:String,xf:Transform3D,uv_scale:Vector2=Vector2.ONE) -> void:
    var arrays:Array=cache[id]
    var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var sts:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
    var inverse:=xf.basis.inverse().transposed()
    var plain:=uv_scale==Vector2.ONE
    for i in indices:
        var p:=xf*verts[i]
        _vertex(p,(inverse*normals[i]).normalized(),sts[i] if plain else sts[i]*uv_scale)
    triangles+=indices.size()/3


func box(key:String,p:Vector3,s:Vector3,b:=Basis.IDENTITY,bevel:=.0) -> void:
    if minf(s.x,minf(s.y,s.z))<.00005:return
    _pick(key,p,s[s.max_axis_index()])
    if bevel<=.0001:
        if not cache.has("cube"):cache.cube=BoxMesh.new().surface_get_arrays(0)
        _primitive("cube",Transform3D(b*Basis.from_scale(s),p))
        return
    var lip:=minf(bevel,.48*s[s.min_axis_index()])
    var half:=s*.5-Vector3.ONE*lip
    # Six broad faces, twelve oblique edge facets and eight mitres. The
    # bevel is specified in metres for long planks and short hardware alike.
    for i:int in 3:
        var x:int=(i+1)%3
        var y:int=(i+2)%3
        var v:=b[i]*half[i]
        var u:=b[x]*half[x]
        var w:=b[y]*half[y]
        for sign_:float in [-1.,1.]:
            var n:=b[i]*sign_
            var c:=p+n*s[i]*.5
            _tri(c-u-w,c+u-w,c+u+w,n,Vector2.ZERO,Vector2.RIGHT,Vector2.ONE)
            _tri(c-u-w,c+u+w,c-u+w,n,Vector2.ZERO,Vector2.ONE,Vector2.DOWN)
            for k:float in [-1.,1.]:
                var q:=b[x]*k
                var corner:=p+v*sign_+u*k
                var edge:=(n+q).normalized()
                var a:=corner+n*lip
                var d:=corner+q*lip
                _tri(a-w,d-w,d+w,edge,Vector2.ZERO,Vector2.RIGHT,Vector2.ONE)
                _tri(a-w,d+w,a+w,edge,Vector2.ZERO,Vector2.ONE,Vector2.DOWN)
                if i==0:
                    for m:float in [-1.,1.]:
                        var r:=b[y]*m
                        var tip:=corner+w*m
                        _tri(tip+n*lip,tip+q*lip,tip+r*lip,(n+q+r).normalized(),Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN)


func ball(key:String,p:Vector3,s:Vector3,b:=Basis.IDENTITY) -> void:
    var size:=s[s.max_axis_index()]
    if s[s.min_axis_index()]<=.0:return
    var tag:="small" if size<.115 else "sphere"
    _pick(key,p,size)
    if not cache.has(tag):
        var mesh:=SphereMesh.new()
        mesh.radial_segments=10 if size<.115 else 20
        mesh.rings=5 if size<.115 else 10
        cache[tag]=mesh.surface_get_arrays(0)
    _primitive(tag,Transform3D(b*Basis.from_scale(s),p))


func _basis(axis:Vector3) -> Basis:
    var y:=axis.normalized()
    var x:=y.cross(UP if absf(y.y)<.98 else Z).normalized()
    return Basis(x,y,x.cross(y))


func rod(key:String,a:Vector3,b:Vector3,radius:float,sides:=16) -> void:
    taper(key,a,b,radius,radius,sides)


func taper(key:String,a:Vector3,b:Vector3,ra:float,rb:float,sides:=20) -> void:
    var length:=a.distance_to(b)
    var r:=maxf(ra,rb)
    if length<.00005 or r<=.0:return
    var mid:=(a+b)*.5
    _pick(key,mid,maxf(length,r*2.))
    var id:="t%d.%d.%d"%[sides,roundi(1000.*ra/r),roundi(1000.*rb/r)]
    if not cache.has(id):
        var mesh:=CylinderMesh.new()
        mesh.radial_segments=sides
        mesh.bottom_radius=.5*ra/r
        mesh.top_radius=.5*rb/r
        mesh.height=1.
        mesh.rings=0
        cache[id]=mesh.surface_get_arrays(0)
    var basis:=_basis(b-a)*Basis.from_scale(Vector3(2.*r,length,2.*r))
    _primitive(id,Transform3D(basis,mid))


func ring(key:String,p:Vector3,normal:Vector3,radius:float,tube:float,segments:=24) -> void:
    if radius<=tube or tube<=.0:return
    _pick(key,p,radius*2.)
    var id:="r%d.%d"%[segments,roundi(1000.*tube/radius)]
    if not cache.has(id):
        var mesh:=TorusMesh.new()
        mesh.inner_radius=1.-tube/radius
        mesh.outer_radius=1.+tube/radius
        mesh.rings=segments
        mesh.ring_segments=8 if radius>.083 else 6
        cache[id]=mesh.surface_get_arrays(0)
    _primitive(id,Transform3D(_basis(normal).scaled(Vector3.ONE*radius),p))


func path(key:String,points:PackedVector3Array,radius:float,sides:=8) -> void:
    for i:int in range(1,points.size()):
        var d:=points[i]-points[i-1]
        if d.length_squared()<.0000001:continue
        var overlap:=d.normalized()*radius*.177
        rod(key,points[i-1]-overlap,points[i]+overlap,radius,sides)


func flush(scene:Node3D,parent:Node3D,label:="Cell") -> void:
    for id:Vector3i in piles:
        var source:SurfaceTool=piles[id]
        source.index()
        var node:=MeshInstance3D.new()
        node.name=label
        node.mesh=source.commit()
        node.material_override=decal if id.y==3 else material
        node.position=Vector3((id.x+.5)*STEP,.0,(id.z+.5)*STEP)
        var range_:float=[38.,22.,11.,31.][id.y]
        node.visibility_range_end=range_
        node.visibility_range_end_margin=3.25
        if id.y>=2:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        parent.add_child(node,true)
        node.owner=scene
    print(label," / ",piles.size()," groups / ",triangles," triangles")
    piles.clear()
    triangles=0
    _tool=null


func single() -> ArrayMesh:
    if piles.is_empty():return null
    var mesh:=ArrayMesh.new()
    for id:Vector3i in piles:
        var st:SurfaceTool=piles[id]
        st.index()
        st.set_material(decal if id.y==3 else material)
        st.commit(mesh)
    piles.clear()
    triangles=0
    _tool=null
    return mesh

# 64 title cells above 16 square seals. A seal's normal points toward
# the observer. Artwork never needs a separate viewport or a 3D label.
func stamp(key:String,index:int,at:Vector3,n:Vector3,w:float,h:float,tilt:=.0,wear:=.824,up:=UP) -> void:
    var rect:Rect2
    if index<64:
        rect=Rect2((index%4)*.25,(index/4)*.03125,.25,.03125)
    else:
        var slot:=index-64
        rect=Rect2((slot%4)*.25,.5+(slot/4)*.125,.25,.125)
    var normal:=n.normalized()
    if absf(normal.dot(up))>.97:up=-Z
    var u:=up.cross(normal).normalized().rotated(normal,tilt)
    var v:=normal.cross(u).normalized()
    u*=w*.5
    v*=h*.5
    _pick(key,at)
    _tool.set_uv2(Vector2(_mat.x,wear))
    var top:=Vector2(rect.end.x,rect.position.y)
    var bottom:=Vector2(rect.position.x,rect.end.y)
    _tri(at-u+v,at+u+v,at+u-v,normal,rect.position,top,rect.end)
    _tri(at-u+v,at+u-v,at-u-v,normal,rect.position,rect.end,bottom)

