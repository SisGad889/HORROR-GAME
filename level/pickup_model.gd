extends RefCounted
## Static pickup visuals. Coordinates in the modelling routines are
## millimetres. create() returns metres with the base centred on y = 0.
const Arms=preload("res://combat/arms.gd")
const SURFACE=preload("res://combat/view/stock.gdshader")
const FONT=preload("res://ui/fonts/Rubik.ttf")
const PAPER:=0
const ENAMEL:=1
const STEEL:=2
const BRASS:=3
const CERAMIC:=4
const VINYL:=5
const CREAM:=Color("e4d8b8")
const TAR:=Color("21261f")
const LABEL:=Color("ede6cd")
const NICKEL:=Color("aba696")
const DARK:=Color("4a4741")
const GOLD:=Color("d4a554")
const CARMINE:=Color("ae3621")
const FRONT:=Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
const ACROSS:=Basis(Vector3.DOWN,Vector3.RIGHT,Vector3.BACK)
const ATLAS:=Vector2i(1024,512)

static var _stock:Dictionary[StringName,ArrayMesh]={}
static var _rests:Dictionary[StringName,Transform3D]={}
static var _finish:ShaderMaterial
static var _glyphs:Dictionary={}
var _tool:=SurfaceTool.new()


static func create(kind:StringName) -> Node3D:
    if kind==&"pistol" or kind==&"revolver":return _gun(kind)
    if not _stock.has(kind):
        var builder:=new()
        if not _finish:_typeface()
        builder._tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        builder._tool.set_custom_format(0,SurfaceTool.CUSTOM_RGBA8_UNORM)
        match kind:
            &"pistol_ammo":builder._carton(false)
            &"revolver_ammo":builder._carton(true)
            &"medkit":builder._first_aid()
            &"keycard":builder._badge()
            &"fuse":builder._link()
            _:
                push_error("Unknown pickup %s"%kind)
                return Node3D.new()
        builder._tool.index()
        var surface:=builder._tool.commit()
        surface.surface_set_material(0,_finish)
        _stock[kind]=surface
    var root:=Node3D.new()
    root.name=kind
    var visual:=MeshInstance3D.new()
    visual.name="Body"
    visual.mesh=_stock[kind]
    visual.layers=3
    root.add_child(visual)
    var bounds:=visual.get_aabb()
    visual.position=-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
    return root


static func _gun(kind:StringName) -> Node3D:
    var root:=Node3D.new()
    root.name=kind
    var parts:=Arms.new()
    var weapon:Node3D
    if kind==&"pistol":
        parts.avatar.material(parts.avatar.metal,false,null)
        weapon=parts.avatar.pistol(root)
    else:
        parts._metal(parts.revolver,null,false)
        parts._metal(parts.live_round,null,true)
        weapon=parts.prop(Arms.WHEEL,root,parts.revolver)
    for part:MeshInstance3D in weapon.find_children("*","MeshInstance3D",true,false):
        part.layers=3
    if not _rests.has(kind):_rests[kind]=_resting_pose(weapon,kind==&"revolver")
    weapon.transform=_rests[kind]
    return root


static func _resting_pose(weapon:Node3D,wheel:bool) -> Transform3D:
    # Supporting face of the original mesh hull under the centre of mass.
    # In particular the revolver must settle on the barrel, drum and grip.
    var normal:=Vector3(.09498269,.9798227,-.1758572) if wheel else Vector3(.01361379,.99985119,.01059583)
    var tilt:=Basis(Quaternion(normal.normalized(),Vector3.UP))
    var pose:=Transform3D(tilt*Basis(Vector3.DOWN,Vector3.FORWARD,Vector3.RIGHT),Vector3.ZERO)
    var low:=Vector3.INF
    var high:=-Vector3.INF
    for part:MeshInstance3D in weapon.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            var vertices:PackedVector3Array=part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
            for point:Vector3 in pose*part.transform*vertices:
                low=low.min(point)
                high=high.max(point)
    pose.origin=-(low+high)*.5
    pose.origin.y=-low.y
    return pose


