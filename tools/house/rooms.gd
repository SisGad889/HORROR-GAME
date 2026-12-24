extends RefCounted
## Entrance 3. Local +Z faces the room. All room-scale props use precisely
## the frames that made their solid counterparts in the playable blockout.
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const O:=Vector3.ZERO
const I:=Basis.IDENTITY
var _kit
var _f:=Transform3D.IDENTITY
var _size:=Vector3.ZERO
var _rng:=RandomNumberGenerator.new()


func bake(kit) -> void:
    _kit=kit
    _palette()
    _rng.seed=302734
    _bed()
    _boiler()
    _watch()
    _meter()
    _sump()
    _storage()
    _shed()
    _fitter()
    _blind()
    _kit=null


func _palette() -> void:
    # Muted highlights except on rolled enamel rims and meter glass.
    for row:Array in [
        ["iron","504537",.78,.53,"patina",1.3],
        ["oxide","854831",.82,.33,"patina",1.8],
        ["steel","8d8a7b",.59,.67,"patina",1.5],
        ["brass","b08046",.53,.61,"brass",1.5],
        ["ink","28251e",.84,.12,"plain",1.6],
        ["ebony","362d24",.54,.25,"leather",1.3],
        ["void","0e0e0c",.91,.0,"plain",1.],
        ["paint","5c7067",.72,.31,"patina",1.2],
        ["sage","87947b",.67,.26,"patina",1.3],
        ["oat","b9a784",.65,.24,"patina",1.4],
        ["red","8d3322",.68,.22,"patina",1.8],
        ["oak","95643a",.78,.0,"wood",1.1],
        ["pine","b79161",.79,.0,"wood",1.25],
        ["walnut","573524",.72,.0,"wood",1.25],
        ["woodgreen","4c6048",.82,.0,"wood",1.3],
        ["ivory","d8c8a9",.5,.1,"ceramic",1.3],
        ["milk","afab91",.61,.05,"ceramic",1.4],
        ["aqua","769385",.56,.04,"ceramic",1.4],
        ["stone","6e6554",.9,.0,"plain",1.4],
        ["bottle","374537",.34,.13,"ceramic",1.6],
        ["tea","5c3522",.41,.2,"ceramic",1.1],
        ["glass","262f2c",.32,.19,"ceramic",1.2],
        ["dusk","3e4646",.93,.0,"cloth",1.1],
        ["linen","c1ae8e",.89,.0,"cloth",1.4],
        ["canvas","897c58",.91,.0,"cloth",1.2],
        ["claret","8b4840",.86,.0,"cloth",1.25],
        ["tab","b92c21",.79,.0,"cloth",1.5],
        ["paper","d3bd8d",.89,.0,"paper",1.7],
        ["label","b79767",.83,.0,"paper",1.5],
        ["lead","504634",.86,.0,"paper",1.8]]:
        _kit.finish("rooms_"+row[0],Color(row[1]),row[2],row[3],row[4],row[5])


func _mount(key:String) -> void:
    var part:Dictionary=_kit.parts[key]
    _f=Transform3D(part.b,part.p)
    _size=part.s


func _wall(room:String,normal:Vector3,right:float=.0) -> void:
    var node:Dictionary=_kit.plan.nodes[room]
    var span:float=absf(normal.x)*node.size.x+absf(normal.z)*node.size.y
    var b:=Basis(Y.cross(normal),Y,normal)
    _f=Transform3D(b,node.p-normal*span*.5+b.x*right)


func _push(center:Vector3,b:=I) -> Transform3D:
    var parent:=_f
    _f=_f*Transform3D(b,center)
    return parent


func _mat(key:String) -> String:
    if key=="rug" or key=="rosecloth":return key
    return "rooms_"+key


func _box(mat:String,p:Vector3,s:Vector3,bevel:=.0,b:=I) -> void:
    _kit.box(_mat(mat),_f*p,s,_f.basis*b,bevel)


func _ball(mat:String,p:Vector3,s:Vector3,b:=I) -> void:
    _kit.ball(_mat(mat),_f*p,s,_f.basis*b)


func _rod(mat:String,a:Vector3,b:Vector3,r:float,count:=10) -> void:
    _kit.rod(_mat(mat),_f*a,_f*b,r,count)


func _cone(mat:String,a:Vector3,b:Vector3,r:float,s:float,count:=14) -> void:
    _kit.taper(_mat(mat),_f*a,_f*b,r,s,count)


func _ring(mat:String,p:Vector3,n:Vector3,r:float,t:float,count:=16) -> void:
    _kit.ring(_mat(mat),_f*p,_f.basis*n,r,t,count)


func _path(mat:String,points:Array,r:float,count:=7) -> void:
    var buf:=PackedVector3Array()
    for p:Vector3 in points:buf.append(_f*p)
    _kit.path(_mat(mat),buf,r,count)


func _tri(mat:String,a:Vector3,b:Vector3,c:Vector3,n:Vector3) -> void:
    _kit.tri(_mat(mat),_f*a,_f*b,_f*c,_f.basis*n)


func _quad(mat:String,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3) -> void:
    _tri(mat,a,b,c,n)
    _tri(mat,a,c,d,n)


func _head(p:Vector3,r:=.009,metal:="steel",axis:=Z) -> void:
    _rod(metal,p-axis*.002,p+axis*(r*.54),r,6)


func _handle(p:Vector3,w:float,across:=false,mat:="brass") -> void:
    var a:=p-(X if across else Y)*w*.5
    var b:=p+(X if across else Y)*w*.5
    for end:Vector3 in [a,b]:_rod(mat,end-Z*.002,end+Z*.038,.012,8)
    _rod(mat,a+Z*.038,b+Z*.038,.013,10)


func _digits(p:Vector3,value:String,h:float,mat:="lead") -> void:
    const BITS:=[63,6,91,79,102,109,125,7,127,111]
    var x:=p.x-(value.length()-1)*h*.34
    for ch in value:
        var digit:int=BITS[int(ch)]
        for k in 7:
            if (digit&(1<<k))==0:continue
            var vertical:=k!=0 and k!=3 and k!=6
            var offset:Vector2=[Vector2(0,.5),Vector2(.23,.25),Vector2(.23,-.25),
                Vector2(0,-.5),Vector2(-.23,-.25),Vector2(-.23,.25),Vector2.ZERO][k]
            var s:=Vector3(.092,.426,.027) if vertical else Vector3(.484,.099,.027)
            _box(mat,Vector3(x+offset.x*h,p.y+offset.y*h,p.z),s*h)
        x+=h*.68


func _tag(p:Vector3,text:String,angle:=.0) -> void:
    # Punch one eyelet through a faded red laundry ticket. The same run
    # numbers reappear in the drying room, on bundles and on the key rail.
    var parent:=_push(p,Basis(Z,angle))
    _path("canvas",[O,Vector3(-.011,-.038,.014),Vector3(.001,-.062,.018),Vector3(.013,-.039,.021),O],.0025,5)
    _box("tab",Vector3(.0,-.119,.016),Vector3(.089,.146,.006),.002)
    _rod("brass",Vector3(.0,-.06,.018),Vector3(.0,-.06,.021),.008)
    _rod("ink",Vector3(.0,-.06,.021),Vector3(.0,-.06,.022),.004,8)
    _box("linen",Vector3(.0,-.119,.0194),Vector3(.073,.057,.001))
    _stamp(65+int(text)-25,Vector3(.0,-.119,.0206),.062,.047,"graphite")
    _box("linen",Vector3(.0,-.174,.0194),Vector3(.083,.005,.001))
    _f=parent


func _cup(p:Vector3,angle:float,mat:="ivory") -> void:
    var parent:=_push(p,Basis(Y,angle))
    _cone(mat,O,Y*.102,.043,.049)
    _ring("ink",Y*.103,Y,.048,.003)
    _rod("tea",Y*.101,Y*.103,.044,16)
    _path(mat,[Vector3(.046,.089,0),Vector3(.074,.085,0),Vector3(.081,.068,0),Vector3(.078,.039,0),Vector3(.045,.018,0)],.008)
    _box("aqua",Vector3(.0,.053,.046),Vector3(.024,.024,.002),.0,Basis(Z,.785))
    _f=parent


func _paper(p:Vector3,w:float,d:float,a:float,pages:=1) -> void:
    var parent:=_push(p,Basis(Y,a))
    var h:=pages*.0015
    _box("paper",Y*h*.5,Vector3(w,h,d))
    _box("lead",Vector3(-w*.16,h+.00035,-d*.327),Vector3(w*.474,.0006,.008))
    for k in 7:
        var l:=w*_rng.randf_range(.27,.83)
        _box("lead",Vector3(-w*.411+l*.5,h+.00034,d*(-.214+.075*k)),Vector3(l,.00058,.0022))
    _box("claret",Vector3(w*.264,h+.0004,d*.336),Vector3(w*.193,.00068,.014),.0,Basis(Y,-.16))
    _f=parent


func _rag(p:Vector3,w:float,d:float,h:float,mat:String,rot:=.0) -> void:
    var parent:=_push(p,Basis(Y,rot))
    _box(mat,Y*h*.5,Vector3(w,h,d),minf(.022,h*.35))
    _box(mat,Vector3(.0,h*.714,d*.046),Vector3(w*.972,h*.48,d*.96),minf(.013,h*.17))
    _box("canvas" if mat!="canvas" else "linen",Vector3(w*.297,h*.971,d*.046),Vector3(.017,.002,d*.927))
    _f=parent


func _towel(p:Vector3,w:float,drop:float,mat:="linen",amplitude:=.023) -> void:
    var prev:=PackedVector3Array()
    const STEPS:=14
    for j in 17:
        var row:=PackedVector3Array()
        var t:=float(j)/16.
        var dip:=drop*(t*.985+.015)
        for k in STEPS+1:
            var u:=float(k)/STEPS
            var y:=-dip-.019*t*sin(PI*u)-.007*t*sin(4.*u+.23)
            var x:=(u-.5)*w+.015*t*sin(5.*t+u)
            var z:=amplitude*(.63*sin(TAU*2.7*u-.9*t)+.47*sin(31.*u+t)+.36*cos(t*5.7))
            var v:=p+Vector3(x,y,z)
            row.append(v)
            if k>0 and j>0:
                var a:=prev[k-1]
                var b:=prev[k]
                var c:=row[k]
                var d:=row[k-1]
                var front:=(c-a).cross(b-d).normalized()
                var m:="claret" if j==14 or j==12 else mat
                _quad(m,a,b,c,d,front)
                _quad(m,a,b,c,d,-front)
        prev=row


