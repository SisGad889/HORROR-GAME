extends RefCounted
## Worn house shoes and drying lines. All positions are in metres. Only
## geometry is baked here, so the existing traversal envelope is unchanged.

const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
# Toe to heel. Longitudinal position, half-width, height above the insole.
const LAST:=[
    Vector3(-.139,.004,.002),Vector3(-.136,.022,.015),
    Vector3(-.128,.036,.029),Vector3(-.114,.046,.039),
    Vector3(-.092,.051,.043),Vector3(-.069,.054,.047),
    Vector3(-.047,.055,.052),Vector3(-.029,.054,.057),
    Vector3(-.013,.053,.063),Vector3(-.006,.052,.065),
    Vector3(.003,.051,.064),Vector3(.009,.051,.063),
    Vector3(.035,.045,.0),Vector3(.062,.041,.0),
    Vector3(.099,.041,.0),Vector3(.117,.038,.0),
    Vector3(.131,.029,.0),Vector3(.138,.015,.0),Vector3(.139,.003,.0)]
const COVERS:=[
    ["linen_sage","linen_faded","linen_piping"],
    ["linen_brown","linen_russet","linen_faded"],
    ["linen_claret","linen_oat","linen_faded"]]

var k
var _foot:=Transform3D.IDENTITY
var _side:=1.
var _pair:=0
var _rope:=Vector3.ZERO
var _along:=X
var _inward:=Z
var _length:=1.
var _sag:=.0
var _rise:=.0


func bake(kit) -> void:
    k=kit
    for spec:Array in [
        ["liner","6c5641","cloth",.9],
        ["worn","4f3d2c","cloth",.83],
        ["rubber","2d2722","plain",.76],
        ["leather","674b36","leather",.66],
        ["sage","68624e","cloth",.92],
        ["faded","b69c76","canvas",.93],
        ["piping","d0b596","cloth",.92],
        ["brown","483f37","cloth",.9],
        ["russet","91563a","cloth",.92],
        ["claret","65332c","cloth",.84],
        ["oat","9b774f","cloth",.86],
        ["thread","b3a081","canvas",.91],
        ["sheet","c7bc9d","cloth",.96],
        ["bleach","a1977d","canvas",.89],
        ["damp","877d66","cloth",.85],
        ["blue","455a5d","cloth",.92],
        ["stripe","844e44","cloth",.89],
        ["pin","a78356","wood",.76],
        ["stocking","595047","canvas",.86]
    ]:
        k.finish("linen_"+spec[0],Color(spec[1]),spec[3],.0,spec[2],1.61)
    _threshold()
    _wash()
    k=null


func _threshold() -> void:
    # The first pair lies beside the rug, clear of the inward sweep. The
    # pair opposite has been pushed up against the corner by the side hall.
    var kitchen:Dictionary=k.plan.links["kitchen-flat27"]
    var mat:Vector3=kitchen.threshold-kitchen.axis*.529
    _shoe(mat+Vector3(.043,.001,.641),1.525,1.,.945,0)
    _shoe(mat+Vector3(-.019,.001,.779),1.744,-1.,.945,0)
    var across:Dictionary=k.plan.links["kitchen-shoe"]
    var corner:Vector3=across.s-Z*(across.width*.5-.183)
    _shoe(corner+Vector3(.231,.001,.078),-.182,-1.,1.02,1)
    _shoe(corner+Vector3(.392,.001,.039),.121,1.,1.02,1)
    _polish(corner+X*.624-Z*.093)
    # The wide wet drain has longitudinal ribs reaching 13 mm above the slab.
    var bent:Dictionary=k.plan.links["tilt-heel"]
    var grate:=Vector3(-3.7,.0132,bent.p.z)
    _shoe(grate+Vector3(.364,.0,-.183),1.124,1.,.983,2)
    _shoe(grate+Vector3(-.465,.0,.227),-2.034,-1.,.983,2)


func _surface(m:String,a:Vector3,d:Vector3,e:Vector3,f:Vector3,out:Vector3,inside:="") -> void:
    var n:=(e-a).cross(f-d).normalized()
    if n.dot(out)<.0:n=-n
    k.quad(m,a,d,e,f,n)
    if not inside.is_empty():k.quad(inside,a,d,e,f,-n)


func _sole(row:int,u:float,h:float) -> Vector3:
    var shape:Vector3=LAST[row]
    var z:=shape.x
    var toe:=maxf(.0,(-z-.094)*22.)
    var arch:=exp(-pow((z-.026)*18.,2.))
    var width:=shape.y*(1.-.091*arch*maxf(.0,-u*_side))
    var x:=u*width+_side*(.0047*arch-.0037*toe)
    var edge:=.0065*toe*toe+.0014*maxf(.0,(z-.116)*38.)
    return _foot*Vector3(x,h+edge,z)


