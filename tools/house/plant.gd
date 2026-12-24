extends "res://tools/house/lighting.gd"
## Threaded service runs and floor-to-floor risers. The upper return is
## continuous through bends; isolation branches disappear into the wall.
const Hardware=preload("res://tools/house/hardware.gd")
const FEED:="draft out three sill bend basin nest elbow receivers landing bell kitchen seam chair iron gauge chute lid wheel riser"
const HANGERS:=[
    ["bend-basin",EAST],["bell-cross",NORTH],["leg-wire",EAST]]
const RISES:={
    # Corner signs in plan X/Z, valve face, pipe radius, valve height.
    "porch":[Vector2(-1,-1),Vector3(.32,0.,.947),.074,1.323],
    "booth":[Vector2(-1,-1),EAST,.123,1.045],
    "stairs":[Vector2(1,-1),FORWARD,.101,1.031],
    "letter":[Vector2(-1,-1),FORWARD,.099,.847],
    "three":[Vector2(-1,-1),EAST,.106,1.031],
    "sill":[Vector2(1,1),NORTH,.113,1.363],
    "bend":[Vector2(1,1),NORTH,.107,1.126],
    "basin":[Vector2(-1,-1),FORWARD,.095,.883],
    "elbow":[Vector2(1,-1),WEST,.084,1.121],
    "landing":[Vector2(1,1),NORTH,.109,1.52],
    "cross":[Vector2(1,-1),WEST,.126,1.087],
    "iron":[Vector2(1,1),WEST,.133,1.41],
    "wire":[Vector2(1,-1),WEST,.114,1.41],
    "contact":[Vector2(1,-1),WEST,.106,1.245],
    "lid":[Vector2(-1,1),NORTH,.117,.928],
    "riser":[Vector2(0,1),NORTH,.094,1.389],
    "loft":[Vector2(-1,-1),EAST,.123,1.4],
    "dryer":[Vector2(-1,1),NORTH,.094,1.224]}
const POST_HEIGHT:=2.09
const POST_OFFSET:=.121
var pressure_run:Dictionary={}


func _riser_foot(id:String) -> Vector3:
    var node:Dictionary=plan.nodes[id]
    var corner:Vector2=RISES[id][0]
    var inset:=Vector2(.175,.175)
    if id=="porch":inset=Vector2(.406,.289)
    if id=="riser":inset.y=.133
    var offset:Vector2=(node.size*.5-inset)*corner
    if id=="riser":offset.x=-.176
    return node.p+Vector3(offset.x,0.,offset.y)


func _services() -> void:
    kit.finish("gasket",Color("29231b"),.732,.16,"plain")
    _return_main()
    _rattling_sections()
    for e:Dictionary in plan.links.values():
        if e.length<.51 or WARPED.has(e.id):continue
        if not e.room:
            _auxiliary(e)
            if Plan.LOW.has(e.id):_bottleneck(e)
    _post_span()
    for id:String in RISES:
        var row:Array=RISES[id]
        var p:=_riser_foot(id)
        var face:Vector3=row[1]
        var radius:float=row[2]
        var h:float=row[3]
        var top:=p+UP*H
        _main(p,top,radius,"oxide",true)
        for y:float in [.079,h-.26,h+.27,H-.102]:
            _joint(p+UP*y,UP,radius,y>h-.4 and y<h+.3)
        # At open intersections the two adjacent walls may both be absent.
        # Seat the stack in the slabs rather than hanging a clamp in the gap.
        _rod("bracket",p,p+UP*.039,radius*1.231)
        _rod("bracket",top-UP*.063,top,radius*1.231)
        _valve_body(p+UP*h,face,radius)
    _pressure_points()
    _heat_exchanger()


func _main(a:Vector3,b:Vector3,r:float,key:="oxide",solid:=true) -> void:
    if a.distance_squared_to(b)<.00001:return
    var d:=a.direction_to(b)
    _rod(key,a-d*.003,b+d*.003,r)
    if solid:_collider("Pipe",(a+b)*.5,_along(d),Vector3(r*2.,a.distance_to(b),r*2.),true)


