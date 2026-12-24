extends "res://tools/house/plant.gd"
## Direction is given in world space. Marks on the return line and
## municipal exit signs use different colours on the way back.
const HEADERS:=[
    ["linen-heat",0,false,false],["lift-letter",0,false,false],
    ["three-out",1,false,false],["out-draft",39,false,false],
    ["draft-shaft",53,false,true],["shaft-light",47,false,false],
    ["sill-bend",16,false,false],["elbow-receivers",3,false,true],
    ["bell-kitchen",14,false,false],["switch-leg",3,false,true],
    ["chair-iron",3,false,true],["gauge-chute",5,false,true],
    ["lid-wheel",12,false,true],["faucet-loft",63,false,false],
    ["under-loft",39,true,false],["three-dryer",47,true,false],
    ["dry-cloth",63,true,false],["cloth-flap",4,true,false]]
const GUIDE:=[
    # heading, approximate point along the link, inner side, label, intended direction
    ["porch-laundry",.73,-1,47,EAST],["heat-booth",.18,-1,0,EAST],
    ["booth-trunk",.36,1,47,FORWARD],["rack-stairs",.78,1,0,NORTH],
    ["letter-bike",.32,1,47,EAST],["three-sill",.78,-1,3,EAST],
    ["out-draft",.62,1,5,EAST],["sill-bend",.81,-1,12,EAST],
    ["bend-basin",.48,1,3,NORTH],["elbow-drop",.3,1,5,NORTH],
    ["receivers-landing",.36,-1,3,EAST],["cross-shoe",.62,-1,5,FORWARD],
    ["kitchen-seam",.25,-1,3,FORWARD],["shoe-chair",.63,-1,3,FORWARD],
    ["iron-gauge",.66,1,5,WEST],["leg-wire",.49,1,5,FORWARD],
    ["grate-chute",.32,1,12,EAST],["gauge-chute",.79,-1,5,FORWARD],
    ["chute-contact",.21,1,6,EAST],["contact-check",.63,-1,6,FORWARD],
    ["check-lid",.67,-1,5,WEST],["lid-wheel",.58,1,29,WEST],
    ["under-loft",.46,1,47,NORTH],
    ["dryer-under",.39,-1,0,WEST],["dry-cloth",.52,-1,4,NORTH],
    ["three-dryer",.68,1,47,NORTH]]
const CALL_POINTS:={"letter":FORWARD,"landing":FORWARD,"kitchen":EAST,"shoe":WEST,"tilt":NORTH,
    "sill":NORTH,"leg":EAST,"coil":NORTH}
const RECEIVERS:={"letter":FORWARD,"landing":NORTH,"kitchen":WEST,"shoe":EAST,"tilt":NORTH}
var _buttons:=Node3D.new()


func _wayfinding() -> void:
    _buttons.name="Switches"
    scene.add_child(_buttons)
    _buttons.owner=scene
    kit.finish("enamel",Color("184339"),.495,.177,"patina",.632)
    kit.finish("warning",Color("713325"),.572,.219,"patina",.762)
    kit.finish("rim",Color("bfb59c"),.57,.14,"ceramic")
    kit.finish("linenInk",Color("f1e7c8"),.82,.017,"mark")
    kit.finish("honey",Color("a77438"),.564,.24,"patina",1.17)
    _third()
    for row:Array in HEADERS:_header(plan.links[row[0]],row[1],row[2],row[3])
    for row:Array in GUIDE:
        var e:Dictionary=plan.links[row[0]]
        if WARPED.has(e.id):continue
        var n:Vector3=-e.right*row[2]
        var height:=1.133 if row[3] in [3,5,29,12,6] else 1.494
        var p:Vector3=e.s.lerp(e.e,row[1])-n*(e.width*.5-.004)+UP*height
        _paint(p,n,row[3],row[4])
    _corners()
    for key:String in plan.bells:
        _switch(key,plan.bells[key][0],CALL_POINTS[key],true)
        _receiver(plan.bells[key][1],RECEIVERS[key])
    for key:String in plan.clangs:_switch(key,plan.clangs[key][0],CALL_POINTS[key],false)
    _notices()