func _hood(row:int,j:int) -> Vector3:
    var shape:Vector3=LAST[row]
    var a:=(j/12.-.5)*PI
    var u:=sin(a)
    var t:=row/11.
    var squash:=.79 if _pair==2 and _side<.0 else 1.
    var dent:=.19*exp(-pow((u-.34*_side)*3.1,2.)-pow((t-.58)*4.9,2.))
    var ribs:=.019*sin(t*24.+u*2.7+.9*_pair)
    var arch:=pow(maxf(.0,cos(a)),.79)
    var height:=.014+shape.z*(squash+ribs-dent)*arch
    var rim:=.017*pow(t,4.)*arch
    return _sole(row,u*.982,height)-_foot.basis.z*rim


func _shoe(origin:Vector3,angle:float,sign_:float,scale_:float,style:int) -> void:
    _foot=Transform3D(Basis(Y,angle).scaled(Vector3.ONE*scale_),origin)
    _side=sign_
    _pair=style
    var colors:Array=COVERS[style]
    var forward:=_foot.basis.z
    var right:=_foot.basis.x
    var steps:=[-1.,-.75,-.39,.0,.39,.75,1.]
    for i in range(1,LAST.size()):
        for s:float in [-1.,1.]:
            var a:=_sole(i-1,s,.0)
            var d:=_sole(i,s,.0)
            _surface("linen_rubber",a,d,d+Y*.009,a+Y*.009,right*s)
            var heel:=.008 if i>13 and style==1 else .0
            _surface("linen_leather",a+Y*.009,d+Y*.009,
                d+Y*(.017+heel),a+Y*(.017+heel),right*s)
        # Exposed, compressed heel and the darker interior under the vamp.
        for j in range(1,steps.size()):
            var left:float=steps[j-1]
            var u:float=steps[j]
            var lh:=.0155-.0049*(1.-left*left)
            var rh:=.0155-.0049*(1.-u*u)
            var worn:=i>12 and i<17 and j in [3,4]
            var m:="linen_worn" if worn else "linen_liner"
            if i<9:m="linen_brown"
            if j==1 or j==steps.size()-1:m=colors[2] if style==0 else "linen_oat"
            _surface(m,_sole(i-1,left,lh),_sole(i-1,u,rh),_sole(i,u,rh),_sole(i,left,lh),Y)
        _surface("linen_rubber",_sole(i-1,-1.,.0),_sole(i-1,1.,.0),
            _sole(i,1.,.0),_sole(i,-1.,.0),-Y)
    for i in [0,LAST.size()-1]:
        var a:=_sole(i,-1.,.0)
        var d:=_sole(i,1.,.0)
        _surface("linen_leather",a,d,d+Y*.016,a+Y*.016,forward*(-1. if i==0 else 1.))
    for i in range(1,12):
        for j in range(1,13):
            var m:String=colors[0]
            if style==0 and i in [7,9]:m=colors[1]
            if style==1 and j in [4,9]:m=colors[1]
            if style==2:
                if i in [4,8] or j in [3,7,10]:m=colors[1]
                if i in [5,9] or j in [4,8,11]:m=colors[2]
            if i==11:m=colors[2]
            var outside:=Y+right*(j-6.5)*.49-forward*(11-i)*.063
            _surface(m,_hood(i-1,j-1),_hood(i,j-1),_hood(i,j),_hood(i-1,j),
                outside,"linen_brown")
    # The bound opening is thick enough to read when seen from inside.
    var seam:=PackedVector3Array()
    for j in 13:seam.append(_hood(11,j))
    k.path(colors[2],seam,.0027,5)
    if style==1:
        for i in range(3,10):
            var j:=3+i%2
            k.rod("linen_faded",_hood(i,j),_hood(i+1,7-j),.0014,5)
    if style==2 and sign_<.0:
        var loose:=_hood(11,10)
        k.path("linen_thread",PackedVector3Array([loose,loose+right*.014-Y*.011,
            loose+right*.016-Y*.026,loose+right*.023-Y*.031]),.0011,5)


