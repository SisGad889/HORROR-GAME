extends RefCounted
## Domestic interiors for Entrance 3. All fittings are built in the furniture
## frame (+Z towards the player), with the same footprints as the blockout.

const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const O:=Vector3.ZERO
const I:=Basis.IDENTITY

var k
var p:=O
var b:=I
var size:=O


func bake(kit) -> void:
    k=kit
    # Shared finishes keep surfaces mergeable across all four rooms.
    for spec:Array in [
        ["veneer","764631",.62,.0,"wood",1.14],
        ["edge","402822",.53,.0,"wood",1.36],
        ["birch","b89b72",.71,.0,"wood",1.22],
        ["paint","c6b995",.61,.045,"patina",1.71],
        ["wine","8b281e",.39,.11,"patina",2.32],
        ["china","e2d4b8",.36,.0,"ceramic",1.65],
        ["leaf","486152",.53,.08,"ceramic",1.38],
        ["honey","ac7a42",.49,.43,"brass",1.6],
        ["zinc","766c5c",.48,.46,"patina",1.74],
        ["pipe","603b26",.54,.48,"patina",1.2],
        ["iron","342f29",.59,.43,"patina",1.62],
        ["ebonite","211c19",.42,.09,"plain",1.44],
        ["shade","151211",.79,.0,"plain",1.81],
        ["linen","c4ae8c",.9,.0,"cloth",1.74],
        ["damask","745246",.79,.0,"cloth",1.69],
        ["velvet","535448",.84,.0,"cloth",1.34],
        ["welt","54382a",.64,.0,"leather",1.12],
        ["paper","c8b08b",.85,.0,"paper",1.4],
        ["ink","3f4240",.69,.0,"paper",1.26],
        ["light","ffdd9c",.4,.0,"glowing",1.],
        ["tube","8c9ea0",.43,.0,"glowing",1.],
        ["dial","805835",.54,.0,"plain",1.3]
    ]:
        k.finish("homes_"+spec[0],Color(spec[1]),spec[2],spec[3],spec[4],spec[5])
    k.finish("flatshade",Color("dfba7c"),.89,.0,"rosecloth",1.01)
    _paper("flat27")
    _kitchen()
    _paper("flat26")
    _parlor()
    _paper("flat30")
    _repair_shop()
    _paper("wrong")
    _reprise()
    k=null


func _key(m:String) -> String:
    if m=="rosecloth" or m=="wallpaper" or m=="rug" or m=="flatshade":return m
    return "homes_"+m


func _mount(id:String) -> void:
    var part:Dictionary=k.parts[id]
    p=part.p
    b=part.b
    size=part.s


func _frame(origin:Vector3,basis:=I) -> void:
    p=origin
    b=basis


func _box(m:String,c:Vector3,s:Vector3,r:=.0,rot:=I) -> void:
    k.box(_key(m),p+b*c,s,b*rot,r)


func _egg(m:String,c:Vector3,s:Vector3,rot:=I) -> void:
    k.ball(_key(m),p+b*c,s,b*rot)


func _pin(m:String,a:Vector3,d:Vector3,r:float,count:=10) -> void:
    k.rod(_key(m),p+b*a,p+b*d,r,count)


func _cone(m:String,a:Vector3,d:Vector3,r:float,r2:float,count:=14) -> void:
    k.taper(_key(m),p+b*a,p+b*d,r,r2,count)


func _wire(m:String,points:Array,r:float,sides:=7) -> void:
    var route:=PackedVector3Array()
    for v:Vector3 in points:route.append(p+b*v)
    k.path(_key(m),route,r,sides)


func _hoop(m:String,c:Vector3,n:Vector3,r:float,gauge:float,count:=18) -> void:
    k.ring(_key(m),p+b*c,b*n,r,gauge,count)


func _face(m:String,a:Vector3,d:Vector3,e:Vector3,f:Vector3,n:Vector3,back:=false) -> void:
    var name_:=_key(m)
    var normal:=b*n.normalized()
    var va:=p+b*a
    var vd:=p+b*d
    var ve:=p+b*e
    var vf:=p+b*f
    if not va.is_equal_approx(vd):k.tri(name_,va,vd,ve,normal)
    if not ve.is_equal_approx(vf):k.tri(name_,va,ve,vf,normal)
    if back:
        if not va.is_equal_approx(vd):k.tri(name_,va,vd,ve,-normal)
        if not ve.is_equal_approx(vf):k.tri(name_,va,ve,vf,-normal)


func _lathe(m:String,c:Vector3,profile:Array,segments:=20,rot:=I) -> void:
    # Each pair is radius, elevation. Double back for a hollow drinking rim.
    for i in segments:
        var a:=TAU*i/segments
        var d:=TAU*(i+1)/segments
        var radial:=X*cos(a)+Z*sin(a)
        var next:=X*cos(d)+Z*sin(d)
        for j in range(0,profile.size()-2,2):
            var radius:float=profile[j]
            var height:float=profile[j+1]
            var r:float=profile[j+2]
            var h:float=profile[j+3]
            var n:Vector3=(radial+next).normalized()*(h-height)-Y*(r-radius)
            _face(m,c+rot*(radial*radius+Y*height),c+rot*(next*radius+Y*height),
                c+rot*(next*r+Y*h),c+rot*(radial*r+Y*h),rot*n)


func _paper(room:String) -> void:
    # Leave the whole width of each opening untouched, including the two
    # different entrances to 27. Wall ornaments sit inside the room.
    var cell:Dictionary=k.plan.nodes[room]
    var center:Vector3=cell.p
    var spans:Vector2=cell.size*.5
    for axis:Vector3 in [X,-X,Z,-Z]:
        var side:=Y.cross(-axis)
        var extent:=absf(axis.x)*spans.x+absf(axis.z)*spans.y
        var half:=absf(side.x)*spans.x+absf(side.z)*spans.y
        _frame(center+axis*extent,Basis(side,Y,-axis))
        var gaps:Dictionary=k.plan.junctions[room]
        var opening:=.0
        if gaps.has(axis):
            var link:Dictionary=k.plan.links[gaps[axis]]
            opening=link.width*.5+.006
        var width:=half-opening
        for sign_:float in [-1.,1.]:
            var x:=sign_*(opening+width*.5)
            _box("wallpaper",Vector3(x,1.336,.006),Vector3(width,2.668,.008))
            _box("edge",Vector3(x,.049,.028),Vector3(width,.089,.033),.004)
            _box("veneer",Vector3(x,.101,.024),Vector3(width,.016,.026))
            _box("birch",Vector3(x,2.629,.032),Vector3(width,.046,.048),.005)
            if width<1.38:continue
            # A folded loose strip exposes the dull paper backing.
            var start:=Vector3(x+sign_*.214,2.51-.356*absf(axis.x),.012)
            var reach:=.16+.038*sign_+.076*absf(axis.z)
            var last:=start
            var past:=start+X*.167
            for i in range(1,7):
                var t:=float(i)/6.
                var corner:=start-Y*t*reach+Z*(.061*t*t)+X*(.023*t*t)
                var end:=corner+X*(.167-.052*t*t)+Y*.037*t+Z*.024*t
                _face("paper",last,past,end,corner,Z+Y*t*.29,true)
                last=corner
                past=end


