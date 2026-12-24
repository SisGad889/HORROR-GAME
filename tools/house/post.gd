extends RefCounted
## Entrance 3, north wall. The wheels, rack, drive and mail all bake into
## the same static cells as their wall. No extra physics or scene nodes.

const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const O:=Vector3.ZERO
const I:=Basis.IDENTITY
const REAR:=Vector3(-.509,.329,.0)
const FRONT:=Vector3(.504,.329,.0)
const CRANK:=Vector3(-.064,.257,.0)
const SEAT:=Vector3(-.194,.812,.0)
const HEAD:=Vector3(.263,.821,.0)
const FORK:=Vector3(.308,.704,.0)

var k
var p:=O
var b:=I


func bake(kit) -> void:
    k=kit
    for spec:Array in [
        ["post_paint","803624",.56,.31,"patina",2.57],
        ["post_trim","b79567",.59,.23,"patina",2.81],
        ["post_hub","847463",.5,.57,"patina",2.14],
        ["post_stay","4c3b2e",.54,.48,"patina",2.61],
        ["post_guard","513528",.57,.37,"patina",1.82],
        ["post_hide","593323",.63,.02,"leather",1.61],
        ["post_tire","292521",.86,.02,"plain",2.4],
        ["post_rubber","1a1815",.84,.0,"plain",1.63],
        ["post_edge","3f3932",.66,.35,"patina",1.76],
        ["post_plate_a","7b7061",.62,.29,"patina",1.17],
        ["post_plate_b","64574c",.62,.31,"patina",1.51],
        ["post_plate_c","827465",.58,.33,"patina",1.93],
        ["post_letter","d1b988",.88,.0,"paper",2.36],
        ["post_number","e2d6b7",.72,.0,"mark",1.]
    ]:
        k.finish(spec[0],Color(spec[1]),spec[2],spec[3],spec[4],spec[5])
    _boxes()
    var part:Dictionary=k.parts["Bicycle"]
    p=part.p+Z*.012
    b=part.b*Basis(X,-.081)
    _wheel(REAR,false)
    _wheel(FRONT,true)
    _mudguard()
    _frame()
    _rack()
    _seat()
    _cockpit()
    _drive()
    k=null


func _box(m:String,c:Vector3,s:Vector3,r:=.0,rot:=I) -> void:
    k.box(m,p+b*c,s,b*rot,r)


func _pin(m:String,a:Vector3,d:Vector3,r:float,count:=10) -> void:
    k.rod(m,p+b*a,p+b*d,r,count)


func _cone(m:String,a:Vector3,d:Vector3,r:float,r2:float,count:=12) -> void:
    k.taper(m,p+b*a,p+b*d,r,r2,count)


func _path(m:String,points:Array,r:float,count:=7) -> void:
    var row:=PackedVector3Array()
    for c:Vector3 in points:row.append(p+b*c)
    k.path(m,row,r,count)


func _ring(m:String,c:Vector3,n:Vector3,r:float,wire:float,count:=16) -> void:
    k.ring(m,p+b*c,b*n,r,wire,count)


func _quad(m:String,a:Vector3,d:Vector3,e:Vector3,f:Vector3,n:Vector3,back:=false) -> void:
    var normal:=b*n.normalized()
    k.quad(m,p+b*a,p+b*d,p+b*e,p+b*f,normal)
    if back:k.quad(m,p+b*a,p+b*d,p+b*e,p+b*f,-normal)