func _coat(p:Vector3,mat:String) -> void:
    var parent:=_push(p)
    _path("steel",[Vector3(.0,-.116,.0),Vector3(.0,-.055,.0),Vector3(-.024,-.027,.0),
        Vector3(-.017,.003,.0),Vector3(.013,.012,.0),Vector3(.027,-.008,.0)],.005)
    _path("oak",[Vector3(-.22,-.194,.0),Vector3(.0,-.108,.0),Vector3(.22,-.194,.0)],.016)
    # The shoulders are narrow at the neck. Extra cloth gathers near the
    # hem instead of tapering both sides into an elongated rigid box.
    for sign_:float in [-1.,1.]:
        var last:=PackedVector3Array()
        for row in 14:
            var t:=float(row)/13.
            var half:=.126+.086*smoothstep(.0,.13,t)+.029*t
            var y:=-.119-.879*t
            var rim:=PackedVector3Array()
            for k in 21:
                var a:=(.5+float(k)/20.)*PI
                var ripple:=sin(13.*a+2.*t)*.011+sin(21.*a)*.007
                var v:=Vector3(sign_*(.013-half*cos(a)+ripple),
                    y-.047*cos(a)*(1.-t)+.018*sin(12.*a)*t,
                    (.074+.029*t)*sin(a)+ripple*sin(a)*1.8)
                rim.append(v)
                if row>0 and k>0:
                    var n:=Vector3(-sign_*cos(a),0,sin(a))
                    _quad(mat,last[k-1],last[k],v,rim[k-1],n)
            last=rim
        var root:=Vector3(.21*sign_,-.209,.0)
        var elbow:=Vector3(.277*sign_,-.526,.017)
        var cuff:=Vector3(.243*sign_,-.778,.073)
        _cone(mat,root,elbow,.089,.073)
        _cone(mat,elbow,cuff,.074,.054)
        _ball(mat,root,Vector3(.163,.158,.138))
        _ball(mat,elbow,Vector3(.145,.147,.143))
        _cone("canvas",cuff,cuff-Y*.056,.056,.055)
        _box(mat,Vector3(.13*sign_,-.681,.098),Vector3(.154,.162,.024),.007,Basis(Z,-sign_*.099))
        _box("canvas",Vector3(.13*sign_,-.608,.114),Vector3(.157,.038,.009),.003,Basis(Z,-sign_*.099))
        _box("canvas",Vector3(.052*sign_,-.218,.09),Vector3(.102,.183,.026),.011,Basis(Z,-sign_*.314))
    for k in 5:_head(Vector3(.021,-.327-.131*k,.1),.012,"ebony")
    _f=parent


func _quilt() -> void:
    var prev:=PackedVector3Array()
    for j in 35:
        var v:=float(j)/34.
        var row:=PackedVector3Array()
        for k in 41:
            var u:=float(k)/40.
            var hem:=maxf(.0,(v-.765)/.235)
            var x:=-.928+u*1.433+.037*sin(v*4.)+.032*cos(8.*v)*u
            var z:=-.386+minf(v,.765)*1.067+.053*sin(PI*hem*.55)
            var fold:=.012*sin(21.*u+3.*v)+.007*cos(53.*u-3.*v)+.004*sin(66.*v+u)
            var quilting:=.025*pow(sin(PI*8.*u)*sin(PI*7.*v),2.)
            var y:=.524+.084*smoothstep(.77,1.,u)+.036*sin(PI*v)+fold+quilting
            if hem>.0:
                z+=fold+quilting
                y-=hem*(.326+.057*sin(5.*u))+.029*hem*cos(18.*u)
            var point:=Vector3(x,y,z)
            row.append(point)
            if k>0 and j>0:
                var a:=prev[k-1]
                var b:=prev[k]
                var d:=row[k-1]
                var n:=(d-a).cross(b-a).normalized()
                var mat:="claret"
                if k==1 or k==40 or j==34 or j==31:mat="linen"
                elif k>36:mat="rosecloth"
                _quad(mat,a,b,point,d,n)
                _quad(mat,a,b,point,d,-n)
        if j==34:_path("linen",Array(row),.007,5)
        if j==1 or j==34:_rod("claret",row[38],row[40],.014,8)
        prev=row


func _cot() -> void:
    _mount("Cot")
    for sign_:float in [-1.,1.]:
        var x:=.952*sign_
        _box("iron",Vector3(0,.307,.391*sign_),Vector3(1.934,.064,.043),.007)
        for z:float in [-.379,.379]:
            _rod("paint",Vector3(x,.018,z),Vector3(x,.531,z),.026)
            _rod("ebony",Vector3(x,.0,z),Vector3(x,.043,z),.033)
            _ball("brass",Vector3(x,.547,z),Vector3(.062,.065,.062))
            _head(Vector3(x,.306,z+signf(z)*.022))
        _rod("paint",Vector3(x,.525,-.38),Vector3(x,.525,.38),.021)
        _rod("iron",Vector3(x,.285,-.38),Vector3(x,.285,.38),.023)
        for k in 9:
            var z:=.074*(k-4)
            _rod("paint",Vector3(x,.286,z),Vector3(x,.524,z),.009,7)
    for k in 14:_box("walnut",Vector3(-.894+.137*k,.337,.0),Vector3(.093,.029,.76))
    _box("linen",Vector3(.0,.427,.0),Vector3(1.862,.16,.805),.045)
    _box("canvas",Vector3(.0,.416,.403),Vector3(1.751,.014,.006))
    _ball("linen",Vector3(.681,.538,.016),Vector3(.492,.173,.714),Basis(Y,-.138))
    _box("linen",Vector3(.667,.514,.006),Vector3(.479,.086,.687),.036,Basis(Y,-.138))
    _quilt()
    # Two shoes tucked under the bed, one still standing upright.
    for sign_:float in [-1.,1.]:
        var old:=_push(Vector3(.43+.087*sign_,.0,.222+.034*sign_),Basis(Y,.429+.18*sign_))
        _box("ink",Vector3(.0,.015,.0),Vector3(.116,.03,.288),.013)
        _ball("ebony",Vector3(0,.056,.045),Vector3(.127,.083,.214))
        _cone("ebony",Vector3(.0,.052,-.066),Vector3(.0,.176,-.081),.069,.06)
        _rod("void",Vector3(.0,.176,-.081),Vector3(.0,.178,-.081),.048)
        for k in 3:
            _rod("canvas",Vector3(-.033,.091,.005+.022*k),Vector3(.033,.095,.017+.022*k),.003,5)
        _f=old


func _cupboard() -> void:
    _mount("Cupboard")
    _box("walnut",Vector3(.0,.072,.0),Vector3(1.38,.144,.556),.015)
    _box("walnut",Vector3(.0,1.015,-.279),Vector3(1.406,1.761,.044))
    for s:float in [-1.,1.]:
        _box("oak",Vector3(.697*s,1.012,.0),Vector3(.039,1.796,.577),.006)
        _box("pine",Vector3(.689*s,1.034,.283),Vector3(.031,1.817,.036),.005)
    for k in 4:
        _box("oak",Vector3(.0,.153+k*.579,.0),Vector3(1.386,.033,.558),.005)
    _box("oak",Vector3(.0,1.935,.0),Vector3(1.469,.064,.615),.01)
    _box("pine",Vector3(.0,1.894,.29),Vector3(1.427,.02,.027),.005)
    _box("oak",Vector3(.0,1.007,.0),Vector3(.032,1.775,.564))
    # One half lost its door. Hinge leaves and the original screw holes
    # remain beside bed sheets bundled in pairs.
    _box("walnut",Vector3(-.345,1.018,.281),Vector3(.638,1.734,.046),.008)
    for y:float in [.604,1.443]:
        _box("oak",Vector3(-.345,y,.305),Vector3(.522,.732,.012),.005)
        for s:float in [-1.,1.]:
            _box("pine",Vector3(-.345+.268*s,y,.303),Vector3(.016,.747,.018),.003)
            _box("pine",Vector3(-.345,y+.367*s,.303),Vector3(.548,.014,.018),.003)
    _handle(Vector3(-.064,.981,.311),.16)
    for y:float in [.217,1.001,1.741]:
        _box("iron",Vector3(.68,y,.304),Vector3(.062,.098,.009))
        _rod("oxide",Vector3(.656,y-.049,.305),Vector3(.656,y+.049,.305),.008)
        for v:float in [-.028,.028]:_head(Vector3(.688,y+v,.309),.006)
    for j in 3:
        var y:=.17+j*.579
        var count:=4 if j==1 else 3
        for k in count:
            var c:String=["linen","canvas","linen","claret"][k]
            var x:=.345+.017*cos(k+j)
            _rag(Vector3(x,y+k*.103,.058),.522,.431,.106,c,.047*sin(k*2.+j))
        _box("linen",Vector3(.312,y+count*.0515,.282),Vector3(.019,count*.104,.009))
        _box("linen",Vector3(.312,y+count*.103,.067),Vector3(.019,.007,.437))
    _stamp(44,Vector3(-.347,1.62,.312),.4,.076,"stencil",-.012)
    _tag(Vector3(.312,1.593,.289),"27",.137)
    _tag(Vector3(-.068,1.042,.351),"28",-.18)