func _legs(w:float,d:float,h:float,thick:float,m:String,splay:=.0) -> void:
    for sx:float in [-1.,1.]:
        for sz:float in [-1.,1.]:
            var foot:=Vector3(sx*(w+splay),.0,sz*(d+splay))
            var top:=Vector3(sx*w,h,sz*d)
            var along:=foot.direction_to(top)
            var right:=along.cross(Z).normalized()
            var leg:=Basis(right,along,right.cross(along))
            _box(m,foot.lerp(top,.5),Vector3(thick,foot.distance_to(top),thick),.004,leg)
            _box("edge",foot.lerp(top,.048),Vector3(thick+.005,.022,thick+.005),.003,leg)


func _case(w:float,d:float,lo:float,hi:float,m:String) -> void:
    _box("edge",Y*(hi+lo)*.5-Z*(d*.5-.021),Vector3(w-.036,hi-lo,.032))
    for sx:float in [-1.,1.]:
        _box(m,Vector3(sx*(w*.5-.019),(hi+lo)*.5,0),Vector3(.034,hi-lo,d-.013),.004)
    for level:float in [lo,hi]:
        _box(m,Y*level,Vector3(w,.037,d),.005)


func _doors(w:float,d:float,lo:float,hi:float,m:String,knob:=true) -> void:
    for sign_:float in [-1.,1.]:
        var pos:=Vector3(sign_*w*.25,(hi+lo)*.5,d*.5-.013)
        var panel:=Vector3(w*.5-.008,hi-lo-.008,.026)
        _box(m,pos,panel,.005)
        _box("edge",pos+Z*.014,panel-Vector3(.075,.104,.021))
        _box(m,pos+Z*.018,panel-Vector3(.088,.117,.019),.003)
        for h:float in [.096,hi-lo-.096]:
            var bolt:=Vector3(sign_*(w*.5-.017),lo+h,d*.5+.002)
            _pin("honey",bolt-Y*.027,bolt+Y*.027,.006,8)
        if knob:
            var grip:=Vector3(sign_*.044,(lo+hi)*.5,d*.5)
            _pin("honey",grip,grip+Z*.022,.011)
            _egg("honey",grip+Z*.024,Vector3(.036,.039,.028))


func _jar(c:Vector3,h:float,r:float,m:String,lid:String) -> void:
    _lathe(m,c,[.0,.0,r*.86,.0,r,h*.06,r,h*.83,r*.82,h*.9,r*.82,h*.953],14)
    _pin(lid,c+Y*h*.936,c+Y*h,r*.898,16)
    _pin("paper",c+Y*h*.31,c+Y*h*.646,r+.0008,15)
    _box("ink",c+Vector3(0,h*.519,r+.001),Vector3(r*.61,.003,.001))
    _box("ink",c+Vector3(0,h*.457,r+.001),Vector3(r*.49,.002,.001))


func _cup(c:Vector3,rot:=I,full:=true) -> void:
    _lathe("china",c,[.0,.0,.042,.0,.074,.009,.074,.012,.034,.005,.0,.005],18,rot)
    _lathe("china",c,[.0,.006,.029,.006,.031,.013,.041,.046,.046,.083,
        .043,.083,.039,.046,.027,.014,.0,.014],20,rot)
    _lathe("honey",c,[.04575,.079,.0465,.082],18,rot)
    if full:_pin("edge",c+rot*Y*.055,c+rot*Y*.063,.0403,18)
    var handle:Array=[]
    for i in 13:
        var a:=lerpf(-1.81,1.75,i/12.)
        handle.append(c+rot*Vector3(.042+.024*cos(a),.048+.025*sin(a),.0))
    _wire("china",handle,.0049)
    for phi:float in [.0,1.38,3.35]:
        var motif:=rot*Basis(Y,phi)*Basis(X,.145)
        var stem:=c+rot*Basis(Y,phi)*Vector3(0,.053,.0418)
        for i in 5:
            var petal:=motif*Basis(Z,i*TAU/5.)
            _box("wine",stem+petal*Y*.0059,Vector3(.0046,.0078,.0014),0.,petal)
        _box("leaf",stem+motif*Vector3(.007,-.009,.0),Vector3(.006,.011,.0015),0.,motif*Basis(Z,-.67))


func _kettle(c:Vector3,rot:=I) -> void:
    _lathe("wine",c,[.0,.0,.077,.0,.095,.013,.099,.063,.089,.099,
        .074,.114,.05,.118,.049,.122],26,rot)
    _hoop("ebonite",c+rot*Y*.006,rot*Y,.087,.004)
    _hoop("iron",c+rot*Y*.122,rot*Y,.051,.0035)
    _lathe("wine",c,[.055,.122,.054,.126,.019,.136,.0,.136],22,rot)
    _pin("ebonite",c+rot*Y*.133,c+rot*Y*.147,.016,12)
    var tip:=c+rot*Vector3(.154,.127,.032)
    var neck:=c+rot*Vector3(.128,.084,.013)
    var axis:=neck.direction_to(tip)
    _cone("wine",c+rot*Vector3(.084,.048,.0),neck,.029,.02)
    _cone("wine",neck,tip,.02,.015)
    _hoop("zinc",tip,axis,.015,.0018,12)
    _pin("shade",tip,tip+axis*.001,.013,12)
    var grip:Array=[]
    for i in 17:
        var a:=i*PI/16.
        grip.append(c+rot*Vector3(cos(a)*.078,.104+.106*sin(a),-.021*sin(a)))
    _wire("ebonite",grip,.009,9)
    for s:float in [-1.,1.]:
        var hinge:=c+rot*Vector3(.078*s,.102,.0)
        _box("iron",hinge,Vector3(.016,.03,.021),.003,rot)
        _pin("zinc",hinge,hinge+rot*Z*.014,.005,8)


func _skirt_corner(c:Vector3,normal:Vector3,tangent:Vector3,t:float,v:float,drop:float) -> Vector3:
    var fold:=sin(t*39.)+.37*sin(t*81.+.43)
    var hem:=drop+.094*pow(absf(t),8.)+.013*cos(t*13.)
    return c+normal*(.004+v*(.049+.021*fold)+.016*sin(v*PI))+tangent*t*.032*v-Y*v*hem


func _cloth(w:float,d:float,h:float,drop:float) -> void:
    _box("rosecloth",Y*(h-.002),Vector3(w+.009,.006,d+.009),.002)
    for n:Vector3 in [X,-X,Z,-Z]:
        var tangent:=Y.cross(n)
        var extent:float=(w*absf(tangent.x)+d*absf(tangent.z))*.5
        var mid:=Y*h+n*(w*absf(n.x)+d*absf(n.z))*.5
        var count:=ceili(extent*62.)
        for i in count:
            var u1:=2.*i/count-1.
            var u2:=2.*(i+1)/count-1.
            for j in 4:
                var a:=_skirt_corner(mid+tangent*u1*extent,n,tangent,u1,j*.25,drop)
                var q:=_skirt_corner(mid+tangent*u2*extent,n,tangent,u2,j*.25,drop)
                var r:=_skirt_corner(mid+tangent*u2*extent,n,tangent,u2,(j+1)*.25,drop)
                var s:=_skirt_corner(mid+tangent*u1*extent,n,tangent,u1,(j+1)*.25,drop)
                var normal:=(s-a).cross(q-a)
                _face("rosecloth",a,q,r,s,normal,true)
        var corner:=mid+tangent*extent
        for j in 4:
            var u:=j*.25
            var v:=(j+1)*.25
            _face("rosecloth",_skirt_corner(corner,n,tangent,1.,u,drop),
                _skirt_corner(corner,tangent,-n,-1.,u,drop),_skirt_corner(corner,tangent,-n,-1.,v,drop),
                _skirt_corner(corner,n,tangent,1.,v,drop),n+tangent,true)