func _third() -> void:
    # Chamfer the corner. The two folded ends meet the plaster behind
    # the face so the reveal is also closed from the north passage.
    var throat:Vector3=plan.centers.three
    var width:float=plan.links["three-out"].width*.5
    var depth:float=plan.links["three-sill"].width*.5
    var p:=throat+EAST*(width+.08)+NORTH*(depth+.08)
    var n:=(WEST+FORWARD).normalized()
    var b:=Basis(UP.cross(n),UP,n)
    var s:=Vector3(1.174,H+.007,.213)
    var c:=p+UP*H*.5-n*s.z*.5
    _box("plaster",c,s,b)
    _collider("Wall",c,b,s)
    for i:float in [-1.,1.]:
        var face:=p+b.x*i*.557+UP*H*.5
        var back:=NORTH if i>0. else EAST
        var flange:=Basis(back.cross(UP),UP,-back)
        var at:=face+back*.19
        var strip:=Vector3(.058,H,.38)
        _box("plaster",at,strip,flange)
        _collider("Wall",at,flange,strip)
    kit.stamp("stencil",64,p+UP*1.056+b.x*.126+n*.004,n,.614,.649,.008,.654)
    kit.stamp("injury",73,p+UP*1.772-b.x*.07+n*.009,n,.888,1.151,-.194,.318)
    _bleed(p+n*.01-b.x*.224+UP*1.518,n,1.382,.0068)
    _bleed(p+n*.009-b.x*.191+UP*1.622,n,.905,.0041)
    _bleed(p+n*.009-b.x*.123+UP*1.474,n,.516,.0024)
    kit.stamp("scar",75,p+UP*.471+n*.003+b.x*.281,n,.341,.68,-.46,.863)
    for x:float in [-17.379,-16.601]:
        kit.rod("iron",Vector3(x,2.147,-5.054),Vector3(x,H,-5.054),.011,8)
    _plate(Vector3(-16.99,2.164,-5.043),FORWARD,1,1.048,.193,false)
    var tap:=Plan.TAP-UP*.395+EAST*.046
    _plate(tap,EAST,5,.438,.137,true)
    for side:float in [-1.,1.]:
        var start:=tap+FORWARD*side*.155
        kit.rod("iron",start-WEST*.001,start+WEST*.282,.015)
    var edge:Dictionary=plan.links["faucet-heel"]
    _plate(edge.threshold+UP*2.39+edge.axis*.099,edge.axis,63,.932,.172,false)


func _bleed(p:Vector3,n:Vector3,length_:float,width:float) -> void:
    var side:=UP.cross(n)
    var prev:=p
    var prev_w:=side*width
    for i in 12:
        var f:=(i+1.)/12.
        var q:=p-UP*length_*f+side*(.0047*sin(f*16.6+p.z*31.)+.006*sin(4.91*f+p.x))
        var w:=side*width*rng.randf_range(.43,1.6)*(1.-f*.58)
        kit.tri("darkred",prev-prev_w,prev+prev_w,q-w,n)
        kit.tri("darkred",q+w,q-w,prev+prev_w,n)
        prev=q
        prev_w=w
    kit.ball("darkred",prev,Vector3(width*1.87,width*3.1,width*1.87))


func _plate(p:Vector3,n:Vector3,slot:int,w:float,h:float,emergency:bool,tilt:=.0) -> void:
    var b:=Basis(UP.cross(n),UP,n).rotated(n,tilt)
    kit.box("warning" if emergency else "enamel",p,Vector3(w,h,.024),b,.0053)
    for sign_:float in [-1.,1.]:
        var side:=p+b.x*sign_*(.5*w-.011)
        kit.box("rim",side+n*.0121,Vector3(.004,h-.016,.0013),b)
        var rail:=p+b.y*sign_*(.5*h-.01)
        kit.box("rim",rail+n*.0121,Vector3(w-.022,.004,.0013),b)
        for corner:float in [-1.,1.]:
            var rivet:=rail+b.x*corner*(w*.5-.024)-b.y*sign_*.012
            kit.rod("steel",rivet,rivet+n*.016,.0061,8)
    kit.stamp("linenInk",slot,p+n*.014,n,w*.887,h*.678,tilt,.236)


