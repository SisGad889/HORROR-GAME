extends "res://tools/build_basement.gd"
## Solid masonry and the machinery hall section. Divider coordinates describe
## the centre line of the wall. Each side deposits plaster on the floor.

const Map=preload("res://level/layout.gd")
const NORTH:=Vector3.FORWARD
const WEST:=Vector3.LEFT
const HIGH:=Map.HALL_HEIGHT
const DOOR:=Map.NORMAL_HEIGHT
const WIDE:=Map.ACCESS_HEIGHT

func _slab(label:String,key:String,x1:float,z1:float,x2:float,z2:float,y:float) -> void:
    var p:=Vector3((x1+x2)*.5,y,(z1+z2)*.5)
    var s:=Vector3(x2-x1,.18,z2-z1)
    if key=="screed":_screed(p,s)
    else:_box(key,p,s)
    _collider(label,p,Basis.IDENTITY,s)


func _apron(a:Vector3,b:Vector3,normal:Vector3) -> void:
    footings.append(Vector4(a.x,a.z,b.x,b.z))
    inwards.append(normal)


func _solid(key:String,center:Vector3,size:Vector3,b:=Basis.IDENTITY,label:="Wall") -> StaticBody3D:
    _box(key,center,size,b)
    return _collider(label,center,b,size)


func _partition(a:Vector3,b:Vector3,top:=HEIGHT,bottom:=.0,faces:=0) -> void:
    var axis:=(b-a).normalized()
    var basis:=Basis(axis,UP,axis.cross(UP))
    assert(axis.length_squared()>.99 and top>bottom)
    _solid("plaster",(a+b)*.5+UP*(top+bottom)*.5,Vector3(a.distance_to(b)+.01,top-bottom+.002,.2),basis)
    if bottom>.0:return
    var lip:=basis.z*.1
    if faces>=0:_apron(a+lip,b+lip,basis.z)
    if faces<=0:_apron(a-lip,b-lip,-basis.z)


func _frame(center:Vector3,axis:Vector3,width:float,height:float,weight:=1.) -> void:
    var b:=Basis(axis,UP,axis.cross(UP))
    var t:=.034*weight
    var foot:=center+UP*(height*.5)
    for i:int in [-1,1]:
        var column:=foot+axis*i*(width-t)*.5
        _box("bracket",column,Vector3(t,height,.223),b)
        for j:int in [-1,1]:
            _box("iron",column+axis*i*.022+b.z*.113*j,Vector3(t+.045,height,.021),b)
            for k in 4:
                var bolt:=center+axis*i*(width*.5+.012)+UP*(.157+(height-.312)*k/3.)
                _rod("steel",bolt+b.z*j*.122,bolt+b.z*j*.134,.011,"hex")
    _box("iron",center+UP*(height-.009),Vector3(width+.134,.074,.252),b)


func _window(center:Vector3,axis:Vector3,width:float,low:float,top:float) -> void:
    var b:=Basis(axis,UP,axis.cross(UP))
    var h:=top-low
    var base:=center+UP*low
    var p:=base+UP*h*.5
    _box("iron",base+UP*.018,Vector3(width+.155,.06,.413),b)
    _box("bracket",base+UP*(h-.012),Vector3(width+.02,.05,.22),b)
    for side:int in [-1,1]:
        _box("bracket",p+axis*side*width*.49,Vector3(.044,h,.184),b)
        _box("iron",base+UP*(h*.62)+b.z*side*.021,Vector3(width,.015,.018),b)
    var count:=maxi(2,roundi(width/.44))
    for k in range(1,count):
        _box("bracket",p+axis*width*(float(k)/count-.5),Vector3(.03,h,.048),b)
    # Welded security bars. Clear intervals allow sound and projectiles
    # to travel in either direction while keeping the opening impassable.
    count=maxi(4,roundi(width/.13))
    for k in range(1,count):
        var q:=base+axis*width*(float(k)/count-.5)
        _rod("iron",q,q+UP*h,.0078,"hex")
    # The ledge is too high to walk onto. No invisible pane in the shot path.


func _line(a:Vector3,axis:Vector3,end:float,cuts:Array,faces:=0,top:=HEIGHT) -> void:
    var start:=axis.dot(a)
    var zero:=a-axis*start
    for gap:Array in cuts:
        var w:=float(gap[1])
        var y:=float(gap[2])
        var low:=float(gap[3]) if gap.size()>3 else .0
        var left:float=gap[0]-w*.5
        var right:=left+w
        assert(start<=left+.001 and right<=end+.001)
        var at:Vector3=zero+axis*gap[0]
        if start<left-.001:_partition(zero+axis*start,zero+axis*left,top,.0,faces)
        if low>.0:
            _partition(zero+axis*left,zero+axis*right,low,.0,faces)
            _window(at,axis,w,low,y)
        else:
            _frame(at,axis,w,y,1.53 if w>2.7 else 1.)
        if y<top:_partition(zero+axis*left,zero+axis*right,top,y)
        start=right
    if end>start+.001:_partition(zero+axis*start,zero+axis*end,top,.0,faces)


func _row(z:float,start:float,end:float,cuts:=[],faces:=0,top:=HEIGHT) -> void:
    _line(Vector3(start,0,z),EAST,end,cuts,faces,top)


func _col(x:float,start:float,end:float,cuts:=[],faces:=0,top:=HEIGHT) -> void:
    _line(Vector3(x,0,start),FORWARD,end,cuts,faces,top)