func _boxes() -> void:
    p=k.plan.mailboxes
    # Back and dividers. Each cell has an actual letter opening above its door.
    _box("tar",Z*.008,Vector3(1.293,.679,.014))
    _box("post_edge",Z*.026,Vector3(1.303,.687,.027),.005)
    for i in 5:
        var c:=Vector3((i-2)*.319,.0,.103)
        _box("post_edge",c,Vector3(.017,.669,.166),.003)
        _box("post_stay",c+Z*.083,Vector3(.021,.671,.012),.002)
    for i in 3:
        var c:=Vector3(.0,(i-1)*.331,.103)
        _box("post_edge",c,Vector3(1.27,.017,.168),.003)
        _box("post_stay",c+Z*.084,Vector3(1.29,.018,.012),.002)
    _box("post_plate_b",Vector3(.0,.335,.106),Vector3(1.309,.016,.202),.003,Basis(X,.062))
    _box("post_stay",Vector3(.0,.319,.204),Vector3(1.301,.024,.009),.003)
    _box("post_plate_b",Vector3(.0,-.343,.106),Vector3(1.309,.016,.181),.003)
    var base:=p
    for i in 8:
        var x:=((i%4)-1.5)*.319
        var y:=.1655 if i<4 else -.1655
        p=base+Vector3(x,y,.0)
        _box("void",Z*.052,Vector3(.302,.318,.018))
        _box("post_edge",Y*.13+Z*.172,Vector3(.293,.043,.012))
        _box("void",Y*.115+Z*.178,Vector3(.249,.037,.006))
        _box("post_plate_b",Y*.142+Z*.19,Vector3(.293,.021,.027),.003)
        _box("post_edge",Y*.133+Z*.2,Vector3(.261,.008,.014),.001,Basis(X,.283))
        for sign_:float in [-1.,1.]:
            _box("post_stay",Vector3(sign_*.138,.115,.184),Vector3(.024,.043,.015),.002)
        if i==6:
            for j in 3:
                _box("news",Vector3(-.021+j*.017,-.142+j*.006,.128),
                    Vector3(.191,.006,.106),.0,Basis(Y,.061*j))
        if i==2 or i==4:
            var turn:=Basis(Z,.089 if i==2 else -.126)
            var protrusion:=.059 if i==2 else .025
            var fold:=Y*.111+Z*.187
            var end:=fold+turn*Vector3(.0,-.029,protrusion)
            _quad("post_letter",fold-turn*X*.086,fold+turn*X*.086,
                end+turn*X*.086,end-turn*X*.086,Y,true)
            _quad("news",end-turn*X*.086,end+turn*X*.086,
                end+turn*Vector3(.0,-.022,.001),end+turn*Vector3(-.086,-.008,.001),Z,true)
        var hinge:=Vector3(-.142,-.027,.192)
        b=Basis(Y,-.245 if i==6 else .0)*Basis(Z,.007*sin(i*1.98))
        p+=hinge+b*X*.142
        var steel:String=["post_plate_a","post_plate_b","post_plate_c",
            "post_plate_a","post_plate_b","post_plate_b","post_plate_a","post_plate_c"][i]
        _box(steel,O,Vector3(.292,.25,.014),.004)
        _box("post_edge",Y*-.116+Z*.006,Vector3(.282,.011,.006),.002)
        for side:float in [-1.,1.]:
            _box("post_stay",Vector3(side*.14,.0,.006),Vector3(.008,.231,.005))
            var pivot:=Vector3(-.143,side*.081,.007)
            _pin("post_stay",pivot-Y*.026,pivot+Y*.026,.007,8)
            _pin("post_hub",pivot-Y*.026,pivot-Y*.018,.008,8)
            var rivet:=Vector3(.123,side*.098,.007)
            _pin("post_edge",rivet,rivet+Z*.004,.0047,7)
        var lock:=Vector3(.103,-.063,.008)
        _pin("post_stay",lock,lock+Z*.005,.022,14)
        _pin("post_hub",lock+Z*.005,lock+Z*.009,.016,14)
        _box("void",lock+Z*.01,Vector3(.004,.02,.002),.0,Basis(Z,.35*cos(i*2.)))
        k.stamp("post_number",65+i,p+b*Vector3(.0,.02,.0084),b*Z,.117,.103,
            .026*cos(i*4.04),.835+.132*sin(i*1.36),Y)
        b=I


func _rim(c:Vector3,a:float,r:float,z:float,bent:bool) -> Vector3:
    var dir:=Vector3(cos(a),sin(a),.0)
    var warp:=.0
    var roundoff:=.0
    if bent:
        # A local inward fold bends metal, bead and the connected spokes.
        var crush:=exp(17.*(cos(a-.643)-1.))
        warp=.071*crush-.013*sin(2.*a)
        roundoff=.103*crush+.008*exp(48.*(cos(a-1.42)-1.))
    return c+dir*(r-roundoff)+Z*(z+warp)


