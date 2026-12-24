extends RefCounted
## Small, metre-scale castings. Combine all like materials into shared
## surfaces per moving rigid piece, including the ribs, rivets and keys.
var _faces:Dictionary={}
var _materials:Dictionary={}
var _cube:=BoxMesh.new()
var _round:=CylinderMesh.new()
var _bolts:=CylinderMesh.new()

func _init() -> void:
    for m in [_round,_bolts]:
        m.height=1.
        m.top_radius=.5
        m.bottom_radius=.5
        m.rings=1
    _round.radial_segments=24
    _bolts.radial_segments=6
    var colors:={"frame":"423e37","cold":"6b7774","door":"425753","stain":"753b2a","riser":"292e2f",
        "ivory":"b4ab92","amber":"d29b41","steel":"a3a29b","pad":"141719","brass":"ad8050","lead":"53514d"}
    for key in colors:
        var mat:=StandardMaterial3D.new()
        mat.resource_name=key
        mat.albedo_color=Color.from_string(colors[key],Color.WHITE)
        mat.roughness=.624 if key in ["pad","ivory","door"] else .383
        mat.metallic=.683 if key in ["frame","brass","lead","riser","steel"] else .15
        if key not in ["pad","steel","brass"]:
            mat.albedo_texture=preload("res://assets/basement/iron.jpg")
            mat.albedo_color=mat.albedo_color.lightened(.162)
            mat.normal_enabled=true
            mat.normal_texture=preload("res://assets/basement/iron_normal.jpg")
            mat.normal_scale=.749
            mat.uv1_triplanar=true
            mat.uv1_scale=Vector3.ONE*2.013
        _materials[key]=mat


func _shape(tag:String,mesh:Mesh,transform:Transform3D) -> void:
    if not _faces.has(tag):
        var surface:=SurfaceTool.new()
        surface.begin(Mesh.PRIMITIVE_TRIANGLES)
        surface.set_material(_materials[tag])
        _faces[tag]=surface
    _faces[tag].append_from(mesh,0,transform)


func box(tag:String,p:Vector3,s:Vector3,b:=Basis.IDENTITY) -> void:
    _shape(tag,_cube,Transform3D(b*Basis.from_scale(s),p))


func rod(tag:String,a:Vector3,b:Vector3,r:float,hex:=false) -> void:
    var axis:=(b-a).normalized()
    var right:=axis.cross(Vector3.UP if absf(axis.y)<.99 else Vector3.BACK).normalized()
    var basis:=Basis(right,axis,right.cross(axis))
    var size:=Vector3(2.*r,a.distance_to(b),2.*r)
    _shape(tag,_bolts if hex else _round,Transform3D(basis*Basis.from_scale(size),a.lerp(b,.5)))


func emit(root:Node3D,label:String,p:=Vector3.ZERO,b:=Basis.IDENTITY) -> MeshInstance3D:
    var parts:=ArrayMesh.new()
    for st:SurfaceTool in _faces.values():st.commit(parts)
    var visual:=MeshInstance3D.new()
    visual.transform=Transform3D(b,p)
    visual.name=label
    visual.mesh=parts
    root.add_child(visual,true)
    _faces.clear()
    return visual


