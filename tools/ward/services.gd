extends "res://tools/ward/shell.gd"

const CEILING=preload("res://tools/ceiling.gd")

func _strip(x:float,y:float,z:float,yaw:float,energy:float,radius:float,color:=Color(.867,.961,.978),roof:=HEIGHT) -> void:
    var b:=Map.facing(yaw)
    var p:=Vector3(x,y,z)
    var top:=p+UP*.078
    for side:int in [-1,1]:
        var knot:=top+b.x*side*.493
        _rod("bracket",knot,knot+UP*(roof-knot.y),.011,"hex")
        _box("bracket",knot+UP*(roof-knot.y-.019),Vector3(.128,.039,.096),b)
        var q:=p+b.z*.055*side
        for sign_:int in [-1,1]:
            _box("pale",q+b.x*.611*sign_,Vector3(.038,.048,.045),b)
        _box("iron",p+b.x*.637*side+UP*.011,Vector3(.022,.114,.245),b)
        _box("bracket",p+b.z*.118*side+UP*.024,Vector3(1.258,.068,.018),b.rotated(b.x,-side*.39))
        _rod("steel",p+b.z*.136*side-UP*.012-b.x*.633,p+b.z*.136*side-UP*.012+b.x*.633,.006,"hex")
    for pos:float in [-.427,.427]:
        for side:int in [-1,1]:
            var plate:=p+b.x*pos+b.z*.126*side
            _rod("bracket",plate,plate-UP*.041,.005)
        _rod("bracket",p+b.x*pos-b.z*.126-UP*.041,p+b.x*pos+b.z*.126-UP*.041,.005)
    _box("iron",top,Vector3(1.29,.061,.17),b)
    _box("pale",p+UP*.041,Vector3(1.26,.027,.221),b)
    _collider("Cage",p+UP*.038,b,Vector3(1.288,.114,.243))
    var lamp:=OmniLight3D.new()
    lamp.name="Daylight"
    lamp.position=p-UP*.073
    lamp.light_color=color
    lamp.light_energy=energy
    lamp.light_bake_mode=Light3D.BAKE_DYNAMIC
    lamp.light_cull_mask=3
    lamp.light_size=.207
    lamp.light_indirect_energy=1.48
    lamp.light_specular=.688
    lamp.light_volumetric_fog_energy=.735
    lamp.omni_range=radius
    lamp.omni_attenuation=1.671
    lamp.shadow_enabled=true
    lamp.shadow_bias=.027
    lamp.shadow_normal_bias=.422
    lights.add_child(lamp,true)
    lamp.owner=scene
    var shell:=MeshInstance3D.new()
    shell.name="Bulb"
    shell.position=p-lamp.position
    var glass:=CylinderMesh.new()
    glass.height=1.19
    glass.top_radius=.0177
    glass.bottom_radius=.0177
    glass.radial_segments=12
    glass.rings=1
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for side:int in [-1,1]:
        st.append_from(glass,0,Transform3D(b*Basis(FORWARD,PI*.5),b.z*side*.055))
    shell.mesh=st.commit()
    shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var glow:=materials.cold.duplicate() as StandardMaterial3D
    glow.emission=color
    glow.emission_energy_multiplier=2.24
    shell.material_override=glow
    lamp.add_child(shell)
    shell.owner=scene