func _skin(c:Vector3,a:float,phi:float,bent:bool) -> Vector3:
    var radial:=.328+.021*cos(phi)
    var side:=.021*sin(phi)
    var pos:=_rim(c,a,radial,side,bent)
    if pos.y<.041:
        # The tyre bears the frame's weight with a long flat contact patch
        # and a bulged sidewall near the floor. The rim stays circular.
        var u:=clampf((pos.y+.02)/.061,.0,1.)
        pos.y=.002+.039*pow(u,2.1)
        pos.z+=side*.58*(1.-u)
    return pos


func _wheel(c:Vector3,bent:bool) -> void:
    # Radial profile of the tyre, including sidewall seams. The rim carries
    # a bright but scuffed braking track on both sides.
    for i in 80:
        var a:=TAU*i/80.
        var d:=TAU*(i+1)/80.
        var outward:=Vector3(cos(a),sin(a),.0)
        for j in 12:
            var one:=TAU*j/12.
            var two:=TAU*(j+1)/12.
            var v1:=_skin(c,a,one,bent)
            var v2:=_skin(c,d,one,bent)
            var v3:=_skin(c,d,two,bent)
            var v4:=_skin(c,a,two,bent)
            var n:=(v2-v1).cross(v4-v1)
            var m:="post_tire" if j in [1,2,3,8,9,10] else "post_rubber"
            _quad(m,v1,v2,v3,v4,n)
        for s:float in [-1.,1.]:
            _quad("post_hub",_rim(c,a,.298,.012*s,bent),_rim(c,d,.298,.012*s,bent),
                _rim(c,d,.313,.012*s,bent),_rim(c,a,.313,.012*s,bent),Z*s)
            _quad("post_stay",_rim(c,a,.312,.013*s,bent),_rim(c,d,.312,.013*s,bent),
                _rim(c,d,.317,.014*s,bent),_rim(c,a,.317,.014*s,bent),Z*s)
        _quad("post_edge",_rim(c,a,.298,-.012,bent),_rim(c,a,.298,.012,bent),
            _rim(c,d,.298,.012,bent),_rim(c,d,.298,-.012,bent),-outward)
    _pin("post_stay",c-Z*.069,c+Z*.069,.013,12)
    _pin("post_hub",c-Z*.029,c+Z*.029,.024 if bent else .036,18)
    for s:float in [-1.,1.]:
        _pin("post_stay",c+Z*s*.026,c+Z*s*.037,.033 if bent else .043,18)
        _pin("iron",c+Z*s*.049,c+Z*s*.057,.018,12)
        _pin("post_hub",c+Z*s*.055,c+Z*s*.069,.012,6)
    for i in 36:
        var a:=TAU*i/36.
        var s:=1. if i%2 else -1.
        var angle:=a+(.596 if i%4<2 else -.596)
        var spoke:=c+Z*s*.033+Vector3(cos(angle),sin(angle),.0)*(.029 if bent else .039)
        var nipple:=_rim(c,a,.301,.0,bent)
        if bent and i in [3,4,5]:
            if i==4:continue
            _path("post_hub",[spoke,spoke.lerp(nipple,.43)-Z*.016,nipple-X*.024+Z*.036],.00145,5)
        else:
            _pin("post_hub",spoke,nipple,.00135,5)
            _pin("post_stay",nipple,spoke.lerp(nipple,.936),.0027,6)
    var nozzle:=_rim(c,-.616,.299,.0,bent)
    var toward:=nozzle.direction_to(c)
    _pin("brass",nozzle,nozzle+toward*.029,.004,7)
    _pin("post_rubber",nozzle+toward*.024,nozzle+toward*.034,.005,7)


