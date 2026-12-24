extends SceneTree
## Run once with godot --audio-driver Dummy --script tools/build_basement.gd.
## Batches repeated steelwork. Only solid supports have physics shapes.

const HALF := 1.86
const LOW := .958
const HEIGHT := 2.77
const TURN := 7.5
const START := -14.4
const END := 20.0
const PITS:=[Vector3(-.69,0,-12.1), Vector3(.65,0,5.3), Vector3(15.,0,TURN+.68)]
const UP := Vector3.UP
const FORWARD := Vector3.BACK
const EAST := Vector3.RIGHT

var scene := Node3D.new()
var solids := Node3D.new()
var fittings := Node3D.new()
var lights := Node3D.new()
var materials: Dictionary
var batches: Dictionary
var shapes: Dictionary
var rng := RandomNumberGenerator.new()
var footings:=PackedVector4Array()
var inwards:=PackedVector3Array()


func _initialize() -> void:
    if DisplayServer.get_name() == "headless":
        push_error("Geometry baking requires a rendering device (Vulkan or OpenGL).")
        scene.free()
        for object in [solids,fittings,lights]: object.free()
        quit(1)
        return
    rng.seed = 17
    scene.name = "Corridor"
    solids.name = "Collision"
    fittings.name = "Surfaces"
    lights.name = "Luminaires"
    for parent: Node in [solids, fittings, lights]:
        scene.add_child(parent)
        parent.owner = scene
    _materials()
    _shell()
    _plumbing()
    _drain()
    _lamps()
    preload("res://tools/ceiling.gd").new().bake(self)
    _footings()
    preload("res://tools/spoil.gd").new().bake(fittings,scene,footings,inwards)
    preload("res://tools/peeling.gd").new().bake(scene,fittings,materials.plaster,footings,inwards)
    _batch()
    var pack := PackedScene.new()
    var result := pack.pack(scene)
    if result == OK:
        result = ResourceSaver.save(pack, "res://scene/Basement.tscn")
    print("Baked ", fittings.get_child_count(), " batches and ", solids.get_child_count(), " bodies. ",error_string(result))
    scene.free()
    quit(result)


func _materials() -> void:
    for key in ["screed","ceiling","plaster","iron","bracket","pipe","wire"]:
        var mat := ShaderMaterial.new()
        var name_: String = key
        var metal: bool = key in ["iron","bracket","pipe","wire"]
        if metal:
            name_ = "iron"
        if key == "ceiling":
            name_ = "screed"
        mat.shader = load("res://shaders/%s.gdshader" % ("soffit" if key=="ceiling" else name_))
        var path := "res://assets/basement/" + name_
        if key=="plaster":
            mat.set_shader_parameter("limewash",preload("res://assets/basement/limewash.png"))
        else:
            mat.set_shader_parameter("finish", load(path + ".jpg"))
        mat.set_shader_parameter("relief", load(path + "_normal.jpg"))
        if metal:
            mat.set_shader_parameter("arm", load(path + "_arm.jpg"))
            mat.set_shader_parameter("cylindrical",key in ["pipe","wire"])
            mat.set_shader_parameter("frequency",1.17 if key != "wire" else 3.4)
            if key == "wire" or key == "bracket":
                mat.set_shader_parameter("tint",Color(.71,.74,.77))
        else:
            mat.set_shader_parameter("erosion", load(path + "_mask.jpg"))
            if key == "ceiling":
                mat.set_shader_parameter("lime",load("res://assets/basement/plaster.jpg"))
                mat.set_shader_parameter("aggregate",load("res://assets/basement/plaster_mask.jpg"))
        mat.resource_name = key
        materials[key] = mat
    var liner:=ShaderMaterial.new()
    liner.shader=preload("res://shaders/sump.gdshader")
    materials.sump=liner
    for key in ["pale","mortar","charcoal","rubber","steel","chip"]:
        var mat := StandardMaterial3D.new()
        mat.resource_name = key
        mat.albedo_color = {"pale":Color(.55,.53,.47), "mortar":Color(.31,.28,.25),
            "charcoal":Color(.043,.043,.039), "rubber":Color(.084,.082,.08),
            "steel":Color(.27,.26,.23), "chip":Color(.18,.31,.29)}[key]
        mat.roughness = .42 if key == "steel" else .85
        mat.metallic = .72 if key == "steel" else .03
        if key in ["mortar","pale","chip"]:
            mat.albedo_texture = load("res://assets/basement/plaster.jpg")
            mat.albedo_color = mat.albedo_color.lightened(.32)
        materials[key] = mat
    for key in ["amber","cold"]:
        var mat := StandardMaterial3D.new()
        mat.resource_name = key
        mat.emission_enabled = true
        mat.emission = Color(1.,.625,.307) if key == "amber" else Color(.918,.969,1.)
        mat.emission_energy_multiplier = 1.991 if key == "amber" else 2.368
        materials[key] = mat