# Cache the game's own Cyrillic glyphs on one mipmapped sheet. No separate
# viewport, transparent labels, per-frame shaping or font nodes in the level.
static func _typeface() -> void:
    var atlas:=Image.create_empty(ATLAS.x,ATLAS.y,false,Image.FORMAT_LA8)
    var ts:=TextServerManager.get_primary_interface()
    var typeface:=FontVariation.new()
    typeface.base_font=FONT
    typeface.variation_opentype={ts.name_to_tag("wght"):690}
    var rid:=typeface.get_rids()[0]
    var px:=72
    var size:=Vector2i(px,0)
    var pen:=Vector2i(8,8)
    var height:=0
    for ch in "АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ0123456789-.×№/ ":
        var glyph:=ts.font_get_glyph_index(rid,px,ch.unicode_at(0),0)
        ts.font_render_glyph(rid,size,glyph)
        var rect:=Rect2i(ts.font_get_glyph_uv_rect(rid,size,glyph))
        var offset:=ts.font_get_glyph_offset(rid,size,glyph)
        var advance:=ts.font_get_glyph_advance(rid,px,glyph).x
        if pen.x+rect.size.x+8>=ATLAS.x:
            pen.x=8
            pen.y+=height+12
            height=0
        if rect.has_area():
            var page:=ts.font_get_glyph_texture_idx(rid,size,glyph)
            atlas.blit_rect(ts.font_get_texture_image(rid,size,page),rect,pen)
        _glyphs[ch]=[Rect2(pen,rect.size),offset,advance]
        height=maxi(height,rect.size.y)
        pen.x+=rect.size.x+12
    atlas.generate_mipmaps()
    _finish=ShaderMaterial.new()
    _finish.shader=SURFACE
    _finish.set_shader_parameter("letters",ImageTexture.create_from_image(atlas))
    _finish.set_shader_parameter("abrasion",preload("res://assets/player/Abrasion.jpg"))


func _vertex(p:Vector3,n:Vector3,color:Color,finish:int,edge:=.0,uv:=Vector2.ZERO,ink:=Color.BLACK) -> void:
    _tool.set_normal(n)
    _tool.set_color(color)
    _tool.set_uv(uv)
    _tool.set_uv2(Vector2(finish,edge))
    _tool.set_custom(0,ink)
    _tool.add_vertex(p*.001)


func _print(text:String,at:Vector3,width:float,height:float,paper:Color,ink:Color,finish:=PAPER,axes:=Basis.IDENTITY) -> void:
    var extent:=.0
    for ch in text:extent+=_glyphs[ch][2]
    var scale_:=Vector2(width/extent,height/52.)
    var x:=-extent*.5
    for ch in text:
        var g:Array=_glyphs[ch]
        var area:Rect2=g[0]
        if area.has_area():
            var top:=Vector2(x,26.)+Vector2(g[1])
            for corner:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
                var delta:=corner*area.size
                var uv:=(area.position+delta)/Vector2(ATLAS)
                var q:=(top+delta)*scale_
                _vertex(at+axes*Vector3(q.x,0,q.y),axes.y,paper,finish,.0,uv,ink)
        x+=g[2]


func _tile(at:Vector3,width:float,depth:float,color:Color,finish:=PAPER,axes:=Basis.IDENTITY) -> void:
    for pt:Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
        _vertex(at+axes*Vector3(pt.x*width*.5,.0,pt.y*depth*.5),axes.y,color,finish)