func _lamps() -> void:
    super._lamps()
    var bus:=CEILING.new()
    bus.bake(self)
    # Staff quarters. The contrasting warm bulbs lead to the locked shutter.
    _strip(-14.087,2.565,5.627,90.,.817,5.3)
    _lamp(Vector3(-15.27,2.43,2.687),true,.7,4.27,true)
    _strip(-10.421,2.512,2.173,0.,.62,4.8,Color(.788,.916,.857))
    _lamp(Vector3(-4.865,2.41,3.54),true,1.103,4.93,true)
    _strip(-12.684,2.496,-2.496,0.,.933,5.95,Color(.964,.932,.862))
    _lamp(Vector3(-15.323,2.413,-4.556),true,.474,3.886,true)
    _strip(-5.952,2.515,-1.23,90.,.72,5.64,Color(.704,.925,.943))
    _lamp(Vector3(-3.21,2.412,-4.49),true,.43,3.61,true)
    _strip(-7.268,2.501,6.627,0.,.714,5.57)
    _lamp(Vector3(-2.732,2.373,8.767),true,.633,4.413,true)
    bus._bus(Vector3(-15.96,HEIGHT,1.56),EAST,13.89)
    bus._bus(Vector3(-9.861,HEIGHT,-5.24),FORWARD,14.61)
    for x:float in [-14.04,-8.163,-4.16]:
        var p:=Vector3(x,HEIGHT-.06,1.53)
        bus._service_wire(p,p+EAST*1.633,.102)
    # Return through the narrow gallery, elevator car, collection duct.
    _strip(20.215,2.516,7.858,0.,.76,4.993)
    _strip(24.38,2.482,7.42,90.,.614,3.934,Color(1.,.857,.632))
    _lamp(Vector3(4.186,2.46,-13.58),true,1.19,5.693,true)
    _strip(7.783,2.534,-11.124,90.,.522,4.597)
    _strip(11.624,2.501,-12.672,0.,.86,5.227,Color(.974,.91,.746))
    _strip(18.751,2.522,-12.227,0.,.94,5.943,Color(.812,.921,.971))
    bus._bus(Vector3(2.073,HEIGHT,-10.51),EAST,19.927)
    # The upper trusses catch cool light. A smaller pool of sodium light
    # at each end falls short of the intersections between the machines.
    _strip(4.102,3.328,-2.237,90.,1.649,6.816,Color(.836,.947,.987),HIGH)
    _strip(10.731,3.71,-6.807,.0,1.59,6.776,Color(.916,.972,.978),HIGH)
    _strip(10.31,3.579,2.618,.0,1.67,6.791,Color(.87,.981,1.),HIGH)
    _strip(18.796,3.249,-1.49,90.,1.711,6.471,Color(.954,.967,.921),HIGH)
    _strip(5.415,3.492,-8.28,.0,1.073,5.794,Color(1.,.544,.249),HIGH)
    _strip(18.696,3.198,-7.137,90.,1.036,5.718,Color(.936,.982,1.),HIGH)
    _strip(17.836,3.514,4.399,.0,1.17,6.229,Color(1.,.563,.271),HIGH)
    _strip(4.271,3.221,3.589,90.,.776,5.141,Color(1.,.624,.298),HIGH)
    for light:OmniLight3D in lights.get_children():
        light.distance_fade_enabled=true
        light.distance_fade_begin=18.
        light.distance_fade_shadow=10.6
        light.distance_fade_length=6.9


func _flange(center:Vector3,axis:Vector3,r:float) -> void:
    _rod("rubber",center-axis*.012,center+axis*.012,r+.037)
    var side:=axis.cross(EAST if absf(axis.dot(UP))>.98 else UP).normalized()
    for i:int in [-1,1]:
        _rod("pipe",center+axis*.011*i,center+axis*.047*i,r+.045)
    for j in 10:
        var bolt:=center+side.rotated(axis,TAU*j/10.)*(r+.026)
        _rod("steel",bolt-axis*.065,bolt+axis*.065,.013,"hex")


func _valve(center:Vector3,axis:Vector3,rad:float) -> void:
    var rim:=axis.cross(UP).normalized()
    var cap:=center+axis*.337
    _rod("iron",center,cap,.039)
    _rod("pipe",center+axis*.129,center+axis*.206,.094,"hex")
    _rod("steel",cap-axis*.04,cap+axis*.046,.049,"hex")
    for i in 30:
        var a:=rim.rotated(axis,(i-.02)*TAU/30.)
        var b:=rim.rotated(axis,(i+1.02)*TAU/30.)
        _rod("valve",cap+a*rad,cap+b*rad,.018,"hex")
        if i%5==0:_rod("valve",cap,cap+a*rad,.012,"hex")


