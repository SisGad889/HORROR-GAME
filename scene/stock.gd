extends RefCounted
## Low chipped boards and turned sheet-metal drums. The generated mesh,
## collision shape and liquid charts all use the same local coordinates.
const SHADER=preload("res://shaders/salvage.gdshader")
const GRIME=preload("res://assets/basement/screed_mask.jpg")
const TIMBER=preload("res://assets/debris/rough_wood_diff_1k.jpg")
const GRAIN=preload("res://assets/debris/rough_wood_nor_gl_1k.jpg")
const SAP=preload("res://assets/debris/rough_wood_arm_1k.jpg")
const CONCRETE=preload("res://assets/basement/screed.jpg")
const BUMP=preload("res://assets/basement/screed_normal.jpg")
const IRON=preload("res://assets/basement/iron.jpg")
const SCALE=preload("res://assets/basement/iron_normal.jpg")
const OXIDE=preload("res://assets/basement/iron_arm.jpg")
const DRUM:=Vector3(.581,.881,.581)
var tool:=SurfaceTool.new()
var rng:=RandomNumberGenerator.new()
var color:=Color.WHITE


func material(size:Vector3,cylinder:bool,tint:Color,stone:=false) -> ShaderMaterial:
    var mat:=ShaderMaterial.new()
    mat.shader=SHADER
    mat.set_shader_parameter("half_size",size*.5)
    mat.set_shader_parameter("cylinder",cylinder)
    mat.set_shader_parameter("variation",Vector2(rng.randf(),rng.randf()))
    mat.set_shader_parameter("finish",IRON if cylinder else TIMBER)
    mat.set_shader_parameter("relief",SCALE if cylinder else GRAIN)
    mat.set_shader_parameter("arm",OXIDE if cylinder else SAP)
    mat.set_shader_parameter("grime",GRIME)
    if stone:
        mat.set_shader_parameter("finish",CONCRETE)
        mat.set_shader_parameter("relief",BUMP)
        mat.set_shader_parameter("arm",GRIME)
    mat.set_shader_parameter("tint",tint)
    return mat


func _vertex(pos:Vector3,n:Vector3,uv:Vector2) -> void:
    tool.set_normal(n)
    tool.set_color(color)
    tool.set_uv(uv)
    tool.add_vertex(pos)


func _tri(a:Vector3,b:Vector3,c:Vector3,n:Vector3,uv:Vector2,uvb:Vector2,uvc:Vector2) -> void:
    _vertex(a,n,uv)
    if (b-a).cross(c-a).dot(n)<.0:
        _vertex(b,n,uvb)
        _vertex(c,n,uvc)
    else:
        _vertex(c,n,uvc)
        _vertex(b,n,uvb)


func _round(a:Vector3,b:Vector3,c:Vector3,na:Vector3,nb:Vector3,nc:Vector3,uv:Vector2,uvb:Vector2,uvc:Vector2) -> void:
    _vertex(a,na,uv)
    if (b-a).cross(c-a).dot(na)<.0:
        _vertex(b,nb,uvb)
        _vertex(c,nc,uvc)
    else:
        _vertex(c,nc,uvc)
        _vertex(b,nb,uvb)


func _finish() -> ArrayMesh:
    tool.index()
    tool.generate_tangents()
    return tool.commit()


func _stud(p:Vector3,r:float,h:float,segments:int,dir:float) -> void:
    var top:=p+Vector3.UP*h*dir
    var u:=Vector3.UP*dir
    for i in segments:
        var a:=Vector3(cos(TAU*i/segments),0,sin(TAU*i/segments))
        var b:=Vector3(cos(TAU*(i+1)/segments),0,sin(TAU*(i+1)/segments))
        var ua:=Vector2(a.x,a.z)*r
        var ub:=Vector2(b.x,b.z)*r
        var ta:=top+a*r*.861
        var tb:=top+b*r*.861
        var edge:=((a+b)*.5+u*.285).normalized()
        color=Color(.42,.64,.96)
        _tri(p+a*r,p+b*r,tb,edge,Vector2(.0,.0),Vector2(r,.0),Vector2(r,h))
        _tri(p+a*r,tb,ta,edge,Vector2(.0,.0),Vector2(r,h),Vector2(.0,h))
        color=Color(.35,.91,.94)
        _tri(top,ta,tb,u,Vector2(.0,.0),ua,ub)