# Rounded corners and folded edges use a separate tangent on each rim.
func _slab(at:Vector3,size:Vector3,radius:float,bevel:float,color:Color,finish:=PAPER,axes:=Basis.IDENTITY) -> void:
    var half:=size*.5
    var r:=minf(radius,minf(half.x,half.z))
    var b:=minf(bevel,minf(half.y*.85,r*.9))
    var steps:=5 if r>=2. else 2
    var rings:=[Vector3(-half.y,b,-1.),Vector3(-half.y+b,0,0),Vector3(half.y-b,0,0),Vector3(half.y,b,1.)]
    var count:=4*(steps+1)
    var rim:=PackedVector3Array()
    var outward:=PackedVector3Array()
    for i in count:
        var quadrant:=i/(steps+1)
        var theta:=(quadrant+float(i%(steps+1))/steps)*PI*.5
        var v:=Vector3(sin(theta),.0,-cos(theta))
        var sx:=1. if quadrant<2 else -1.
        var sz:=1. if quadrant==1 or quadrant==2 else -1.
        rim.append(at+axes*(Vector3((half.x-r)*sx,0,(half.z-r)*sz)+v*r))
        outward.append(axes*v)
    for i in count:
        var j:=(i+1)%count
        for side:int in [-1,1]:
            var n:=axes.y*side
            var lift:=n*half.y
            _vertex(at+lift,n,color,finish)
            for k:int in ([i,j] if side==1 else [j,i]):
                _vertex(rim[k]+lift-outward[k]*b,n,color,finish)
        for row in 3:
            for pair:int in [0,1,3,0,3,2]:
                var k:=i if (pair&1)==0 else j
                var ring:Vector3=rings[row+(pair>>1)]
                var pos:=rim[k]+axes.y*ring.x-outward[k]*ring.y
                var normal:=(outward[k]+axes.y*ring.z*1.72).normalized()
                _vertex(pos,normal,color,finish,1. if row!=1 else .13)


func _turn(at:Vector3,profile:Array,color:Color,finish:=STEEL,axes:=Basis.IDENTITY,steps:=28) -> void:
    for row in range(1,profile.size()):
        var a:Vector2=profile[row-1]
        var b:Vector2=profile[row]
        var edge:=b-a
        var indices:=[0,1,3,0,3,2]
        if a.x==.0:indices=[0,3,2]
        if b.x==.0:indices=[0,1,3]
        for i in steps:
            for pair:int in indices:
                var theta:=TAU*(i+(pair&1))/steps
                var radial:=Vector3(sin(theta),.0,-cos(theta))
                var q:=a if pair<2 else b
                var normal:=(radial*edge.y-Vector3.UP*edge.x).normalized()
                _vertex(at+axes*(radial*q.x+Vector3.UP*q.y),axes*normal,color,finish,.46)


func _cap(at:Vector3,r:float,h:float,col:Color,finish:=STEEL,axes:=Basis.IDENTITY,steps:=24) -> void:
    var b:=minf(r*.12,h*.31)
    var top:=h*.5
    _turn(at,[Vector2(.0,-top),Vector2(r-b,-top),Vector2(r,-top+b),Vector2(r,top-b),Vector2(r-b,top),Vector2(.0,top)],col,finish,axes,steps)