func _drape(m:String,center:Vector3,w:float,h:float,depth:float,n:int,pull:=.0) -> void:
    var prev:=PackedVector3Array()
    for i in range(n*8+1):
        var u:=i/(n*8.)
        var x:=w*(u-.5)
        var wave:=TAU*n*u
        var strip:=PackedVector3Array()
        for j in 9:
            var v:=j*.125
            var phi:=wave+.48*v*sin(5.*u)+.17*v*v
            var tuck:=sin(v*PI*.841)*pull
            var width:=x*(1.+.027*v-.4*absf(tuck))
            var hem:=(.023*sin(13.*u)+.011*cos(phi))*.04*h*v*12.
            var pos:=center+X*(width+w*tuck*.24)+Y*(-h*v+hem)+Z*depth*(
                (.8+.28*v)*cos(phi)+.23*sin(phi*2.)+.5*sin(u*PI)*v)
            strip.append(pos)
            if i>0 and j>0:
                var normal:=(prev[j]-prev[j-1]).cross(pos-prev[j])
                _face(m,prev[j-1],strip[j-1],pos,prev[j],normal,true)
                if m=="linen" and n==3 and i in [3,5,21]:
                    _pin("wine",strip[j-1],pos,.002,5)
        prev=strip


func _shade(c:Vector3,crooked:bool) -> void:
    # Pleated printed shade, sloping silk ribs and individual loose fringe.
    var top:=Vector3(c.x+(.25 if crooked else .0),2.659,c.z-.029)
    _pin("ebonite",top-Y*.044,top+Y*.018,.059,16)
    _wire("ebonite",[top-Y*.041,c+Vector3(.0,.267,.0),c+Y*.084],.0058)
    _pin("honey",c+Y*.058,c+Y*.183,.03,14)
    _pin("ebonite",c+Y*.031,c+Y*.096,.022,14)
    _egg("light",c,Vector3(.069,.093,.069))
    var lean:=Basis(Z,.192 if crooked else -.025)
    var tiers:=[Vector2(.058,.171),Vector2(.149,.154),Vector2(.218,.091),
        Vector2(.258,.009),Vector2(.279,-.089),Vector2(.284,-.126)]
    for i in 72:
        var a:=TAU*i/72.
        var d:=TAU*(i+1)/72.
        var n:=X*cos(a)+Z*sin(a)
        var next:=X*cos(d)+Z*sin(d)
        var crease:=.0039 if i%2==0 else -.0039
        var rib:Array=[]
        for j in tiers.size():
            var atop:Vector2=tiers[j]
            rib.append(c+lean*(n*(atop.x+.006)+Y*atop.y))
            if j==0:continue
            var low:Vector2=tiers[j-1]
            var normal:=(n+next).normalized()*(low.y-atop.y)+Y*(atop.x-low.x)
            _face("flatshade",c+lean*(n*(low.x+crease)+Y*low.y),
                c+lean*(next*(low.x-crease)+Y*low.y),
                c+lean*(next*(atop.x-crease)+Y*atop.y),
                c+lean*(n*(atop.x+crease)+Y*atop.y),lean*normal,true)
        if i%6==0:_wire("honey",rib,.0033)
        var edge:=c+lean*(n*.284-Y*.126)
        _pin("linen",edge,edge+lean*(n*.004-Y*(.046+.016*absf(sin(i*1.63)))),.0032,5)
    for j in [0,4,5]:
        var rim:Vector2=tiers[j]
        _hoop("honey",c+lean*Y*rim.y,lean*Y,rim.x,.005,32)


func _flange(c:Vector3,outer:float) -> void:
    _pin("pipe",c-X*.024,c+X*.024,outer,22)
    _pin("iron",c-X*.004,c+X*.004,outer+.002,22)
    for i in 8:
        var v:=c+(Y*cos(TAU*i/8.)+Z*sin(TAU*i/8.))*outer*.849
        _pin("iron",v-X*.043,v+X*.034,.012,6)


func _heating(w:float,y:float) -> void:
    var a:=Vector3(-w*.5,y,.193)
    var d:=Vector3(w*.5,y,.193)
    _pin("pipe",a,d,.113,24)
    for t:float in [.19,.787]:
        var c:=a.lerp(d,t)
        _flange(c,.162)
        _box("iron",c-X*.137-Y*.146-Z*.032,Vector3(.048,.03,.337),.004)
        _box("zinc",c-X*.137-Y*.157-Z*.153,Vector3(.079,.193,.038),.004)
        _hoop("iron",c-X*.137,X,.119,.009,18)
    var wire:Array=[]
    for i in 13:
        var u:=i/12.
        wire.append(a.lerp(d,u)+Y*(.171-.082*sin(u*TAU*.5))+Z*.118)
    _wire("ebonite",wire,.005)


func _stove() -> void:
    _mount("Stove")
    _legs(.309,.273,.115,.063,"iron")
    _box("paint",Y*.482,Vector3(.779,.81,.691),.018)
    _box("iron",Y*.831,Vector3(.79,.016,.699),.005)
    _box("paint",Y*.864,Vector3(.79,.057,.718),.013)
    _box("paint",Y*.95-Z*.331,Vector3(.786,.186,.035),.012)
    _box("iron",Y*.969-Z*.31,Vector3(.678,.011,.008))
    for ix:float in [-1.,1.]:
        for iz:float in [-1.,1.]:
            var hub:=Vector3(ix*.155,.891,iz*.144)
            _pin("iron",hub,hub+Y*.015,.081,16)
            _pin("ebonite",hub+Y*.009,hub+Y*.021,.053,16)
            _hoop("iron",hub+Y*.029,Y,.093,.006)
            for n:Vector3 in [X,-X,Z,-Z]:
                var c:=hub+n*.078+Y*.032
                _box("iron",c,Vector3(.072,.019,.012),0.,Basis(Y,PI*.5 if n.z else .0))
    _kettle(Vector3(-.155,.932,.144))
    _box("paint",Y*.777+Z*.348,Vector3(.773,.104,.028),.008)
    for i in 5:
        var c:=Vector3((i-2)*.139,.777,.359)
        _pin("zinc",c,c+Z*.012,.039,14)
        _pin("ebonite",c+Z*.006,c+Z*.043,.029,14)
        var twist:=Basis(Z,-.72 if i==0 else .0)
        _box("iron",c+Z*.048,Vector3(.015,.056,.016),.002,twist)
        _box("china",c+Z*.057+twist*Y*.019,Vector3(.004,.008,.002),.0,twist)
    _box("iron",Y*.461+Z*.345,Vector3(.735,.503,.023),.012)
    _box("paint",Y*.461+Z*.36,Vector3(.712,.481,.025),.012)
    _box("ebonite",Y*.461+Z*.373,Vector3(.608,.325,.013),.006)
    _box("shade",Y*.461+Z*.381,Vector3(.563,.281,.005))
    for i in 5:
        _box("iron",Vector3(.0,.376+.025*i,.385),Vector3(.526,.006,.003))
    _box("paint",Y*.146+Z*.346,Vector3(.744,.109,.034),.006)
    for i in 19:_box("shade",Vector3((i-9)*.031,.15,.365),Vector3(.021,.004,.002))
    _wire("ebonite",[Vector3(-.298,.667,.368),Vector3(-.298,.667,.413),
        Vector3(-.264,.667,.428),Vector3(.264,.667,.428),
        Vector3(.298,.667,.413),Vector3(.298,.667,.368)],.013,10)
    _drape("linen",Vector3(.173,.684,.446),.196,.482,.008,3)
    _box("linen",Vector3(.173,.684,.421),Vector3(.196,.007,.055))
    # The gas line climbs from the rear of the stove to a shut-off tap.
    _wire("zinc",[Vector3(-.327,.51,-.338),Vector3(-.466,.51,-.476),
        Vector3(-.466,.69,-.545),Vector3(-.466,1.43,-.545)],.018)
    _pin("honey",Vector3(-.466,1.21,-.545),Vector3(-.466,1.29,-.545),.027,12)
    _box("wine",Vector3(-.466,1.244,-.514),Vector3(.122,.016,.023),.004,Basis(Z,-.37))


