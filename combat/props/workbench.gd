extends RefCounted
## Bolted workshop furniture. The frame stays together under load, the
## tool chest and paint tin have their own inertia and fall independently.
const Part=preload("res://scene/loose_body.gd")
const HARDWARE=preload("res://combat/props/hardware.gdshader")
const STEEL:=Color(.252,.208,.161)
const BRASS:=Color(.631,.375,.104)
const OXBLOOD:=Color(.415,.069,.028)
const GREEN:=Color(.046,.204,.188)
const DULL:=Color(.082,.069,.058)
const OAK:=Color(.83,.584,.328)
const DARK:=Color(.43,.198,.087)
const TEAL:=Color(.235,.468,.377)
const UP:=Vector3.UP
const Z:=Vector3.BACK

class Joinery extends "res://scene/loose_body.gd":
    var knock:=.0
    var bearing:Vector3
    var side:=.0
    var travel:=.0
    var lift:=.0
    var clatter_at:=.0

    func strain(point:Vector3,_axis:Vector3,force:float) -> void:
        if force>knock:
            knock=force
            bearing=point

var table:Joinery
var chair:Joinery
var tool_chest:Joinery
var paint_tin:Joinery
var bodies:Array[Joinery]=[]
var rack:Node
var display:bool
var current:Joinery
var decorations:=SurfaceTool.new()
var steel:ShaderMaterial
var cube:=BoxMesh.new()
var tube:=CylinderMesh.new()
var cube_arrays:Array
var tube_arrays:Array
var offset:Vector3


func build(objects:Node) -> void:
    rack=objects
    display=rack.actor.blood.display
    if display:
        steel=ShaderMaterial.new()
        _finish_metal(steel)
        cube_arrays=cube.get_mesh_arrays()
        tube.top_radius=.5
        tube.bottom_radius=.5
        tube.height=1.
        tube.radial_segments=12
        tube.rings=1
        tube_arrays=tube.get_mesh_arrays()
    _bench()
    _chair()
    _tools()
    _tin()


func _finish_metal(material:ShaderMaterial) -> void:
    material.shader=HARDWARE
    material.set_shader_parameter("metal",preload("res://assets/basement/iron.jpg"))
    material.set_shader_parameter("oxide",preload("res://assets/basement/iron_arm.jpg"))
    material.set_shader_parameter("pits",preload("res://assets/basement/iron_normal.jpg"))


func _start(label:String,p:Vector3,center_y:float,yaw:=.0) -> Joinery:
    var body:=Joinery.new()
    offset=Vector3.UP*center_y
    body.name=label
    body.kind=Part.Kind.PANEL
    body.transform=Transform3D(Basis(UP,yaw),p+offset)
    body.initial=body.transform
    body.collision_mask|=128|256
    var mat:=PhysicsMaterial.new()
    mat.bounce=.103
    mat.friction=.784
    body.physics_material_override=mat
    body.angular_damp=.56
    rack.add_child(body)
    rack.bodies.append(body)
    rack.registers[body.get_rid()]=body
    bodies.append(body)
    current=body
    if display:decorations.begin(Mesh.PRIMITIVE_TRIANGLES)
    return body


func _timber(p:Vector3,span:Vector3,kg:float,wood:Color,turn:=Basis.IDENTITY,pins:=PackedVector3Array()) -> void:
    rack._piece(current,Transform3D(turn,p-offset),span,kg,wood,pins)


func _rail(a:Vector3,b:Vector3,depth:float,width:float,kg:float,wood:Color) -> void:
    var x:=(b-a).normalized()
    var z:=x.cross(UP if absf(x.y)<.8 else Vector3.LEFT).normalized()
    _timber((a+b)*.5,Vector3(a.distance_to(b),depth,width),kg,wood,Basis(x,z.cross(x),z))


func _finish() -> void:
    current.sleeping=true
    if not display:return
    var mesh:MeshInstance3D
    if current.members.size()==1:
        # Preserve the material registered by Debris for fluid tracking
        # when replacing the tin or chest's single proxy with its shell.
        mesh=current.members[0].get_node("Surface")
        _finish_metal(mesh.material_override)
    else:
        mesh=MeshInstance3D.new()
        mesh.name="Fittings"
        mesh.material_override=steel
        current.add_child(mesh)
    decorations.index()
    mesh.mesh=decorations.commit()


