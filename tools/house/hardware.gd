extends RefCounted
## Hardware is baked in hinge space. The same panel is used for slow
## opening, collision-driven stops and the asymmetric strike fracture.
const Kit=preload("res://tools/house/kit.gd")
const Plan=preload("res://level/house/plan.gd")
const Leaf=preload("res://level/house/leaf.gd")
const UP=Vector3.UP
const Z=Vector3.BACK
const X=Vector3.RIGHT
const NUMBERS:={"26":66,"27":67,"30":70}
const STAMPS:={"porch-bed":60,"laundry-boiler":2,"booth-watch":20,"out-meter":7,"basin-sump":25,
    "landing-storage":8,"wire-shed":41,"check-fitter":6,"drop-switch":10,"faucet-heel":4,"sill-under":16}
var k:=Kit.new()
var parts:=Node3D.new()
var rng:=RandomNumberGenerator.new()
var frame:Kit
var _seed:=36


func bake(kit:Kit) -> void:
    rng.seed=226
    frame=kit
    k.setup(kit.plan,kit.parts,true)
    parts.name="Moving"
    k.finish("cellar",Color("394737"),.631,.058,"boards")
    k.finish("woodcut",Color("392e21"),.742,.01,"wood")
    k.finish("split",Color("826049"),.798,.0,"wood")
    k.finish("vinyl",Color("66302b"),.541,.01,"quilt")
    k.finish("oxblood",Color("512423"),.524,.027,"quilt")
    k.finish("lampred",Color("8b2713"),.67,.17,"patina")
    k.finish("numbers",Color("cf9546"),.37,.64,"mark")
    for id:String in Plan.DOORS:
        var data:Array=Plan.DOORS[id]
        var link:Dictionary=kit.plan.links[id]
        var w:float=data[0]-Leaf.EDGE_GAP-Leaf.HINGE_INSET
        var h:float=data[1]-Leaf.FLOOR_GAP*2.
        if NUMBERS.has(data[-1]):_flat(w,h,data[3],data[-1],id=="tilt-wrong")
        else:_planks(w,h,data[3],id)
        _save(id)
        _jamb(link,data)
    _bolt()
    _save("Bolt")
    for i in [1,-1]:
        _fracture(i)
        _save("Buckle"+str(i))
    _wheel(k,Vector3.ZERO,X,.193)
    _save("Wheel")
    for id:String in Plan.BARS:
        var e:Dictionary=kit.plan.links[id]
        _gate(e.width,false)
        _save(id)
    _gate(1.78,true)
    _save("Exit")
    var pack:=PackedScene.new()
    var result:=pack.pack(parts)
    if result==OK:result=ResourceSaver.save(pack,"res://level/house/Fittings.scn",ResourceSaver.FLAG_COMPRESS)
    if result!=OK:push_error(error_string(result))
    parts.free()


func _save(id:String) -> void:
    var node:=MeshInstance3D.new()
    node.name=id
    node.mesh=k.single()
    parts.add_child(node)
    node.owner=parts


static func _wheel(kit:Kit,p:Vector3,n:Vector3,r:float) -> void:
    var across:=n.cross(UP if absf(n.y)<.8 else X).normalized()
    var along:=n.cross(across)
    kit.rod("iron",p-n*r*1.39,p+n*.024,.031)
    kit.rod("red",p-n*.031,p+n*.023,.058)
    kit.rod("steel",p+n*.023,p+n*.031,.035,6)
    kit.rod("fork",p+n*.025,p+n*.039,.011,6)
    kit.ring("red",p,n,r,.0176,40)
    for i:int in 6:
        var angle:=float(i)*TAU/6.
        var radial:=across*cos(angle)+along*sin(angle)
        var side:=radial.cross(n)
        kit.taper("red",p+radial*.036,p+radial*r-n*.002+side*.012,.017,.011,10)
        kit.ball("red",p+radial*r+side*.012,Vector3(.034,.034,.034))
    for j in 17:
        var a:=j*TAU/17.
        kit.ball("umber",p+(across*cos(a)+along*sin(a))*(r-.001)+n*.012,Vector3(.011,.013,.009))


