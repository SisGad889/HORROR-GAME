extends Node3D
## Cracks stay in the local space of the struck object. The visible shape
## and the convex hull of each larger piece are made from the same faces.
const CHIP=preload("res://combat/effects/chip.gdshader")
const SUBMERGED=preload("res://shaders/submerged_chip.gdshader")
const GRIT=preload("res://assets/basement/screed_mask.jpg")
const BUMP=preload("res://assets/basement/screed_normal.jpg")
const LIMIT:=132
enum Surface { MASONRY, METAL, TIMBER, SOFT, CERAMIC }

var rng:=RandomNumberGenerator.new()
var debris:Node
var powder:Node
var masonry:=StandardMaterial3D.new()
var soaked:StandardMaterial3D
var timber:=StandardMaterial3D.new()
var ceramic:StandardMaterial3D
var geometry:Array[Mesh]=[]
var hulls:Array[ConvexPolygonShape3D]=[]
var stickers:Array[MeshInstance3D]=[]
var dings:=0
var chips:=0
var landings:=0
var splinters:=0
var dust_calls:=0 # Impacts ejecting solid fines, including the wet suspension.
var display:=false
var quad:=QuadMesh.new()


func setup(fragment_store:Node,fx:Node) -> void:
    debris=fragment_store
    powder=fx
    display=DisplayServer.get_name()!="headless"
    rng.seed=7741161
    masonry.roughness=.895
    masonry.albedo_color=Color("968570")
    masonry.vertex_color_use_as_albedo=true
    soaked=masonry.duplicate()
    soaked.roughness=.331
    soaked.albedo_color=Color("645b50")
    timber=masonry.duplicate()
    timber.albedo_color=Color("90603d")
    ceramic=masonry.duplicate()
    ceramic.albedo_color=Color("ede6cc")
    ceramic.roughness=.29
    debris.landed.connect(_landed)
    for i in 12:_chunk(i>=9,i%3)


func _landed(kind:String,_p:Vector3,_speed:float) -> void:
    if kind=="Stone":landings+=1


func _chunk(wood:bool,level:int) -> void:
    var radius:float=[.009,.017,.027][level]
    var scale_:=Vector3(.32,1.89,.187) if wood else Vector3(1.,.51,.797)
    var contour:=PackedVector3Array()
    var sides:=rng.randi_range(4,7)
    for i in sides:
        var angle:=TAU*(i+rng.randf_range(-.216,.216))/sides
        var p:=Vector3(cos(angle),rng.randf_range(-.21,.17),sin(angle))
        contour.append(p*scale_*radius*rng.randf_range(.66,1.21))
    contour.append(Vector3(.19,1.,-.177)*radius*scale_)
    contour.append(Vector3(-.311,-.741,.057)*radius*scale_)
    var hull:=ConvexPolygonShape3D.new()
    hull.margin=.00032
    hull.points=contour
    hulls.append(hull)
    var batch:=SurfaceTool.new()
    batch.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in sides:
        var j:=(i+1)%sides
        for ids in [[i,j,sides],[j,i,sides+1]]:
            var a:Vector3=contour[ids[0]]
            var b:Vector3=contour[ids[1]]
            var c:Vector3=contour[ids[2]]
            var n:Vector3=(c-a).cross(b-a).normalized()
            var k:=rng.randf_range(.48,1.17)
            for p:Vector3 in [a,b,c]:
                batch.set_normal(n)
                batch.set_color(Color(k,k*.978,k*.879))
                batch.add_vertex(p)
    geometry.append(batch.commit())