func _tea() -> void:
    _mount("KitchenTable")
    _legs(.548,.369,.794,.066,"birch")
    _box("veneer",Y*.723,Vector3(1.162,.126,.779),.008)
    _box("birch",Y*.787,Vector3(1.32,.044,.94),.007)
    _cloth(1.32,.94,.812,.251)
    _cup(Vector3(-.346,.814,.195),Basis(Y,.37))
    _cup(Vector3(.284,.814,-.197),Basis(Y,2.77))
    var c:=Vector3(.031,.815,-.053)
    _lathe("china",c,[.039,.0,.064,.017,.067,.067,.056,.082,
        .059,.09,.024,.105,.0,.105],18)
    _hoop("honey",c+Y*.084,Y,.057,.002,16)
    _egg("china",c+Y*.114,Vector3(.024,.022,.024))
    _jar(Vector3(.397,.813,.191),.148,.058,"wine","honey")
    _pin("china",Vector3(-.127,.814,.213),Vector3(-.127,.823,.213),.081,18)
    for i in 3:
        _pin("birch",Vector3(-.122,.823+.009*i,.215),Vector3(-.122,.832+.009*i,.215),.036,12)
    _pin("zinc",Vector3(.14,.82,.078),Vector3(.095,.82,.194),.003,7)
    _egg("zinc",Vector3(.091,.818,.196),Vector3(.022,.007,.036),Basis(Y,-.46))
    _box("paper",Vector3(-.401,.816,-.241),Vector3(.253,.005,.149),.001,Basis(Y,.12))
    # A shallow basin, two potatoes and a spare cloth under the table.
    c=Vector3(.303,.002,-.081)
    _lathe("paint",c,[.0,.0,.118,0.,.157,.112,.15,.112,.114,.009,.0,.009])
    _hoop("iron",c+Y*.112,Y,.156,.005)
    for i in 3:
        _egg("birch",c+Vector3(-.044+.043*i,.05,.067*cos(i*2.7)),Vector3(.079,.088,.091))
    _box("damask",Vector3(.344,.135,-.083),Vector3(.159,.033,.234),.012,Basis(Y,-.16))
    _mount("Stool")
    var tilt:=Basis(Y,-.107)
    b=b*tilt
    _legs(.124,.124,.415,.041,"paint",.021)
    for sign_:float in [-1.,1.]:
        _box("birch",Vector3(sign_*.139,.173,.0),Vector3(.029,.044,.284),.003)
        _box("birch",Vector3(.0,.138,sign_*.139),Vector3(.282,.037,.03),.003)
    _box("paint",Y*.428,Vector3(.363,.044,.363),.009)
    for sx:float in [-1.,1.]:
        for sz:float in [-1.,1.]:
            var tip:=Vector3(sx*.126,.449,sz*.126)
            _pin("iron",tip,tip+Y*.002,.004,6)


func _saucepans() -> void:
    _box("birch",Vector3(.0,1.435,.156),Vector3(1.38,.034,.276),.004)
    for sx:float in [-1.,1.]:
        var x:=sx*.543
        _box("iron",Vector3(x,1.344,.035),Vector3(.025,.182,.027),.002)
        _pin("iron",Vector3(x,1.26,.051),Vector3(x,1.422,.235),.008)
    for i in 5:
        _jar(Vector3(-.532+i*.206,1.453,.138),.167+.039*sin(i*1.93),.076,
            ["leaf","wine","paint","china","paint"][i],"iron")
    var c:=Vector3(.526,1.453,.17)
    _lathe("leaf",c,[.054,.0,.054,.148,.029,.193,.018,.203,.018,.252],14)
    _pin("birch",c+Y*.248,c+Y*.28,.016,10)
    c=Vector3(.36,1.12,.12)
    var tilt:=Basis(X,PI*.5)
    _lathe("zinc",c,[.0,.0,.111,.0,.128,.021,.141,.064,.136,.065,
        .12,.022,.102,.008,.0,.008],22,tilt)
    _pin("edge",c+Y*.109,c+Y*.251,.017,12)
    _hoop("iron",c+Y*.264,Z,.014,.0031,12)
    _wire("iron",[c+Y*.301,c+Y*.27,c+Y*.266+Z*.012,c+Y*.283+Z*.016],.0035)
    for i in 3:
        var cutlery:=Vector3(-.159+i*.08,1.39,.153)
        _pin("iron",cutlery+Y*.033,cutlery-Y*.153,.005,7)
        _egg("zinc",cutlery-Y*.162,Vector3(.046,.063,.014))


func _wardrobe(m:String,echoed:=false) -> void:
    var w:=size.x
    var d:=size.z
    var h:=size.y
    _box("edge",Y*.05,Vector3(w-.07,.084,d-.081),.007)
    _case(w,d,.098,h-.035,m)
    _box("edge",Y*(h-.012),Vector3(w,.024,d),.005)
    _doors(w-.067,d,.108,.809,m)
    if echoed:
        _doors(w-.059,d,.816,h-.056,m)
        _box("edge",Vector3(.0,1.362,d*.5+.011),Vector3(.013,1.025,.01))
        _box("iron",Vector3(.0,1.378,d*.5+.019),Vector3(.169,.047,.015),.005,Basis(Z,-.13))
        for sign_:float in [-1.,1.]:
            _pin("zinc",Vector3(.061*sign_,1.371,d*.5+.018),Vector3(.061*sign_,1.371,d*.5+.031),.005,6)
        return
    for level:float in [.833,1.226,1.609]:
        _box("birch",Y*level,Vector3(w-.051,.027,d-.006),.004)
    for i in 4:
        var c:=Vector3(-.483+.278*i,.849,.126)
        for j in 3+i:
            _cone("china",c+Y*.012*j,c+Y*(.013+.012*j),.089,.117,14)
    for i in 6:
        _jar(Vector3(-.557+i*.222,1.241,.204),.197+.048*cos(i*.83),.086,
            ["wine","zinc","leaf","paint","paper","leaf"][i],"iron")
    _box("paper",Vector3(-.413,1.763,.137),Vector3(.349,.263,.289),.012)
    _box("paint",Vector3(-.408,1.894,.138),Vector3(.372,.048,.3),.005)
    _jar(Vector3(.194,1.625,.138),.215,.13,"paint","leaf")
    _jar(Vector3(.479,1.625,.138),.181,.103,"wine","honey")