func _bed() -> void:
    _cot()
    _cupboard()
    _wall("bed",Z,-1.429)
    _box("walnut",Vector3(.0,1.78,.036),Vector3(1.169,.184,.07),.01,Basis(Z,-.012))
    for k in 5:
        var x:float=(k-2)*.239
        _head(Vector3(x,1.735,.071),.009)
        _box("iron",Vector3(x,1.784,.076),Vector3(.052,.126,.012),.005)
        _path("brass",[Vector3(x,1.806,.08),Vector3(x,1.831,.151),Vector3(x,1.846,.19),Vector3(x,1.883,.203)],.011)
        _path("brass",[Vector3(x,1.76,.08),Vector3(x,1.724,.131),Vector3(x,1.749,.157)],.008)
        _ball("brass",Vector3(x,1.884,.202),Vector3(.029,.031,.029))
    _coat(Vector3(-.235,1.871,.177),"dusk")
    _tag(Vector3(.0,1.747,.161),"27",-.16)
    _tag(Vector3(.478,1.845,.197),"29",.22)
    _towel(Vector3(.275,1.849,.206),.267,.793)
    _path("linen",[Vector3(.212,1.814,.2),Vector3(.238,1.874,.17),Vector3(.285,1.816,.194)],.012)
    _wall("bed",Z,1.442)
    for y:float in [.22,.812]:
        _rod("iron",Vector3(-.489,y,.13),Vector3(.52,y,.13),.037)
    for i in 10:
        var x:=.087*(i-4.5)
        _box("oat",Vector3(x,.527,.132),Vector3(.069,.686,.181),.028)
        _box("oat",Vector3(x,.527,.208),Vector3(.034,.493,.045),.016)
        for y:float in [.231,.8]:
            _rod("oat",Vector3(x-.039,y,.137),Vector3(x+.039,y,.137),.076)
    _rod("oxide",Vector3(.499,.0,.13),Vector3(.499,2.685,.13),.027)
    for y:float in [.223,.852,2.303]:
        _rod("iron",Vector3(.499,y-.033,.13),Vector3(.499,y+.033,.13),.042)
        _box("iron",Vector3(.499,y,.055),Vector3(.047,.031,.109))
    _rod("brass",Vector3(.499,.869,.152),Vector3(.499,.869,.246),.014)
    _rod("ink",Vector3(.499,.869,.214),Vector3(.499,.869,.26),.049)
    _towel(Vector3(.187,.881,.229),.244,.408,"canvas")
    _box("canvas",Vector3(.187,.874,.136),Vector3(.242,.013,.193))
    _box("oak",Vector3(.019,1.302,.137),Vector3(1.067,.041,.262),.006)
    for x:float in [-.399,.419]:
        _path("iron",[Vector3(x,1.093,.018),Vector3(x,1.278,.236),Vector3(x,1.278,.023),Vector3(x,1.093,.018)],.009,6)
    _cup(Vector3(.202,1.3225,.176),-.594)
    _tin(Vector3(-.36,1.3225,.134),.082,.141,"aqua",true)
    _tin(Vector3(-.146,1.3225,.11),.072,.106,"ivory",true)
    _wall("bed",-X,.0)
    _box("rug",Vector3(.0,.0055,1.953),Vector3(1.631,.011,1.109),.003,Basis(Y,-.083))
    _wall("bed",-Z,.083)
    _box("woodgreen",Vector3(.0,.306,.054),Vector3(1.719,.611,.098),.009)
    for i in 11:
        _box("oak",Vector3(-.805+.161*i,.309,.109),Vector3(.142,.586,.012),.003)
    _rod("steel",Vector3(-.817,.638,.077),Vector3(.833,.638,.077),.024)
    _wall("bed",X,.88)
    _box("walnut",Vector3(.0,1.326,.031),Vector3(.596,.773,.046),.012,Basis(Z,-.042))
    _box("glass",Vector3(.0,1.326,.059),Vector3(.516,.697,.017),.008,Basis(Z,-.042))
    for i in 4:
        var y:float=1.386-.048*i
        _rod("iron",Vector3(-.238,y+.053,.071),Vector3(-.097+.02*i,y-.047,.071),.0025,5)


func _stamp(slot:int,p:Vector3,w:float,h:float,ink:="stencil",tilt:=.0,wear:=.56) -> void:
    _kit.stamp(ink,slot,_f*p,_f.basis.z,w,h,tilt,wear)


func _tin(p:Vector3,r:float,h:float,mat:String,label:=false,open:=false) -> void:
    var old:=_push(p)
    _rod(mat,Y*.003,Y*(h-.003),r,16)
    for y:float in [.005,h-.005]:
        _rod("steel",Y*(y-.005),Y*(y+.005),r+.004,16)
    if open:_rod("void",Y*h,Y*(h+.0007),r-.005,16)
    if label:
        # A partial band follows the tin. The two edges do not meet.
        var left:Vector3
        for k in 9:
            var a:=(k-4)*.367+.31
            var point:=Vector3(sin(a),.0,cos(a))*(r+.002)
            if k>0:
                var edge:=h*(.735-.083*smoothstep(5.,8.,k))
                _quad("label",left+Y*h*.23,point+Y*h*.23,point+Y*edge,left+Y*h*.734,point+left)
            left=point
        _box("claret",Vector3(.0,h*.514,r+.004),Vector3(r*.628,.021,.002))
    _f=old


func _gauge(p:Vector3,r:float,angle:float) -> void:
    var parent:=_push(p)
    _rod("ink",Z*(-.048),Z*.014,r+.008,24)
    _rod("milk",Z*.012,Z*.021,r,24)
    _ring("steel",Z*.02,Z,r,.009,24)
    _stamp(76,Z*.022,2.*r,2.*r,"graphite",.0,.246)
    var d:=Vector3(sin(angle),cos(angle),0.)
    _rod("ink",Z*.024-d*r*.19,Z*.024+d*r*.798,.0034,6)
    _rod("brass",Z*.021,Z*.028,.008,10)
    _f=parent


func _bucket(p:Vector3,r:float,h:float,mat:="steel",bail:=true) -> void:
    var parent:=_push(p)
    var prev:=X
    for i in range(1,21):
        var a:=TAU*i/20.
        var v:=Vector3(cos(a),0,sin(a))
        var b0:=prev*r*.765
        var b1:=v*r*.765
        var t0:=prev*r+Y*h
        var t1:=v*r+Y*h
        var n:=(prev+v).normalized()-Y*(r*.235/h)
        _quad(mat,b0,b1,t1,t0,n)
        _quad(mat,b0,b1,t1,t0,-n)
        prev=v
    _rod("iron",O,Y*.012,r*.772,20)
    _ring("iron",Y*h,Y,r,.008,20)
    _ring(mat,Y*h*.171,Y,r*.814,.006,20)
    if bail:
        for sign_:float in [-1.,1.]:
            _rod("iron",Vector3(sign_*(r-.019),h*.801,0),Vector3(sign_*(r+.015),h*.801,0),.016)
        var handle:Array=[]
        for i in 12:
            var a:=PI*i/11.
            handle.append(Vector3((r+.012)*cos(a),h*.801-r*.231*sin(a),(r+.018)*sin(a)))
        _path("iron",handle,.0045,6)
        _rod("walnut",handle[5]+X*.026,handle[6]-X*.026,.012)
    _f=parent


func _tiles(room:String,normal:Vector3,w:float,rows:int) -> void:
    _wall(room,normal)
    var cols:=roundi(w/.16)
    var space:=w/cols
    var top:=.105+rows*space
    _box("stone",Vector3(.0,top*.5,.007),Vector3(w-.022,top,.013))
    _box("iron",Vector3(.0,.051,.016),Vector3(w-.036,.1,.018))
    _box("aqua",Vector3(.0,top,.017),Vector3(w-.023,.032,.021),.004)
    for j in rows:
        for k in cols:
            var pt:=Vector3(-w*.5+(k+.5)*space,.105+space*(j+.5),.016)
            var cluster:=sin(k*1.03+j*.32)+.63*cos(1.13*j-k*.431)
            if cluster>.91 and _rng.randf()<.53:continue
            var mat:="aqua" if j==rows-2 else ("ivory" if _rng.randf()>.232 else "milk")
            var broken:=cluster>.74 and _rng.randf()<.49
            if not broken:
                _box(mat,pt,Vector3(space-.004,space-.004,_rng.randf_range(.006,.011)))
                continue
            var old:=_push(pt+Z*.005,Basis(Z,PI*.5*_rng.randi_range(0,3)))
            var r:=(space-.004)*.5
            var corner:=[Vector3(-r,-r,.0),Vector3(r,-r,.0),Vector3(r,r*.32,.0),Vector3(.29*r,.07*r,.0),
                Vector3(.271*r,.432*r,.0),Vector3(-.337*r,r,.0),Vector3(-r,r,.0)]
            for i in corner.size():
                var a:Vector3=corner[i]
                var b:Vector3=corner[(i+1)%corner.size()]
                _tri(mat,Vector3(-.013,-.009,.0),a,b,Z)
                if i>=2 and i<5:_quad("milk",a,b,b-Z*.009,a-Z*.009,(b-a).cross(Z))
            _f=old


func _basin_loop(w:float,d:float,r:float,y:float) -> Array:
    var pts:Array=[]
    for i in 4:
        var corner:=Vector3(1. if i==0 or i==3 else -1.,.0,1. if i<2 else -1.)
        for k in 7:
            var angle:=(i+k/6.)*PI*.5
            pts.append(Vector3(corner.x*(w-r)+cos(angle)*r,y,corner.z*(d-r)+sin(angle)*r))
    pts.append(pts[0])
    return pts


func _washtub() -> void:
    _mount("Washtub")
    var rows:=[_basin_loop(.566,.223,.181,.143),_basin_loop(.634,.267,.225,.188),
        _basin_loop(.754,.334,.256,.512),_basin_loop(.764,.346,.263,.568),
        _basin_loop(.802,.38,.28,.571),_basin_loop(.804,.383,.28,.542)]
    for i in range(rows.size()-1):
        for j in range(1,rows[i].size()):
            var a:Vector3=rows[i][j-1]
            var b:Vector3=rows[i][j]
            var c:Vector3=rows[i+1][j]
            var d:Vector3=rows[i+1][j-1]
            var n:=(b-a).cross(d-a).normalized()
            _quad("ivory",a,b,c,d,n)
            _quad("oat",a,b,c,d,-n)
    for j in range(1,rows[0].size()):
        _tri("milk",Y*.143,rows[0][j-1],rows[0][j],Y)
    _path("ink",rows[4],.009,7)
    _path("ivory",rows[3],.012,8)
    for sign_:float in [-1.,1.]:
        for side:float in [-1.,1.]:
            var foot:=Vector3(.53*sign_,.0,.204*side)
            _cone("iron",foot,foot+Vector3(.049*sign_,.21,.021*side),.042,.027)
            _box("iron",foot+Y*.019,Vector3(.114,.032,.104),.006)
    _rod("steel",Vector3(.416,.143,0),Vector3(.416,.151,0),.064)
    _rod("void",Vector3(.416,.15,0),Vector3(.416,.152,0),.044)
    for i in 4:
        var t:=X.rotated(Y,PI*i*.25)*.038
        _rod("steel",Vector3(.416,.153,.0)-t,Vector3(.416,.153,.0)+t,.003)
    _path("ink",[Vector3(.413,.06,.0),Vector3(.423,.082,-.236),Vector3(.41,.073,-1.05)],.042)
    _rag(Vector3(-.416,.149,.061),.257,.206,.047,"dusk",.21)
    # The drip strikes the listener's TUB coordinate. Its darker water
    # ring remains in the enamel, below the rag rather than on the floor.
    _rod("glass",Y*.1433,Y*.144,.182,32)
    _ring("steel",Y*.144,Y,.098,.0019,24)
    _ring("steel",Y*.144,Y,.059,.0016,24)
    _rod("oxide",Vector3(-1.43,2.218,.0),Vector3(4.04,2.218,.0),.064,16)
    for x:float in [-.708,.0,.199,1.83,3.586]:
        _rod("iron",Vector3(x-.047,2.218,0),Vector3(x+.047,2.218,0),.081,14)
    for x:float in [-.708,1.83,3.586]:
        _rod("iron",Vector3(x,2.28,0),Vector3(x,2.69,0),.017,8)
        _box("iron",Vector3(x,2.663,0),Vector3(.159,.033,.078),.008)
    _rod("oxide",Vector3(.0,2.079,.0),Vector3(.0,2.202,.0),.041)
    _rod("brass",Vector3(.0,2.065,.0),Vector3(.0,2.127,.0),.049,6)
    _ball("glass",Vector3(.0,2.052,.0),Vector3(.022,.049,.022))
    _stamp(61,Vector3(.712,1.909,-1.036),.642,.111,"graphite",.01)
    _towel(Vector3(-.37,.572,.398),.264,.326,"canvas")
    _box("canvas",Vector3(-.37,.577,.296),Vector3(.269,.015,.227))