func _mudguard() -> void:
    for i in 37:
        var a:=lerpf(.197,3.456,i/37.)
        var d:=lerpf(.197,3.456,(i+1)/37.)
        var radial:=Vector3(cos(a),sin(a),.0)
        var na:=REAR+radial*.368
        var nd:=REAR+Vector3(cos(d),sin(d),.0)*.368
        _quad("post_guard",na+Z*.025,na-Z*.025,nd-Z*.025,nd+Z*.025,radial,true)
        for s:float in [-1.,1.]:
            var q:=Z*s*.025
            var rim:=q*1.19-radial*.011
            _quad("post_stay",na+q,nd+q,nd+rim,na+rim,Z*s,true)
    for s:float in [-1.,1.]:
        _pin("post_stay",REAR+Z*.044*s,REAR+Vector3(-.342,.111,.031*s),.0036,7)
    var reflector:=REAR+Vector3(-.357,.096,.0)
    _box("post_edge",reflector,Vector3(.019,.049,.043),.004,Basis(Z,-.229))
    _pin("red",reflector-X*.011,reflector-X*.016,.02,12)


func _frame() -> void:
    _pin("post_paint",CRANK,SEAT,.0192,16)
    _pin("post_paint",CRANK,FORK,.0213,16)
    _pin("post_paint",SEAT,HEAD,.0163,16)
    var axis:=FORK.direction_to(HEAD)
    _pin("post_paint",FORK-axis*.032,HEAD+axis*.029,.024,16)
    for tube:Array in [[SEAT,HEAD,.0163],[FORK,CRANK,.0213],[SEAT,CRANK,.0192]]:
        var a:Vector3=tube[0]
        var d:Vector3=tube[1]
        var r:float=tube[2]
        var from:=a.direction_to(d)
        _pin("post_guard",a,a+from*.046,r+.002)
        _pin("post_guard",d,d-from*.042,r+.002)
        for t:float in [.131,.148,.837,.858]:
            _pin("post_trim",a.lerp(d,t),a.lerp(d,t)+from*.005,r+.0007,12)
    var bridge:=FORK-axis*.036
    _pin("post_hub",FORK-axis*.029,FORK-axis*.041,.031,16)
    _pin("post_hub",HEAD+axis*.018,HEAD+axis*.036,.028,16)
    # Bowed blades and paired rear stays clear the mudguard and the chain.
    for sign_:float in [-1.,1.]:
        var foot:=REAR+Z*.046*sign_
        var hub:=FRONT+Z*.044*sign_
        var rail:=bridge+Z*.05*sign_
        _pin("post_paint",bridge,rail,.022,10)
        _cone("post_paint",rail,rail+Vector3(.06,-.164,.0),.015,.01,12)
        _path("post_paint",[rail+Vector3(.06,-.164,.0),
            hub+Vector3(-.052,.063,.0),hub+Vector3(-.032,.021,.0),hub],.0098,9)
        _box("post_stay",hub,Vector3(.047,.018,.009),.004,Basis(Z,-.319))
        _box("post_stay",foot,Vector3(.061,.026,.008),.003,Basis(Z,.282))
        _cone("post_paint",foot,SEAT+Z*.026*sign_,.008,.01)
        _cone("post_paint",foot,CRANK+Z*.032*sign_,.009,.013)
    # A kickstand folded out just enough to lean on the wall.
    var anchor:=REAR.lerp(CRANK,.778)-Z*.034
    var foot:=Vector3(-.284,.012,-.129)
    _pin("post_hub",anchor,foot,.009)
    _box("post_rubber",foot,Vector3(.053,.018,.029),.004)
    _pin("post_stay",SEAT-X*.013,SEAT+X*.016,.021)