func _joint(p:Vector3,axis:Vector3,r:float,flange:=true) -> void:
    var radius:=r*(1.304 if flange else 1.137)
    _rod("bracket",p-axis*.041,p+axis*.041,r*1.061)
    _rod("oxide",p-axis*.028,p+axis*.028,radius)
    _rod("wire",p-axis*.006,p+axis*.005,radius+.002)
    if not flange:return
    var v:=axis.cross(UP if absf(axis.y)<.8 else FORWARD).normalized()
    var u:=axis.cross(v)
    var count:=8 if r>.09 else 6
    for j in count:
        var theta:=j*TAU/count
        var center:=p+(v*cos(theta)+u*sin(theta))*r*1.164
        _rod("steel",center-axis*.037,center+axis*.034,minf(.011,r*.104),"hex")


func _valve_body(p:Vector3,n:Vector3,r:float) -> void:
    var pos:=p+n*(r+.128)
    _rod("pipe",p,pos,.067)
    _rod("bracket",p+n*(r+.061),p+n*(r+.103),.089)
    _rod("steel",p+n*(r+.103),p+n*(r+.114),.069)
    _rod("iron",p+n*(r+.115),p+n*(r+.213),.027,"hex")
    Hardware._wheel(kit,p+n*(r+.237),n,.134 if r<.093 else .161)


func _elbow_at(a:Vector3,b:Vector3,c:Vector3,r:float,key:="oxide") -> void:
    var last:=a
    for j:int in range(1,9):
        var f:=j/8.
        var p:=a.lerp(b,f).lerp(b.lerp(c,f),f)
        var v:=last.direction_to(p)
        _rod(key,last-v*.018,p+v*.018,r)
        last=p


func _return_main() -> void:
    var path:=FEED.split(" ")
    var first:Vector3
    var last:Vector3
    var previous:=Vector3.ZERO
    for j in range(1,path.size()):
        var key:String=plan.roads[path[j-1]+"|"+path[j]]
        pressure_run[key]=true
        var t:Dictionary=plan.links[key]
        var d:Vector3=(plan.centers[path[j]]-plan.centers[path[j-1]]).normalized()
        var right:=d.cross(UP)
        var h:=2.107 if not Plan.LOW.has(key) else 2.393
        var r:=.099 if t.width>2.26 else .079
        var shift:Vector3=-right*(t.width*.5-.124)+UP*h
        # The corner is made of two quarter turns when the level changes
        # or a riser blocks the intersection. The spool never floats on the
        # wall as the player rounds the junction.
        first=(t.s if t.axis.dot(d)>.0 else t.e)+shift
        if j>1:
            var delta:=first-last
            if path[j-1]=="three":
                # Both runs stop in the chamfer. The elbow is buried.
                var gap:Vector3=last+previous*.029
                var pick:Vector3=first-d*.026
                _main(last,gap,r,"oxide",false)
                _main(pick,first,r,"oxide",false)
                _main(gap,gap-previous.cross(UP)*.272,r,"oxide",false)
                _main(pick,pick-d.cross(UP)*.303,r,"oxide",false)
            elif absf(previous.dot(d))<.2:
                var corner:=last+previous*delta.dot(previous)
                if absf(delta.y)>.03:corner.y=first.y
                var start:=last.lerp(corner,.651)
                var end:=first.lerp(corner,.651)
                _main(last,start,r,"oxide",false)
                _elbow_at(start,corner,end,r)
                _main(end,first,r,"oxide",false)
            else:
                _main(last,first,r,"oxide",false)
        last=(t.e if t.axis.dot(d)>.0 else t.s)+shift
        if Plan.LOW.has(key):
            # Make room for the lateral low bundle. The insulated feed
            # disappears into the wall and re-emerges beyond the collars.
            _main(first,t.p+shift-d*.665,r,"oxide")
            _main(t.p+shift+d*.665,last,r,"oxide")
            for side:int in [-1,1]:
                var q:Vector3=t.p+shift+d*.665*side
                _main(q,q-right*.182,r,"oxide",false)
                _joint(q+d*.172*side,d,r,true)
        else:
            _main(first,last,r,"oxide")
        var count:=maxi(1,floori(first.distance_to(last)/3.37))
        for i in count:
            var c:=first.lerp(last,(i+.33)/count)
            if Plan.LOW.has(key) and c.distance_to(t.p+shift)<.87:continue
            _joint(c,d,r,i%2==0)
            for q in [c+d*.22,c+d*.313]:
                _rod("red",q-d*.024,q+d*.024,r+.002)
            _saddle(c+d*.401,d,right,r)
        previous=d
    var outlet:=_riser_foot("riser")+UP*last.y
    var outlet_radius:=rng.randf_range(.091,.102)
    _main(last,outlet,outlet_radius)
    var mid:=last.lerp(outlet,.5)
    var node:Dictionary=plan.nodes["riser"]
    _saddle(mid,WEST,NORTH,outlet_radius,node.p.z+node.size.y*.5-mid.z)