func timber(size:Vector3,nails:PackedVector3Array,stone:=false) -> ArrayMesh:
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var half:=size*.5
    var bevel:=size.y*.282 if stone else minf(.0051,size.y*.106)
    var rim:=[Vector2(-half.y,-half.z+bevel),Vector2(-half.y,half.z-bevel),
        Vector2(-half.y+bevel,half.z),Vector2(half.y-bevel,half.z),
        Vector2(half.y,half.z-bevel),Vector2(half.y,-half.z+bevel),
        Vector2(half.y-bevel,-half.z),Vector2(-half.y+bevel,-half.z)]
    var n:=maxi(7,roundi(size.x/.082))
    var previous:=PackedVector3Array()
    for i in n+1:
        var ring:=PackedVector3Array()
        var x:=size.x*(float(i)/n-.5)
        for k in 8:
            var corner:Vector2=rim[k]
            var chip:=rng.randf_range(.0016,.0084) if (k&1)==1 and rng.randf()<.17 else rng.randf_range(.0,.0013)
            if stone:chip=rng.randf_range(.001,.017)
            corner-=corner.normalized()*chip
            var end_cut:float=rng.randf_range(.0,.0063)*signf(x) if i==0 or i==n else .0
            ring.append(Vector3(x-end_cut,corner.x,corner.y))
        if i==0 or i==n:
            var dir:=Vector3.RIGHT*signf(x)
            color=Color(.28,.92,.0)
            for k in 8:
                var j:=(k+1)%8
                _tri(Vector3(x,0,0),ring[k],ring[j],dir,Vector2.ZERO,rim[k]*2.,rim[j]*2.)
        if i:
            var edge:=.0
            for k in 8:
                var j:=(k+1)%8
                var span:float=rim[k].distance_to(rim[j])
                var a:=previous[k]
                var b:=ring[k]
                var c:=ring[j]
                var d:=previous[j]
                var normal:=(b-a).cross(c-a).normalized()
                if normal.dot(Vector3(0,(a.y+c.y)*.5,(a.z+c.z)*.5))<.0:normal=-normal
                color=Color(.86 if k%2 else .26,.973,.0)
                _tri(a,b,c,normal,Vector2(edge,a.x)*1.52,Vector2(edge,b.x)*1.52,Vector2(edge+span,c.x)*1.52)
                _tri(a,c,d,normal,Vector2(edge,a.x)*1.52,Vector2(edge+span,c.x)*1.52,Vector2(edge+span,d.x)*1.52)
                edge+=span
        previous=ring
    for point in nails:
        _stud(point,.0063,.0019,8,signf(point.y))
    return _finish()