func _planks(w:float,h:float,hinge:int,id:String) -> void:
    var half:=w*.5
    k.box("woodcut",Vector3.ZERO,Vector3(w,h,.031))
    var count:=8 if w>1.03 else 7
    var spacing:=w/count
    var steel:=id in ["out-meter","check-fitter"]
    var pale:=id in ["porch-bed","booth-watch","laundry-boiler"]
    var damaged:=id in ["wire-shed","landing-storage","check-fitter","drop-switch"]
    for sign_:float in [-1.,1.]:
        var z:=Z*sign_
        var wood:="paint" if steel else ("door" if pale else "cellar")
        for i in count:
            var x:=(i+.5)*spacing-half
            var p:=X*x+z*.019
            var key:="woodcut" if damaged and i==count-3 and sign_<.0 else wood
            k.box(key,p,Vector3(spacing-.0029,h-.004,.013),Basis.IDENTITY,.002)
            for j in (20 if damaged else 8):
                var mark:=p+X*rng.randf_range(-spacing*.451,spacing*.451)+UP*rng.randf_range(-h*.451,h*.451)+z*.0067
                var len_:=rng.randf_range(.009,.17)
                k.tri("split" if j%3 else "plank",mark,mark+UP*len_,mark+.004*X+UP*len_*.314,z)
        var bar:="iron" if steel or damaged else "door"
        for y:float in [-h*.452,-h*.23,h*.307,h*.45]:
            if y<-.4 and y>-h*.33 and id=="porch-bed":continue
            k.box(bar,z*.032+UP*y,Vector3(w-.004,.057,.019),Basis.IDENTITY,.0035)
            for x:float in [-half+.036,-half+.145,half-.223,half-.036]:
                k.rod("fork",X*x+UP*y+z*.041,X*x+UP*y+z*.049,.008,6)
        for side in [-1.,1.]:
            k.box("iron" if damaged or steel else wood,z*.032+X*side*(half-.023),Vector3(.042,h,.017),Basis.IDENTITY,.003)
        for y:float in [-.677,.586]:
            var outer:=X*hinge*(half-.121)+UP*y
            k.box("fork",outer+z*.037,Vector3(.25,.05,.023),Basis.IDENTITY,.004)
            k.rod("iron",outer+z*.05-UP*.067+X*hinge*.106,outer+z*.05+UP*.067+X*hinge*.106,.015,12)
            for i:int in 3:
                var spot:=outer+X*hinge*(i-1)*.067
                k.rod("steel",spot+z*.047,spot+z*.053,.006,6)
        var knob:=X*(-hinge*(half-.088))+UP*(1.008-h*.5)
        _grip(knob,z,hinge,damaged)
        if sign_>.0 and STAMPS.has(id):
            var where:=UP*.445+z*.035
            var width:=.381 if id!="check-fitter" else .541
            k.box("iron",where,Vector3(width,.103,.015),Basis.IDENTITY,.004)
            k.stamp("stencil",STAMPS[id],where+z*.009,z,width*.956,.081,-.009,.774)
        if sign_<.0:
            var bolt:=X*(-hinge*(half-.175))+UP*.236
            for i:int in [-1,0,1]:
                var pad:=bolt+X*(.093*i)
                k.box("iron",pad+z*.033,Vector3(.054,.112,.014),Basis.IDENTITY,.006)
                for s in [-1,1]:
                    var q:Vector3=pad+UP*.04*s
                    k.rod("fork",q+z*.035,q+z*.048,.008,7)
                k.box("fork",pad+z*.047,Vector3(.033,.06,.044),Basis.IDENTITY,.008)
    if damaged:
        k.stamp("scar",75,UP*.149+Z*.027,Z,.426,.372,-.347,.814)
        k.stamp("injury",73,-X*hinge*.16+UP*.119+Z*.028,Z,.32,.49,-.14,.91)


func _grip(p:Vector3,z:Vector3,hinge:int,bow:bool) -> void:
    k.box("fork",p+z*.031,Vector3(.076,.224,.017),Basis.IDENTITY,.005)
    for y:float in [-.091,.091]:
        k.rod("steel",p+UP*y+z*.039,p+UP*y+z*.043,.006,9)
    if bow:
        k.path("iron",PackedVector3Array([p+UP*.08+z*.034,p+UP*.083+z*.075,
            p+UP*.071+z*.102,p-UP*.061+z*.102,p-UP*.081+z*.077,p-UP*.08+z*.034]),.012,14)
    else:
        var root:=p+UP*.036
        k.rod("fork",root+z*.035,root+z*.058,.028)
        k.rod("steel",root+z*.053,root+z*.097,.012)
        k.taper("iron",root+z*.093,root+X*hinge*.121+z*.081+UP*.011,.012,.017)
        k.ball("iron",root+X*hinge*.117+z*.081+UP*.011,Vector3(.034,.034,.034))
        k.rod("void",p-UP*.038+z*.038,p-UP*.038+z*.041,.006)