func panel(w:float,h:float,dir:int,lift:bool) -> void:
    var under:=.113 if lift else .087
    box("door" if not lift else "lead",Vector3.ZERO,Vector3(w,h,under))
    for sign_:int in [-1,1]:
        var z:=sign_*under*.5
        for edge:int in [-1,1]:
            box("frame",Vector3(edge*(w*.5-.026),.0,z),Vector3(.048,h,.033))
            box("cold",Vector3(.0,(h*.5-.074)*edge,z),Vector3(w-.076,.116,.036))
        for k in 6:
            var y:=(-h*.414)+(h*.828/5.)*k
            for edge:int in [-1,1]:
                var q:=Vector3((w*.5-.074)*edge,y,z)
                rod("steel",q,q+Vector3.BACK*sign_*.022,.012,true)
        var at:=z+.011*sign_
        if lift:
            for k in 7:
                box("cold",Vector3((k-3)*w*.116,.0,at),Vector3(.026,h*.871,.025))
            for k in 8:
                box("riser",Vector3(.0,.516+.042*k,at+sign_*.021),Vector3(w*.531,.02,.025))
        else:
            for k in 5:
                box("cold",Vector3(.0,(k-2)*.416,at),Vector3(w-.214,.062,.025))
            for k in 13:
                var q:=Vector3(-dir*(w*.5-.071),(k-6)*.153,at+sign_*.015)
                box("amber" if k%2==0 else "riser",q,Vector3(.067,.153,.031))
            var end:=Vector3(-dir*(w*.5-.222),.0,z)
            rod("riser",end+Vector3.UP*.141,end+Vector3.UP*.141+Vector3.BACK*.093*sign_,.02)
            rod("riser",end-Vector3.UP*.141,end-Vector3.UP*.141+Vector3.BACK*.093*sign_,.02)
            rod("steel",end+Vector3.BACK*.093*sign_-Vector3.UP*.154,end+Vector3.BACK*.093*sign_+Vector3.UP*.154,.017)


func reader() -> void:
    box("cold",Vector3(.0,.0,.042),Vector3(.213,.394,.084))
    box("riser",Vector3(.0,.0,.091),Vector3(.181,.355,.021))
    box("pad",Vector3(.0,.071,.11),Vector3(.154,.135,.021))
    box("steel",Vector3(.0,-.038,.106),Vector3(.146,.016,.028))
    for i in 4:box("pad",Vector3(.0,-.098-.014*i,.103),Vector3(.118,.007,.013))
    for y:float in [-.165,.151]:
        for x:float in [-.078,.078]:rod("steel",Vector3(x,y,.102),Vector3(x,y,.109),.006,true)


func junction() -> void:
    box("cold",Vector3(.0,.0,.081),Vector3(.949,1.237,.162))
    box("lead",Vector3(.0,.0,.183),Vector3(.871,1.159,.062))
    for k in 18:
        var row:=.491-.024*k
        box("riser",Vector3(.22,row,.216),Vector3(.323,.009,.028))
    box("pad",Vector3(-.186,.0,.236),Vector3(.393,.932,.052))
    for i in 3:
        var x:float=-.302+i*.116
        var y:=.155
        rod("ivory",Vector3(x,.0,.288),Vector3(x,-.247,.288),.039)
        for side:int in [-1,1]:
            var dz:=.284
            var at:float=-.119+.123*side
            box("brass",Vector3(x,at,dz),Vector3(.087,.043,.083))
            rod("lead",Vector3(x,at,dz),Vector3(x,at,dz+.06),.018,true)
            var k:=Vector3(x,y+.051*side,.311)
            rod("brass",k,k+Vector3.UP*.026*side,.022)
            box("brass",k-Vector3.BACK*.018,Vector3(.057,.041,.086))
        if i!=1:
            rod("ivory",Vector3(x,y-.05,.311),Vector3(x,y+.05,.311),.022)
    box("pad",Vector3(.21,-.228,.241),Vector3(.293,.468,.081))
    for side:int in [-1,1]:
        rod("lead",Vector3(.21,-.196,.244),Vector3(.21+.125*side,-.196,.244),.065,true)
    for x:float in [-.334,-.203,.048,.213,.334]:
        rod("lead",Vector3(x,.589,.112),Vector3(x,1.75,.112),.031)
        rod("riser",Vector3(x,.605,.112),Vector3(x,.651,.112),.042,true)
        rod("riser",Vector3(x,1.284,.112),Vector3(x,1.329,.112),.042,true)
    for x:float in [-.41,.41]:
        for y:float in [-.534,.534]:
            rod("steel",Vector3(x,y,.199),Vector3(x,y,.232),.017,true)


func handle() -> void:
    for x:float in [-.098,.098]:
        rod("steel",Vector3(x,.0,.0),Vector3(x,.0,.269),.014)
    rod("stain",Vector3(-.136,.0,.269),Vector3(.136,.0,.269),.034)
    for i in 12:
        var x:float=(float(i)-5.5)*.021
        rod("pad",Vector3(x,.0,.269),Vector3(x+.005,.0,.269),.035)