func _plumbing() -> void:
    # Preserve the supports of the pressure line around the original
    # dogleg. Short free lengths over openings take their weight on rails.
    var ax:=-HALF+.20
    _pipe(Vector3(ax,1.95,START),Vector3(ax,1.95,1.126),.119,WEST)
    _pipe(Vector3(ax,1.95,3.911),Vector3(ax,1.95,TURN+1.6),.119,WEST)
    for z:float in [1.124,3.912]:
        _flange(Vector3(ax,1.95,z),FORWARD,.119)
        _rod("iron",Vector3(ax,1.95,z),Vector3(ax,2.573,z),.102)
        _rod("pipe",Vector3(ax,2.552,z),Vector3(-2.093,2.552,z),.104)
        _shape("bulb","pipe",Vector3(ax,1.95,z),Vector3(.24,.24,.24))
    _pipe(Vector3(-1.73,1.95,9.16),Vector3(4.5,1.95,9.16),.119,FORWARD)
    _pipe(Vector3(13.71,1.905,5.84),Vector3(17.53,1.905,5.84),.119,NORTH)
    _flange(Vector3(17.47,1.905,5.84),EAST,.119)
    _shape("bulb","pipe",Vector3(ax,1.95,9.16),Vector3(.25,.25,.25))
    for k in 4:
        var x:=-1.37+k*.166
        var r:=.061 if k%2==0 else .036
        _pipe(Vector3(x,HEIGHT-.125,START),Vector3(x,HEIGHT-.125,9.36),r,UP)
    for i in 3:
        var z:=TURN-.4+i*.223
        _pipe(Vector3(-HALF,HEIGHT-.135,z),Vector3(22.1,HEIGHT-.135,z),.062,UP)
    for side:int in [-1,1]:
        var x:float=side*(HALF-.098)
        for i in 2:
            var y:=HEIGHT-.118-i*.055
            _rod("wire",Vector3(x,y,START),Vector3(x,y,TURN-side*HALF),.017)
        for z:float in [-12.44,-9.6,-6.2,-2.86,.19,4.27]:
            _box("bracket",Vector3(x,HEIGHT-.147,z),Vector3(.08,.229,.173))
    for x:float in [6.8,11.67]:_box("bracket",Vector3(x,2.67,TURN),Vector3(.126,.20,2.42))
    for z:float in [-10.26,-5.7,-1.7,4.48,7.44]:_flange(Vector3(ax,1.95,z),FORWARD,.119)
    for pair:Vector2 in [Vector2(-16.,-2.06),Vector2(2.06,22.)]:
        var z:=3.039 if pair.x<.0 else -13.49
        for i in 3:
            _pipe(Vector3(pair.x,2.633,z+.228*i),Vector3(pair.y,2.633,z+.228*i),.071 if i!=1 else .043,UP)
    for x:float in [-15.615,-10.211,-3.212]:
        for offset:float in [.0,.217]:
            _pipe(Vector3(x+offset,2.581,-5.24),Vector3(x+offset,2.581,9.36),.071,UP,false)
    for z:float in [4.597,8.52,-2.126,-4.515]:
        _pipe(Vector3(-15.829,.0,z),Vector3(-15.829,HEIGHT,z),.083,WEST,false)
        _flange(Vector3(-15.829,1.529,z),UP,.083)
    _pipe(Vector3(2.31,.0,-14.116),Vector3(2.31,HEIGHT,-14.116),.19,WEST)
    _valve(Vector3(2.31,1.217,-14.116),FORWARD,.247)
    _gantry()


func _drain_limit() -> float:
    return 22.


func _gantry() -> void:
    for x:float in [2.362,7.11,14.13,21.714]:
        for edge:float in [-9.09,5.17]:
            var column:=Vector3(x,0.,edge)
            _solid("iron",column+UP*HIGH*.5,Vector3(.307,HIGH,.279),Basis.IDENTITY,"Column")
            for dir:int in [-1,1]:
                _box("bracket",column+UP*HIGH*.5+FORWARD*.138*dir,Vector3(.381,HIGH,.031))
            for y:float in [.0,.678,2.58,4.541]:
                _box("iron",column+UP*(y+.057),Vector3(.396,.114,.379))
        var along:=Vector3(x,HIGH-.048,-9.36)
        for depth:float in [.0,.68]:
            _box("bracket",along+FORWARD*7.4-UP*depth,Vector3(.27,.071,14.8))
            _box("iron",along+FORWARD*7.4-UP*(depth+.051),Vector3(.041,.125,14.8))
        for i in 20:
            var a:=along+FORWARD*.74*i
            var b:=a+FORWARD*.74
            if (i%2)==0:b.y-=.68
            else:a.y-=.68
            _rod("bracket",a,b,.066,"hex")
            _rod("steel",a-EAST*.064,a+EAST*.064,.025,"hex")
    for step in 5:
        var zz:float=-7.302+step*2.589
        _box("iron",Vector3(12.04,HIGH-.114,zz),Vector3(20.,.214,.159))
    # A pressurised manifold on each bank. Branches connect straight
    # to the tanks and motors. Each cast flange has its own bolt circle.
    for side:int in [-1,1]:
        var x:=7.11 if side==-1 else 14.13
        var z:float=1.14 if side==-1 else -4.88
        var a:=Vector3(x,3.631,-9.36)
        var b:=Vector3(x,3.631,5.44)
        _rod("pipe",a,b,.256)
        for at:float in [-7.36,-5.31,-.42,2.03,4.44]:
            _flange(Vector3(x,3.631,at),FORWARD,.256)
            var seat:=Vector3(x,3.631,at-.14)
            _rod("bracket",seat-FORWARD*.06,seat+FORWARD*.06,.276)
            for d:int in [-1,1]:
                _rod("steel",seat+EAST*d*.236,seat+EAST*d*.236+UP*.56,.017)
        _headers(side,x,z)
    for i in 3:
        var y:=2.683+i*.371
        _pipe(Vector3(21.79,y,-9.36),Vector3(21.79,y,5.44),.127,EAST,false)
        for at:float in [-7.188,-3.118,.928,3.48]:_flange(Vector3(21.79,y,at),FORWARD,.127)