func _shape(kind: String, key: String, p: Vector3, size: Vector3, b := Basis.IDENTITY) -> void:
    var tag := key+"_"+kind
    if not batches.has(tag):
        batches[tag] = []
    batches[tag].append(Transform3D(b * Basis.from_scale(size),p))


func _box(key: String, p: Vector3, size: Vector3, b := Basis.IDENTITY) -> void:
    _shape("block",key,p,size,b)


func _along(v: Vector3) -> Basis:
    var y := v.normalized()
    var x := y.cross(UP if absf(y.dot(UP)) < .99 else FORWARD).normalized()
    return Basis(x,y,x.cross(y))


func _rod(key: String, a: Vector3, b: Vector3, r: float, detail := "tube") -> void:
    _shape(detail,key,(a+b)*.5,Vector3(2*r,a.distance_to(b),2*r),_along(b-a))


func _collider(label: String,p: Vector3,b: Basis,size: Vector3,cylinder := false) -> StaticBody3D:
    var solid := StaticBody3D.new()
    solid.name = label
    solid.collision_layer = 2 if cylinder else 1
    solid.collision_mask = 0
    solid.transform = Transform3D(b,p)
    solids.add_child(solid,true)
    solid.owner = scene
    var shell := CollisionShape3D.new()
    shell.name = "Shape"
    if cylinder:
        var c := CylinderShape3D.new()
        c.radius = size.x*.5
        c.height = size.y
        c.margin = .002
        shell.shape = c
    else:
        var shape := BoxShape3D.new()
        shape.size = size
        shape.margin = .003
        shell.shape = shape
    solid.add_child(shell)
    shell.owner = scene
    return solid


func _batch() -> void:
    var primitives := {}
    for kind in ["block","tube","hex","pebble","bulb"]:
        if kind == "block":
            primitives[kind] = BoxMesh.new()
        elif kind == "tube" or kind == "hex":
            var c := CylinderMesh.new()
            c.height = 1.
            c.top_radius = .5
            c.bottom_radius = .5
            c.radial_segments = 24 if kind == "tube" else 6
            c.rings = 1
            primitives[kind] = c
        else:
            var s := SphereMesh.new()
            s.radial_segments = 18 if kind == "bulb" else 5
            s.rings = 10 if kind == "bulb" else 3
            primitives[kind]=s
    for tag in batches:
        var parts: PackedStringArray = tag.split("_")
        var batch := MultiMesh.new()
        batch.mesh = primitives[parts[1]]
        batch.transform_format = MultiMesh.TRANSFORM_3D
        batch.instance_count = batches[tag].size()
        for i in batch.instance_count:
            batch.set_instance_transform(i,batches[tag][i])
        var instance := MultiMeshInstance3D.new()
        instance.name = tag
        instance.multimesh = batch
        instance.material_override = materials[parts[0]]
        if parts[1] == "bulb":
            instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        fittings.add_child(instance)
        instance.owner = scene


func _wall(a: Vector3, b: Vector3, outward: Vector3) -> void:
    var along := (b-a).normalized()
    var basis := Basis(along,UP,along.cross(UP))
    var normal := basis.z * signf(outward.dot(basis.z))
    var p := (a+b)*.5 + UP*(HEIGHT*.5) + normal*.1
    var size := Vector3(a.distance_to(b)+.01,HEIGHT+.02,.2)
    _box("plaster",p,size,basis)
    _collider("Wall",p,basis,size)
    footings.append(Vector4(a.x,a.z,b.x,b.z))
    inwards.append(-normal)


func _drain_limit() -> float:
    return END