func _kitchen() -> void:
    _stove()
    _tea()
    _mount("Cabinet")
    _wardrobe("paint")
    var wall:Rect2=k.plan.nodes["flat27"].rect
    _frame(Vector3(wall.get_center().x,.0,wall.position.y))
    _heating(wall.size.x,1.92)
    _frame(Vector3(30.302,.0,wall.position.y))
    _saucepans()
    _frame(O)
    _shade(Vector3(31.46,1.99,-6.21),false)
    # A curtain normally drawn over the washing line hides plain masonry.
    _frame(Vector3(31.492,.0,wall.end.y),Basis(Y,PI))
    _pin("zinc",Vector3(-1.178,2.214,.157),Vector3(1.178,2.214,.157),.015)
    for sx:float in [-1.,1.]:
        var x:=sx*1.107
        _pin("iron",Vector3(x,2.216,.014),Vector3(x,2.216,.151),.018)
        _egg("birch",Vector3(x*1.067,2.214,.157),Vector3(.074,.057,.057))
        for i in 8:
            var u:=i/7.
            _hoop("honey",Vector3(sx*(.21+u*.851),2.203,.157),X,.025,.003,10)
        _drape("linen",Vector3(sx*.63,2.18,.157),.927,1.817,.041,8,sx*.62)
    _drape("rosecloth",Vector3(.0,2.222,.219),2.19,.257,.027,13)
    _box("edge",Vector3(.0,1.38,.046),Vector3(1.785,.086,.038),.006)
    for i in 5:
        var hook:=Vector3(-.29+.168*i,1.381,.064)
        _wire("honey",[hook,hook+Z*.05-Y*.012,hook+Z*.063+Y*.014],.009)
    _drape("damask",Vector3(.043,1.394,.129),.183,.714,.032,4)
    _frame(Vector3(32.337,.0,-3.695))
    _box("rug",O+Y*.009,Vector3(1.142,.014,.774),.002,Basis(Y,.042))


func _socket(c:Vector3) -> void:
    _box("paint",c+Z*.02,Vector3(.088,.09,.04),.009)
    _pin("ebonite",c+Z*.041,c+Z*.083,.028,13)
    _pin("ebonite",c+Z*.078,c+Z*.102,.011,9)


func _carpet(c:Vector3,width:float,height:float) -> void:
    _box("rug",c,Vector3(width,height,.018),.005)
    for sign_:float in [-1.,1.]:
        _box("damask",c+X*sign_*(width*.5-.026)+Z*.012,Vector3(.021,height,.009))
        _box("welt",c+Y*sign_*(height*.5-.023)+Z*.013,Vector3(width,.015,.008))
    for i in 59:
        var stitch:=c+X*((i/58.-.5)*(width-.026))-Y*height*.5
        _pin("linen",stitch,stitch+Vector3(.009*sin(i*3.1),-.045-.019*sin(i*1.037),.005),.0032,5)
    for i in 7:
        var tack:=c+X*((i/6.-.5)*(width-.06))+Y*(height*.5-.023)
        _pin("honey",tack+Z*.011,tack+Z*.021,.006,7)


func _dial(c:Vector3,w:float,h:float) -> void:
    _box("iron",c,Vector3(w,h,.031),.008)
    _box("dial",c+Z*.018,Vector3(w-.027,h-.024,.008))
    for i in 40:
        var tick:=c+X*(w-.055)*(i/39.-.5)+Z*.024
        _box("paper",tick,Vector3(.002,.017 if i%5 else .031,.001))
    _box("wine",c+X*.063+Z*.026,Vector3(.006,h-.031,.003))
    _box("honey",c-Y*.024+Z*.024,Vector3(w-.05,.002,.001))


func _radio() -> void:
    _mount("Radiogram")
    _legs(.548,.242,.309,.074,"edge",.04)
    _case(1.34,.695,.309,1.255,"veneer")
    _box("edge",Vector3(.0,.756,.285),Vector3(1.273,.833,.077),.011)
    _box("velvet",Vector3(.0,.644,.327),Vector3(1.213,.544,.019),.004)
    for i in 29:
        var x:=(i-14)*.041
        _box("birch",Vector3(x,.644,.341),Vector3(.011,.541,.01),.003)
    _box("honey",Vector3(.0,.936,.331),Vector3(1.215,.018,.02),.004)
    _box("ebonite",Vector3(.0,1.056,.325),Vector3(1.236,.195,.037),.006)
    _dial(Vector3(.0,1.089,.341),.747,.114)
    for sx:float in [-1.,1.]:
        var knob:=Vector3(sx*.488,1.056,.352)
        _pin("honey",knob,knob+Z*.014,.068,20)
        _cone("ebonite",knob+Z*.011,knob+Z*.054,.063,.055,20)
        _pin("honey",knob+Z*.054,knob+Z*.057,.034,18)
        _box("china",knob+Z*.058+Y*.044,Vector3(.003,.018,.002))
    for i in 8:_box("china",Vector3((i-3.5)*.064,.991,.36),Vector3(.057,.037,.057),.004)
    _box("veneer",Vector3(.0,1.261,.0),Vector3(1.331,.037,.69),.006)
    # Vinyl in a split paper sleeve under the gramophone lid.
    var sleeve:=Vector3(-.297,1.283,.051)
    _box("paper",sleeve,Vector3(.318,.006,.314),0.,Basis(Y,-.19))
    _pin("ebonite",sleeve+X*.069,sleeve+X*.069+Y*.006,.151,28)
    _pin("wine",sleeve+X*.069+Y*.006,sleeve+X*.069+Y*.008,.047,16)
    _pin("paper",sleeve+X*.069+Y*.008,sleeve+X*.069+Y*.01,.005,7)
    for i in 4:
        _hoop("iron",sleeve+X*.069+Y*.006,Y,.071+.018*i,.00079,28)
    _frame(Vector3(36.27,1.28,-22.72),Basis(Y,PI*.5+.11))
    _cone("iron",O,Y*.026,.126,.118,20)
    _cone("honey",Y*.026,Y*.061,.081,.034)
    _pin("honey",Y*.054,Y*.353,.012,12)
    _pin("ebonite",Y*.07,Y*.121,.018)
    _pin("honey",Y*.326-X*.147,Y*.326+X*.147,.009)
    _egg("light",Y*.315,Vector3(.096,.056,.056))
    # Green pressed-glass shade. Open below so the light washes the wood.
    var mid:=Y*.317
    for i in 16:
        var a:=lerpf(-1.88,1.88,i/16.)
        var d:=lerpf(-1.88,1.88,(i+1)/16.)
        var l:=mid+Y*.094*cos(a)+Z*.118*sin(a)
        var r:=mid+Y*.094*cos(d)+Z*.118*sin(d)
        _face("leaf",l-X*.158,l+X*.158,r+X*.158,r-X*.158,(l+r)*.5-mid,true)
        for sx:float in [-1.,1.]:
            var edge:=X*sx*.158
            _face("leaf",mid+edge,mid+edge,l+edge,r+edge,X*sx,true)
    _wire("honey",[Vector3(.137,.331,.017),Vector3(.145,.271,.017),
        Vector3(.144,.208,.016)],.0025)
    _egg("honey",Vector3(.144,.203,.016),Vector3(.011,.021,.011))
    _frame(Vector3(35.57,.0,-22.3),Basis(Y,PI*.5))
    _socket(Vector3(.909,.411,.013))
    _wire("ebonite",[Vector3(.418,1.292,.701),Vector3(.381,1.288,.356),
        Vector3(.392,1.199,.263),Vector3(.506,.467,.137),Vector3(.654,.228,.088),
        Vector3(.807,.217,.092),Vector3(.909,.361,.114),Vector3(.909,.411,.114)],.0052)