func _saddle(p:Vector3,d:Vector3,inward:Vector3,r:float,wall_depth:=.124) -> void:
    var b:=Basis(d,UP,d.cross(UP))
    var plate:=p-inward*(wall_depth-.009)
    var lip:=p+inward*(r+.019)
    _box("bracket",plate,Vector3(.091,.31,.019),b)
    _box("iron",plate.lerp(lip,.5)-UP*(r+.009),Vector3(.075,.019,plate.distance_to(lip)),b)
    _rod("bracket",p+inward*r*.88-UP*r,plate-UP*.138,.014,"hex")
    for h:float in [-.129,.129]:
        var q:=plate+UP*h
        _rod("steel",q+inward*.008,q+inward*.025,.013,"hex")


func _post_span() -> void:
    # The bicycle recess is deeper than either stretch of the hall. Take up
    # the difference inside the recess and anchor both brackets on its wall.
    var node:Dictionary=plan.nodes["bike"]
    var centre:Vector3=node.p+NORTH*(node.size.y*.5-POST_OFFSET)+UP*POST_HEIGHT
    var half_run:float=node.size.x*.5-.411
    _main(centre+WEST*half_run,centre+EAST*half_run,.084)
    for id:String in ["letter-bike","bike-three"]:
        var e:Dictionary=plan.links[id]
        var side:=WEST if e.b=="bike" else EAST
        var end:Vector3=(e.e if e.b=="bike" else e.s)+NORTH*(e.width*.5-POST_OFFSET)+UP*POST_HEIGHT
        var elbow:=centre+side*half_run
        _main(elbow,end,.084)
        _joint(elbow,EAST,.084,false)
        _joint(end,EAST,.084,false)
        _saddle(centre+side*half_run*.644,EAST,FORWARD,.084,POST_OFFSET)