# Subtract each channel from the rendered slab. The supported metal grid
# keeps the same continuous walkable collider as the surrounding concrete.
func _screed(p:Vector3,s:Vector3) -> void:
    var rect:=Rect2(Vector2(p.x-s.x*.5,p.z-s.z*.5),Vector2(s.x,s.z))
    var cuts:=[Rect2(-.095,START,.19,TURN-START+.116),
        Rect2(.121,TURN-.095,_drain_limit()-.121,.19)]
    for cover:Vector3 in PITS:
        cuts.append(Rect2(cover.x-.38,cover.z-.38,.76,.76))
    var solids_2d:Array[Rect2]=[rect]
    for opening:Rect2 in cuts:
        var remaining:Array[Rect2]=[]
        for cell:Rect2 in solids_2d:
            var hole:=cell.intersection(opening)
            if not hole.has_area():
                remaining.append(cell)
                continue
            for piece:Rect2 in [
                Rect2(cell.position.x,cell.position.y,cell.size.x,hole.position.y-cell.position.y),
                Rect2(cell.position.x,hole.end.y,cell.size.x,cell.end.y-hole.end.y),
                Rect2(cell.position.x,hole.position.y,hole.position.x-cell.position.x,hole.size.y),
                Rect2(hole.end.x,hole.position.y,cell.end.x-hole.end.x,hole.size.y)]:
                if piece.size.x>.0001 and piece.size.y>.0001:remaining.append(piece)
        solids_2d=remaining
    for part in solids_2d:
        var c:=part.get_center()
        _box("screed",Vector3(c.x,p.y,c.y),Vector3(part.size.x,s.y,part.size.y))


func _shell() -> void:
    var slabs := [
        [Vector3(0,0,(START+TURN+HALF)*.5), Vector3(2.*HALF,.18,TURN+HALF-START)],
        [Vector3((END+HALF)*.5,0,TURN), Vector3(END-HALF,.18,HALF*2.)]]
    for slab: Array in slabs:
        var p: Vector3 = slab[0]
        var s: Vector3 = slab[1]
        _screed(p-UP*.09,s)
        _box("ceiling",p+UP*(HEIGHT+.09),s)
        _collider("Floor",p-UP*.09,Basis.IDENTITY,s)
        _collider("Ceiling",p+UP*(HEIGHT+.09),Basis.IDENTITY,s)
    _wall(Vector3(-HALF,0,START),Vector3(-HALF,0,TURN+HALF),-EAST)
    _wall(Vector3(HALF,0,START),Vector3(HALF,0,TURN-HALF),EAST)
    _wall(Vector3(-HALF,0,START),Vector3(HALF,0,START),-FORWARD)
    _wall(Vector3(-HALF,0,TURN+HALF),Vector3(HALF,0,TURN+HALF),FORWARD)
    _wall(Vector3(END,0,TURN-HALF),Vector3(END,0,TURN+HALF),EAST)
    for side: int in [-1,1]:
        var pts := [Vector2(HALF,HALF), Vector2(4.65,HALF),Vector2(7.5,LOW),Vector2(10.98,LOW),Vector2(13.7,HALF),Vector2(END,HALF)]
        for i in pts.size()-1:
            var a: Vector2 = pts[i]
            var b: Vector2 = pts[i+1]
            _wall(Vector3(a.x,0,TURN+side*a.y), Vector3(b.x,0,TURN+side*b.y), side*FORWARD)
    for z: float in [START+.37,TURN+HALF-.25]:
        _box("bracket",Vector3(0,HEIGHT-.09,z),Vector3(3.71,.19,.15))
    # Recessed inspection hatches at the two blocked ends.
    for p: Vector3 in [Vector3(0,0,START+.04), Vector3(END-.04,0,TURN)]:
        var b := Basis.IDENTITY if p.x == 0 else Basis(UP,-PI*.5)
        _box("bracket",p+UP*1.12,Vector3(1.63,2.24,.052),b)
        _box("iron",p+UP*1.097+b.z*.041,Vector3(1.49,2.144,.034),b)
        _box("charcoal",p+UP*1.53+b.z*.068,Vector3(.67,.34,.018),b)
        for i in 8:
            _box("bracket",p+UP*(1.38+i*.042)+b.z*.087,Vector3(.71,.013,.034),b.rotated(b.x,.4))
        for side: int in [-1,1]:
            for y: float in [.29,1.05,1.89]:
                _box("bracket",p+UP*y+b.x*side*.704+b.z*.08,Vector3(.16,.103,.057),b)