func _pad_point(u:float,v:float,s:Vector3,tufts:int,side:float) -> Vector3:
    var x:=u*(1.-.065*pow(absf(v),8.))
    var z:=v*(1.-.085*pow(absf(u),8.))
    var crown:=pow(maxf(.0,(1.-pow(u,6.))*(1.-pow(v,6.))),.31)
    var stitch:=.0
    for i in tufts:
        var dx:=u-(2.*i+1.)/tufts+1.
        stitch+=.394*exp(-82.*dx*dx-34.*v*v)
    var wrinkles:=.019*sin(u*39.+v*8.)*absf(v)*absf(v)
    var y:=side*(.161+crown*(.839-stitch+wrinkles))
    return Vector3(x,y,z)*s*.5


func _cushion(c:Vector3,s:Vector3,m:String,tufts:int,rot:=I) -> void:
    var nx:=maxi(16,tufts*8)
    var nz:=12
    for sign_:float in [-1.,1.]:
        var prev:=PackedVector3Array()
        for i in range(nx+1):
            var strip:=PackedVector3Array()
            var u:=2.*i/nx-1.
            for j in range(nz+1):
                var v:=2.*j/nz-1.
                var point:=c+rot*_pad_point(u,v,s,tufts,sign_)
                strip.append(point)
                if i>0 and j>0:
                    var normal:=(prev[j]-prev[j-1]).cross(point-prev[j])*sign_
                    _face(m,prev[j-1],strip[j-1],point,prev[j],normal)
            prev=strip
    for direction:Vector3 in [X,-X,Z,-Z]:
        var count:=nz if absf(direction.x)>.5 else nx
        var line:Array=[]
        var last:=O
        var hem:=rot*Y*(s.y*.161)
        for i in range(count+1):
            var q:=direction+Y.cross(direction)*(2.*i/count-1.)
            var point:=c+rot*_pad_point(q.x,q.z,s,tufts,1.)
            if i>0:_face(m,last,point,point-hem,last-hem,rot*direction)
            last=point
            line.append(point)
        _wire("welt",line,.004,5)
    for i in tufts:
        var button:=c+rot*_pad_point((2.*i+1.)/tufts-1.,.0,s,tufts,1.)
        _pin("welt",button-rot*Y*.003,button+rot*Y*.005,.015,8)


func _sofa() -> void:
    _mount("Couch")
    _legs(.973,.393,.215,.079,"edge",.027)
    _box("veneer",Y*.234,Vector3(2.208,.214,.977),.016)
    _box("edge",Y*.15+Z*.485,Vector3(2.196,.037,.016),.005)
    _box("velvet",Y*.69-Z*.466,Vector3(2.073,.821,.11),.034)
    for sign_:float in [-1.,1.]:
        _cushion(Vector3(sign_*.463,.425,.113),Vector3(.929,.197,.788),"velvet",0)
        _cushion(Vector3(sign_*.463,.785,-.318),Vector3(.931,.231,.651),"velvet",3,Basis(X,1.401))
        _box("velvet",Vector3(sign_*1.026,.452,.011),Vector3(.185,.477,.924),.068)
        _box("veneer",Vector3(sign_*1.026,.689,-.009),Vector3(.203,.045,.953),.019)
    _cushion(Vector3(-.509,.614,.056),Vector3(.499,.252,.411),"damask",1,Basis(Y,.381)*Basis(Z,.106))
    _box("rug",Vector3(.526,.521,.18),Vector3(.456,.051,.618),.019)
    _drape("rug",Vector3(.526,.544,.51),.453,.411,.018,4)
    _box("paper",Vector3(.043,.534,.211),Vector3(.181,.032,.234),.003,Basis(Y,-.352))
    _box("ink",Vector3(.043,.553,.211),Vector3(.188,.007,.239),.001,Basis(Y,-.352))
    _box("paper",Vector3(.043,.557,.175),Vector3(.128,.002,.033),0.,Basis(Y,-.352))


func _telephone() -> void:
    _box("ebonite",Vector3(.0,1.384,.088),Vector3(.255,.292,.118),.034)
    _pin("iron",Vector3(.0,1.341,.143),Vector3(.0,1.341,.167),.094,26)
    _pin("paint",Vector3(.0,1.341,.167),Vector3(.0,1.341,.179),.079,26)
    for i in 10:
        var a:=.52+i*.503
        var c:=Vector3(.0,1.341,.177)+Vector3(cos(a),sin(a),.0)*.061
        _pin("ebonite",c,c+Z*.004,.011,9)
    _pin("paper",Vector3(.0,1.341,.178),Vector3(.0,1.341,.182),.036,12)
    var receiver:=[Vector3(-.159,1.472,.142),Vector3(-.11,1.515,.172),
        Vector3(.11,1.515,.172),Vector3(.159,1.472,.142)]
    _wire("ebonite",receiver,.029,12)
    for sign_:float in [-1.,1.]:
        var c:=Vector3(sign_*.164,1.472,.153)
        _cone("ebonite",c,c-Z*.054,.038,.053,16)
        _pin("iron",c-Z*.055,c-Z*.069,.053,16)
    var cable:Array=[]
    for i in 121:
        var t:=i/120.
        var pos:=Vector3(-.164+.126*t,1.461-.216*t-.53*4.*t*(1.-t),.115)
        pos+=.011*(X*cos(t*TAU*20.)+Z*sin(t*TAU*20.))
        cable.append(pos)
    _wire("ebonite",cable,.0039,5)
    _wire("paper",[Vector3(.0,1.267,.034),Vector3(.0,.131,.03),Vector3(.819,.131,.03)],.004)


func _portrait(c:Vector3,w:float,h:float,tilt:float) -> void:
    var rot:=Basis(Z,tilt)
    _box("edge",c,Vector3(w,h,.031),.005,rot)
    _box("honey",c+Z*.017,Vector3(w-.033,h-.033,.008),.002,rot)
    _box("paper",c+Z*.024,Vector3(w-.046,h-.046,.007),0.,rot)
    _box("ink",c+Z*.029,Vector3(w*.676,h*.727,.005),0.,rot)
    # Faded sepia silhouettes. Variation comes from frame proportions.
    _egg("dial",c+Z*.032+rot*Y*h*.105,Vector3(w*.287,h*.279,.004),rot)
    _egg("edge",c+Z*.033-rot*Y*h*.18,Vector3(w*.551,h*.305,.005),rot)
    _box("paper",c+Z*.038-rot*Y*h*.083,Vector3(w*.089,h*.064,.002),0.,rot)


