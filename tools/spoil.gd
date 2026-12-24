extends RefCounted
## Low scatter from the wall finish. Unique angular silhouettes, worn lips
## and fractured centres are baked into a single static mesh. No physics.
const U:=Vector3.UP
const FORWARD:=Vector3.BACK
var rand:=RandomNumberGenerator.new()
var mesh:=SurfaceTool.new()
var count:=0


func _vertex(pos:Vector3,normal:Vector3,tint:Color) -> void:
    mesh.set_color(tint)
    mesh.set_uv(Vector2(pos.x-.41*pos.y,pos.z+.83*pos.y))
    mesh.set_normal(normal)
    mesh.add_vertex(pos)


func _face(a:Vector3,b:Vector3,c:Vector3,up:Vector3,tint:Color,round_off:=.0) -> void:
    var n:=(c-a).cross(b-a).normalized()
    if n.length_squared()<.02:return
    var flip:=n.dot(up)<.0
    if flip:n=-n
    n=n.lerp(up.normalized(),round_off).normalized()
    _vertex(a,n,tint)
    _vertex(c if flip else b,n,tint)
    _vertex(b if flip else c,n,tint)


func _stone(at:Vector3,width:float,flaky:bool) -> void:
    var sides:=rand.randi_range(5,8) if width>.021 else rand.randi_range(4,6)
    var rotate:=Basis(U,rand.randf_range(-PI,PI))
    var thin:=rand.randf_range(.43,.91)
    var depth:=clampf(width*rand.randf_range(.085,.21) if flaky else width*rand.randf_range(.31,.53),.0014,.036)
    var slopes:=Vector2(rand.randf_range(-.29,.29),rand.randf_range(-.28,.28))
    var tone:=rand.randf_range(.57,1.05) if flaky else rand.randf_range(.25,.91)
    var body:=Color(.656,.618,.534)*tone
    var top:=body
    var use_paint:=flaky and rand.randf()<.31
    if use_paint:
        top=Color(.235,.39,.357)*tone
    elif flaky:
        top=Color(.823,.79,.692)*tone
    var upper:=PackedVector3Array()
    var side:=PackedVector3Array()
    var base:=PackedVector3Array()
    for i in sides:
        var angle:=TAU*(i+rand.randf_range(-.227,.227))/sides
        var unit:=Vector2.from_angle(angle)*rand.randf_range(.69,1.12)
        var lateral:=rotate*Vector3(unit.x,.0,unit.y*thin)*width
        var y:=depth*(.913+slopes.dot(unit)+rand.randf_range(-.116,.114))
        var shoulder:=lateral*rand.randf_range(.927,1.04)
        base.append(at+lateral-U*.0007)
        side.append(at+shoulder+U*y*(.76 if flaky else .49))
        upper.append(at+shoulder*rand.randf_range(.68,.964)+U*y)
    var centre:=at+U*(depth*(.985 if flaky else 1.24))
    var core:=body.darkened(.239)
    for i in sides:
        var j:=(i+1)%sides
        var out:=(side[j].lerp(side[i],.5)-at).slide(U).normalized()
        var blend:=(out+U).normalized()
        _face(base[i],base[j],side[j],out,core)
        _face(base[i],side[j],side[i],out,core)
        _face(side[i],side[j],upper[j],blend,body,.18)
        _face(side[i],upper[j],upper[i],blend,body,.18)
        _face(centre,upper[i],upper[j],U,top,.615 if flaky else .34)
    count+=1


func scatter(a:Vector3,b:Vector3,inward:Vector3,depth:float,density:=1.) -> void:
    var dir:=(b-a).normalized()
    var length:=a.distance_to(b)
    var clusters:=ceili(length*2.7*density)
    for i in clusters:
        var u:=length*(i+rand.randf_range(.12,.88))/clusters
        var runout:=.127+depth*pow(rand.randf(),2.317)
        var chunks:=rand.randi_range(3,10)
        var major:=rand.randf()<.168
        for j in chunks:
            var size:=rand.randf_range(.004,.012)+.034*pow(rand.randf(),3.4)
            if j==0 and major:size=rand.randf_range(.049,.098)
            var across:=runout+rand.randfn(.0,.121)
            if across<size+.004 or across>depth+.066:continue
            var along:=clampf(u+rand.randfn(.0,.166),size,length-size)
            _stone(a+dir*along+inward*across,size,major or rand.randf()<.47)


func bake(parent:Node3D,scene:Node3D,edges:PackedVector4Array,normals:PackedVector3Array) -> void:
    rand.seed=94837
    mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in edges.size():
        var e:=edges[i]
        var a:=Vector3(e.x,.0,e.y)
        var b:=Vector3(e.z,.0,e.w)
        var wide:=1.398
        if absf(normals[i].z)>.28 and b.x>3.1 and minf(a.x,b.x)<13.7:wide=.67
        scatter(a,b,normals[i],wide)
    # Larger falls beneath the most damaged panels, tapering into fine grit.
    for patch in [Vector3(1.11,0.,-3.353),Vector3(-1.342,0.,-4.534),Vector3(.899,0.,.053),
            Vector3(-1.26,0.,3.693),Vector3(2.174,0.,8.946),Vector3(13.871,0.,6.81)]:
        _stone(patch,rand.randf_range(.076,.124),true)
        for i in 28:
            var offset:=Vector3(rand.randfn(.0,.194),.0,rand.randfn(.0,.211))
            if offset.length()<.081 or offset.length()>.37:continue
            var weight:=1.-smoothstep(.0,.42,offset.length())
            _stone(patch+offset,rand.randf_range(.009,.058)*weight+.004,i%3!=0)
    mesh.index()
    var bank:=MeshInstance3D.new()
    var material:=ShaderMaterial.new()
    material.shader=preload("res://shaders/spoil.gdshader")
    material.set_shader_parameter("grain",preload("res://assets/basement/screed_mask.jpg"))
    material.set_shader_parameter("strata",preload("res://assets/basement/plaster_mask.jpg"))
    bank.name="FallenMortar"
    bank.mesh=mesh.commit()
    bank.material_override=material
    parent.add_child(bank)
    bank.owner=scene
    print("Baked ",count," pieces of broken render")