func _auxiliary(t:Dictionary) -> void:
    var a:Vector3=t.s
    var b:Vector3=t.e
    var d:Vector3=t.axis
    var across:Vector3=t.right
    var id:String=t.id
    var narrow:bool=t.width<2.
    var quiet:bool=t.zone==Plan.FLATS
    var labor:bool=t.zone==Plan.PLANT
    var doublet:bool=labor or t.zone in [Plan.WET,Plan.SHORT]
    var n:=1 if narrow else (4 if labor else (2 if doublet else 1))
    var side:=1 if d.x+d.z>.0 else -1
    if id in ["bell-cross","wire-grate","bend-basin"]:side=-side
    var length:float=t.length
    var tail:=.06 if Plan.DOORS.has(id) else (.7 if length>4. else .18)
    var post:=id in ["letter-bike","bike-three"]
    if post:side=-1
    var right:=across*side
    for i in n:
        var radius:float=[.029,.046,.023,.032][i]
        var shift:Vector3=right*(t.width*.5-.251-.11*i)+UP*(H-.13-.019*float(i%2))
        if absf(a.y-b.y)>.0:shift.y-=.088
        var p:=a+shift-d*tail
        var q:=b+shift+d*tail
        if Plan.LOW.has(id):
            var offset:Vector3=t.p+shift
            _rod("wire",p,offset-d*.141,radius)
            _rod("wire",offset+d*.141,q,radius)
        else:_rod("oxide" if i==1 else "wire",p,q,radius)
        # Exposed cut pipes, old plates and dangling wires have supports
        # at their ends. Straight stretches cross their intervening nodes.
        for end:int in [0,1]:
            var r:=p if end==0 else q
            var cap:=r+UP*(H+maxf(a.y,b.y)+.015-r.y)
            if cap.y-r.y>.03:
                _rod("bracket",r,cap,radius)
                _rod("bracket",cap-UP*.049,cap,radius+.024)
        var tally:=maxi(1,ceili(length/3.01))
        for j in tally:
            var c:=p.lerp(q,(j+.51)/tally)
            if Plan.LOW.has(id):
                var distance:float=(c-t.p).dot(d)
                if absf(distance)<.244:c+=d*(.244-distance)
            _rod("bracket",c-d*.023,c+d*.023,radius+.008)
            if i==0:
                var width:=.12*n+.055
                var xf:=Basis(across,UP,-d)
                _box("iron",c-right*.053*(n-1)-UP*.073,Vector3(width,.015,.037),xf)
                for off in [-.068,.068+.109*(n-1)]:
                    var tr:Vector3=c-right*float(off)
                    _rod("bracket",tr-UP*.086,tr+UP*.157,.006,"hex")
    if not pressure_run.has(id) and not narrow and not quiet and not Plan.LOW.has(id):
        var r:=.084 if not labor else .108
        var wall_depth:=POST_OFFSET if post else maxf(.121,r*1.304+.005)
        var height:=POST_HEIGHT if post else 1.937+minf(.147,.013*length)
        var x:Vector3=right*(t.width*.5-wall_depth)+UP*height
        # Turn wall stubs before reaching a wider room where the wall stops.
        var recess:=minf(.172,length*.139)
        var p:=a+x+(Vector3.ZERO if id=="bike-three" else d*recess)
        var q:=b+x-(Vector3.ZERO if id=="letter-bike" else d*recess)
        _main(p,q,r,"oxide")
        _joint(p.lerp(q,.381),d,r)
        for f:float in [.124,.744]:
            var c:=p.lerp(q,f)
            _saddle(c,d,-right,r,wall_depth)
        for end:int in [0,1]:
            if id=="letter-bike" and end==1:continue
            if id=="bike-three" and end==0:continue
            var point:=p if end==0 else q
            _rod("oxide",point,point+right*.304,r)
            _rod("bracket",point-d*.059,point+d*.059,r+.008)
        if labor:
            _main(p-UP*.293,q-UP*.293,.108,"lag")
            _joint(p.lerp(q,.651)-UP*.293,d,.109)
            for point:Vector3 in [p,q]:
                _rod("lag",point-UP*.293,point-UP*.293+right*.229,.108)
    if length>3.342 and not narrow:
        var side_wall:Vector3=-right*(t.width*.5-.03)
        var h:=2.306 if quiet else 2.375
        var p:=a+side_wall+UP*h+d*.173
        var count:=maxi(1,roundi(length/2.36))
        var pitch:=(length-.346)/count
        for i in range(count+1):
            var box:=p+d*pitch*i
            var xf:=Basis(across,UP,-d)
            _box("iron",box,Vector3(.067,.119,.155),xf)
            if i==count:break
            var last:=box
            var sag:=rng.randf_range(.03,.216)
            for j in range(1,11):
                var u:=j/10.
                var q:Vector3=box+d*u*pitch+right*sin(u*PI)*.027-UP*sin(PI*u)*sag
                _rod("wire",last,q,.008,"hex")
                last=q


func _rattling_sections() -> void:
    var root_:Node3D=Node3D.new()
    root_.name="Rattles"
    scene.add_child(root_)
    root_.owner=scene
    for i in range(HANGERS.size()*2):
        var row:Array=HANGERS[i>>1]
        var e:Dictionary=plan.links[row[0]]
        var axis:Vector3=e.axis
        if axis.z<.0:axis=-axis
        var setback:=.812+.16*float(i%2)
        var p:Vector3=e.p+row[1]*(e.width*.5-setback)+UP*(H-.155)
        var length_:float=e.length-.322
        var body:=Node3D.new()
        body.name="Motion%d"%i
        body.position=p
        body.set_meta(&"length",length_)
        body.set_meta(&"axis",axis)
        root_.add_child(body)
        body.owner=scene
        for j in 3:
            var node:=MeshInstance3D.new()
            var mesh:=CylinderMesh.new()
            mesh.radial_segments=18
            mesh.height=1.
            mesh.top_radius=.5
            mesh.bottom_radius=.5
            var radius:=.052 if j==0 else .069
            var span:=length_ if j==0 else .083
            node.mesh=mesh
            node.transform=Transform3D(_along(axis)*Basis.from_scale(Vector3(radius*2.,span,radius*2.)),
                Vector3.ZERO if j==0 else axis*((j-1.6)*length_*.533))
            node.material_override=materials["pipe" if j==0 else "bracket"]
            body.add_child(node)
            node.owner=scene
        _collider("Pipe",p,_along(axis),Vector3(.104,length_,.104),true)
        for end:int in [-1,1]:
            var seat:=p+axis*end*(length_*.5)
            _rod("bracket",seat,seat+UP*.162,.054)
            _rod("bracket",seat-axis*.052,seat+axis*.052,.063)