func _washer() -> void:
    _mount("Washing")
    _box("iron",Y*.075,Vector3(.801,.15,.752),.024)
    _box("sage",Vector3(.0,.758,-.061),Vector3(.914,1.224,.715),.028)
    _box("oat",Vector3(.0,.773,.306),Vector3(.847,1.131,.056),.022)
    _box("iron",Vector3(.0,1.382,-.046),Vector3(.938,.039,.824),.009)
    _box("milk",Vector3(.0,1.415,-.046),Vector3(.947,.041,.832),.012)
    var c:=Vector3(.0,.711,.336)
    _rod("iron",c,c+Z*.038,.343,36)
    _ring("steel",c+Z*.05,Z,.288,.038,32)
    _rod("ink",c+Z*.036,c+Z*.082,.271,32)
    _ring("steel",c+Z*.08,Z,.233,.021,28)
    _ball("glass",c+Z*.079,Vector3(.439,.063,.439),Basis(X,PI*.5))
    for k in 12:
        _head(c+Vector3(cos(PI*k/6.)*.335,sin(PI*k/6.)*.335,.04),.011)
    _box("steel",c+Vector3(-.317,.0,.072),Vector3(.089,.223,.047),.013)
    _rod("iron",c+Vector3(-.338,-.151,.091),c+Vector3(-.338,.151,.091),.024)
    _box("steel",c+Vector3(.321,.0,.081),Vector3(.104,.145,.041),.011)
    _handle(c+Vector3(.36,.0,.095),.139,false,"ink")
    _box("paint",Vector3(.0,1.214,.358),Vector3(.786,.186,.07),.01)
    _gauge(Vector3(-.25,1.214,.406),.064,-.937)
    for k in 4:
        var x:float=-.097+.088*k
        _rod("iron",Vector3(x,1.231,.392),Vector3(x,1.231,.416),.031)
        _rod("red" if k==1 else "ink",Vector3(x,1.231,.416),Vector3(x,1.231,.432),.023)
    _stamp(34,Vector3(-.052,1.163,.394),.139,.037)
    _stamp(56,Vector3(.124,1.163,.394),.123,.035)
    _rod("ink",Vector3(.278,1.214,.384),Vector3(.278,1.214,.43),.061,16)
    _box("ivory",Vector3(.278,1.214,.435),Vector3(.017,.077,.009),.003,Basis(Z,-.45))
    for x:float in [-.342,.348]:_head(Vector3(x,1.263,.396))
    for i in 7:_box("ink",Vector3(-.195+i*.061,.261,.336),Vector3(.044,.014,.006))
    _path("ink",[Vector3(-.348,1.31,-.27),Vector3(-.571,1.314,-.21),Vector3(-.694,1.43,-.14),
        Vector3(-.732,1.34,-.037),Vector3(-.673,.517,.072),Vector3(-.604,.107,.079),
        Vector3(-.448,.064,.117),Vector3(-.376,.064,.106)],.026)
    _rag(Vector3(.183,1.438,.023),.385,.351,.089,"linen",-.05)
    _tin(Vector3(-.25,1.436,.031),.09,.192,"oat",true)


func _rack(levels:Array,planks:="oak",paint:="iron") -> void:
    var w:=_size.x
    var d:=_size.z
    var h:=_size.y
    for side:float in [-1.,1.]:
        for end:float in [-1.,1.]:
            var corner:=Vector3(side*(w*.5-.026),.0,end*(d*.5-.026))
            _box(paint,corner+Y*h*.5,Vector3(.041,h,.042),.005)
            _box("iron",corner+Y*.018,Vector3(.052,.036,.052),.005)
        var x:=(w*.5-.038)*side
        _rod("oxide",Vector3(-x,.127,-d*.5+.017),Vector3(x,h-.087,-d*.5+.017),.009,7)
        for v:float in levels:
            _box(paint,Vector3(x,v-.051,.0),Vector3(.044,.048,d-.04),.004)
            _head(Vector3(x,v-.012,d*.5-.003),.011)
            _head(Vector3(x,v-.063,d*.5-.003),.009)
    for v:float in levels:
        var step:=(d-.073)/3.
        for i in 3:
            _box(planks,Vector3(.0,v-.018,(i-1)*step),Vector3(w-.051,.036,step-.003),.004)
        _box(paint,Vector3(.0,v-.048,d*.5-.048),Vector3(w-.049,.037,.019),.003)


func _boiler() -> void:
    _tiles("boiler",Z,5.46,10)
    _tiles("boiler",X,4.23,9)
    _tiles("boiler",-X,4.23,9)
    _washtub()
    _washer()
    _mount("LaundryRack")
    _rack([.145,.56,.973,1.401,1.923],"walnut","paint")
    _bucket(Vector3(-.409,.145,.0),.18,.282,"oat")
    _bucket(Vector3(.123,.145,.041),.194,.255)
    for i in 3:
        for j in 3:
            var m:String=["linen","canvas","linen","claret"][((i+j)%4)]
            _rag(Vector3((j-1)*.471,.56+i*.089,.0),.425,.44,.092,m,.056*cos(i*.7+j))
    _tag(Vector3(-.469,.825,.226),"28",-.18)
    _tag(Vector3(.0,.827,.233),"25",.069)
    _tag(Vector3(.476,.823,.229),"26",.027)
    _tin(Vector3(-.516,.973,.043),.114,.226,"ivory",true)
    _tin(Vector3(-.305,.973,.018),.076,.164,"paint",true)
    _tin(Vector3(-.117,.973,.139),.079,.152,"red")
    _box("paper",Vector3(.336,1.119,-.062),Vector3(.381,.292,.301),.007)
    _stamp(44,Vector3(.336,1.159,.091),.311,.067,"graphite")
    for x:float in [.266,.411]:_box("canvas",Vector3(x,1.122,.094),Vector3(.015,.302,.008))
    for k in 4:
        var x:float=-.539+k*.318
        _rag(Vector3(x,1.401,-.016),.296,.381,.137,"dusk" if k%2 else "claret",.04*k)
        _rag(Vector3(x+.011,1.536,.005),.28,.4,.123,"linen",.022*k)
    _rod("canvas",Vector3(-.746,1.842,.273),Vector3(.749,1.842,.273),.009)
    for k in 2:
        var x:float=-.338+.75*k
        _towel(Vector3(x,1.849,.298),.503,.689 if k else .572,"linen" if k else "dusk")
        for side:float in [-1.,1.]:
            _box("pine",Vector3(x+.192*side,1.86,.291),Vector3(.017,.097,.022),.005,Basis(X,-.17))
    _wall("boiler",Z,1.191)
    _box("iron",Vector3(.0,1.27,.065),Vector3(1.122,.087,.081),.007)
    for x:float in [-.442,.0,.436]:
        _path("steel",[Vector3(x,1.269,.107),Vector3(x,1.244,.226),Vector3(x,1.103,.252)],.024)
        _rod("oxide",Vector3(x,1.299,.133),Vector3(x,1.416,.133),.016)
        _rod("ivory",Vector3(x-.046,1.413,.133),Vector3(x+.046,1.413,.133),.016)
    _rod("oxide",Vector3(.203,1.299,.082),Vector3(.203,2.69,.082),.033)
    _wall("boiler",X,.08)
    for i in 13:
        var p:=Vector3(_rng.randf_range(-1.32,1.11),.006,_rng.randf_range(.07,.478))
        var d:=X.rotated(Y,_rng.randf_range(.0,TAU))
        var edge:=_rng.randf_range(.032,.119)
        _tri("milk",p,p+d*edge,p+(Y.cross(d)+d*.35)*edge*.78,Y)


func _table(key:String,shop:=false) -> void:
    _mount(key)
    var w:=_size.x
    var d:=_size.z
    var h:=_size.y
    var frame:="paint" if shop else "walnut"
    for side:float in [-1.,1.]:
        var x:=(w*.5-.072)*side
        var z:=(d*.5-.069)*side
        for sign_:float in [-1.,1.]:
            _box(frame,Vector3(x,.379,sign_*z),Vector3(.076,.758,.076),.005)
            _box("iron",Vector3(x,.032,sign_*z),Vector3(.084,.064,.084),.005)
        _box(frame,Vector3(x,.162,.0),Vector3(.049,.082,d-.118),.005)
        _box(frame,Vector3(x,.63,.0),Vector3(.063,.192,d-.126),.004)
        _box(frame,Vector3(.0,.648,z),Vector3(w-.146,.174,.071),.005)
    _box(frame,Vector3(.0,.177,-d*.5+.068),Vector3(w-.135,.073,.043),.006)
    _box(frame,Vector3(.0,.566,.0),Vector3(w-.071,.036,d-.066),.004)
    # Reserve the exact top plane for the pickups in Plan.SUPPLIES.
    var boards:=4 if shop else 1
    for i in boards:
        var z:=((i+.5)/boards-.5)*d
        _box("oak",Vector3(.0,h-.039,z),Vector3(w,.078,d/boards-.002),.007)
    for i in 2:
        var x:=(i-.5)*(w*.5-.082)
        _box("woodgreen" if shop else "oak",Vector3(x,.657,d*.5-.032),Vector3(w*.5-.119,.131,.055),.007)
        _handle(Vector3(x,.657,d*.5-.005),.126,true,"iron" if shop else "brass")
        if shop:
            for z:float in [-.309,.309]:_head(Vector3(x*1.83,h,z),.012,"steel",Y)