func _parlor() -> void:
    _radio()
    _sofa()
    var wall:Rect2=k.plan.nodes["flat26"].rect
    _frame(Vector3(wall.end.x,.0,-22.04),Basis(Y,-PI*.5))
    _carpet(Vector3(.0,1.497,.033),2.71,1.73)
    _frame(Vector3(38.,.0,wall.position.y))
    _portrait(Vector3(-.456,1.741,.044),.323,.418,-.044)
    _portrait(Vector3(-.066,1.697,.044),.269,.346,.071)
    _portrait(Vector3(.278,1.816,.044),.249,.306,.0)
    _portrait(Vector3(.529,1.489,.044),.222,.281,-.119)
    _box("veneer",Vector3(.0,1.129,.134),Vector3(1.256,.029,.212),.006)
    for sign_:float in [-1.,1.]:
        _pin("iron",Vector3(sign_*.47,.968,.022),Vector3(sign_*.47,1.116,.201),.009)
    for i in 9:
        var h:=.139+.066*absf(cos(i*1.14))
        var c:=Vector3(-.452+i*.048,1.145+h*.5,.129)
        _box(["wine","velvet","edge","ink"][i%4],c,Vector3(.043,h,.148),.003)
        _box("paper",c+Z*.074+Y*h*.206,Vector3(.039,.017,.002))
    _jar(Vector3(.39,1.145,.128),.174,.062,"leaf","zinc")
    _frame(Vector3(36.637,.0,wall.end.y),Basis(Y,PI))
    _telephone()
    _frame(Vector3(38.08,.009,-21.89),Basis(Y,.052))
    _box("rug",O,Vector3(1.23,.014,2.053),.003)


func _crt_point(u:float,v:float) -> Vector3:
    var edge_u:=pow(absf(u),4.)
    var edge_v:=pow(absf(v),4.)
    return Vector3(.231*u*(1.-.128*edge_v),.172*v*(1.-.168*edge_u),
        .036-.019*u*u-.016*v*v)


func _crt() -> void:
    _mount("TV")
    _legs(.281,.285,.122,.043,"edge",.026)
    _case(.755,.744,.118,.518,"veneer")
    for i in 12:
        var w:=.028+.013*sin(i)
        var x:=-.273+i*.044
        var c:=Vector3(x,.306,.134)
        _box(["ink","edge","damask","paper","leaf"][i%5],c,Vector3(w,.321,.37),.002)
        _box("paper",c+Z*.187,Vector3(w*.7,.089,.004))
    _box("veneer",Y*.821-Z*.087,Vector3(.76,.538,.575),.022)
    _box("edge",Y*.822+Z*.256,Vector3(.751,.528,.132),.017)
    _box("honey",Y*.824+Z*.321,Vector3(.718,.487,.012),.005)
    _box("ebonite",Y*.824+Z*.331,Vector3(.703,.473,.016),.006)
    var center:=Vector3(-.089,.813,.347)
    _box("iron",center,Vector3(.515,.409,.024),.011)
    _box("shade",center+Z*.014,Vector3(.489,.373,.017),.008)
    center+=Z*.024
    for i in 20:
        for j in 16:
            var u:=i*.1-1.
            var v:=j*.125-1.
            var a:=center+_crt_point(u,v)
            var d:=center+_crt_point(u+.1,v)
            var e:=center+_crt_point(u+.1,v+.125)
            var f:=center+_crt_point(u,v+.125)
            _face("tube",a,d,e,f,(d-a).cross(f-a))
    for i in 2:
        var c:=Vector3(.25,.965-i*.123,.335)
        _pin("zinc",c,c+Z*.014,.055,18)
        _cone("ebonite",c+Z*.012,c+Z*.054,.048,.042,18)
        _box("china",c+Z*.057,Vector3(.005,.069,.009),.001,Basis(Z,-.68-i*.58))
        for j in 12:
            var rot:=Basis(Z,j*TAU/12.)
            _box("paper",c+rot*Y*.049+Z*.015,Vector3(.003,.007,.002),0.,rot)
    for i in 14:
        _box("zinc",Vector3(.242,.642+i*.01,.343),Vector3(.161,.003,.008))
    _box("ebonite",Y*1.106-Z*.128,Vector3(.758,.031,.469),.007)
    for i in 20:
        _box("iron",Vector3((i-9.5)*.032,1.124,-.112),Vector3(.012,.006,.264))
    _egg("ebonite",Vector3(.071,1.128,-.217),Vector3(.125,.073,.105))
    for sign_:float in [-1.,1.]:
        var root:=Vector3(.071,1.143,-.217)
        var tip:=root+Vector3(.402*sign_,.522+sign_*.091,-.04)
        _pin("zinc",root,root.lerp(tip,.547),.007,8)
        _pin("zinc",root.lerp(tip,.521),tip,.004,8)
        _pin("ebonite",tip,tip+Y*.018,.006,8)
    _frame(Vector3(60.325,.0,-3.9),Basis(Y,-PI*.5))
    _socket(Vector3(-.659,.298,.012))
    _wire("ebonite",[Vector3(.12,.695,.368),Vector3(-.05,.39,.244),Vector3(-.225,.083,.194),
        Vector3(-.373,.029,.185),Vector3(-.561,.052,.09),Vector3(-.657,.263,.114),Vector3(-.659,.298,.114)],.006)