func _bottleneck(e:Dictionary) -> void:
    var bottom:float=Plan.LOW[e.id]
    for r:float in [.13,.1075,.1075]:
        var at:Vector3=e.p+UP*(bottom+r)
        for sign_:int in [-1,1]:
            var ring:Vector3=at+e.right*sign_*(e.width*.5-.266)
            _joint(ring,e.right,r,sign_==-1)
        bottom+=2.*r+.021
    # In the little pedestrian crosscuts, the crown carries a band of
    # frayed insulation rather than a game marker.
    if e.width<2.:
        var p:Vector3=e.p+UP*(Plan.LOW[e.id]+.13)
        for j in 11:
            var v:Vector3=p+e.right*(j-4)*.078
            _rod("lag",v,v+e.right*.074,.131+sin(j)*.005)
        _box("bracket",p+UP*.251,Vector3(.069,.756,.291),Basis(e.right,UP,-e.axis))
        for sign_:int in [-1,1]:
            var bias:Vector3=e.axis*sign_
            kit.stamp("marker",23,p+bias*.141,bias,.392,.092,-.041)


func _pressure_points() -> void:
    var at:=Plan.TAP
    var pipe:=at+WEST*.19
    var foot:=pipe.slide(UP)
    _main(foot,foot+UP*H,.139,"oxide",false)
    for y:float in [.13,.733,.962,1.42,2.117,2.453]:_joint(foot+UP*y,UP,.139,y<1.6)
    _main(pipe,at+WEST*.069,.104,"oxide",false)
    _rod("bracket",at+WEST*.16,at+WEST*.084,.144)
    _rod("red",at+WEST*.098,at+WEST*.073,.093)
    _rod("iron",at+WEST*.078,at+EAST*.04,.038,"hex")
    for d:float in [-1.,1.]:
        var riser:=foot+FORWARD*d*.873
        _main(riser,riser+UP*H,.072,"oxide")
        _joint(riser+UP*1.72,UP,.072)
        _main(foot+UP*1.91,riser+UP*1.91,.083,"oxide",false)
    _gauge(foot+UP*1.734,EAST)
    var vent:=Plan.RISER
    _main(vent.slide(UP),vent.slide(UP)+UP*H,.073)
    _joint(vent+UP*.164,UP,.073,true)
    _joint(vent-UP*.219,UP,.073,false)
    _rod("steel",vent+WEST*.043,vent+WEST*.096,.039)
    var meter:=Plan.METER
    _main(meter.slide(UP),meter.slide(UP)+UP*H,.136)
    _joint(meter+UP*.26,UP,.136)
    _joint(meter-UP*.41,UP,.136)
    _rod("iron",meter+UP*.342,Plan.STEAM,.044)
    _rod("steel",Plan.STEAM+EAST*.033,Plan.STEAM,.056,"hex")
    _gauge(meter+UP*.058,Vector3(-.2,0.,-.98).normalized())
    _valve_body(meter+UP*.519,NORTH,.137)
    # A missing section of insulation outlines the emergency take-off.
    var passage:Dictionary=plan.links["sill-bend"]
    var side:Vector3=passage.right
    var axis:Vector3=passage.axis
    var flood:Vector3=passage.s.lerp(passage.e,.403)+side*(passage.width*.5-.184)
    _main(flood,flood+UP*H,.118)
    for y:float in [.13,.822,1.51,2.388]:_joint(flood+UP*y,UP,.118,y<2.38)
    _valve_body(flood+UP*1.161,axis,.118)
    var connector:=flood+UP*2.27-side*.079
    var end:Vector3=passage.e+UP*2.27+side*(passage.width*.5-.263)-axis*.224
    _main(flood+UP*2.27,connector,.079,"oxide",false)
    _main(connector,end,.072,"oxide")
    _rod("bracket",end,end+side*.322,.075)
    _joint(connector.lerp(end,.808),axis,.072)
    _saddle(connector.lerp(end,.399),axis,-side,.072,.263)