func _padlock(p:Vector3) -> void:
    var parent:=_push(p,Basis(Z,-.092))
    _path("steel",[Vector3(-.023,-.067,.0),Vector3(-.023,-.024,.0),Vector3(-.014,-.006,.0),
        Vector3(.0,.0,.0),Vector3(.014,-.006,.0),Vector3(.023,-.024,.0),Vector3(.023,-.067,.0)],.008)
    _box("brass",Vector3(.0,-.091,.0),Vector3(.084,.075,.038),.008)
    _rod("ink",Vector3(.0,-.089,.018),Vector3(.0,-.089,.021),.008)
    _box("ink",Vector3(.0,-.097,.021),Vector3(.006,.017,.003))
    _f=parent


func _locker(key:String,count:int) -> void:
    _mount(key)
    var w:=_size.x
    var h:=_size.y
    var d:=_size.z
    var pitch:=(w-.046)/count
    var z:=d*.5
    _box("iron",Vector3(.0,.054,.0),Vector3(w-.104,.108,d-.043),.012)
    _box("paint",Vector3(.0,h*.5+.044,-.026),Vector3(w,h-.105,d-.054),.016)
    _box("steel",Vector3(.0,h-.022,-.006),Vector3(w,.036,d-.007),.005)
    _box("ink",Vector3(.0,h*.5+.053,z-.049),Vector3(w-.044,h-.158,.014))
    for k in count:
        var x:=(k+.5-count*.5)*pitch
        var mat:="sage" if k==1 else "paint"
        var local:=_push(Vector3(x,.0,z-.016),Basis(Z,.003*(k-1)))
        _box(mat,Vector3(.0,h*.5+.054,-.014),Vector3(pitch-.018,h-.176,.042),.009)
        for group:float in [.281,h-.366]:
            for i in 5:
                var c:=Vector3(.0,group+i*.036,.008)
                _box("ink",c,Vector3(pitch*.599,.019,.004))
                _box(mat,c+Vector3(.0,.007,.008),Vector3(pitch*.611,.022,.021),.003,Basis(X,-.488))
        var lock:=Vector3(pitch*.325,h*.466,.009)
        _box("iron",lock,Vector3(.077,.16,.012),.005)
        _handle(lock,.092,false,"steel")
        if k==0:_padlock(lock+Vector3(.0,.028,.051))
        if k==2:_tag(lock+Vector3(.0,.049,.043),"31",.09)
        _box("iron",Vector3(.0,h-.524,.011),Vector3(.196,.112,.01),.003)
        _box("paper",Vector3(.0,h-.524,.018),Vector3(.169,.091,.005),.002)
        _digits(Vector3(.0,h-.524,.022),str(11+k),.061)
        for y:float in [.266,.902,h-.213]:
            var hinge:=Vector3(.012-.5*pitch,y,.019)
            _rod("iron",hinge-Y*.061,hinge+Y*.061,.012)
        _f=local


func _radio() -> void:
    var parent:=_push(Vector3(-.508,.81,-.068),Basis(Y,.245))
    _box("ebony",Vector3(.0,.032,.0),Vector3(.303,.061,.17),.012)
    _box("paint",Vector3(.0,.151,.0),Vector3(.399,.257,.217),.019)
    _box("iron",Vector3(.0,.159,.103),Vector3(.367,.207,.026),.008)
    _box("ink",Vector3(-.089,.161,.117),Vector3(.154,.173,.013),.003)
    for i in 13:
        _rod("steel",Vector3(-.164,.087+.012*i,.126),Vector3(-.013,.087+.012*i,.126),.0033,6)
    _box("brass",Vector3(.088,.209,.118),Vector3(.151,.064,.009),.003)
    _box("label",Vector3(.088,.209,.125),Vector3(.132,.048,.009))
    for i in 19:
        var h:=.016 if i%3==0 else .009
        _box("lead",Vector3(.033+i*.006,.225-.5*h,.131),Vector3(.0017,h,.002))
    _box("red",Vector3(.073,.21,.132),Vector3(.002,.037,.003))
    for i in 2:
        var c:=Vector3(.052+i*.067,.119,.124)
        _rod("ink",c,c+Z*.024,.029,16)
        _rod("brass",c+Z*.024,c+Z*.028,.016)
        _box("ivory",c+Z*.029,Vector3(.004,.033,.003),.0,Basis(Z,.723-1.071*i))
    _path("ebony",[Vector3(-.101,.275,.0),Vector3(-.101,.327,.0),Vector3(.101,.327,.0),Vector3(.101,.275,.0)],.012)
    _rod("ebony",Vector3(-.16,.258,-.076),Vector3(-.16,.323,-.076),.019)
    _rod("steel",Vector3(-.16,.299,-.076),Vector3(-.212,.739,-.127),.004)
    _ball("ink",Vector3(-.212,.739,-.127),Vector3(.012,.012,.012))
    # A loose cable from the receiver curls down the far edge of the desk.
    var coil:=[Vector3(-.187,.126,.055),Vector3(-.249,.063,.078)]
    for i in 58:
        var a:=float(i)*.866
        coil.append(Vector3(-.244+.016*cos(a),.024+.013*sin(a),.096+.005*i))
    coil.append(Vector3(-.167,.013,.406))
    _path("ink",coil,.004,5)
    _box("ebony",Vector3(-.124,.034,.337),Vector3(.091,.061,.149),.016,Basis(Y,-.16))
    for i in 5:_box("ink",Vector3(-.116,.065,.271+.013*i),Vector3(.057,.003,.004))
    _f=parent


func _journal() -> void:
    var parent:=_push(Vector3(.492,.811,.027),Basis(Y,-.14))
    _box("woodgreen",Y*.008,Vector3(.433,.016,.298),.006)
    _rod("ebony",Vector3(.0,.013,-.149),Vector3(.0,.013,.149),.013)
    for sign_:float in [-1.,1.]:
        var b:=_push(Vector3(sign_*.104,.027,.0),Basis(Z,-.051*sign_))
        _box("paper",O,Vector3(.201,.021,.28),.002)
        _box("claret",Vector3(-.067,.0112,.0),Vector3(.0018,.001,.256))
        for k in 14:
            _box("lead",Vector3(.0,.011,-.078+k*.015),Vector3(.178,.0006,.0009))
        if sign_>.0:
            var prev:=_push(Vector3(.0,.0122,-.109),Basis(X,-PI*.5))
            _stamp(9,O,.145,.028,"graphite",.0,.243)
            _f=prev
        else:
            _box("claret",Vector3(-.021,.0119,-.115),Vector3(.123,.001,.008))
        for row in (11 if sign_<.0 else 6):
            var x:float=-.057
            for k in _rng.randi_range(1,3):
                var l:=_rng.randf_range(.022,.041)
                var a:float=.022*sin(row+k)
                _box("lead",Vector3(x+l*.5,.0118,-.084+.015*row),Vector3(l,.0005,.003),.0,Basis(Y,a))
                x+=l+.004
        _f=b
    var end:=Vector3(.046,.044,.095)
    _rod("paint",end,end+Vector3(.132,.0,-.083),.005)
    _cone("steel",end,end-Vector3(.013,.0,-.008),.005,.001,8)
    _f=parent


func _watch() -> void:
    _table("PostTable")
    _radio()
    _journal()
    _cup(Vector3(.574,.81,-.283),.136)
    _paper(Vector3(-.073,.81,-.308),.277,.147,.079,4)
    _locker("Lockers",3)
    _wall("watch",X,.708)
    _box("woodgreen",Vector3(.0,1.56,.039),Vector3(1.132,.773,.069),.011)
    _box("walnut",Vector3(.0,1.56,.078),Vector3(1.051,.706,.031))
    for i in 8:
        var x:=(i%4-1.5)*.242
        var y:=1.741-floorf(i*.25)*.309
        _box("paper",Vector3(x,y+.082,.097),Vector3(.093,.053,.005),.0,Basis(Z,-.036))
        _stamp(65+i,Vector3(x,y+.082,.101),.063,.045,"graphite")
        _path("brass",[Vector3(x,y,.089),Vector3(x,y-.009,.144),Vector3(x,y+.014,.163)],.008)
        if i==2 or i==7:continue
        _ring("steel",Vector3(x,y-.023,.146),Z,.029,.003,12)
        _rod("brass",Vector3(x,y-.052,.142),Vector3(x-.017,y-.164,.148),.006)
        _box("brass",Vector3(x-.007,y-.145,.145),Vector3(.034,.012,.009))
        if i%3==0:_tag(Vector3(x+.011,y,.165),str(25+i),.142)
    _wall("watch",Z,.232)
    var clock_center:=Vector3(.0,1.964,.074)
    _rod("ebony",clock_center-Z*.072,clock_center,.248,30)
    _rod("milk",clock_center,clock_center+Z*.011,.223,30)
    _ring("brass",clock_center+Z*.01,Z,.227,.006,32)
    for j in 12:
        var a:=PI*j/6.
        _box("ink",clock_center+Vector3(.19*sin(a),.19*cos(a),.013),Vector3(.016,.039,.004),.0,Basis(Z,-a))
    _rod("ink",clock_center+Z*.018,clock_center+Vector3(-.077,.084,.018),.007,7)
    _rod("ink",clock_center+Z*.022,clock_center+Vector3(.134,-.076,.022),.005,7)
    _head(clock_center+Z*.024,.013,"red")


func _jar(p:Vector3,r:float,h:float,mat:String,variant:int) -> void:
    # Rolled lids, a fluid line behind the shoulder, and an old paper
    # inventory slip on every fourth jar. Two widths share one shelf.
    var old:=_push(p,Basis(Y,.42*cos(2.16*variant)))
    _cone(mat,O,Y*.017,r*.912,r,16)
    _rod(mat,Y*.017,Y*(h*.759),r,16)
    _cone(mat,Y*(h*.759),Y*(h*.892),r,r*.657,16)
    _rod("bottle",Y*(h*.892),Y*(h-.012),r*.669,16)
    _rod("glass",Y*(h*.714),Y*(h*.738),r*1.013,16)
    var lid:String=["steel","oat","oxide","paint"][variant%4]
    _rod(lid,Y*(h-.025),Y*h,r*.747,16)
    _rod("iron",Y*(h-.018),Y*(h-.012),r*.773,16)
    if variant%4==0:
        _box("label",Vector3(0.,h*.46,r+.002),Vector3(.089,.053,.004),.0,Basis(Z,-.064))
        _stamp(30,Vector3(0.,h*.46,r+.0045),.072,.024,"graphite",-.064,.29)
    elif variant%6==1:
        _cone("linen",Y*(h-.056),Y*(h-.017),r*.961,r*.684,12)
        _ring("canvas",Y*(h-.021),Y,r*.727,.005,12)
    _f=old