# The two branches follow the actual casts. Only the pump is reversed
# on the east pedestal, both vessels have identical nozzle orientation.
func _headers(side:int,x:float,z:float) -> void:
    var tank_top:=Vector3(x-.014,2.5538,z-.0538)
    _rod("pipe",tank_top,tank_top+UP*1.078,.10)
    _flange(tank_top+UP*.036,UP,.10)
    _flange(tank_top+UP*.658,UP,.10)
    var tap:=Vector3(x-.7013,1.0504,z+.0186)
    var axis:=FORWARD.rotated(UP,deg_to_rad(-84.))
    var elbow:=tap+axis*.449
    _flange(tap+axis*.032,axis,.092)
    _elbow(tap,elbow,Vector3(elbow.x,3.631,elbow.z),.092)
    _rod("pipe",Vector3(elbow.x,3.631,elbow.z),Vector3(x,3.631,elbow.z),.092)
    _valve(elbow+UP*.353,FORWARD,.206)
    _flange(elbow+UP*.703,UP,.092)
    _collider("Pipe",elbow+UP*1.27,_along(UP),Vector3(.188,2.619,.188),true)
    var back:=Vector3(x+.0312,1.7756,z-.7014)
    var shaft:=FORWARD.rotated(UP,deg_to_rad(176.))
    var vent:=back+shaft*.467
    _elbow(back,vent,Vector3(vent.x,.01,vent.z),.109)
    _flange(back+shaft*.04,shaft,.109)
    _flange(vent-UP*1.606,UP,.109)
    _collider("Pipe",vent-UP*.895,_along(UP),Vector3(.218,1.786,.218),true)
    var pump:=Vector3(x,.197,-3.74-z)
    var intake:=pump+Vector3(side*1.209,.7005,.0)
    var shoe:=intake+EAST*(.652*side)
    _elbow(intake,shoe,Vector3(shoe.x,.0,shoe.z),.13)
    _flange(intake+EAST*(.041*side),EAST,.142)
    _flange(shoe-UP*.798,UP,.156)
    _collider("Pipe",shoe-UP*.444,_along(UP),Vector3(.287,.951,.287),true)
    _collider("Pipe",(intake+shoe)*.5,_along(EAST),Vector3(.256,.654,.256),true)
    var outlet:=pump+Vector3(side*.7633,1.3046,side*.363)
    var bend:=Vector3(outlet.x,3.631,outlet.z)
    _elbow(outlet,bend,Vector3(x,3.631,outlet.z),.127)
    _flange(outlet+UP*.042,UP,.145)
    _flange(outlet+UP*.878,UP,.127)
    _valve(outlet+UP*.411,EAST*side,.193)
    _collider("Pipe",outlet+UP*1.04,_along(UP),Vector3(.266,2.081,.266),true)


func _elbow(start:Vector3,corner:Vector3,end:Vector3,radius:float) -> void:
    var a:=corner.move_toward(start,radius*1.984)
    var b:=corner.move_toward(end,radius*1.984)
    var center:=a+b-corner
    var u:=a-center
    var v:=b-center
    var prev:=a
    _rod("pipe",start,a,radius)
    for i in range(1,11):
        var t:=PI*.05*i
        var next:=center+u*cos(t)+v*sin(t)
        var overlap:=(next-prev).normalized()*radius*.083
        _rod("pipe",prev-overlap,next+overlap,radius)
        prev=next
    _rod("pipe",b,end,radius)