func _carton(wheel:bool) -> void:
    var height:=46. if wheel else 37.
    var depth:=68. if wheel else 61.
    var paint:=Color("8f3029") if wheel else Color("185368")
    var rim:=Color("e5a944") if wheel else Color("dfa567")
    var black:=Color("251e1a") if wheel else Color("112d3b")
    var caliber:=".357" if wheel else "9×19"
    var heading:="РЕВОЛЬВЕРНЫЕ" if wheel else "ПИСТОЛЕТНЫЕ"
    # The outer paper sleeve is stopped short of the end of the insert.
    _slab(Vector3(-9,height*.5,0),Vector3(98,height,depth),1.25,1.05,paint)
    var card:=Color("b89d70")
    _slab(Vector3(49.8,height*.41,0),Vector3(20.3,height*.82,depth-3.),1.1,.64,card)
    _slab(Vector3(49.6,height*.83,0),Vector3(18.9,1.5,depth-5.8),.9,.45,black)
    for side:int in [-1,1]:
        _slab(Vector3(49.7,height*.57,side*(depth*.5-2.)),Vector3(20.1,height*.73,1.5),.44,.32,card)
    _slab(Vector3(59.3,height*.482,0),Vector3(1.4,height*.94,depth-3.),.48,.26,card)
    var count:=4 if wheel else 5
    var spacing:=14.8 if wheel else 11.15
    var radius:=5.87 if wheel else 4.86
    for i in count:
        var p:=Vector3(49.45,height-2.15,(i-(count-1)*.5)*spacing)
        _turn(p,[Vector2(radius-.57,-6.8),Vector2(radius-.57,-1.7),Vector2(radius,-1.4),
            Vector2(radius,-.37),Vector2(radius-.36,.0),Vector2(2.38,.0),
            Vector2(2.24,-.31)],GOLD,BRASS,Basis.IDENTITY,20)
        _cap(p+Vector3.DOWN*.18,2.23,.29,DARK,STEEL,Basis.IDENTITY,18)
        _cap(p+Vector3.UP*.018,1.93,.19,NICKEL,STEEL,Basis.IDENTITY,16)
    # Lot band, folded seam, type block and contrasting calibre stripe.
    var y:=height+.075
    _tile(Vector3(-9,y,-2.5),96.,24.5,CREAM)
    _tile(Vector3(-9,y,11.7),96.,2.8,rim)
    _tile(Vector3(-9,y,-16.8),96.,1.4,rim)
    _print(caliber,Vector3(-20,y+.09,-2.3),60.,18.5,CREAM,black)
    _print("ПАТРОНЫ",Vector3(-20,y+.09,-22.9),55.,5.3,paint,LABEL)
    _print(heading,Vector3(-12,y+.09,21.1),72.,5.6,paint,LABEL)
    _tile(Vector3(24,y+.10,-2.5),21.,24.5,black)
    _print("№",Vector3(24,y+.21,-7.2),8.,6.4,black,rim)
    _print("042" if wheel else "136",Vector3(24,y+.21,2.3),15.8,5.1,black,LABEL)
    for i in 3:
        _tile(Vector3(29+i*3.1,y,-22.9),1.7,7.,rim,PAPER,Basis(Vector3.UP,.34))
    var z:=depth*.5+.08
    _tile(Vector3(-9,height*.54,z),96.,height*.53,CREAM,PAPER,FRONT)
    _print(caliber,Vector3(-34,height*.54,z+.08),32.,11.4,CREAM,black,PAPER,FRONT)
    _print(heading,Vector3(9,height*.62,z+.08),46.,4.7,CREAM,black,PAPER,FRONT)
    _tile(Vector3(9,height*.45,z+.08),46.,1.5,paint,PAPER,FRONT)
    _tile(Vector3(-9,height*.16,z),96.,2.1,rim,PAPER,FRONT)