func _pantry(key:String,deep:bool) -> void:
    _mount(key)
    var levels:=[.119,.492,.897,1.281,1.595,_size.y-.009]
    _rack(levels,"oak","oxide")
    var width:=_size.x
    var d:=_size.z
    for level in 5:
        var y:float=levels[level]
        var count:=floori((width-.16)/.247)
        var span:=(width-.154)/count
        var start:=-width*.5+.077+.5*span
        var depth:float=levels[level+1]
        var limit:=depth-y-.11
        for k in count:
            var x:=start+k*span
            var id:=level*17+k
            var alias:=(id*7+level*3)%11
            if alias==4:continue
            if level==0 and k<=2:continue
            var r:=_rng.randf_range(.076,.097)
            var h:=limit*_rng.randf_range(.73,1.)
            var p:=Vector3(x,y,d*.5-r-_rng.randf_range(.039,.108))
            if alias==6 or level==2 and k>=2 and k<=4:
                _tin(p,r,h,"oat" if k%2 else "oxide",true)
            else:
                var mat:String=["tea","bottle","glass","tea","bottle"][id%5]
                _jar(p,r,h,mat,id)
            if (level==1 or level==3) and (deep or k%2==0):
                _jar(Vector3(x+.01,y,-.132),.083,limit*.952,"bottle",id+7)
    var x:=-width*.5+.474
    _crate(Vector3(x,.119,.0),.716,.421,.261)
    _stamp(8,Vector3(x,.286,.214),.428,.083)
    var pile:=Vector3(width*.248,_size.y-.009,.0)
    _rag(pile,.473,.384,.142,"canvas",.09)
    _rag(pile+Vector3(-.034,.137,.018),.398,.366,.12,"dusk",-.171)
    _tin(Vector3(-width*.216,_size.y-.009,.018),.137,.22,"paint",false,true)
    _tin(Vector3(-width*.216+.253,_size.y-.009,-.071),.094,.181,"oat",true)


func _crate(p:Vector3,w:float,d:float,h:float) -> void:
    var old:=_push(p)
    var board:=(h-.012)/3.
    _box("walnut",Y*.013,Vector3(w,.026,d))
    for sign_:float in [-1.,1.]:
        var x:=sign_*(.5*w-.024)
        var z:=sign_*(.5*d-.011)
        for end:float in [-1.,1.]:
            _box("oak",Vector3(x,h*.5,end*(.5*d-.041)),Vector3(.046,h,.051),.003)
        for i in 3:
            _box("pine" if i==1 else "oak",Vector3(.0,(i+.5)*board,z),Vector3(w,board-.008,.021),.003)
            _box("oak",Vector3(x,(i+.5)*board,.0),Vector3(.022,board-.007,d-.032),.002)
            _head(Vector3(x,(i+.5)*board,d*.5),.006,"iron")
    _f=old


func _meter_face(p:Vector3,index:int) -> void:
    var old:=_push(p)
    _box("ebony",Vector3(.0,.0,.024),Vector3(.357,.438,.057),.027)
    _box("oat",Vector3(.0,.016,.083),Vector3(.318,.373,.102),.02)
    _box("iron",Vector3(.0,.053,.143),Vector3(.239,.206,.019),.009)
    _box("milk",Vector3(.0,.053,.155),Vector3(.214,.182,.008),.003)
    _box("ink",Vector3(.0,.085,.161),Vector3(.184,.057,.006))
    _digits(Vector3(-.011,.086,.165),str(4167+index*9),.041,"paper")
    _box("red",Vector3(.066,.086,.166),Vector3(.027,.047,.005))
    _box("ebony",Vector3(.0,-.002,.164),Vector3(.175,.025,.007))
    _box("steel",Vector3(.0,-.002,.168),Vector3(.147,.005,.002))
    _box("ink",Vector3(.0,-.167,.096),Vector3(.241,.094,.084),.009)
    for x:float in [-.121,.121]:
        _head(Vector3(x,.162,.135),.008,"brass")
        _head(Vector3(x,-.084,.135),.008,"brass")
        var pin:=Vector3(.71*x,-.228,.103)
        _rod("milk",pin-Y*.064,pin,.027)
        _rod("ink",pin-Y*.087,pin-Y*.064,.021)
        _path("ink",[pin-Y*.087,pin-Y*.176,Vector3(x,-.266,.047),Vector3(x,-.133,.01)],.008,6)
    _stamp(40,Vector3(.0,-.083,.139),.202,.042,"graphite")
    var cord:=Vector3(.12,-.082,.141)
    _path("brass",[cord,cord+Vector3(.021,-.088,.016),cord+Vector3(.043,-.021,.001)],.002,5)
    _ball("steel",cord+Vector3(.021,-.088,.016),Vector3(.025,.025,.011))
    _f=old


func _broom(p:Vector3,angle:float) -> void:
    var old:=_push(p,Basis(Z,angle))
    _rod("pine",Y*.211,Y*1.596,.018,12)
    _rod("walnut",Y*.19,Y*.377,.032)
    for i in 21:
        var x:float=.014*(i-10)
        var top:=Vector3(x*.136,.484,.0)
        var base:=Vector3(x,.016-x*sin(angle),.024*sin(i))
        _cone("canvas" if i%3 else "pine",base,top,.019,.005,6)
    for y:float in [.102,.218,.314]:
        _box("walnut",Y*y,Vector3(.324*(1.-y*1.56),.012,.071),.004)
    _f=old


func _meter() -> void:
    _pantry("Store",false)
    _mount("Fuses")
    _box("paint",Vector3(.0,.881,-.118),Vector3(1.838,1.702,.112),.018)
    for i in 8:
        _box("oak",Vector3((i-3.5)*.216,.893,-.046),Vector3(.211,1.595,.044),.006)
    _box("iron",Vector3(.0,1.714,-.036),Vector3(1.86,.043,.236),.008)
    for k in 4:
        var x:=.426*(k-1.5)
        _meter_face(Vector3(x,1.219,-.024),k)
        _box("ebony",Vector3(x,.637,.018),Vector3(.286,.294,.083),.011)
        _box("paper",Vector3(x,.428,-.018),Vector3(.175,.052,.009))
        _stamp(65+k,Vector3(x,.428,-.012),.08,.044,"graphite")
        for sign_:float in [-1.,1.]:
            var px:=x+.071*sign_
            _rod("ivory",Vector3(px,.651,.059),Vector3(px,.651,.112),.062,16)
            _cone("ink",Vector3(px,.651,.106),Vector3(px,.651,.149),.049,.042,12)
            _rod("paper",Vector3(px,.651,.148),Vector3(px,.651,.157),.018)
            _path("ink",[Vector3(px,.769,.014),Vector3(px,.93,.039),Vector3(px,1.025,.041)],.01)
            _path("ink",[Vector3(px,.514,.017),Vector3(px,.328,.016),Vector3(px+.028,.272,.016),Vector3(px+.096,.247,.016)],.009)
        _path("ink",[Vector3(x,1.416,.028),Vector3(x,1.747,.01),Vector3(x*.95,1.853,-.028),
            Vector3(x*.72,1.918,-.072),Vector3(x*.62,2.035,-.079),Vector3(x*.62,2.69,-.079)],.013)
    _box("steel",Vector3(.0,.254,.013),Vector3(1.746,.098,.067),.008)
    _box("steel",Vector3(.0,2.227,-.086),Vector3(.962,.068,.074),.005)
    _box("label",Vector3(.0,1.594,-.014),Vector3(.661,.142,.019),.004)
    _stamp(7,Vector3(.0,1.594,-.001),.613,.111,"graphite")
    _broom(Vector3(1.236,.0,.492),-.178)
    _bucket(Vector3(1.006,.0,.643),.142,.289)
    _paper(Vector3(.665,.003,.63),.237,.309,-.339)
    _paper(Vector3(.549,.006,.764),.23,.287,.172)
    # A bent mop leans into the dead corner behind the pail.
    _rod("oak",Vector3(1.485,.064,.378),Vector3(1.197,1.487,.341),.017)
    _box("pine",Vector3(1.45,.061,.377),Vector3(.39,.061,.077),.004,Basis(Y,.376))
    for k in 12:
        _rod("dusk" if k%4 else "linen",Vector3(1.304+.027*k,.04,.371),
            Vector3(1.292+.028*k,.014,.504+.038*sin(1.972*k)),.013,6)


func _flange(p:Vector3,n:Vector3,r:float,count:=8) -> void:
    var a:=n.cross(Y if absf(n.y)<.8 else X).normalized()
    var b:=n.cross(a)
    _rod("iron",p-n*.027,p+n*.026,r,18)
    _rod("oxide",p-n*.003,p+n*.003,r+.003,18)
    for k in count:
        var v:=p+(a*cos(TAU*k/count)+b*sin(TAU*k/count))*r*.816
        _rod("steel",v-n*.039,v+n*.038,.016,6)


func _wheel(p:Vector3,r:float,mat:="iron") -> void:
    _ring(mat,p,Z,r,.012,20)
    _rod("iron",p-Z*.092,p+Z*.012,.025)
    for k in 5:
        var edge:=Vector3(cos(TAU*k/5.),sin(TAU*k/5.),.0)*r
        _rod(mat,p-Z*.018,p+edge,.009,7)
    _head(p+Z*.013,.019,"brass")


func _electric(p:Vector3,r:float,length:float) -> void:
    var old:=_push(p)
    var d:=length*.5
    _rod("paint",-X*d,X*d,r,18)
    for k in 18:
        var rot:=Basis(X,TAU*k/18.)
        _box("paint",rot*Y*(r+.01),Vector3(length*.834,.025,.009),.003,rot)
    _box("iron",Vector3(.0,r+.018,.0),Vector3(length*.475,.068,.123),.005)
    for s:float in [-1.,1.]:
        _rod("iron",s*X*(d-.032),s*X*(d+.016),r+.018,18)
        _cone("paint",s*X*(d+.014),s*X*(d+.048),r*.871,r*.686,14)
    _rod("steel",Vector3(d+.05,.0,.0),Vector3(d+.155,.0,.0),r*.227)
    _f=old