func _rack() -> void:
    var above:=REAR+Y*.414
    for s:float in [-1.,1.]:
        var side:=above+Z*.074*s
        _path("post_stay",[side-X*.287-Y*.047,side-X*.264,
            side+X*.171,SEAT-X*.068-Y*.017+Z*.031*s,SEAT+Z*.031*s],.0068)
        _pin("post_hub",side-X*.218,REAR+Z*.051*s,.0064)
        _pin("post_stay",side+X*.096,REAR+Z*.051*s,.0052)
        _pin("post_guard",above-Z*.029*s-X*.244,above-Z*.029*s+X*.131,.0051,8)
    for i in 5:
        var c:=above+X*(i*.098-.244)
        _pin("post_guard",c-Z*.074,c+Z*.074,.0054)
    # The sprung carrier clip rests crooked against the slats.
    var clamp:=above-X*.206+Y*.018
    _pin("post_hub",clamp-Z*.067,clamp+Z*.067,.008)
    _path("post_stay",[clamp+Z*.058,clamp+X*.036+Y*.013+Z*.06,
        clamp+X*.229+Z*.047,clamp+X*.271+Y*.042+Z*.043,
        clamp+X*.267+Y*.051-Z*.046,clamp+X*.223-Z*.049,
        clamp+X*.024-Y*.004-Z*.055,clamp-Z*.055],.0048)
    for i in 5:_ring("post_guard",clamp+Z*(i-2)*.009,Z,.011,.0024,9)


func _seat() -> void:
    var center:=Vector3(-.218,.907,.0)
    _pin("post_hub",SEAT,center-Y*.043,.014)
    _pin("post_stay",center-Y*.069-Z*.039,center-Y*.069+Z*.039,.011,9)
    for sign_:float in [-1.,1.]:
        var root:=center+Vector3(-.081,-.082,.054*sign_)
        _path("post_stay",[root,center+Vector3(.025,-.068,.022*sign_),
            center+Vector3(.117,-.038,.017*sign_)],.006)
        var spring:Array=[]
        for i in 31:
            var a:=TAU*i/7.5
            spring.append(root+Y*(.063*i/30.)+(X*cos(a)+Z*sin(a))*.019)
        _path("post_hub",spring,.0031,6)
    var stations:=[Vector3(-.129,.031,.011),Vector3(-.113,.025,.073),
        Vector3(-.077,.018,.087),Vector3(-.015,.009,.071),Vector3(.048,.0,.042),
        Vector3(.126,-.006,.023),Vector3(.146,-.01,.012)]
    var prev:=PackedVector3Array()
    for i in stations.size():
        var row:Vector3=stations[i]
        var band:=PackedVector3Array()
        for j in 17:
            var a:=TAU*j/16.
            var v:=Vector3(row.x,row.y-.016+.028*cos(a),row.z*sin(a))
            band.append(center+v)
            if i>0 and j>0:
                var normal:=(band[j]-band[j-1]).cross(band[j-1]-prev[j-1])
                _quad("post_hide",prev[j-1],prev[j],band[j],band[j-1],normal)
        if i==0 or i==stations.size()-1:
            var normal:=-X if i==0 else X
            var cap:=center+Vector3(row.x,row.y-.016,.0)
            for j in 16:k.tri("post_hide",p+b*cap,p+b*band[j],p+b*band[j+1],b*normal)
        for s:float in [-1.,1.]:
            var rivet:=center+Vector3(row.x,row.y-.014,s*row.z)
            if i in [1,2,3,5]:_pin("post_trim",rivet,rivet+Z*.003*s,.004,7)
        prev=band