func _header(t:Dictionary,slot:int,reverse:bool,danger:bool) -> void:
    var d:Vector3=-t.axis if reverse else t.axis
    var base:Vector3=t.e if reverse else t.s
    var w:=.793 if slot in [4,5,12,14,39,47] else 1.077
    var h:=.177
    var p:=base+UP*2.377+d*(.037 if Plan.BARS.has(t.id) else .211)
    var tilt:float=rng.randf_range(-.034,.034)
    _plate(p,-d,slot,w,h,danger,tilt)
    for i:float in [-1.,1.]:
        var at:Vector3=p+t.right*w*.361*i
        kit.rod("iron",at,at+UP*.379,.0084,7)
        kit.box("fork",at+UP*.294,Vector3(.063,.023,.061))


func _paint(p:Vector3,n:Vector3,slot:int,d:Vector3) -> void:
    var s:=UP.cross(n)
    var rot:=0. if s.dot(d)>.0 else PI
    var width:=.596 if slot in [5,14,39,47] else .951
    var key:="faint" if slot in [47,39,4,0] else "marker"
    kit.stamp(key,slot,p-d*.178,n,width,.143,-.019,.637)
    kit.stamp(key,74,p+d*(width*.5+.068)-UP*.018,n,.372,.216,rot+.027,.723)


func _corners() -> void:
    # The fire doors and old hydraulic routes do not show on a map.
    # An arrow on the far wall leads the eye through each blind turn.
    _paint(plan.wall_at("linen",WEST,1.61,.04,.007),WEST,0,NORTH)
    _paint(plan.wall_at("heat",FORWARD,1.476,-.04,.008),FORWARD,47,EAST)
    _paint(plan.wall_at("rack",WEST,1.098,-.136,.008),WEST,0,NORTH)
    _paint(plan.wall_at("letter",FORWARD,.925,.358,.008),FORWARD,1,EAST)
    _paint(plan.wall_at("out",FORWARD,1.411,-.14,.009),FORWARD,1,WEST)
    _paint(plan.wall_at("receivers",FORWARD,1.278,.13,.007),FORWARD,3,EAST)
    _paint(plan.wall_at("iron",NORTH,1.39,.0,.008),NORTH,12,WEST)
    _paint(plan.wall_at("leg",EAST,1.156,.237,.011),EAST,5,FORWARD)
    _paint(plan.wall_at("lid",NORTH,1.153,.37,.008),NORTH,29,WEST)
    _paint(plan.wall_at("warp",EAST,1.18,-.142,.007),EAST,5,NORTH)
    _paint(plan.wall_at("curve",FORWARD,1.057,.0,.008),FORWARD,29,WEST)
    _paint(plan.wall_at("under",FORWARD,1.508,.0,.006),FORWARD,0,WEST)
    _paint(plan.wall_at("dryer",EAST,1.53,-.291,.009),EAST,47,NORTH)