func _sump() -> void:
    _mount("Sediment")
    _box("stone",Y*.122,Vector3(1.397,.24,.836),.024)
    _box("iron",Y*.26,Vector3(1.316,.061,.737),.009)
    for x:float in [-.614,.614]:
        for z:float in [-.324,.324]:_head(Vector3(x,.291,z),.023,"steel",Y)
    # Settling vessel on two short legs. A thin sight tube runs beside
    # the main cylinder, held between separate unions at its ends.
    var p:=Vector3(-.284,.0,-.013)
    for x:float in [-.216,.216]:
        _box("iron",p+Vector3(x,.415,.0),Vector3(.106,.256,.43),.01)
    _ball("oxide",p+Y*.566,Vector3(.65,.373,.65))
    _rod("paint",p+Y*.566,p+Y*1.178,.326,28)
    _ball("paint",p+Y*1.174,Vector3(.649,.291,.649))
    for y:float in [.604,1.167]:
        _flange(p+Y*y,Y,.358,12)
        _rod("brass",p+Vector3(.0,y,.287),p+Vector3(.0,y,.411),.028)
    _rod("glass",p+Vector3(.0,.605,.395),p+Vector3(.0,1.161,.395),.019)
    for k in 12:_rod("oat",p+Vector3(-.019,.661+k*.04,.407),p+Vector3(.019,.661+k*.04,.407),.003,5)
    _rod("iron",p+Vector3(.0,1.283,.0),p+Vector3(.0,1.42,.0),.037)
    _gauge(p+Vector3(.0,1.361,.07),.093,1.13)
    _path("oxide",[Vector3(-.284,.942,-.151),Vector3(-.284,.942,-.593),
        Vector3(-.284,1.03,-.724),Vector3(-.284,1.137,-.783),Vector3(-.284,2.69,-.783)],.085,16)
    _flange(Vector3(-.284,1.817,-.783),Y,.14)
    _flange(Vector3(-.284,2.485,-.783),Y,.14)
    _box("iron",Vector3(.311,.366,.0),Vector3(.509,.149,.388),.009)
    _electric(Vector3(.332,.59,.0),.139,.469)
    _path("iron",[Vector3(.634,.591,.0),Vector3(.651,.645,.0),Vector3(.651,.922,.0),
        Vector3(.593,1.019,.0),Vector3(.524,1.037,.0),Vector3(.0,1.037,.0)],.059,14)
    _flange(Vector3(.131,1.037,.0),X,.105)
    _flange(Vector3(.461,1.037,.0),X,.105)
    _ball("oxide",Vector3(.286,1.037,.056),Vector3(.179,.174,.181))
    _wheel(Vector3(.286,1.037,.215),.131)
    _box("paper",Vector3(.362,.122,.42),Vector3(.512,.125,.006))
    _stamp(25,Vector3(.362,.122,.424),.389,.084,"graphite",-.011)
    _wall("sump",Z,.977)
    _box("paint",Vector3(.0,1.291,.092),Vector3(.588,.766,.173),.018)
    _box("sage",Vector3(.0,1.291,.185),Vector3(.551,.728,.025),.008)
    _stamp(13,Vector3(.0,1.486,.201),.451,.095,"graphite",.044)
    _rod("iron",Vector3(.0,1.258,.191),Vector3(.0,1.258,.232),.081,14)
    _rod("ink",Vector3(.0,1.258,.233),Vector3(-.12,1.116,.28),.018)
    _ball("ebony",Vector3(-.12,1.116,.28),Vector3(.063,.063,.078))
    for i in 3:
        var x:=.099*i-.099
        _path("ink",[Vector3(x,.951,.083),Vector3(x,.62,.083),Vector3(x-.135,.51,.099),
            Vector3(-.524,.438+.046*i,.114),Vector3(-1.06,.464,.721)],.014)
    _box("void",Vector3(-.66,.003,1.754),Vector3(1.303,.005,.588))
    for sign_:float in [-1.,1.]:
        _box("iron",Vector3(-.66,.013,1.754+sign_*.292),Vector3(1.32,.021,.036),.004)
        _box("iron",Vector3(-.66+sign_*.651,.013,1.754),Vector3(.034,.021,.59),.004)
    for i in 23:_box("oxide",Vector3(-1.277+i*.056,.013,1.754),Vector3(.012,.017,.552))
    for i in 6:_box("iron",Vector3(-.66,.01,1.526+.091*i),Vector3(1.283,.01,.017))


func _storage() -> void:
    _pantry("PantryShelf",true)
    _table("PantryTable")
    _crate(Vector3(-.535,.81,-.068),.349,.519,.161)
    _jar(Vector3(-.531,.837,-.142),.102,.263,"tea",11)
    _jar(Vector3(-.529,.837,.074),.083,.22,"bottle",3)
    _paper(Vector3(.481,.811,.072),.213,.311,.188,9)
    _paper(Vector3(.533,.826,.047),.217,.282,-.106)
    _tin(Vector3(.647,.811,-.237),.087,.173,"paint",true)
    _tin(Vector3(.421,.811,-.263),.069,.132,"oxide",false,true)
    var parent:=_push(Vector3(.624,.907,.224),Basis(Z,PI*.5)*Basis(X,.327))
    _tin(Vector3(.0,-.012,.0),.086,.199,"oat",true)
    _f=parent
    _crate(Vector3(-.284,.0,.031),.635,.472,.412)
    for i in 3:_tin(Vector3(-.483+i*.2,.027,.059),.089,.451,"iron" if i==0 else "oxide",true)
    _wall("storage",Z,.123)
    # Light from the doorway should catch only the raised slat edges and
    # the salvaged hinges. Spare boards stop before the shelving.
    for i in 7:
        var x:=.27*(i-3)
        var height:=1.284+.147*cos(i*2.347)
        _box("oak" if i%2 else "woodgreen",Vector3(x,height*.5,.087),Vector3(.249,height,.046),.004,
            Basis(X,-.069)*Basis(Z,.019*sin(i)))
        _head(Vector3(x,.291,.133),.008,"iron")
    _box("walnut",Vector3(.0,.308,.151),Vector3(1.939,.091,.031),.005,Basis(Z,-.048))
    _box("walnut",Vector3(.0,.913,.101),Vector3(1.932,.088,.031),.004,Basis(Z,.053))
    _rod("iron",Vector3(-1.103,1.78,.086),Vector3(1.028,1.78,.086),.021)
    for x:float in [-.942,-.192,.235,.943]:
        _rod("oxide",Vector3(x,1.79,-.009),Vector3(x,1.79,.088),.014)
        _path("iron",[Vector3(x,1.78,.109),Vector3(x,1.653,.161),Vector3(x,1.676,.192)],.009,6)
    for x:float in [-.942,.235,.943]:
        for k in 3:
            _ring("canvas",Vector3(x+.006*k,1.474-.017*k,.171+.009*k),Z,.182+.014*k,.009,19)
    _towel(Vector3(-.179,1.688,.187),.227,.634,"dusk")
    _tag(Vector3(-.182,1.692,.203),"32",-.146)


func _spanner(p:Vector3,l:float,tilt:float) -> void:
    var old:=_push(p,Basis(Z,tilt))
    var r:=l*.092
    _ring("steel",O,Z,r,.009,14)
    _box("steel",Vector3(.0,-l*.5,.0),Vector3(r*1.07,l-r,.014),.005)
    _box("iron",Vector3(.0,-l*.5,.008),Vector3(r*.534,l-3.*r,.002))
    for sign_:float in [-1.,1.]:
        _path("steel",[Vector3(.0,-l+.7*r,.0),Vector3(sign_*r,-l-.16*r,.0),Vector3(sign_*r,-l-1.13*r,.0)],.011,7)
    _f=old


func _bench_board(p:Vector3,w:float) -> void:
    var old:=_push(p)
    var plank:=w/8.
    for i in 8:
        _box("woodgreen",Vector3((i-3.5)*plank,.0,.013),Vector3(plank-.003,.836,.037),.004)
    for side:float in [-1.,1.]:
        _box("iron",Vector3(.0,side*.387,.037),Vector3(w+.011,.056,.031),.005)
        _head(Vector3(side*(w*.5-.041),.386,.052),.012)
        _head(Vector3(side*(w*.5-.041),-.389,.052),.012)
    _stamp(41,Vector3(.0,.271,.034),w*.465,.093)
    for i in 7:
        var x:=(i-3)*w*.116
        var hook:=Vector3(x,.163,.07)
        _path("iron",[hook-Z*.044,hook+Z*.038,hook+Vector3(.0,.017,.041)],.006,6)
        if i==4:
            _tag(hook+Z*.038,"31",-.178)
        elif i==5:
            _rod("pine",hook,hook+Vector3(-.023,-.366,.0),.017)
            _box("iron",hook+Vector3(.0,-.013,.003),Vector3(.103,.058,.043),.008,Basis(Z,.063))
            _cone("iron",hook+Vector3(.038,-.014,.0),hook+Vector3(.081,-.017,.0),.023,.011,7)
        elif i==6:
            for j in 3:
                _ring("ink",hook+Vector3(.0,-.124-j*.012,j*.011),Z,.132+j*.009,.008,19)
        else:
            _spanner(hook-Y*.023,.223+i*.055,.09*cos(i*2.7))
    _f=old


func _vise(p:Vector3) -> void:
    var old:=_push(p,Basis(Y,.073))
    _rod("iron",O,Y*.036,.121,16)
    _rod("paint",Y*.036,Y*.073,.093,14)
    _box("oxide",Vector3(.0,.093,.017),Vector3(.111,.083,.251),.014)
    for sign_:float in [-1.,1.]:
        _box("paint",Vector3(.0,.143,.071*sign_),Vector3(.102,.102,.069),.012)
        _box("iron",Vector3(.0,.199,.063*sign_),Vector3(.176,.059,.053),.007)
        _box("steel",Vector3(.0,.206,.034*sign_),Vector3(.177,.037,.014),.003)
        _head(Vector3(sign_*.086,.036,.0),.011,"steel",Y)
    _rod("steel",Vector3(.0,.101,.099),Vector3(.0,.101,.203),.016)
    _rod("iron",Vector3(.0,.101,.183),Vector3(.0,.101,.227),.033)
    var a:=Vector3(-.106,-.024,.209)
    var b:=Vector3(.052,.161,.209)
    _rod("steel",a,b,.008)
    for end:Vector3 in [a,b]:_ball("ink",end,Vector3(.026,.026,.026))
    _f=old