func _desk() -> void:
    _mount("Desk")
    _box("veneer",Y*.787,Vector3(1.73,.046,.77),.006)
    _box("edge",Y*.751,Vector3(1.687,.032,.729),.005)
    _box("veneer",Y*.563-Z*.342,Vector3(1.612,.375,.047),.003)
    _box("edge",Vector3(-.769,.383,.0),Vector3(.048,.757,.703),.004)
    _box("edge",Vector3(.548,.383,.0),Vector3(.506,.757,.705),.011)
    for i in 4:
        var c:=Vector3(.551,.155+i*.164,.359)
        _box("veneer",c,Vector3(.472,.155,.037),.005)
        _wire("zinc",[c-X*.062,c-X*.062+Z*.046,c+X*.062+Z*.046,c+X*.062],.008)
    # The visible centre of the desk is reserved for the playable pickup.
    var board:=Vector3(-.443,.817,-.027)
    _box("leaf",board,Vector3(.409,.014,.254),.003)
    for ix in 6:
        for iz in 3:
            var pad:=board+Vector3((ix-2.5)*.064,.014,(iz-1)*.063)
            if (ix+iz)%3==0:
                _pin("iron",pad-Y*.008,pad+Y*.045,.019)
                _pin("zinc",pad+Y*.041,pad+Y*.047,.016)
            else:
                _box("ebonite",pad+Y*.012,Vector3(.047,.031,.018),.001)
                for i in 4:
                    var x:=(i-1.5)*.011
                    _wire("zinc",[pad+Vector3(x,.012,.0),pad+Vector3(x,.012,.016),
                        pad+Vector3(x,-.01,.016)],.0014,5)
    var iron:=Vector3(-.497,.837,.228)
    var u:=Vector3(.94,.0,-.32)
    _pin("edge",iron,iron+u*.14,.021,12)
    _pin("zinc",iron+u*.131,iron+u*.239,.009)
    _cone("iron",iron+u*.239,iron+u*.285,.009,.002)
    _wire("ebonite",[iron,iron-X*.109-Y*.017,Vector3(-.793,.82,.096),
        Vector3(-.798,.822,-.318),Vector3(-.797,.754,-.436),
        Vector3(-.738,.452,-.604),Vector3(-.691,.457,-.646)],.005)
    _socket(Vector3(-.691,.457,-.748))
    for i in 4:
        var sheet:=Vector3(.476+i*.017,.812+i*.003,.043+.009*i)
        var rot:=Basis(Y,.21*float(i-2))
        _box("paper",sheet,Vector3(.312,.003,.258),0.,rot)
        if i==3:
            for j in 17:
                var length_:=.181+.052*sin(j*1.07)
                var offset:=Vector3(-.126+length_*.5,.002,(j-8)*.011)
                _box("ink",sheet+rot*offset,Vector3(length_,.001,.0016),.0,rot)
    _box("iron",Vector3(.679,.836,-.202),Vector3(.227,.052,.164),.004)
    _pin("wine",Vector3(.711,.834,.108),Vector3(.678,.834,.236),.017,10)
    _pin("zinc",Vector3(.711,.834,.108),Vector3(.733,.834,-.019),.004,8)
    _box("edge",Vector3(-.528,.096,.011),Vector3(.294,.173,.452),.009)
    for i in 5:
        _hoop("iron",Vector3(-.544,.186,.018),Y,.089-i*.009,.004,16)


func _divider() -> void:
    _mount("Partition")
    # A portable three-leaf dressing screen, accordion folded.
    for i in 3:
        var rot:=Basis(Y,.417 if i%2==0 else -.417)
        var c:=Vector3((i-1)*.36,.0,.0)
        _box("linen",c+Y*.995,Vector3(.376,1.788,.027),.002,rot)
        for sx:float in [-1.,1.]:
            _box("edge",c+Y*.966+rot*X*.184*sx,Vector3(.027,1.927,.036),.003,rot)
        for y:float in [.102,.45,1.81,1.913]:
            _box("veneer",c+Y*y,Vector3(.397,.035,.044),.006,rot)
        for h:float in [.342,1.523]:
            _box("honey",c+Y*h+rot*X*.191,Vector3(.026,.078,.036),.003,rot)
    for side:float in [-1.,1.]:
        _box("edge",Vector3(side*.394,.03,.0),Vector3(.069,.06,.572),.006)
    _drape("velvet",Vector3(-.29,1.919,.108),.312,1.037,.041,4,-.17)
    _box("velvet",Vector3(-.29,1.933,.012),Vector3(.317,.017,.19),.004)
    _drape("velvet",Vector3(-.29,1.92,-.098),.316,.789,.026,4,-.22)


func _repair_shop() -> void:
    _desk()
    _crt()
    _divider()
    var wall:Rect2=k.plan.nodes["flat30"].rect
    _frame(Vector3(58.87,.0,wall.position.y))
    _box("edge",Vector3(.0,1.557,.046),Vector3(1.59,.881,.05),.007)
    _box("birch",Vector3(.0,1.557,.077),Vector3(1.541,.828,.014))
    for i in 5:
        var c:=Vector3(-.564+.276*i,1.921,.089)
        _pin("zinc",c,c+Z*.064,.006,8)
        _box("iron",c+Vector3(.0,-.073,.056),Vector3(.028,.155,.013),.002)
        _hoop("zinc",c+Z*.056,Z,.021,.006,10)
        _box("ebonite",c+Vector3(.0,-.173,.056),Vector3(.041,.122,.029),.008)
    for j in 3:
        var a:=Vector3(-.537+.484*j,1.368,.131)
        for i in 3:
            _hoop("wine" if j==2 else "ebonite",a+Z*.012*i,Z,.128-.014*i,.0063,16)
        _pin("zinc",a-Z*.054+Y*.124,a+Z*.041+Y*.124,.008,9)
        _wire("ebonite",[a+X*.113,a+X*.134-Y*.187,a+X*.083-Y*.342],.005)
    _frame(Vector3(58.217,.0,wall.end.y),Basis(Y,PI))
    _portrait(Vector3(.0,1.527,.053),.371,.486,.105)
    _box("birch",Vector3(.121,.909,.083),Vector3(1.109,.032,.144),.003)
    for i in 4:
        var c:=Vector3(-.276+i*.217,.929,.096)
        _box("iron",c+Y*.057,Vector3(.139,.114,.098),.006,Basis(Y,.102*i))
        _pin("zinc",c+Y*.111,c+Y*.139,.027,10)


func _reprise() -> void:
    # The same shade, paper and service return in an alcove too small to
    # contain the first kitchen. The steam riser disappears into the wall.
    _mount("Wardrobe")
    _wardrobe("edge",true)
    _mount("Sideboard")
    _box("edge",Y*.043,Vector3(1.604,.075,.703),.008)
    _case(1.69,.77,.1,.79,"veneer")
    _doors(1.59,.761,.113,.746,"veneer")
    _cloth(1.691,.77,.812,.233)
    _cup(Vector3(-.497,.814,-.128),Basis(Y,-.221),false)
    _cup(Vector3(.491,.814,.073),Basis(Y,2.4),false)
    _jar(Vector3(-.673,.814,.136),.148,.058,"wine","honey")
    _jar(Vector3(.641,.814,-.193),.133,.06,"china","zinc")
    _frame(O)
    _shade(Vector3(2.12,1.98,42.39),true)
    var wall:Rect2=k.plan.nodes["wrong"].rect
    _frame(Vector3(wall.get_center().x+1.414*sin(.096),.0,wall.end.y),Basis(Y,PI)*Basis(Z,-.096))
    _heating(wall.size.x/cos(.096)+.018,1.414)
    _frame(Vector3(2.611,2.673,42.986),Basis(X,PI))
    # Imprints of breakfast on the ceiling, in the same relative positions.
    _cup(Vector3(-.346,.0,.195),Basis(Y,.37),false)
    _cup(Vector3(.284,.0,-.197),Basis(Y,2.77),false)
    _kettle(Vector3(.533,.0,.152),Basis(Y,PI))
    _frame(Vector3(wall.end.x,.0,41.823),Basis(Y,-PI*.5))
    _box("veneer",Vector3(.0,2.036,.084),Vector3(1.839,.035,.133),.005,Basis(Z,-.136))
    # The curtain has slipped off one end of the rail.
    var tilt:=Basis(Z,-.136)
    _frame(Vector3(wall.end.x,.0,41.823)+b*(Y*2.036),b*tilt)
    _drape("linen",Vector3(.106,-.021,.142),1.252,1.537,.043,9,-.35)
    for i in 9:
        var a:=Vector3(-.519+i*.156,-.023,.141)
        _hoop("honey",a,X,.023,.003,10)
    _frame(Vector3(2.124,.011,41.931),Basis(Y,-.216))
    _box("rug",O,Vector3(1.589,.015,.841),.003)