func _bolt() -> void:
    k.rod("iron",X*-.146,X*.146,.018)
    k.rod("fork",X*-.148,X*-.127,.023)
    k.rod("steel",X*.04-Z*.007,X*.04-Z*.072,.012)
    k.ball("iron",X*.04-Z*.069,Vector3(.031,.035,.038))


func _flat(w:float,h:float,hinge:int,label:String,off:bool) -> void:
    var half:=w*.5
    var skin:="oxblood" if off or label!="27" else "vinyl"
    k.box("woodcut",Vector3.ZERO,Vector3(w,h,.043),Basis.IDENTITY,.005)
    for sign_:float in [-1.,1.]:
        var z:=Z*sign_
        if sign_<.0:
            k.box("walnut",z*.023,Vector3(w-.017,h-.016,.014),Basis.IDENTITY,.005)
            for y:float in [-.461,.436]:
                k.box("plank",z*.031+UP*y,Vector3(w-.21,h*.363,.009),Basis.IDENTITY,.003)
                k.box("walnut",z*.035+UP*y,Vector3(w-.233,h*.35,.016),Basis.IDENTITY,.005)
        else:
            k.box(skin,z*.029,Vector3(w-.026,h-.019,.028),Basis.IDENTITY,.011)
            _upholstery(w-.033,h-.044,skin)
            var medal:=UP*.655+z*.075
            k.stamp("numbers",NUMBERS[label],medal,z,.148,.115,-.047,.139)
            k.rod("brass",UP*.414+z*.052,UP*.414+z*.081,.024,24)
            k.ring("fork",UP*.414+z*.08,z,.016,.004)
            k.rod("void",UP*.414+z*.081,UP*.414+z*.083,.012)
        for i:int in [-1,1]:
            k.rod("burgundy",X*i*(half-.022)-UP*(h*.5-.026)+z*.045,
                X*i*(half-.022)+UP*(h*.5-.026)+z*.045,.015,12)
        var p:=X*(-hinge*(half-.086))+UP*(1.006-h*.5)
        k.box("brass",p+z*.06,Vector3(.058,.184,.023),Basis.IDENTITY,.006)
        k.rod("brass",p+UP*.021+z*.062,p+UP*.021+z*.088,.037)
        k.taper("brass",p+UP*.021+z*.084,p+UP*.021+z*.123,.014,.026)
        k.ball("brass",p+UP*.021+z*.12,Vector3(.069,.069,.061))
        k.rod("void",p-UP*.054+z*.072,p-UP*.054+z*.074,.009)
        for i in 12:
            var at:=UP*(h*.45*(2.*i/11.-1.))+X*(half-.022)*hinge+z*.059
            k.rod("brass",at,at+z*.004,.007,8)
    if off:
        k.stamp("scar",75,Z*.073+UP*.01,Z,.326,.385,-.679,1.3)


func _upholstery(w:float,h:float,skin:String) -> void:
    # Each padded lozenge is pinched at its four studs. The flanks cast
    # their own narrow shadows across the lowered backing.
    var sx:=w*.25
    var sy:=h/10.
    for i:int in range(-2,3):
        for j:int in range(-5,6):
            var c:=X*i*sx+UP*j*sy
            if (i+j)%2==0:
                k.rod("brass",c+Z*.043,c+Z*.052,.009,12)
                k.ball("brass",c+Z*.052,Vector3(.019,.019,.012))
                continue
            for u:int in [-1,1]:
                if absf(i+u)>2:continue
                for v:int in [-1,1]:
                    if absf(j+v)>5:continue
                    var centre:=c+Z*.068
                    var a:=c+X*u*sx+Z*.044
                    var b:=c+UP*v*sy+Z*.044
                    var d:=a.lerp(b,.5)+Z*.004
                    var m:=centre.lerp(d,.54)+Z*.006
                    for pair in [[a,centre],[centre,b],[b,d],[d,a]]:
                        var normal:Vector3=(pair[0]-m).cross(pair[1]-m).normalized()
                        if normal.z<.0:normal=-normal
                        k.tri(skin,m,pair[0],pair[1],normal)


