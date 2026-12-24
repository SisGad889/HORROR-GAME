extends RefCounted
## Extra supports are batched with the existing pipework. The load-bearing
## pipes and the light housings already have their own collision shapes.
const U:=Vector3.UP
const X:=Vector3.RIGHT
const Z:=Vector3.BACK
var build:SceneTree
var top:float


func _mount(p:Vector3,rail:Vector3,across:Vector3,count:int,spacing:float) -> void:
    var span:=(count-1)*spacing+.33
    var beam:=p-U*.217
    var frame:=Basis(across,U,across.cross(U))
    build._box("bracket",beam,Vector3(span,.024,.054),frame)
    build._box("iron",beam+rail*.03+U*.013,Vector3(span,.04,.008),frame)
    for side in [-1,1]:
        var at:Vector3=p+across*(.5*span-.037)*side
        build._box("iron",at-U*.012,Vector3(.101,.021,.131),frame)
        build._rod("bracket",at,at-U*.256,.012)
        for depth in [.026,.185,.238]:
            build._rod("steel",at-U*depth,at-U*(depth+.016),.021,"hex")
    for j in count:
        var loc:=beam+across*(j-float(count-1)*.5)*spacing
        var big:=count==3 or j%2==0
        var radius:=.066 if big else .04
        var end:=.032 if big else .052
        var center:=loc+U*(.084 if count==3 else .092)
        build._rod("bracket",center-rail*.018,center+rail*.018,radius)
        build._box("rubber",loc+U*end*.5,Vector3(.097,end,.047),frame)


func _bend(a:Vector3,c:Vector3,b:Vector3,radius:float,key:String) -> void:
    var old:=a
    for i in range(1,8):
        var t:=i/7.
        var q:Vector3=a.lerp(c,t).lerp(c.lerp(b,t),t)
        var overlap:=(q-old).normalized()*radius*.19
        build._rod(key,old-overlap,q+overlap,radius)
        old=q


func _feed(crown:Vector3,direction:Vector3,reach:float) -> void:
    var at:=crown-U*.039
    var socket:=at+direction*reach
    var b:=Basis(direction,U,direction.cross(U))
    build._box("bracket",socket,Vector3(.172,.084,.162),b)
    build._box("steel",socket-U*.046,Vector3(.163,.012,.148),b)
    for d in [-1,1]:
        var screw:Vector3=socket+b.x*.061+b.z*.052*d
        build._rod("wire",screw-U*.06,screw-U*.05,.0085,"hex")
    build._rod("wire",at,socket,.013)
    build._rod("bracket",at+direction*.109,at+direction*.144,.022,"hex")
    build._rod("bracket",socket-direction*.131,socket-direction*.07,.021,"hex")
    if reach>.72:
        var center:=at.lerp(socket,.52)
        build._box("bracket",center+U*.008,Vector3(.033,.06,.053),b)


func _bus(at:Vector3,axis:Vector3,length:float) -> void:
    var end:=at+axis*length
    var across:=axis.cross(U)
    var b:=Basis(axis,U,axis.cross(U))
    for j in 2:
        var offset:=across*(j-.5)*.069-U*(.055+.013*j)
        build._rod("wire",at+offset,end+offset,.018 if j==0 else .012)
    var repeat:=ceili(length/1.76)
    for i in repeat:
        var line:=at+axis*((i+.5)*length/repeat)
        build._box("bracket",line-U*.055,Vector3(.031,.102,.016),b)
        build._box("iron",line-U*.088,Vector3(.057,.014,.134),b)
        for d in [-1,1]:
            var rod:Vector3=line+across*.034*d-U*.061
            build._rod("bracket",rod-axis*.021,rod+axis*.021,.025)


func _service_wire(a:Vector3,b:Vector3,depth:float) -> void:
    var r:=(b-a).normalized()
    var c:=a.lerp(b,.5)-U*depth
    _bend(a,c,b,.0078,"rubber")
    for at in [a,b]:
        build._rod("iron",at-r*.008,at+r*.008,.032)


func bake(host:SceneTree) -> void:
    build=host
    top=host.HEIGHT
    var a:float=host.START
    var t:float=host.TURN
    var end:float=host.END
    var x:=-1.121
    var z:=t-.177
    for k:float in [-13.12,-10.01,-7.85,-5.27,-2.16,.693,3.53,6.45,8.48]:
        _mount(Vector3(x,top,k),Z,X,4,.166)
    for k:float in [.568,3.164,5.62,8.14,10.748,13.418,16.275,18.876]:
        _mount(Vector3(k,top,z),X,Z,3,.223)
    _bus(Vector3(1.379,top,a),Z,t+1.102-a)
    _bus(Vector3(-.535,top,t+.646),X,end+.535)
    for light:OmniLight3D in host.lights.get_children():
        var p:=light.position
        var on_z:=p.x<1.6 and p.z<t+.2
        var direction:=X if on_z else Z
        var distance:=1.379-p.x if on_z else t+.646-p.z
        _feed(Vector3(p.x,top,p.z),direction*signf(distance),absf(distance))
    # Short slack loops span two insulated saddles. Keep the low points
    # clear of the main section in which the hunter braces its hands.
    for k:float in [-10.06,-4.713,.673,3.68]:
        _service_wire(Vector3(1.415,top-.058,k),Vector3(1.415,top-.063,k+2.03),.182)
    for k:float in [-12.74,-8.84,-5.88,-1.34,2.1,4.52]:
        var p:=Vector3(-1.37,top-.125,k)
        var q:=p+X*.332
        for line in [p,q]:
            build._rod("iron",line-Z*.042,line+Z*.042,.074)
            for d in [-1,1]:
                build._rod("bracket",line+Z*d*.038,line+Z*d*.052,.079,"hex")