func _polish(c:Vector3) -> void:
    # Dried shoe blacking, an upturned lid and a worn beech brush.
    k.rod("tin",c+Y*.001,c+Y*.021,.043,18)
    k.rod("tar",c+Y*.021,c+Y*.022,.04,18)
    k.ring("brass",c+Y*.022,Y,.041,.0015,16)
    var lid:=c+X*.082+Z*.062
    k.rod("umber",lid+Y*.001,lid+Y*.006,.044,16)
    k.ring("tin",lid+Y*.008,Y,.041,.003,16)
    var handle:=c-X*.011+Z*.148
    var basis:=Basis(Y,-.415)
    k.box("walnut",handle+Y*.032,Vector3(.139,.017,.052),basis,.008)
    for i in 12:
        var h:=.023+.002*sin(i*1.67)
        var root:=handle+basis*X*(i-5.5)*.0106+Y*.024
        k.box("linen_brown" if i%4 else "linen_worn",root-Y*h*.5,
            Vector3(.009,h,.045),basis)
    k.box("pine",handle+Y*.041,Vector3(.074,.001,.003),basis)


func _wash() -> void:
    # Only the outer 17 cm of the corridor are used by the laundry.
    # Leave the painted arrow in the middle of dryer-under uncovered.
    _line("dryer-under",-1,.57,.795,2.025,-.039,.137)
    _stocking(.388,1.)
    _stocking(.656,1.)
    _peg(1.069,-.184)
    _peg(_length-1.024,.053)
    _hanger(_length-.545)
    # Keep full-size laundry between the hooks as the junctions widen.
    _line("under-dry",-1,.58,.63,2.012,-.051,.193)
    _sheet(.816,1.322,1.116,"linen_sheet",0)
    _sheet(_length*.473,.405,.641,"linen_bleach",1)
    _sheet(_length-.94,.949,.942,"linen_sheet",2)
    _peg(_length-.18,.201)
    # Beneath the western return pipe. The opposite wall carries the way out.
    _line("dry-cloth",1,.59,.56,1.744,-.021,.151)
    _sheet(.78,.575,.598,"linen_bleach",1)
    _peg(_length*.49,-.216)
    _sheet(_length-.752,1.148,.852,"linen_bleach",2)
    _line("loft-cloth",-1,.86,1.235,1.999,.032,.136)
    _hanger(.498)
    _sheet(_length*.537,.744,.891,"linen_blue",1)
    _peg(_length-.36,-.063)


func _line(id:String,side:int,start:float,end:float,h:float,tilt:float,sag:float) -> void:
    var passage:Dictionary=k.plan.links[id]
    _inward=-passage.right*side
    _along=passage.axis
    _length=passage.length-start-end
    _sag=sag
    _rise=tilt
    _rope=passage.s+_along*start+Y*h-_inward*(passage.width*.5-.113)
    var cord:=PackedVector3Array()
    for i in 21:cord.append(_at(_length*i/20.))
    k.path("linen_thread",cord,.0046,6)
    for t:float in [.0,_length]:
        var eye:=_at(t)
        var foot:=eye-_inward*.112
        k.rod("iron",foot,foot+_inward*.018,.031,10)
        k.rod("fork",foot+_inward*.016,eye-_inward*.011,.007,7)
        k.ring("iron",eye,Y,.014,.0038,9)
        k.ring("linen_thread",eye+_along*(.018 if t==.0 else -.018),_along,.006,.003,8)
    var tail:=_at(_length)
    k.path("linen_thread",PackedVector3Array([tail,tail+_along*.021-Y*.027,
        tail+_along*.018-Y*.113,tail+_along*.029-Y*.139]),.0036,6)


func _at(s:float) -> Vector3:
    var u:=s/_length
    return _rope+_along*s+Y*(_rise*u-4.*_sag*u*(1.-u))+_inward*.007*sin(PI*u)


func _peg(s:float,tilt:float) -> void:
    var bite:=_at(s)
    var basis:=Basis(Y.cross(_inward),Y,_inward)*Basis(Z,tilt)
    var axis:=basis.x
    var centre:=bite+basis.y*.018
    # Two opposed wooden jaws with a steel torsion spring between them.
    for sign_:float in [-1.,1.]:
        var jaw:=basis*Basis(X,sign_*.123)
        k.box("linen_pin",centre+jaw.y*.011+_inward*(sign_*.008),
            Vector3(.012,.077,.009),jaw,.0012)
        k.box("linen_pin",centre-jaw.y*.021+_inward*(sign_*.0056),
            Vector3(.012,.012,.008),jaw)
    k.rod("zinc",centre-axis*.008,centre+axis*.008,.0052,8)
    k.box("iron",centre,Vector3(.003,.003,.031),basis)