func _pipe(a: Vector3,b: Vector3,r: float,mount: Vector3,grab := true) -> void:
    var tangent := (b-a).normalized()
    var across := tangent.cross(mount).normalized()
    var length := a.distance_to(b)
    _rod("pipe",a,b,r)
    if grab:
        _collider("Pipe",(a+b)*.5,_along(tangent),Vector3(2*r,length,2*r),true)
    var at := minf(.52,length*.5)
    while at < length:
        var p := a+tangent*at
        var radius := r+.017
        var offset := r+.073
        var frame := Basis(across,mount,across.cross(mount))
        _box("iron",p+mount*offset,Vector3(2.*radius+.099,.021,.12),frame)
        _box("bracket",p+mount*(r+.035),Vector3(.058,.093,.075),frame)
        _rod("pipe",p-tangent*.053,p+tangent*.053,radius)
        for d: int in [-1,1]:
            var q := p+across*d*(radius+.022)+mount*(offset-.009)
            _rod("steel",q,q-mount*.026,.017,"hex")
            _rod("steel",p+tangent*d*.034-mount*radius,p+tangent*d*.034-mount*(radius+.013),.011,"hex")
        at+=2.32


func _plumbing() -> void:
    var ax := -HALF+.20
    _pipe(Vector3(ax,1.95,START),Vector3(ax,1.95,TURN+1.6),.119,-EAST)
    _pipe(Vector3(-1.73,1.95,TURN+1.66),Vector3(4.5,1.95,TURN+1.66),.119,FORWARD)
    _pipe(Vector3(13.65,1.905,TURN-1.66),Vector3(END,1.905,TURN-1.66),.119,-FORWARD)
    _shape("bulb","pipe",Vector3(ax,1.95,TURN+1.66),Vector3(.25,.25,.25))
    for i in 4:
        var x := -1.37+i*.166
        var r := .061 if i == 0 or i == 2 else .036
        _pipe(Vector3(x,HEIGHT-.125,START),Vector3(x,HEIGHT-.125,TURN+HALF),r,UP)
    for i in 3:
        var z := TURN-.4+i*.223
        _pipe(Vector3(-HALF,HEIGHT-.135,z),Vector3(END,HEIGHT-.135,z),.062,UP)
    for side: int in [-1,1]:
        var x := side*(HALF-.098)
        for i in 2:
            var y := HEIGHT-.118-i*.055
            _rod("wire",Vector3(x,y,START),Vector3(x,y,TURN-side*HALF),.017)
        for z: float in [-12.44,-9.6,-6.2,-2.86,.19,4.27]:
            _box("bracket",Vector3(x,HEIGHT-.147,z),Vector3(.08,.229,.173))
    for x: float in [6.8,11.67]:
        _box("bracket",Vector3(x,2.67,TURN),Vector3(.126,.20,2.42))
    # Separate couplings with six visible studs around the flange.
    for z: float in [-10.26,-5.7,-1.7,2.88,7.44]:
        var p := Vector3(ax,1.95,z)
        for d: int in [-1,1]:
            _rod("pipe",p+FORWARD*d*.005,p+FORWARD*d*.04,.155)
        _rod("rubber",p-FORWARD*.006,p+FORWARD*.006,.151)
        for j in 8:
            var q := p+.137*(UP*cos(j*TAU/8.)+EAST*sin(j*TAU/8.))
            _rod("steel",q-FORWARD*.056,q+FORWARD*.056,.013,"hex")


func _channel(start: Vector3,axis: Vector3,len_: float) -> void:
    var right := UP.cross(axis)
    var b := Basis(right,UP,axis)
    var p := start+axis*len_*.5
    _box("sump",p-UP*.351,Vector3(.192,.024,len_),b)
    for end:int in [-1,1]:
        _box("sump",p+axis*end*(len_*.5-.004)-UP*.17,Vector3(.19,.34,.008),b)
    for d: int in [-1,1]:
        _box("sump",p+right*.092*d-UP*.17,Vector3(.009,.345,len_),b)
        _box("iron",p+right*.104*d+UP*.006,Vector3(.032,.014,len_),b)
        _box("steel",p+right*.122*d+UP*.004,Vector3(.004,.01,len_),b)
    var n := roundi(len_/.078)
    for i in n:
        var q := start+axis*((i+.5)*len_/n)
        _box("bracket",q+UP*.009,Vector3(.179,.017,.024),b)
        _box("iron",q+UP*.017,Vector3(.176,.003,.019),b)
        if i%9 == 0:
            for d: int in [-1,1]:
                var r := q+right*d*.103+UP*.016
                _rod("wire",r-UP*.004,r+UP*.001,.013)
                _rod("steel",r-UP*.001,r+UP*.005,.0086,"hex")
                _box("rubber",r+axis*.028-UP*.002,Vector3(.037,.004,.004),b)