func _scar(body:Node3D,p:Vector3,n:Vector3,direction:Vector3,energy:float,substance:int,wet:bool) -> void:
    var tangent:=direction.slide(n)
    var cross:=tangent.normalized()
    if substance==Surface.TIMBER:
        # Bench slats and chest boards run along the model's local X.
        cross=body.global_basis.x.slide(n)
        if cross.length_squared()<.05:cross=body.global_basis.z.slide(n)
        cross=cross.normalized()
    elif tangent.length_squared()<.027:
        cross=Vector3.RIGHT.slide(n).normalized() if absf(n.x)<.8 else Vector3.UP.slide(n).normalized()
    var across:=n.cross(cross).normalized()
    var diameter:=clampf(sqrt(energy)*.294,.126,.683)
    if substance!=Surface.MASONRY:diameter*=.277 if substance==Surface.SOFT else .46
    var aspect:=1.+.373*tangent.length_squared()
    var frame:=Transform3D(Basis(cross*diameter*aspect,across*diameter,n),p+n*.00231)
    var variation:=Vector3(rng.randf()*9.,rng.randf()*9.,rng.randf_range(.877,1.116))
    dings+=1
    if not display:return
    while stickers.size()>=LIMIT:
        var retired:MeshInstance3D=stickers.pop_front()
        if is_instance_valid(retired):retired.queue_free()
    var tile:=MeshInstance3D.new()
    tile.name="Fracture%d"%dings
    var coating:=ShaderMaterial.new()
    coating.shader=SUBMERGED if wet else CHIP
    coating.set_shader_parameter("aggregates",GRIT)
    coating.set_shader_parameter("surface",BUMP)
    coating.set_shader_parameter("variation",variation)
    if not wet:coating.set_shader_parameter("substance",substance)
    tile.mesh=quad
    tile.material_override=coating
    tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    body.add_child(tile)
    tile.global_transform=frame
    tile.reset_physics_interpolation()
    stickers.append(tile)


func fracture(body:Node3D,p:Vector3,n:Vector3,direction:Vector3,energy:float,substance:=Surface.MASONRY,wet:=false) -> void:
    var scale_:=sqrt(energy)
    var heavy:=energy>1.63
    var wood:=substance==Surface.TIMBER
    _scar(body,p,n,direction,energy*.39 if wet else energy,substance,wet)
    if substance==Surface.METAL:
        powder.sparks(p+n*.013,direction.bounce(n),13 if heavy else 7,7.36,.735,.262)
        powder.dust(p,n,1.18*scale_,.176,3,Color(.27,.181,.092,.0))
        return
    if substance==Surface.SOFT:
        powder.dust(p,n,.89*scale_,.122,4,Color(.297,.266,.197,.0))
        return
    var glazed:=substance==Surface.CERAMIC
    var color:=Color(.311,.176,.073,.0) if wood else Color(.378,.341,.29,.0)
    if glazed:color=Color(.671,.652,.587,.0)
    var speed:float=scale_*(2.171 if wood else 2.71)
    var width:float=.36 if wood else .638 if heavy else .421
    if wet:
        # Water carries a pinch of silt up. It settles with the droplets.
        for i in 3:
            var drift:=n*(.171+.083*i)+direction.slide(n)*.21
            powder.veil(p+n*.013,drift*speed,width*(.155+.041*i),.32,.196+.037*i,Color(.133,.142,.149,.0),-.44,5.3)
    else:
        powder.dust(p,n,speed,width,14 if heavy else 9,color)
    dust_calls+=1
    var count:=rng.randi_range(9,14) if heavy else rng.randi_range(5,8)
    if wet:count=roundi(count*.58)
    if energy<=.35:count=2
    for i in count:
        var idx:=rng.randi_range(9,11) if wood else rng.randi_range(0,8)
        if not heavy and idx%3==2:idx-=1
        var t:=Vector3(rng.randfn(),rng.randfn(),rng.randfn()).slide(n).normalized()
        var start:=p+t*width*rng.randf_range(.011,.091)+n*(.019+.013*(idx%3))
        var drift:Vector3=t*rng.randf_range(.61,1.49)+n*rng.randf_range(.53,1.87)+direction.slide(n)*.728
        var velocity:=drift.normalized()*rng.randf_range(1.71,5.25)*scale_+Vector3.UP*.466
        var mass:=.003+.0029*pow(idx%3,2.)
        var name_:="Sliver" if wood else "Stone"
        if wet:velocity*=.64
        var material:=timber if wood else ceramic if glazed else soaked if wet else masonry
        var piece:RigidBody3D=debris._launch(name_,start,velocity,mass,geometry[idx],material,hulls[idx])
        piece.angular_velocity=t*rng.randf_range(12.1,47.3)
        if wood:splinters+=1
        else:chips+=1