func _shell() -> void:
    _slab("Floor","screed",-1.86,START,22.,9.36,-.09)
    _slab("Floor","screed",-16.,-5.24,-1.86,9.36,-.09)
    _slab("Floor","screed",22.,5.64,25.64,9.36,-.09)
    _slab("Ceiling","ceiling",-16.,-5.24,-1.86,9.36,HEIGHT+.09)
    _slab("Ceiling","ceiling",-1.86,START,2.01,9.36,HEIGHT+.09)
    _slab("Ceiling","ceiling",2.01,START,22.,-9.46,HEIGHT+.09)
    _slab("Ceiling","ceiling",2.01,5.55,25.64,9.36,HEIGHT+.09)
    _slab("Ceiling","ceiling",2.01,-9.46,22.,5.55,HIGH+.09)
    # Personnel block and a low maintenance hatch back to the gallery.
    _col(-16.1,-5.34,9.46,[],-1)
    _row(-5.34,-16.1,-1.96,[],1)
    _row(9.46,-16.1,1.86,[],-1)
    _row(.94,-16.,-2.06,[
        [-14.14,1.36,DOOR],[-11.52,2.052,2.14,1.104],
        [-7.81,1.34,DOOR],[-4.37,1.866,2.19,1.252]])
    _row(4.1,-16.,-2.06,[[-12.096,1.45,DOOR],[-6.91,1.61,DOOR]])
    _col(-10.55,4.2,9.36)
    _col(-9.5,-5.24,.84,[[-3.73,1.252,DOOR]])
    _col(-1.96,START,-5.34,[],-1)
    _col(-1.96,-5.34,9.36,[
        [-2.808,1.44,2.241,1.22],
        [Map.GATE.z,Map.GATE_WIDTH,WIDE],[Map.CRAWL.z,Map.CRAWL_WIDTH,Map.CRAWL_HEIGHT]])
    # Stairs to the collapsed duct, open machinery hall and booth.
    _row(START-.1,-2.06,22.2,[],1)
    _col(1.96,START,-9.46,[[-11.982,3.126,WIDE]])
    _col(1.96,-9.46,5.64,[[-2.462,3.23,WIDE],[3.166,3.128,WIDE]],0,HIGH)
    _row(-9.46,1.96,22.,[
        [5.06,3.302,WIDE],[10.688,1.478,2.215,1.115],
        [12.49,1.32,DOOR],[14.12,1.296,2.215,1.115],
        [20.17,1.63,DOOR]],0,HIGH)
    _col(9.4,START,-9.56)
    _col(15.10,START,-9.56,[[-12.879,1.402,DOOR]])
    _col(22.1,START,-9.46,[],1)
    _col(22.1,-9.46,5.54,[],1,HIGH)
    # Tall return over the old dogleg. The sloping masonry remains narrow
    # enough to force the hunter to fold its outer limbs around the chest.
    _row(5.54,1.96,13.7,[],-1,HIGH)
    _apron(Vector3(1.86,.0,5.64),Vector3(4.65,.0,5.64),FORWARD)
    _row(5.54,13.7,22.,[[19.49,3.602,WIDE]],0,HIGH)
    var left:=[Vector2(4.65,HALF), Vector2(7.5,LOW), Vector2(10.98,LOW), Vector2(13.7,HALF)]
    for i in left.size()-1:
        var u:Vector2=left[i]
        var v:Vector2=left[i+1]
        _wall(Vector3(u.x,0,TURN-u.y),Vector3(v.x,0,TURN-v.y),NORTH)
    _row(9.46,1.86,4.65,[],-1)
    _row(9.46,13.70,25.74,[],-1)
    for i in left.size()-1:
        var u:Vector2=left[i]
        var v:Vector2=left[i+1]
        _wall(Vector3(u.x,0,TURN+u.y),Vector3(v.x,0,TURN+v.y),FORWARD)
    _col(22.1,5.64,9.36,[[Map.LIFT.z,Map.LIFT_WIDTH,WIDE]])
    _row(5.54,22.,25.74,[],1)
    _col(25.74,5.54,9.46,[],1)
    _box("bracket",Vector3(0,HEIGHT-.09,START+.37),Vector3(3.71,.19,.15))
    _box("bracket",Vector3(0,HEIGHT-.09,9.11),Vector3(3.71,.19,.15))


func _edge_field() -> void:
    # Precompute a distance field for all wall/floor joints. A single
    # filtered lookup replaces 100+ segment tests per shaded pixel.
    const MIN_PT:=Vector2(-17.,-15.)
    const SCALE:=40.
    const MAX_DIST:=.72
    const RES:=Vector2i(44*40,25*40)
    var img:=Image.create(RES.x,RES.y,false,Image.FORMAT_R8)
    img.fill(Color.WHITE)
    for e:Vector4 in footings:
        var a:=Vector2(e.x,e.y)
        var b:=Vector2(e.z,e.w)
        var lo:=Vector2i(((a.min(b)-MIN_PT-Vector2.ONE*MAX_DIST)*SCALE).floor()).max(Vector2i.ZERO)
        var hi:=Vector2i(((a.max(b)-MIN_PT+Vector2.ONE*MAX_DIST)*SCALE).ceil()).min(RES)
        for j in range(lo.y,hi.y):
            for i in range(lo.x,hi.x):
                var p:=MIN_PT+Vector2(i+.5,j+.5)/SCALE
                var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))/MAX_DIST
                if img.get_pixel(i,j).r>d:img.set_pixel(i,j,Color(d,d,d))
    materials.screed.set_shader_parameter("bank_atlas",Vector4(MIN_PT.x,MIN_PT.y,SCALE/RES.x,SCALE/RES.y))
    materials.screed.set_shader_parameter("bank_field",ImageTexture.create_from_image(img))