func _switch(key:String,p:Vector3,n:Vector3,bell:bool) -> void:
    var b:=Basis(UP.cross(n),UP,n)
    var moving:=Kit.new()
    moving.setup(plan,parts,true)
    var node:=MeshInstance3D.new()
    node.name=key
    node.transform=Transform3D(b,p)
    var up:=UP*(H-p.y)
    if bell:
        # Recessed porcelain switch and a twisted surface cable.
        var depth:float={"letter":.103,"landing":.062,"kitchen":.04,"shoe":.068,"tilt":.076}[key]
        var base:=p-n*depth
        kit.box("walnut",base+n*(depth*.5-.017),Vector3(.108, .153,depth-.019),b,.005)
        kit.box("rim",p-n*.029,Vector3(.094,.128,.031),b,.008)
        kit.ring("brass",p-n*.012,n,.031,.003,16)
        for side:float in [-1.,1.]:
            var fastener:=p+UP*side*.051
            kit.rod("iron",fastener-n*.021,fastener-n*.011,.0046,9)
            var cable:=base+n*.012+b.x*side*.004
            kit.path("cable",[cable+UP*.061,cable+UP*.31-b.x*.005,
                cable+UP*.621+b.x*.009,cable+up-UP*.117,cable+up-UP*.082+b.x*.045,cable+up+b.x*.163],.0037,6)
        for y:float in [.19,.61,.914]:
            kit.box("steel",base+UP*y+n*.015,Vector3(.037,.013,.012),b,.002)
        var at:=p+UP*.227+n*.014
        kit.box("iron",at-n*.047,Vector3(.206,.074,.068),b,.005)
        kit.stamp("stencil",49 if key!="letter" else 9,at-n*.011,n,.171,.037,.006,.22)
        moving.taper("cream",NORTH*.024,FORWARD*.004,.024,.021,20)
        moving.ball("cream",FORWARD*.002,Vector3(.042,.042,.015))
        node.set_meta(&"throw",-n*.015)
    else:
        var back:=p-n*.126
        if key=="sill":
            kit.rod("steel",back,_riser_foot("sill")+UP*p.y,.038)
        else:
            kit.box("fork",back-n*.069,Vector3(.194,.26,.139),b,.016)
        kit.box("honey",back+n*.041,Vector3(.276,.438,.087),b,.015)
        kit.box("iron",back+n*.086,Vector3(.115,.23,.017),b,.008)
        kit.box("tar",back+n*.097,Vector3(.051,.193,.011),b)
        var origin:=back+UP*.218
        kit.path("cable",[origin,origin+UP*.632,origin+up-UP*.317,
            origin+up-UP*.246-n*.059,origin+up-UP*.203-n*.318],.011)
        kit.stamp("stencil",48,back+n*.086+UP*.161,n,.195,.054,.03,.254)
        for i:float in [-1.,1.]:
            for j:float in [-1.,1.]:
                var q:=back+b.x*.112*i+UP*.167*j
                kit.rod("steel",q+n*.076,q+n*.087,.007,7)
        moving.rod("steel",UP*.057+NORTH*.044,UP*.057+FORWARD*.05,.017,9)
        moving.rod("red",-EAST*.102+UP*.057+FORWARD*.05,EAST*.102+UP*.057+FORWARD*.05,.029,16)
        for i in [-1,1]:
            moving.ball("umber",UP*.057+FORWARD*.05+EAST*.1*i,Vector3(.028,.057,.057))
        node.set_meta(&"throw",-UP*.124)
    node.mesh=moving.single()
    node.visibility_range_end=19.
    _buttons.add_child(node)
    node.owner=scene


func _receiver(p:Vector3,n:Vector3) -> void:
    var b:=Basis(UP.cross(n),UP,n)
    kit.box("walnut",p,Vector3(.231,.141,.064),b,.012)
    for i:float in [-1.,1.]:
        var at:=p+n*.047+b.x*i*.055
        kit.ball("brass" if i>.0 else "iron",at,Vector3(.102,.102,.069),b)
        kit.rod("zinc",at,at+n*.048,.0063,9)
    kit.rod("iron",p+n*.041,p+n*.117+UP*.034,.005)
    kit.ball("steel",p+n*.117+UP*.034,Vector3.ONE*.021)
    kit.rod("cable",p,p+UP*(H-p.y),.0062)


func _paper(p:Vector3,n:Vector3,slot:int,tilt:float,s:=1.) -> void:
    var b:=Basis(UP.cross(n),UP,n).rotated(n,tilt)
    kit.box("news",p,Vector3(.318*s,.407*s,.003),b)
    kit.stamp("graphite",slot,p+n*.0023,n,.301*s,.378*s,tilt,.236)
    var pin:=p+b.y*.181*s
    kit.rod("brass",pin,pin+n*.005,.006,8)
    var a:=p-b.x*.159*s-b.y*.193*s
    var c:=p-b.x*.091*s-b.y*.203*s
    kit.tri("sack",a+UP*.067,c,a+n*.019,n)


func _notices() -> void:
    # A timetable in the laundry entrance. The later repair notice
    # explicitly names the valve and a recognisable apartment.
    _paper(Vector3(-43.378,1.428,33.174),NORTH,78,.028,.921)
    _paper(plan.wall_at("letter",EAST,1.546,-.127,.006),EAST,77,-.077)
    _paper(plan.wall_at("letter",EAST,1.483,.277,.007),EAST,79,.031,.912)
    _paper(Vector3(-51.254,2.081,32.271),EAST,78,-.04,.768)
    _paper(plan.wall_at("three-out",EAST,1.612,.776,.007),EAST,77,.048)
    _paper(plan.wall_at("landing",NORTH,1.42,.247,.006),NORTH,79,-.063,.794)
    _paper(plan.wall_at("kitchen-flat27",FORWARD,1.534,.41,.007),FORWARD,77,-.064,.98)
    _paper(plan.wall_at("check",NORTH,1.357,.683,.008),NORTH,79,.024)
    _paper(plan.wall_at("under-loft",WEST,1.562,1.182,.005),WEST,78,-.092,.873)