func _first_aid() -> void:
    var red:=Color("ae3924")
    var lid:=Color("c64826")
    var trim:=Color("75291e")
    _slab(Vector3(0,21,0),Vector3(196,42,128),13.,3.7,red,ENAMEL)
    _slab(Vector3(0,40,0),Vector3(199,7,131),14.,1.6,trim,ENAMEL)
    _slab(Vector3(0,43.9,0),Vector3(197.5,2.7,130.3),13.3,.8,TAR,VINYL)
    _slab(Vector3(0,52.7,0),Vector3(200,16.3,132),14.7,3.8,lid,ENAMEL)
    _slab(Vector3(0,59,0),Vector3(187,8,119),12.8,2.7,red,ENAMEL)
    _slab(Vector3(0,62,0),Vector3(181,4.2,113),10.4,1.7,lid,ENAMEL)
    # Stamped lid, raised cross, inspection seal and two exposed hinges.
    _slab(Vector3(-46,64,0),Vector3(70,3,72),8.,1.,trim,ENAMEL)
    _slab(Vector3(-46,65,0),Vector3(66,2.3,68),6.5,.9,red,ENAMEL)
    _slab(Vector3(-46,66.45,0),Vector3(16.8,2.2,52.8),1.7,.67,LABEL,ENAMEL)
    for side:int in [-1,1]:
        _slab(Vector3(-46+side*17.1,66.43,0),Vector3(18.3,2.2,16.8),1.,.55,LABEL,ENAMEL)
        var x:=61.*side
        _cap(Vector3(x,43,66.3),4.4,29.,NICKEL,STEEL,ACROSS)
        _slab(Vector3(x,43,67.1),Vector3(22.7,33.2,4.5),1.65,1.2,DARK,STEEL)
        _slab(Vector3(x,38.5,69.8),Vector3(19.2,24.3,4.),1.6,.9,NICKEL,STEEL)
        _cap(Vector3(x,48.2,70),3.7,24.4,NICKEL,STEEL,ACROSS)
        _cap(Vector3(x,31.5,72.1),2.1,1.1,DARK,STEEL,FRONT,16)
        _cap(Vector3(x,43,-65.8),4.4,32.,DARK,STEEL,ACROSS)
        for k:int in [-1,1]:_cap(Vector3(x+k*10.,43,-65.8),4.84,8.,NICKEL,STEEL,ACROSS)
        _slab(Vector3(side*28.,28,66.),Vector3(11,10,7),2.,1.,NICKEL,STEEL)
        _cap(Vector3(side*28.,28,74),2.82,17.,DARK,STEEL,FRONT,16)
    _slab(Vector3(0,28,82),Vector3(61.,8.,8.),3.75,2.,DARK,STEEL)
    _slab(Vector3(0,28,82),Vector3(44.,11.,11.),4.,2.5,TAR,VINYL)
    _print("АПТЕЧКА",Vector3(38,64.28,-12),81.,15.7,lid,LABEL,ENAMEL)
    _tile(Vector3(38,64.29,1.5),79.,2.,LABEL,ENAMEL)
    _print("ПЕРВАЯ ПОМОЩЬ",Vector3(38,64.3,12.6),78.,6.8,lid,LABEL,ENAMEL)
    _slab(Vector3(64.,64.,37.),Vector3(38.,1.,13.),1.,.27,CREAM)
    _print("№ 0481",Vector3(64.,64.68,37.),31.,6.,CREAM,TAR)
    for n in 3:_tile(Vector3(-78+n*8,64.25,45),4.,9.,LABEL,ENAMEL,Basis(Vector3.UP,-.31))