func _hardware(at:Vector3,size:Vector3,color:Color,rot:=Basis.IDENTITY,circular:=false) -> void:
    if not display:return
    var source:=tube_arrays if circular else cube_arrays
    var verts:PackedVector3Array=source[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=source[Mesh.ARRAY_NORMAL]
    var idx:PackedInt32Array=source[Mesh.ARRAY_INDEX]
    decorations.set_color(color)
    for k in idx:
        var n:=rot*normals[k]
        var p:=rot*(verts[k]*size)+at-offset
        var across:Vector3=n.cross(UP if absf(n.y)<.81 else Z).normalized()
        decorations.set_normal(n)
        decorations.set_tangent(Plane(across,1.))
        decorations.set_uv(Vector2(p.dot(across),p.dot(n.cross(across))))
        decorations.add_vertex(p)


func _bar(a:Vector3,b:Vector3,r:float,hue:Color) -> void:
    if not display:return
    var y:=(b-a).normalized()
    var x:=y.cross(Z if absf(y.z)<.81 else UP).normalized()
    _hardware((a+b)*.5,Vector3(r*2.,a.distance_to(b),r*2.),hue,Basis(x,y,x.cross(y)),true)


func _stud(p:Vector3,r:=.008) -> void:
    _bar(p-Z*.002,p+Z*.005,r,STEEL)
    _hardware(p+Z*.0051,Vector3(1.38*r,r*.246,.0007),DULL,Basis(Z,sin(p.x*74.1)))


func _handle(at:Vector3,half:float,brass:Color) -> void:
    for s in [-1,1]:
        var pivot:=at+Vector3(s*half,.0,.0)
        _bar(pivot,pivot+Z*.007,.017,STEEL)
        _bar(pivot,pivot+Z*.037,.0067,brass)
        _bar(pivot+Z*.037,pivot+Vector3(-s*.013,0.,.047),.0067,brass)
    var horizontal:=Vector3.RIGHT*(half-.013)
    _bar(at+Z*.047-horizontal,at+Z*.047+horizontal,.0072,brass)


func _bench() -> void:
    table=_start("Workbench",Vector3(.88,.003,-5.415),.38)
    var pins:=PackedVector3Array()
    for x in [-.501,.501]:
        for z in [-.061,.061]:pins.append(Vector3(x,.027,z))
    for k in 3:
        _timber(Vector3(0.,.733,(k-1)*.21),Vector3(1.19,.054,.208),3.08,OAK*(.94+.073*k),Basis.IDENTITY,pins)
    for ix in [-1,1]:
        var x:float=ix*.492
        for iz in [-1,1]:
            var z:float=iz*.237
            _rail(Vector3(x,.0,z),Vector3(x,.706,z),.075,.068,1.72,TEAL)
            _hardware(Vector3(x,.032,z),Vector3(.078,.064,.071),STEEL)
            _hardware(Vector3(x,.515,z),Vector3(.079,.029,.072),DULL)
        _rail(Vector3(x,.665,-.201),Vector3(x,.665,.201),.08,.054,.83,DARK)
        _rail(Vector3(x,.218,-.201),Vector3(x,.218,.201),.065,.047,.55,TEAL)
        _hardware(Vector3(x,.621,.276),Vector3(.064,.142,.008),STEEL)
        for y in [.571,.664]:_stud(Vector3(x,y,.28),.011)
    _timber(Vector3(0.,.354,-.238),Vector3(.904,.105,.047),1.72,TEAL)
    _timber(Vector3(0.,.634,-.238),Vector3(.904,.14,.05),1.61,DARK)
    _timber(Vector3(0.,.552,.242),Vector3(.904,.021,.054),.44,TEAL)
    for ix in [-1,1]:
        var x:float=ix*.226
        _timber(Vector3(x,.635,.248),Vector3(.443,.134,.048),1.05,OAK*.776)
        _hardware(Vector3(x,.636,.273),Vector3(.186,.047,.004),DULL)
        _hardware(Vector3(x,.636,.276),Vector3(.097,.024,.004),BRASS)
        _hardware(Vector3(x,.636,.279),Vector3(.084,.014,.002),STEEL)
        _handle(Vector3(x,.622,.277),.073,BRASS)
    _finish()


func _chair() -> void:
    chair=_start("Chair",Vector3(-.375,.003,-5.34),.459,-.095)
    for s in [-1,1]:
        var x:float=s*.168
        _rail(Vector3(x,.0,-.17),Vector3(x,.424,-.16),.042,.044,.48,DARK)
        _rail(Vector3(x,.424,-.16),Vector3(x,.927,-.228),.042,.044,.46,DARK)
        _rail(Vector3(s*.183,.0,.199),Vector3(x,.424,.181),.042,.044,.47,DARK)
        _rail(Vector3(x,.18,-.147),Vector3(x,.18,.163),.026,.028,.138,OAK*.71)
        _rail(Vector3(x,.39,-.138),Vector3(x,.39,.163),.057,.029,.216,DARK)
        _hardware(Vector3(x,.031,-.17),Vector3(.045,.044,.047),STEEL)
        _hardware(Vector3(s*.182,.031,.198),Vector3(.045,.044,.047),STEEL)
    _timber(Vector3(.0,.39,.179),Vector3(.294,.058,.032),.257,DARK)
    _timber(Vector3(.0,.225,.189),Vector3(.294,.029,.025),.141,DARK)
    for k in 3:
        _timber(Vector3(.0,.44,.042+(k-1)*.125),Vector3(.426,.032,.123),.48,OAK*(.547+.084*k))
    for height in [.622,.779]:
        _timber(Vector3(.0,height,-.162-.128*(height-.425)),Vector3(.301,.042,.022),.188,DARK,Basis(Vector3.RIGHT,-.135))
    _timber(Vector3(.0,.866,-.199),Vector3(.404,.093,.027),.512,OAK*.69,Basis(Vector3.RIGHT,-.135))
    for k in [-1,0,1]:
        _rail(Vector3(.083*k,.642,-.191),Vector3(.083*k,.759,-.207),.024,.016,.072,DARK)
    for x in [-.167,.167]:
        _stud(Vector3(x,.866,-.184))
        _stud(Vector3(x,.393,.204))
    _finish()


func _tools() -> void:
    tool_chest=_start("Toolbox",Vector3(1.082,.77,-5.446),.094,-.23)
    _timber(Vector3(.0,.094,.0),Vector3(.409,.188,.181),3.7,DARK)
    _hardware(Vector3(.0,.073,.0),Vector3(.414,.135,.188),OXBLOOD)
    _hardware(Vector3(.0,.017,.0),Vector3(.42,.023,.191),DULL)
    _hardware(Vector3(.0,.14,.0),Vector3(.418,.009,.189),STEEL)
    _hardware(Vector3(.0,.164,.0),Vector3(.416,.041,.19),OXBLOOD)
    for s in [-1,1]:
        var x:float=s*.136
        _hardware(Vector3(x,.132,.096),Vector3(.037,.063,.009),BRASS)
        _hardware(Vector3(x,.132,.104),Vector3(.024,.043,.009),STEEL)
        _stud(Vector3(x,.114,.11),.004)
        _bar(Vector3(s*.071,.182,.0),Vector3(s*.071,.231,.0),.007,STEEL)
    _bar(Vector3(-.071,.231,.0),Vector3(.071,.231,.0),.013,DULL)
    _finish()


func _tin() -> void:
    paint_tin=_start("PaintTin",Vector3(.54,.77,-5.357),.095)
    _timber(Vector3(0.,.095,0.),Vector3(.146,.19,.146),1.59,TEAL)
    _bar(Vector3.ZERO,UP*.19,.079,GREEN)
    for y in [.0,.18]:_bar(UP*y,UP*(y+.011),.081,STEEL)
    _bar(UP*.051,UP*.127,.0793,Color(.65,.54,.369))
    _bar(UP*.055,UP*.061,.0796,OXBLOOD)
    _bar(UP*.114,UP*.124,.0796,OXBLOOD)
    for s in [-1,1]:
        _bar(Vector3(s*.08,.14,.0),Vector3(s*.038,.227,.026),.0026,STEEL)
    _bar(Vector3(-.038,.227,.026),Vector3(.038,.227,.026),.0044,STEEL)
    _finish()


func update(dt:float) -> void:
    for part in bodies:
        part.side=maxf(part.side,1.-part.global_basis.y.y)
        part.travel=maxf(part.travel,part.position.distance_to(part.initial.origin))
        part.lift=maxf(part.lift,part.position.y-part.initial.origin.y)
        part.clatter_at-=dt
        if part.knock>12. and part.clatter_at<=.0:
            rack.noise.emit("nail",part.bearing,clampf(part.knock*.054,.49,2.4))
            part.clatter_at=.141
        part.knock=.0