func _fracture(dir:int) -> void:
    # Broken leaves keep their hinge rail and a jagged lintel. The strip
    # never spans the usable doorway after the third contact.
    k.box("woodcut",Vector3.ZERO,Vector3(.062,1.94,.054),Basis.IDENTITY,.004)
    for y:float in [-.667,.64]:
        k.box("fork",UP*y,Vector3(.09,.052,.065),Basis.IDENTITY,.003)
    for j in 17:
        var p:=UP*(-.92+j*.115)
        var tip:=p+X*dir*rng.randf_range(.047,.149)+UP*.065
        for sign_ in [-1,1]:
            var face:Vector3=Z*sign_*.027
            k.tri("split" if j%3 else "cellar",p+face,p+UP*.12+face,tip,sign_*Z)


func _jamb(t:Dictionary,door:Array) -> void:
    var w:float=door[0]
    var h:float=door[1]
    var n:Vector3=-t.axis
    var x:Vector3=t.right
    var p:Vector3=t.threshold
    var b:=Basis(x,UP,n)
    for side:int in [-1,1]:
        var at:=p+x*side*(w*.5+.031)
        frame.box("plank",at+UP*h*.5,Vector3(.062,h,.212),b,.005)
        for face:int in [-1,1]:
            var d:=n*face
            frame.box("fork" if face<0 else "door",at+UP*h*.5+d*.095,Vector3(.081,h,.041),b,.006)
            for y:float in [.19,1.09,1.84]:
                frame.rod("iron",at+UP*y+d*.115,at+UP*y+d*.119,.006,8)
    frame.box("plank",p+UP*(h+.034),Vector3(w+.148,.068,.206),b,.004)
    frame.box("steel",p+UP*.003,Vector3(w,.006,.153),b)
    if NUMBERS.has(door[-1]):
        var mat:=p+n*.529
        var twist:=rng.randf_range(-.089,.041)
        var xf:=b.rotated(UP,twist)
        frame.box("mat",mat+UP*.005,Vector3(w*.921,.011,.526),xf,.004)
        frame.box("rug",mat+UP*.011,Vector3(w*.882,.005,.475),xf,.002)
        for i in 41:
            var corner:=mat+xf.z*.221+xf.x*((i/40.-.5)*w*.843)
            frame.rod("sack",corner+UP*.013,corner+xf.z*rng.randf_range(.046,.089)+UP*.003,.0027,5)
    if door[2]:
        frame.stamp("marker",46,p+UP*(h+.213)-n*.084,-n,.421,.123,.02)
        frame.stamp("stencil",52,p+UP*(h+.225)+n*.084,n,.438,.116,.016)


func _gate(w:float,emergency:bool) -> void:
    var h:=Plan.ROOF
    var half:=w*.5
    k.box("iron",Vector3.ZERO,Vector3(w,.167,.096),Basis.IDENTITY,.008)
    for sign_:int in [-1,1]:
        k.box("fork",UP*sign_*(.5*h-.066),Vector3(w,.132,.096),Basis.IDENTITY,.008)
        k.box("fork",X*sign_*(half-.039),Vector3(.078,h,.094),Basis.IDENTITY,.007)
        k.box("iron",UP*sign_*.68,Vector3(w,.052,.079),Basis.IDENTITY,.004)
    var count:=floori(w/.108)
    for i in range(1,count):
        var p:=X*((float(i)/count-.5)*w)
        k.rod("fork",p-UP*(h*.5-.103),p+UP*(h*.5-.103),.014,10)
        if i%2==0:
            k.rod("steel",p+Z*.048,p+Z*.054,.008,7)
    for sign_:int in [-1,1]:
        var z:=Z*sign_
        k.box("red" if emergency else "paint",z*.05,Vector3(.691,.154,.02),Basis.IDENTITY,.004)
        k.stamp("stencil",53 if emergency else (46 if sign_<0 else 52),z*.062,z,.638,.123,.0,.634)
    if emergency:
        for i:int in [-1,1]:
            var b:=Basis(Z,i*.412)
            k.box("red",Z*.073+UP*.429,Vector3(w*1.029,.056,.019),b,.003)
    else:
        for i:int in 24:
            var normal:=X if i%2==0 else Z
            k.ring("fork",-Z*.066+X*(half-.119)+UP*(1.17-i*.056),normal,.032,.006,10)
        k.ring("red",-Z*.067+X*(half-.119)-UP*.189,Z,.071,.011)