func _badge() -> void:
    var navy:=Color("1c393d")
    var rust:=Color("a83f19")
    _slab(Vector3(0,.64,0),Vector3(85.6,1.28,54.),3.75,.28,LABEL,VINYL)
    _tile(Vector3(0,1.34,-17.4),84.,11.4,navy,VINYL)
    _tile(Vector3(0,1.35,-10.7),84.,1.24,rust,VINYL)
    _print("ПРОПУСК",Vector3(-19.,1.41,-17.3),35.,6.4,navy,LABEL,VINYL)
    _print("Б-2",Vector3(-23.3,1.45,.1),31.,15.4,LABEL,rust,VINYL)
    _print("ДЕЖУРНЫЙ",Vector3(15.75,1.45,-5.7),35.1,4.43,LABEL,navy,VINYL)
    _print("№ 042",Vector3(14.,1.45,3.8),31.4,8.26,LABEL,TAR,VINYL)
    _tile(Vector3(-3.7,1.36,-.5),.64,16.,navy,VINYL)
    _tile(Vector3(37.8,1.38,-.2),4.3,16.,rust,VINYL)
    for i in 5:_tile(Vector3(13.5+5.25*i,1.42,-17.3),2.7,8.,LABEL,VINYL,Basis(Vector3.UP,.46))
    # Contact pads and the punched clip eyelet catch the lamp at glancing angles.
    _slab(Vector3(-29,1.37,16.9),Vector3(17.,.46,12.6),2.45,.15,DARK,VINYL)
    for row in 3:
        for col in 2:
            _slab(Vector3(-32.8+7.61*col,1.62,13.3+row*3.65),Vector3(7.23,.29,3.36),.53,.1,GOLD,BRASS)
    _slab(Vector3(-29,1.79,16.85),Vector3(5.,.13,4.2),1.,.04,NICKEL,STEEL)
    var pattern:="110100110111001101001010011100101100010101101011100110010001101000100111"
    for i in pattern.length():
        if pattern[i]=="1":_tile(Vector3(-14.55+i*.698,1.37,16.85),.72,10.5,navy,VINYL)
    _slab(Vector3(36.,1.36,17.),Vector3(5.,.48,12.1),2.42,.19,NICKEL,STEEL)
    _slab(Vector3(36.,1.63,17.),Vector3(2.94,.28,10.2),1.43,.1,TAR,VINYL)


func _link() -> void:
    var body:=Color("e2d9be")
    var copper:=Color("b36a42")
    var axis:=Vector3.UP*18.5
    _turn(axis,[Vector2(0,-34),Vector2(13.8,-34),Vector2(15.6,-31),Vector2(15.6,31),
        Vector2(13.8,34),Vector2(0,34)],body,CERAMIC,ACROSS,36)
    for side:int in [-1,1]:
        var x:=float(side)
        for k in 2:
            _cap(axis+Vector3.RIGHT*x*(23.5+k*3.7),17.1,2.77,body,CERAMIC,ACROSS,32)
        _cap(axis+Vector3.RIGHT*31.*x,17.4,2.,DARK,STEEL,ACROSS,32)
        _cap(axis+Vector3.RIGHT*36.7*x,18.5,10.4,GOLD,BRASS,ACROSS,32)
        _cap(axis+Vector3.RIGHT*41.7*x,17.5,2.45,NICKEL,STEEL,ACROSS,32)
        _cap(axis+Vector3.RIGHT*43.2*x,8.43,3.34,copper,BRASS,ACROSS,24)
        # A slotted terminal is open to the end of each blade.
        _slab(axis+Vector3.RIGHT*x*53.,Vector3(23.,3.86,17.2),2.,.7,copper,BRASS)
        for fork:int in [-1,1]:
            _slab(axis+Vector3(x*67.,0,fork*5.97),Vector3(14.,3.75,5.25),1.3,.46,copper,BRASS)
        _cap(axis+Vector3(x*52.,1.95,0),3.7,1.24,NICKEL,STEEL,Basis.IDENTITY,16)
        _tile(axis+Vector3(x*52.,2.65,0),5.2,.89,TAR,STEEL,Basis(Vector3.UP,.35*x))
    _slab(Vector3(0,33.,0),Vector3(41.,4.,17.2),3.1,1.4,body,CERAMIC)
    _print("32 А",Vector3(-4.4,35.14,0),25.,9.2,body,TAR,CERAMIC)
    _cap(Vector3(13.9,35.,.0),4.05,1.39,DARK,STEEL)
    _cap(Vector3(13.9,36.,.0),2.8,1.76,CARMINE,ENAMEL)
    _slab(Vector3(0,18.5,14.4),Vector3(41.,3.9,16.4),3.1,1.25,body,CERAMIC,FRONT)
    _print("ПН-2",Vector3(-8.,18.5,16.48),18.,6.1,body,TAR,CERAMIC,FRONT)
    _print("500 В",Vector3(10.,18.5,16.48),14.7,4.55,body,CARMINE,CERAMIC,FRONT)