func _gauge(at:Vector3,face:Vector3) -> void:
    var c:=at+face*.242
    _rod("bracket",at,c,.042,"hex")
    kit.rod("iron",c-face*.078,c,.143,36)
    kit.rod("bone",c,c+face*.006,.124,36)
    kit.ring("brass",c+face*.005,face,.132,.007,38)
    kit.stamp("graphite",76,c+face*.007,face,.247,.247,.0,.261)
    var pin:=c+face*.009
    var side:=UP.cross(face)
    kit.rod("cable",pin+side*.022+UP*.013,pin-side*.078-UP*.048,.0032,8)
    kit.rod("iron",pin-face*.01,pin+face*.005,.011,14)
    kit.ball("fork",c+face*.008+side*.068+UP*.079,Vector3.ONE*.006)


func _heat_exchanger() -> void:
    # Broken expanded-metal panel pulled aside at the pressure reducers.
    for id:String in ["wire-grate","gauge-chute"]:
        var e:Dictionary=plan.links[id]
        var offset:Vector3=e.right*(e.width*.5-.06)
        # Keep the full-size screen against the wall of the link. At the
        # short grating the jambs now come within 1.38 m of the cross-pipe.
        var at:Vector3=e.p+offset-e.axis*minf(1.063,e.length*.5-.681)
        var b:=Basis(e.right,UP,-e.axis)
        var axis:Vector3=e.axis
        var lift:Vector3=UP
        var n:Vector3=-e.right
        for x:float in [-.617,.617]:
            _box("bracket",at+axis*x+UP*.835,Vector3(.047,1.681,.041),b)
        for h:float in [.059,1.657]:
            _box("iron",at+UP*h,Vector3(.049,.041,1.269),b)
        for sign_:int in [-1,1]:
            for i:int in range(-9,19):
                var x:float=i*.118-.617
                var last:=Vector3.INF
                for j:int in 30:
                    var y:=.069+j*.05445
                    var z:=x+y*sign_*.662
                    if z<-.612 or z>.612:continue
                    var bias:=1.-smoothstep(.08,.525,Vector2(z-.29,y-1.14).length())
                    var p:=at+axis*z+lift*y+n*(bias*.176+.006*sign_)
                    if last.is_finite() and bias<.91:
                        _rod("wire",last,p,.0037,"hex")
                    last=p if bias<.911 else Vector3.INF
        var backwards:=minf(2.893,e.length*.5-.155)
        if id=="gauge-chute":
            backwards=minf(backwards,(e.p-Plan.METER).dot(axis)-.374)
        var paired:Vector3=e.p+n*(e.width*.5-.151)
        var span:=backwards-.085
        for h:float in [.506,.879]:
            var pos:=paired+UP*h
            var a:=pos-axis*backwards
            var z:=pos-axis*.085
            _main(a,z,.109,"lag")
            _joint(a+axis*minf(.572,span*.274),axis,.109,true)
            _joint(z-axis*minf(.226,span*.194),axis,.109,false)
            _rod("oxide",z,z+n*.203,.108)
            _rod("oxide",a,a+n*.203,.108)
            var wraps:=floori((span-.039)/.103)
            for i in wraps:
                var c:=a+axis*(i*.103+.066)
                _rod("lag",c,c+axis*.076,.113)
            for j in 8:
                var strip:=a.lerp(z,rng.randf_range(.336,.723))-n*.097
                var end:=strip-UP*rng.randf_range(.046,.286)-n*.045
                kit.tri("sack",strip-axis*.042,strip+axis*.042,end,-n)