func _fold(s:float,width:float,drop:float,u:float,v:float,kind:int) -> Vector3:
    var x:=(u-.5)*width
    var phase:=TAU*(u*(3.74+width)+.053*s)+.424*v
    var wave:=sin(phase)+.372*sin(phase*1.98+.479)
    var sag:=.038*sin(PI*u)*(1.-v*.33)
    var length:=drop*(1.+.037*cos(5.2*u+s)+.015*wave)
    if kind==2:
        # A torn sheet held by two surviving corners, with an uneven hem.
        length*=.89-.29*exp(-pow((u-.754)*14.,2.))+.058*sin(24.*u)
        length-=.065*exp(-pow((u-.222)*26.,2.))
    var hang:=-Y*(length*v+sag)
    hang+=_along*(minf(.018,width*.016)*wave*v+.031*x*v+.009*sin(u*6.+s)*v*v)
    hang+=_inward*(.019*wave*(.17+.83*sqrt(v))+.008*sin(u*32.-v*4.)*v)
    return _at(s+x)+hang


func _sheet(s:float,width:float,drop:float,m:String,kind:int) -> void:
    var strips:=maxi(17,ceili(24.*width))
    var top:=PackedVector3Array()
    var prev:=PackedVector3Array()
    for i in range(strips+1):
        var u:=float(i)/strips
        var column:=PackedVector3Array()
        for j in 10:
            var v:float=[.0,.07,.217,.43,.65,.841,.884,.921,.954,1.][j]
            var point:=_fold(s,width,drop,u,v,kind)
            column.append(point)
            if not j:top.append(point)
            if not i or not j:continue
            var fabric:=m
            if kind==1 and j in [6,8]:fabric="linen_thread" if m=="linen_blue" else "linen_stripe"
            if kind==2 and j==9 and i%7:fabric="linen_damp"
            if kind==0 and i in [3,4] and j in [4,5]:fabric="linen_bleach"
            _surface(fabric,prev[j-1],column[j-1],point,prev[j],_inward,fabric)
        if i>0:
            # Fold the top edge back over the line. The corners touch the
            # jaws while the fabric in between slips slightly under load.
            var a:=top[i-1]
            var d:=top[i]
            var ha:=a-_inward*.011+Y*.009
            var hd:=d-_inward*.011+Y*.009
            _surface(m,a,d,hd,ha,Y,m)
            _surface(m,ha,hd,hd-Y*.063-_inward*.004,ha-Y*.063-_inward*.004,
                -_inward,"linen_damp")
        if kind==2 and i%4==2:
            var tail:=column[-1]
            k.rod("linen_thread",tail,tail+_along*.006-Y*(.018+.016*sin(i*.713)),.0016,5)
        prev=column
    for sign_:float in [-1.,1.]:
        _peg(s+sign_*(.5*width-.012),sign_*.096+.057*sin(s*4.73))


func _stocking(s:float,hand:float) -> void:
    var c:=_at(s)
    var toe:=_along*hand
    var axis:=[Vector3(-.043,.0,.043),Vector3(-.046,-.024,.045),
        Vector3(-.038,-.049,.039),Vector3(-.044,-.137,.034),
        Vector3(-.037,-.235,.028),Vector3(-.045,-.271,.063),
        Vector3(-.036,-.311,.123),Vector3(.011,-.345,.162),
        Vector3(.089,-.392,.188),Vector3(.139,-.407,.176)]
    var prev:=PackedVector3Array()
    for i in axis.size():
        var row:Vector3=axis[i]
        var strip:=PackedVector3Array()
        for j in 6:
            var u:=j*.2
            var point:=c+toe*lerpf(row.x,row.z,u)+Y*(row.y+.003*sin(u*PI))
            point+=_inward*(.008*sin(u*TAU*1.39+i*.26)+.003*cos(i*2.7))
            strip.append(point)
            if not i or not j:continue
            var fabric:="linen_stocking"
            if i==1 or i==9:fabric="linen_brown"
            if i==2 or (i in [5,6] and j<=2):fabric="linen_russet"
            _surface(fabric,prev[j-1],strip[j-1],point,prev[j],_inward,fabric)
        prev=strip
    _peg(s,-.071*hand)


func _hanger(s:float) -> void:
    var c:=_at(s)
    var hook:=PackedVector3Array()
    for i in 12:
        var a:=lerpf(-1.892,2.586,i/11.)
        hook.append(c+_inward*.018*sin(a)+Y*(.022*cos(a)-.017))
    var joint:=c-Y*.091
    hook.append(joint)
    k.path("steel",hook,.0028,5)
    var left:=joint-_along*.207-Y*.077
    var right:=joint+_along*.207-Y*.093
    var wire:=PackedVector3Array([joint,joint-_along*.068-Y*.016,
        left,left-_along*.009-Y*.017,left+_along*.009-Y*.025,
        right-_along*.009-Y*.025,right+_along*.009-Y*.017,right,
        joint+_along*.068-Y*.024,joint])
    k.path("fork",wire,.0037,6)