func _drain() -> void:
    _channel(Vector3(0,0,START),FORWARD,TURN-START+.116)
    _channel(Vector3(.121,0,TURN),EAST,_drain_limit()-.121)
    scene.set_meta(&"drain_end",_drain_limit())
    for p: Vector3 in PITS:
        _box("sump",p-UP*.437,Vector3(.76,.032,.76))
        for d in 4:
            var b:=Basis(UP,d*PI*.5)
            _box("bracket",p+b.z*.391+UP*.008,Vector3(.82,.023,.039),b)
            _box("sump",p+b.z*.377-UP*.212,Vector3(.76,.434,.009),b)
        for i in 19:
            _box("iron",p+EAST*(i-9)*.04+UP*.028,Vector3(.014,.02,.767))


func _gallery_light(light:OmniLight3D,warmth:bool,energy:float,radius:float,shadows:bool) -> void:
    light.light_color = Color(1.,.532,.235) if warmth else Color(.921,.971,1.)
    light.light_energy = energy
    light.light_cull_mask=3
    light.light_size=.061 if warmth else .096
    light.light_indirect_energy=1.75 if warmth else 1.584
    light.light_specular=1.023 if warmth else .673
    light.omni_range = radius
    light.omni_attenuation=1.79 if warmth else 1.674
    light.light_volumetric_fog_energy=2.29 if warmth else 1.12
    light.shadow_enabled = shadows
    light.shadow_bias = .033 if warmth else .025
    light.shadow_normal_bias = .49 if warmth else .395
    light.distance_fade_enabled = true
    light.distance_fade_begin = 17.
    light.distance_fade_shadow = 11.
    light.distance_fade_length = 5.


func _lamp(p: Vector3, warmth: bool, energy: float, radius: float, shadows: bool) -> void:
    var socket := Vector3(p.x,HEIGHT,p.z)
    var low := p-UP*.132
    var guard := _collider("Cage",low.lerp(socket,.5),Basis.IDENTITY,Vector3(.238,socket.y-low.y,.238),true)
    guard.collision_layer = 1
    _rod("wire",socket,p,.019)
    _rod("bracket",socket-UP*.067,socket,.121)
    _rod("bracket",p+UP*.077,p+UP*.126,.086)
    _rod("bracket",p+UP*.06,p+UP*.082,.116)
    if not warmth:
        # Flared steel reflector with a rolled outer rim. Its shadow cuts
        # direct light above the bulb while leaving the damp floor open.
        _rod("bracket",p+UP*.058,p+UP*.068,.138)
        _rod("iron",p+UP*.043,p+UP*.059,.181)
        _rod("bracket",p+UP*.035,p+UP*.045,.188)
    for i in 8:
        var d := EAST*cos(i*TAU/8.)+FORWARD*sin(i*TAU/8.)
        _rod("steel",p+d*.092+UP*.061,p+d*.078-UP*.073,.006,"hex")
        _rod("steel",p+d*.078-UP*.073,p-UP*.126,.006,"hex")
        for y: float in [-.062,.019]:
            var e := EAST*cos((i+1)*TAU/8.)+FORWARD*sin((i+1)*TAU/8.)
            _rod("steel",p+d*.087+UP*y,p+e*.087+UP*y,.006,"hex")
    var light := OmniLight3D.new()
    light.name = "Tungsten" if warmth else "Mercury"
    light.position = p-UP*.031
    _gallery_light(light,warmth,energy*(.798 if warmth else .463),radius,shadows)
    lights.add_child(light,true)
    light.owner=scene
    var shell:=MeshInstance3D.new()
    shell.name="Bulb"
    shell.position=p-light.position
    var glass:=SphereMesh.new()
    glass.radial_segments=24
    glass.rings=12
    glass.radius=.0585
    glass.height=.181
    shell.mesh=glass
    shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    shell.material_override=materials["amber" if warmth else "cold"].duplicate()
    light.add_child(shell)
    shell.owner=scene