func _shed() -> void:
    _table("ToolTable",true)
    _vise(Vector3(-.431,.81,.149))
    _rag(Vector3(.461,.81,-.141),.318,.275,.054,"dusk",.254)
    _tin(Vector3(-.312,.81,-.224),.069,.108,"oxide",false,true)
    for k in 6:
        _rod("steel",Vector3(-.317+.007*k,.91,-.223),Vector3(-.399+.032*k,1.127+.06*sin(k),-.216),.005,6)
        _rod("ebony" if k%2 else "red",Vector3(-.384+.026*k,1.09+.05*sin(k),-.218),
            Vector3(-.413+.037*k,1.177+.077*sin(k),-.211),.014)
    for i in 7:
        var c:=Vector3(.423+.081*cos(i*2.),.819,.175+.097*sin(i*.766))
        _rod("steel",c-Y*.009,c+Y*.009,.019,6)
        _rod("ink",c+Y*.009,c+Y*.01,.01,8)
    _mount("ToolBins")
    var z:=.5*_size.z
    _box("iron",Vector3(.0,.092,.0),Vector3(1.405,.184,.619),.009)
    _box("paint",Vector3(.0,.998,-.013),Vector3(1.493,1.73,.611),.011)
    _box("void",Vector3(.0,1.002,z-.041),Vector3(1.439,1.638,.022))
    _box("oak",Vector3(.0,1.851,.0),Vector3(1.506,.053,.68),.009)
    for i in 4:
        for j in 7:
            var x:=(i-1.5)*.352
            var y:=.302+.23*j
            if (i==1 and j==4) or (i==3 and j==5):continue
            var out:=.075 if i==2 and j==3 else .0
            var center:=Vector3(x,y,z-.012+out)
            var mat:="sage" if (i+j*3)%7==0 else "paint"
            _box(mat,center-Z*.044,Vector3(.346,.216,.107),.008)
            _box("iron",center+Vector3(.0,.041,.013),Vector3(.151,.073,.006),.002)
            _box("label",center+Vector3(.0,.041,.018),Vector3(.137,.063,.003))
            _digits(center+Vector3(.0,.041,.021),str((6-j)*4+i+1),.032)
            _handle(center+Vector3(.0,-.037,.009),.082,true,"iron")
    _tin(Vector3(-.547,1.878,.053),.095,.177,"oxide",true)
    _tin(Vector3(-.302,1.878,.045),.129,.226,"steel",false,true)
    _crate(Vector3(.327,1.878,-.062),.641,.46,.281)
    _wall("shed",X,-1.286)
    _bench_board(Vector3(.0,1.533,.016),1.365)


func _compressor() -> void:
    _mount("Compressor")
    var c:=Vector3(.0,.406,.0)
    _rod("oxide",c-X*.463,c+X*.463,.302,28)
    for side:float in [-1.,1.]:
        var x:=side*.473
        _ball("oxide",c+X*x,Vector3(.337,.593,.593))
        _ring("iron",c+X*x,X,.302,.015,26)
        _box("iron",Vector3(.415*side,.091,.0),Vector3(.079,.174,.389),.009)
        for end:float in [-1.,1.]:
            var a:=Vector3(.415*side,.128,end*.274)
            _rod("ink",a-Z*.033,a+Z*.033,.122,16)
            _rod("sage",a-Z*.037,a+Z*.037,.069,14)
            _rod("steel",a-Z*.057,a+Z*.057,.019,6)
    _box("label",c+Vector3(.0,.0,.307),Vector3(.33,.096,.008),.003)
    _stamp(24,c+Vector3(.0,.0,.313),.283,.072,"graphite")
    _box("iron",Vector3(.0,.709,.0),Vector3(1.117,.076,.541),.012)
    _electric(Vector3(-.249,.917,.0),.141,.387)
    _box("paint",Vector3(.268,.842,.0),Vector3(.368,.22,.316),.019)
    for sign_:float in [-1.,1.]:
        var head:=Vector3(.271,.893,.0)
        var dir:=Vector3(sign_*.558,.83,.0)
        _rod("iron",head,head+dir*.343,.09,14)
        for i in 7:
            var t:=head+dir*(.114+.029*i)
            _rod("steel",t,t+dir*.011,.113,14)
        _cone("oxide",head+dir*.332,head+dir*.393,.106,.066,12)
        _path("brass",[head+dir*.391,head+dir*.439,head+dir*.442-Z*.16,
            Vector3(.252,1.113,-.252),Vector3(.231,.645,-.244)],.018)
    var hub:=Vector3(.255,.943,.208)
    _wheel(hub,.217)
    _rod("iron",Vector3(-.242,.917,.164),Vector3(-.242,.917,.225),.071,16)
    _path("ink",[Vector3(-.262,.988,.207),Vector3(.207,1.157,.207),Vector3(.284,1.153,.207)],.013,8)
    _path("ink",[Vector3(-.261,.851,.207),Vector3(.226,.725,.207),Vector3(.28,.725,.207)],.013,8)
    _rod("brass",Vector3(-.5,.596,.184),Vector3(-.5,1.123,.184),.022)
    _gauge(Vector3(-.5,1.153,.221),.083,.632)
    _path("ink",[Vector3(-.396,.633,.124),Vector3(-.573,.685,.186),Vector3(-.683,.59,.274),
        Vector3(-.689,.294,.311),Vector3(-.577,.099,.399),Vector3(-.323,.039,.41),Vector3(-.154,.093,.346)],.019)
    _rod("steel",Vector3(-.15,.095,.346),Vector3(-.091,.122,.319),.028,6)


func _fitter() -> void:
    _compressor()
    _locker("Locker",3)
    _table("Armory",true)
    # Pistol to the left of the sightline. Ammunition sits on the right.
    # Preserve the reach ray as well as a clear patch of bare wood.
    _paper(Vector3(-.739,.812,-.121),.223,.332,.081,6)
    _tin(Vector3(-.763,.811,.216),.096,.152,"paint",true)
    _vise(Vector3(.696,.81,.139))
    _box("red",Vector3(.621,.888,-.214),Vector3(.51,.153,.257),.012)
    _box("iron",Vector3(.621,.971,-.214),Vector3(.525,.023,.264),.006)
    _stamp(41,Vector3(.621,.899,-.083),.404,.072)
    _crate(Vector3(.362,.0,-.017),.641,.527,.372)
    _bucket(Vector3(-.504,.0,.021),.176,.312,"paint")
    _wall("fitter",-X,-.686)
    _bench_board(Vector3(.0,1.552,.016),1.809)
    _wall("fitter",-Z,.111)
    _rod("oxide",Vector3(-1.83,2.214,.11),Vector3(1.91,2.214,.11),.056,12)
    for x:float in [-.861,.119,.643]:
        _rod("steel",Vector3(x-.036,2.214,.11),Vector3(x+.036,2.214,.11),.071,14)
        _box("iron",Vector3(x,2.21,.046),Vector3(.05,.025,.089))
    _wall("fitter",Z,.561)
    for k in 5:_ring("ink",Vector3(.0,1.367,.071+.026*k),Z,.316+.015*k,.014,28)
    _rod("iron",Vector3(.0,1.699,.0),Vector3(.0,1.699,.234),.022)
    _path("ink",[Vector3(.304,1.483,.181),Vector3(.348,1.299,.171),Vector3(.275,.89,.169),
        Vector3(.231,.408,.182),Vector3(.26,.061,.16)],.014)
    _rod("brass",Vector3(.26,.059,.16),Vector3(.287,.031,.179),.021,6)


func _blind() -> void:
    _mount("Steps")
    # Full depth concrete landing below the gun. No lip above its top.
    # Three narrowing false treads continue into the masonry behind it.
    _box("stone",Y*.378,Vector3(1.683,.755,.696),.014)
    _box("milk",Y*.781,Vector3(1.72,.058,.74),.008)
    _box("iron",Vector3(.0,.755,.367),Vector3(1.693,.053,.009))
    for j in 4:
        var y:=.085+.182*j
        for k in 6:
            var x:=(k-2.5)*.278
            var mat:="stone" if (k+j*3)%5 else "milk"
            _box(mat,Vector3(x,y,.345),Vector3(.274,.177,.019),.004)
    for k in 3:
        var depth:=.535-.164*k
        var p:=Vector3(.0,.891+.171*k,-.887+.5*depth)
        _box("stone",p,Vector3(1.62,.175,depth),.005)
        _box("milk",p+Vector3(.0,.077,.5*depth-.091),Vector3(1.65,.029,.225),.004)
        _box("iron",p+Vector3(.0,.066,.5*depth+.016),Vector3(1.655,.028,.017))
    for side:float in [-1.,1.]:
        var edge:=Vector3(.746*side,.81,.287)
        for k in 5:
            var post:=edge+Vector3(.0,.117*k,-.282*k)
            var top:=post+Y*.823
            var base:=Vector3(post.x,.81 if k<3 else (1.139 if k==3 else 1.31),post.z)
            _rod("iron",base,top,.019 if k%2 else .025)
            _rod("oxide",base-Y*.012,base+Y*.039,.046)
            _rod("brass",top-Y*.063,top,.036)
        _rod("iron",edge+Y*.823,edge+Vector3(.0,1.349,-1.269),.032)
        _rod("walnut",edge+Vector3(.0,.872,.033),edge+Vector3(.0,1.398,-1.239),.039,12)
        _ball("walnut",edge+Vector3(.0,.871,.033),Vector3(.087,.087,.085))
    _wall("blind",-Z,.227)
    # A second flight is suggested only by the rising rail sockets, where
    # someone has plastered over the opening flush with the plaster wall.
    for i in 5:
        var p:=Vector3(-.777+i*.343,1.324+.186*i,.014)
        _box("stone",p,Vector3(.164,.16,.026),.0,Basis(Z,.044))
        for x:float in [-.047,.047]:_head(p+Vector3(x,.041,.015),.013,"oxide")
    _box("woodgreen",Vector3(.0,2.347,.029),Vector3(1.207,.24,.048),.007,Basis(Z,-.039))
    _stamp(59,Vector3(.0,2.347,.057),1.066,.181,"stencil",-.039,.852)
