extends RefCounted
## Section through the underside, double-rolled edge and inside bottom.
## The two hulls share this builder and the room's existing texture set.
const FINISH=preload("res://level/house/enamel.gdshader")
const IRON=preload("res://assets/basement/iron.jpg")
const BUMP=preload("res://assets/basement/iron_normal.jpg")
const GRIME=preload("res://assets/basement/screed_mask.jpg")

var _tool:=SurfaceTool.new()
var _half:Vector3
var _cup:bool


func dress(skin:MeshInstance3D,size:Vector3,cup:bool,line:float) -> void:
    _cup=cup
    _half=size*.5
    _tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var next:=_hull(80 if cup else 112)
    if cup:_handle(next)
    skin.mesh=_tool.commit()
    var mat:=ShaderMaterial.new()
    mat.shader=FINISH
    mat.set_shader_parameter("rusted",IRON)
    mat.set_shader_parameter("relief",BUMP)
    mat.set_shader_parameter("patina",GRIME)
    mat.set_shader_parameter("half_size",_half)
    mat.set_shader_parameter("cylinder",cup)
    mat.set_shader_parameter("waterline",line)
    skin.material_override=mat


func _join(first:int,segments:int) -> void:
    for i in segments:
        var a:=first+i
        var b:=a+segments+1
        _tool.add_index(a)
        _tool.add_index(a+1)
        _tool.add_index(b)
        _tool.add_index(a+1)
        _tool.add_index(b+1)
        _tool.add_index(b)


func _chip(angle:float) -> float:
    var large:=smoothstep(.936,.987,cos(angle+.57))
    var small:=smoothstep(.984,.999,cos(angle-2.27))
    return maxf(large,small*.69)*(.81+.13*cos(angle*44.)+.06*sin(angle*29.))


func _point(section:Vector4,a:float) -> Vector3:
    var r:=section.x
    var y:=section.y
    var lip:=smoothstep(.61,.95,y)
    var x:=cos(a)
    var z:=sin(a)
    if _cup:
        var scar:=_chip(a)*lip
        y-=.177*scar
        r*=1.-.048*scar-.013*lip*smoothstep(.88,.996,cos(a-2.12))
    else:
        # Soft stamped corners and a shallow dent in the near wall.
        x=signf(x)*pow(absf(x),.805)
        z=signf(z)*pow(absf(z),.805)
        var dent:=smoothstep(.79,.981,cos(a-1.94))
        r*=1.-.066*dent*(.39+.61*smoothstep(-.83,.77,y))
        r*=1.+.008*sin(3.*a-.41)+.004*cos(7.*a+.13)
        y+=lip*(.012*sin(6.*a)-.056*dent)
    return _half*Vector3(x*r,y,z*r)


func _hull(segments:int) -> int:
    var heel:=.888 if _cup else .723
    var side:=.942 if _cup else .907
    var seam:=.032 if _cup else .012
    # Relative radius, relative height, enamel wear, inside surface.
    var profile:Array[Vector4]=[
        Vector4(.0001,-.971,.21,.0),Vector4(heel-.073,-.971,.30,.0),
        Vector4(heel-.034,-1.,.79,.0),Vector4(heel,-1.,.92,.0),
        Vector4(heel+.027,-.96,.68,.0),Vector4(heel+.044,-.88,.15,.0),
        Vector4(lerpf(heel+.044,side,.27),-.514,.01,.0),
        Vector4(lerpf(heel+.044,side,.78),.517,.0,.0),
        Vector4(side,.833,.23,.0),Vector4(side+.005,.892,.64,.0),
        Vector4(.977,.89,.86,.0),Vector4(.995,.908,.95,.0),
        Vector4(1.,.948,1.,.0),Vector4(.989,.985,.93,.0),
        Vector4(.97,1.,.78,.41),Vector4(.949,.99,.97,.94),
        Vector4(side-seam,.941,.82,1.),Vector4(side-seam,.831,.35,1.),
        Vector4(lerpf(heel+.044,side,.78)-seam,.517,.0,1.),
        Vector4(lerpf(heel+.044,side,.27)-seam,-.514,.06,1.),
        Vector4(heel+.04-seam,-.85,.31,1.),Vector4(heel+.01-seam,-.913,.61,1.),
        Vector4(heel-.037,-.933,.5,1.),Vector4(.0001,-.933,.19,1.)]
    var perimeter:=PI*(_half.x+_half.z)
    for row in profile.size():
        var section:=profile[row]
        for j in segments+1:
            var u:=float(j)/segments
            var a:=u*TAU
            var p:=_point(section,a)
            var tangent:=(_point(section,a+.007)-_point(section,a-.007)).normalized()
            var across:=_point(profile[mini(row+1,profile.size()-1)],a)-_point(profile[maxi(0,row-1)],a)
            var n:=across.cross(tangent).normalized()
            var damage:=_chip(a)*smoothstep(.57,.91,section.y) if _cup else .0
            _tool.set_normal(n)
            _tool.set_tangent(Plane(tangent,1.))
            _tool.set_color(Color(section.z,damage,section.w,1.))
            _tool.set_uv(Vector2(u*perimeter,-p.y))
            _tool.add_vertex(p)
        if row>0:_join((row-1)*(segments+1),segments)
    return profile.size()*(segments+1)


func _loop(t:float,axis:Vector3) -> Vector3:
    var bulb:=pow(maxf(.0,sin(PI*t)),.735)
    return axis*(_half.x*.887+.044*bulb)+Vector3.UP*(.0325*cos(t*PI)+.003)


func _handle(first:int) -> void:
    const BENDS:=24
    const SECTIONS:=12
    var axis:=Vector3(-.483,.0,.876).normalized()
    var side:=axis.cross(Vector3.UP)
    for row in BENDS+1:
        var t:=float(row)/BENDS
        var centre:=_loop(t,axis)
        var along:=(_loop(t+.006,axis)-_loop(t-.006,axis)).normalized()
        var outward:=side.cross(along)
        var weld:=1.-smoothstep(.0,.118,minf(t,1.-t))
        var radius:=.0041+.0046*weld
        for i in SECTIONS+1:
            var a:=TAU*float(i)/SECTIONS
            var n:=outward*cos(a)-side*sin(a)
            var tangent:=-outward*sin(a)-side*cos(a)
            _tool.set_normal(n)
            _tool.set_tangent(Plane(tangent,1.))
            _tool.set_color(Color(.41+.58*weld,weld*.73,.0,.0))
            _tool.set_uv(Vector2(.244+a*.0041,t*.127))
            _tool.add_vertex(centre+n*radius)
        if row>0:_join(first+(row-1)*(SECTIONS+1),SECTIONS)