func _lamps() -> void:
    _lamp(Vector3(-.68,2.435,-11.65),true,.78,5.09,true)
    _lamp(Vector3(-1.407,2.341,-5.796),true,1.11,5.55,true)
    _lamp(Vector3(-.711,2.49,2.39),true,.892,4.9,true)
    _lamp(Vector3(5.43,2.48,TURN+.742),true,1.37,4.86,true)
    _lamp(Vector3(16.24,2.43,TURN+1.21),true,1.05,4.89,true)
    # The unlit return after the throat is picked out by the tungsten cage.
    _lamp(Vector3(.309,2.53,-8.468),false,1.54,5.79,true)
    _lamp(Vector3(.501,2.565,-.818),false,1.614,5.83,true)
    _lamp(Vector3(10.24,2.547,TURN-.475),false,1.358,5.715,true)
    _lamp(Vector3(.34,2.546,7.645),false,1.18,5.561,true)


func _footings() -> SurfaceTool:
    # Deposit the same material onto both faces at their intersection.
    # No extra solid here: grains are below the pad collision tolerance.
    var bank:=ShaderMaterial.new()
    bank.shader=preload("res://shaders/talus.gdshader")
    for mat:ShaderMaterial in [bank,materials.plaster,materials.screed]:
        mat.set_shader_parameter("sediment",load("res://assets/basement/screed_mask.jpg"))
        mat.set_shader_parameter("aggregate",load("res://assets/basement/screed.jpg"))
        mat.set_shader_parameter("grain",load("res://assets/basement/screed_normal.jpg"))
    if footings.size()<=15:materials.screed.set_shader_parameter("footings",footings)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var field:=FastNoiseLite.new()
    field.seed=9021
    field.frequency=1.521
    field.fractal_octaves=5
    var prev:=0
    for i in footings.size():
        var edge:=footings[i]
        var a:=Vector3(edge.x,.0,edge.y)
        var b:=Vector3(edge.z,.0,edge.w)
        var forward:=(b-a).normalized()
        var inward:=inwards[i]
        var reverse:=forward.cross(UP).dot(inward)>.0
        var n:=ceili(a.distance_to(b)/.023)
        var pile:=.0
        for k in n+1:
            var v:=a.lerp(b,float(k)/n)
            var wash:=field.get_noise_2d(v.x,v.z)
            var clod:=field.get_noise_2d(v.z*4.68,v.x*4.68)
            var rise:=smoothstep(-.36,.42,wash*.83+clod*.56)
            var high:=.0016+rise*rise*.032*rng.randf_range(.526,1.243)
            var wide:=.003+(.006+.046*rise)*rise*rng.randf_range(.644,1.37)
            for s in 5:
                var u:=s*.25
                var t:=u+rng.randf_range(-.051,.051)*sin(PI*u)
                var p:=v+inward*(wide*t*t-.0008)+UP*(high*(1.-t)*(1.-t)-.0008)
                var normal:=(inward*(1.-t)*high+UP*t*wide).normalized()
                st.set_normal(normal)
                st.set_uv(Vector2(k*.023,wide*t-high*(1.-t)))
                st.add_vertex(p)
                if s==0 or k==0:continue
                for index in ([0,-5,-6,0,-6,-1] if reverse else [0,-6,-5,0,-1,-6]):
                    st.add_index(prev+s+index)
            prev+=5
            if rng.randf()<.047+rise*.149:pile=rng.randf_range(.56,1.)
            pile*=.72
            if rng.randf()<pile:
                var pos:=v+inward*(.008+.187*pow(rng.randf(),2.73))
                var r:float=rng.randf_range(.004,.045)*(.45+.829*rise)
                var tint: String = ["mortar","chip","mortar","chip","pale"][rng.randi()%5]
                var basis:=Basis(UP,rng.randf_range(-PI,PI)).rotated(forward,rng.randf_range(-.23,.23))
                _shape("pebble",tint,pos+UP*r*.036,Vector3(r,r*.325,r*rng.randf_range(.37,1.24)),basis)
    st.generate_tangents()
    var instance:=MeshInstance3D.new()
    instance.mesh=st.commit()
    instance.material_override=bank
    instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.name="Talus"
    fittings.add_child(instance)
    instance.owner=scene
    return st
