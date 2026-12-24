extends "res://tools/house/wayfinding.gd"
## Beyond the plant, an apartment has become a blind impression in
## the concrete. A living door and a second, buried copy share upholstery.
func _crooked() -> void:
    var catalog:PackedScene=ResourceLoader.load("res://level/house/Fittings.scn","",ResourceLoader.CACHE_MODE_IGNORE)
    var samples:=catalog.instantiate()
    var leaf:=MeshInstance3D.new()
    leaf.name="Interiors27"
    leaf.mesh=samples.get_node("tilt-wrong").mesh
    samples.free()
    var t:Dictionary=plan.links["tilt-heel"]
    var lean:=.264
    var u:=.526
    var n:=NORTH.rotated(EAST,lean)
    var b:=Basis(WEST,UP.rotated(EAST,lean),n)
    var foot:=_edge(t,u,FORWARD,.0)+NORTH*.108
    leaf.transform=Transform3D(b,foot+b.y*.991)
    leaf.visibility_range_end=27.
    surfaces.add_child(leaf)
    leaf.owner=scene
    var size:=Vector3(1.122,1.96,.102)
    _collider("Recess",leaf.position,b,size).set_meta(&"timber",true)
    kit.box("door",leaf.position-n*.071,Vector3(1.058,1.939,.091),b,.013)
    kit.box("iron",foot+b.y*1.973,Vector3(1.184,.093,.194),b,.007)
    kit.box("fork",foot+b.y*1.964+n*.089,Vector3(1.216,.061,.042),b,.005)
    for off:float in [-1.,1.]:
        var x:=b.x*off
        kit.box("door",foot+b.y*.967+x*.531,Vector3(.099,1.967,.236),b,.011)
        kit.box("iron",foot+b.y*.993+x*.546+n*.109,Vector3(.081,1.991,.036),b,.005)
        var a:=foot+x*.519
        var width:=.155
        for j in 17:
            var h:=j/17.
            var f:=(j+1.)/17.
            var next_width:=rng.randf_range(.137,.168)
            var lo:=a+b.y*2.034*h+n*.113
            var hi:=a+b.y*2.034*f+n*.113
            var prev:=_edge(t,u+off*(.519+width)/t.length,FORWARD,lo.y)+NORTH*.004
            var edge:=_edge(t,u+off*(.519+next_width)/t.length,FORWARD,hi.y)+NORTH*.004
            var face:=(hi-lo).cross(edge-lo).normalized()
            if face.dot(n)<.0:face=-face
            kit.quad("door",lo,hi,edge,prev,face)
            if j%3==1:
                kit.rod("iron",lo,lo+n*.021,.009,8)
                kit.rod("iron",lo,prev,.011,7)
            width=next_width
    # Fill the tapered lintel up to the soffit without changing the usable
    # width. An amber line visible under the door gives the return away.
    var p:=foot+b.y*1.977
    for i in 12:
        var x:=i*.105-.63
        var a:=p+b.x*x-n*.034
        var z:=a+b.x*.105
        var j:float=u+x/t.length
        var l:=_edge(t,j,FORWARD,2.284)+NORTH*.006
        var r:=_edge(t,j+.105/t.length,FORWARD,2.284)+NORTH*.006
        kit.quad("mortar",a,z,r,l,n)
    for side:float in [-1.,1.]:
        var point:=foot+b.x*side*.339
        kit.box("iron",point+b.y*.008,Vector3(.381,.018,.296),b,.003)
    kit.box("lamp",foot+UP*.012,Vector3(.962,.023,.021),Basis.IDENTITY,.004)
    var source:=_point(foot+UP*.073+NORTH*.119,HEAT,.649,.716,.254,.024,false)
    source.light_volumetric_fog_energy=.3
    source.shadow_bias=.014
    kit.box("mat",foot+NORTH*.388+UP*.006,Vector3(.921,.011,.451),Basis(UP,-.164))
    kit.box("rug",foot+NORTH*.388+UP*.012,Vector3(.887,.005,.418),Basis(UP,-.164))
    _choked_pipe(t)
    for id:String in WARPED:
        var link:Dictionary=plan.links[id]
        var hand:=1. if id in ["flap-tilt","tilt-heel","heel-fall","warp-curve"] else -1.
        var side:Vector3=link.right*hand
        var at:=.634 if id=="tilt-heel" else rng.randf_range(.281,.696)
        var s:=_edge(link,at,side,1.585)
        var tangent:=(_edge(link,at+.013,side,1.585)-s).normalized()
        var high:=(_edge(link,at,side,1.635)-s).normalized()
        var contact:=tangent.cross(high).normalized()
        if contact.dot(side)>.0:contact=-contact
        if id=="tilt-heel":
            kit.stamp("marker",5,s+contact*.009,contact,.45,.133,-.045,.794,high)
        else:
            kit.stamp("scar",75,s+contact*.012,contact,.398,.765,-.491,.708,high)


func _choked_pipe(t:Dictionary) -> void:
    # Broken leads change axis and sink into the bowed ceiling.
    for i in 3:
        var path:=PackedVector3Array()
        for k in 28:
            var f:=.07+.673*k/27.
            var y:=1.814+.118*i+.286*sin(f*6.)+.717*pow(k/27.,5.)
            var p:=_edge(t,f,NORTH,y)+FORWARD*(.076+.067*i+.14*sin(f*7.7)-.201*pow(k/27.,6.))
            path.append(p)
        for j in range(1,path.size()):
            var a:=path[j-1]
            var z:=path[j]
            var axis:=(z-a).normalized()
            _rod("oxide",a-axis*.012,z+axis*.011,.037+i*.004)
            if j%8==6:_rod("bracket",a-axis*.049,a+axis*.04,.056+i*.004)
    for i:float in [.083,.24,.42,.651]:
        var p:=_edge(t,i,NORTH,1.817+.286*sin(i*6.))
        _rod("bracket",p-NORTH*.276,p,.013)
        _rod("bracket",p-NORTH*.276,p-NORTH*.276+UP*.391,.013)
    var edge:Dictionary=plan.links["riser-warp"]
    var path:=PackedVector3Array()
    for j in 17:
        var t0:=(j+.37)/17.
        var side:Vector3=edge.right
        var y:=1.864+.297*sin(t0*7.1)
        var point:=_edge(edge,t0,side,y)-side*(sin(t0*TAU)*.27+.057)
        path.append(point)
    for j in range(1,path.size()):
        var d:=path[j-1].direction_to(path[j])
        _rod("oxide",path[j-1]-d*.016,path[j]+d*.016,.088)
        if j==3 or j==9:_joint(path[j-1],d,.088)