func _turn(center:Vector3,profile:Array,segments:int,dent:float) -> void:
    var arc:=.0
    var radius:=.0
    var phase:=rng.randf_range(-PI,PI)
    for k in range(1,profile.size()):
        var a:Vector3=profile[k-1]
        var b:Vector3=profile[k]
        var tangent:=Vector2(b.x-a.x,b.y-a.y)
        var span:=tangent.length()
        var n:=Vector2(tangent.y,-tangent.x).normalized()
        radius=maxf(radius,maxf(a.x,b.x))
        color=Color(1.,1.,b.z)
        for j in segments:
            var angle:=float(j)/segments*TAU
            var angle2:=float(j+1)/segments*TAU
            var f:=Vector3(cos(angle),0,sin(angle))
            var g:=Vector3(cos(angle2),0,sin(angle2))
            var na:=(f*n.x+Vector3.UP*n.y).normalized()
            var nb:=(g*n.x+Vector3.UP*n.y).normalized()
            var crumple:=pow(maxf(.0,cos(angle-phase)),16.)*dent
            var crumple2:=pow(maxf(.0,cos(angle2-phase)),16.)*dent
            var l:=pow(maxf(.0,1.-absf(a.y+.113)/.163),1.4)
            var r:=pow(maxf(.0,1.-absf(b.y+.113)/.163),1.4)
            var q:=center+f*(a.x-crumple*l)+Vector3.UP*a.y
            var w:=center+g*(a.x-crumple2*l)+Vector3.UP*a.y
            var e:=center+g*(b.x-crumple2*r)+Vector3.UP*b.y
            var t:=center+f*(b.x-crumple*r)+Vector3.UP*b.y
            if absf(n.y)>.96:
                var uq:=Vector2(q.x,q.z)
                var uw:=Vector2(w.x,w.z)
                var ue:=Vector2(e.x,e.z)
                var ut:=Vector2(t.x,t.z)
                _tri(q,w,e,na,uq,uw,ue)
                _tri(q,e,t,na,uq,ue,ut)
            else:
                _round(q,w,e,na,nb,nb,Vector2(angle*radius,arc),Vector2(angle2*radius,arc),Vector2(angle2*radius,arc+span))
                _round(q,e,t,na,nb,na,Vector2(angle*radius,arc),Vector2(angle2*radius,arc+span),Vector2(angle*radius,arc+span))
        arc+=span


func drum() -> ArrayMesh:
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var profile:=[Vector3(.0001,-.425,.0),Vector3(.258,-.425,.0),Vector3(.272,-.430,.21),
        Vector3(.273,-.438,.47),Vector3(.279,-.441,.81),Vector3(.286,-.439,.86),
        Vector3(.288,-.435,.63),Vector3(.288,-.429,.46),Vector3(.279,-.424,.33)]
    for y in [-.142,.142]:
        for v in [Vector3(.279,-.024,.0),Vector3(.281,-.017,.09),Vector3(.289,-.009,.12),Vector3(.291,-.003,.39),Vector3(.291,.004,.52),Vector3(.289,.009,.38),Vector3(.281,.017,.19),Vector3(.279,.024,.11)]:
            profile.append(v+Vector3.UP*y)
    profile.append_array([Vector3(.279,.422,.0),Vector3(.287,.425,.26),Vector3(.289,.433,.45),
        Vector3(.286,.438,.85),Vector3(.279,.441,.76),Vector3(.272,.438,.533),
        Vector3(.27,.423,.172),Vector3(.25,.419,.27),Vector3(.239,.419,.0),
        Vector3(.232,.416,.23),Vector3(.227,.416,.14),Vector3(.22,.419,.12),Vector3(.0001,.419,.0)])
    # Extra hoops on the flat sections and annuli on the lids allow
    # permanent local folds without splitting the seam or the cap.
    var hoops:=[profile[0]]
    for i in range(1,profile.size()):
        var span:=ceili(Vector2(profile[i].x-profile[i-1].x,profile[i].y-profile[i-1].y).length()/.0174)
        for k in span:hoops.append(profile[i-1].lerp(profile[i],float(k+1)/span))
    _turn(Vector3.ZERO,hoops,72,rng.randf_range(.006,.013))
    for scale_ in [1.,-.602]:
        var at:=Vector3(.179*signf(scale_),.418,0)
        var r:=absf(scale_)
        _turn(at,[Vector3(.046*r,.0,.58),Vector3(.042*r,.009,.68),Vector3(.037*r,.011,.68),
            Vector3(.035*r,.006,.42),Vector3(.033*r,.003,.76)],24,.0)
        _stud(at,.032*r,.014,8,1.)
        _stud(at+Vector3.UP*.014,.015*r,.004,4,1.)
    return _finish()