func _cockpit() -> void:
    var crown:=Vector3(.325,.925,.0)
    var stem:=Vector3(.236,.896,.0)
    _path("post_hub",[HEAD,stem-Y*.024,stem,crown],.0145,12)
    _pin("post_stay",crown-Z*.027,crown+Z*.027,.019,11)
    _pin("post_hub",stem,stem+Y*.012,.009,6)
    for s:float in [-1.,1.]:
        var elbow:=crown+Vector3(-.04,.057,s*.124)
        var grip:=crown+Vector3(-.131,.064,s*.151)
        _path("post_hub",[crown,crown+Z*.071*s,
            crown+Vector3(-.01,.021,.098*s),elbow,grip],.011,12)
        _pin("post_rubber",elbow,grip,.0156,12)
        for i in 7:
            var c:=elbow.lerp(grip,i*.141+.063)
            _pin("post_tire",c,c+X*.005,.016,9)
        _pin("post_hub",elbow,elbow-X*.011,.017,12)
        _path("post_stay",[elbow,elbow+Vector3(.006,-.03,s*.009),
            grip+Vector3(.011,-.051,s*.009)],.0052)
    var bell:=crown+Vector3(-.013,.051,.056)
    _pin("post_guard",crown+Z*.056,bell,.007)
    _pin("post_stay",bell-Y*.009,bell,.036,17)
    k.ball("post_hub",p+b*bell,Vector3(.07,.041,.07),b)
    _pin("post_stay",bell+Y*.018,bell+Y*.022,.006,6)
    _pin("post_stay",bell,bell-X*.052,.0045)
    _box("post_tire",bell-X*.053,Vector3(.019,.011,.032),.004)
    _path("post_rubber",[crown+Vector3(-.037,.031,.128),crown+Vector3(.049,.009,.105),
        crown+Vector3(.12,-.064,.093),crown+Vector3(.146,-.128,.087),
        crown+Vector3(.131,-.176,.062),Vector3(.408,.705,.041),
        Vector3(.382,.675,.049),Vector3(.328,.661,.044)],.003)
    _path("post_rubber",[crown+Vector3(-.039,.028,-.129),crown+Vector3(.038,-.014,-.094),
        crown+Vector3(.062,-.082,-.056),HEAD+Y*.02-Z*.026,HEAD-X*.12-Y*.021-Z*.01,
        SEAT+X*.117-Y*.017-Z*.012,SEAT-Y*.007-Z*.022,SEAT-X*.059-Y*.073-Z*.038],.003)


func _drive() -> void:
    _pin("post_stay",CRANK-Z*.059,CRANK+Z*.068,.031,16)
    var big:=CRANK+Z*.083
    var small:=REAR+Z*.083
    _ring("post_hub",big,Z,.093,.007,36)
    _ring("post_stay",big,Z,.037,.006,18)
    _pin("post_stay",big-Z*.032,big+Z*.012,.016)
    _pin("post_guard",small-Z*.023,small,.039,18)
    for i in 5:
        var n:=X*cos(TAU*i/5.)+Y*sin(TAU*i/5.)
        var tangent:=Z.cross(n)
        _pin("post_hub",big+n*.012,big+n*.092+tangent*.011,.007)
        _pin("post_stay",big+n*.053,big+n*.088-tangent*.021,.0046,7)
    for i in 40:
        var rot:=Basis(Z,TAU*i/40.)
        _box("post_stay",big+rot*Y*.098,Vector3(.006,.008,.004),.0,rot)
    # Common tangent of unequal sprockets. The slack side sags between them.
    var axis:=big.direction_to(small)
    var q:=(.101-.042)/big.distance_to(small)
    for s:float in [-1.,1.]:
        var normal:=axis*q-axis.cross(Z)*sqrt(1.-q*q)*s
        var a:=big+normal*.101
        var d:=small+normal*.042
        var last:=a
        for i in range(1,35):
            var t:=i/34.
            var pos:=a.lerp(d,t)
            if normal.y<.0:pos.y-=.022*4.*t*(1.-t)
            _pin("post_guard",last,pos,.0037,6)
            _pin("post_stay",pos-Z*.004,pos+Z*.004,.0028,6)
            last=pos
    var angle:=atan2(axis.y,axis.x)
    var corner:=acos(q)
    for j in 2:
        var center:=small if j else big
        var radius:=.042 if j else .101
        var start:=angle-corner if j else angle+corner
        var arc:=2.*corner if j else TAU-2.*corner
        var track:Array=[]
        for i in 25:
            var phi:=start+i*arc/24.
            track.append(center+radius*Vector3(cos(phi),sin(phi),.0))
        _path("post_guard",track,.0037,6)
    for s:float in [-1.,1.]:
        var base:=CRANK+Z*.106*s
        var end:=base+Vector3(.136,-.092,.0)*s
        _pin("post_hub",CRANK,base+Z*.012*s,.011)
        _cone("post_hub",base,end,.013,.008,9)
        _pin("post_stay",end,end+Z*.079*s,.008,8)
        _box("post_stay",end+Z*s*.078,Vector3(.073,.017,.007),.002)
        for sx:float in [-1.,1.]:
            _box("post_rubber",end+X*.027*sx+Z*s*.045,Vector3(.017,.021,.067),.003)
        _box("post_trim",end+Z*s*.083,Vector3(.039,.011,.002))

