extends "res://tools/house/frame.gd"
## Intact load-bearing floor collider above every drain. The visible faces
## end at the steel lips; there is no grey floor between the rungs.
const Kit=preload("res://tools/house/kit.gd")
const Sections=preload("res://tools/ward/sections.gd")
const NORTH=Vector3.FORWARD
const WEST=Vector3.LEFT
const TRENCH:=[
    "laundry linen heat booth trunk rack stairs lift",
    "letter bike three sill bend basin nest elbow receivers landing bell kitchen seam chair iron gauge chute lid wheel riser warp curve flap tilt heel fall coil knee warp",
    "out three dryer under dry bend drop elbow",
    "kitchen shoe chair","gauge leg wire grate chute contact check lid",
    "flap cloth dry","loft under","faucet loft cloth"]
const WIDE_DRAIN:={"gauge-chute":.866,"switch-leg":.759,"chute-lid":.76,
    "wire-grate":.821,"wire-shed":.391,"flap-tilt":.289,"tilt-heel":.542,"riser-warp":.219}
const WARPED:=["flap-tilt","tilt-heel","riser-warp","warp-curve","heel-fall","fall-coil","coil-knee"]
var kit:=Kit.new()
var channels:Array[Dictionary]=[]
var network:Dictionary={}
var surfaces:=Node3D.new()
var tilted:SurfaceTool
var _ridges:=PackedVector3Array()
var _bows:=PackedVector3Array()


func _build_network() -> void:
    for path:String in TRENCH:
        var names:=path.split(" ")
        for i in range(1,names.size()):
            var id:String=plan.roads[names[i-1]+"|"+names[i]]
            network[id]=true
    for id:String in WIDE_DRAIN:network[id]=true
    for key:String in ["switch-leg","switch-seam","seam-chair","sill-board","board-basin"]:
        network[key]=true


func _materials() -> void:
    super._materials()
    for mat:ShaderMaterial in [materials.plaster,materials.screed]:
        mat.set_shader_parameter("sediment",load("res://assets/basement/screed_mask.jpg"))
        mat.set_shader_parameter("aggregate",load("res://assets/basement/screed.jpg"))
        mat.set_shader_parameter("grain",load("res://assets/basement/screed_normal.jpg"))
    materials.plaster.set_shader_parameter("enamel",Color("3c564d"))
    materials.plaster.set_shader_parameter("stripe_height",1.321)
    materials.screed.set_shader_parameter("elbow_z",-1024.)
    materials.screed.set_shader_parameter("water_level",.479)
    for pair:Array in [["red",Color(1.69,.494,.32)],["lag",Color(.839,.857,.69)],["oxide",Color(1.11,.88,.649)]]:
        var mat:ShaderMaterial=materials.pipe.duplicate()
        mat.set_shader_parameter("tint",pair[1])
        materials[pair[0]]=mat
    materials.concrete=materials.ceiling.duplicate()
    materials.concrete.set_shader_parameter("lime",load("res://assets/basement/plaster.jpg"))
    materials.banks=materials.screed.duplicate()
    materials.banks.set_shader_parameter("water_level",-.71)
    materials.banks.set_shader_parameter("elbow_z",-1024.)
    var acid:=materials["amber"].duplicate() as StandardMaterial3D
    acid.emission=Color("f52002")
    materials.alarm=acid


func _slabs(t:Dictionary,slope:bool,fp:Vector3,b:Basis,s:Vector3,rp:Vector3,rs:Vector3) -> void:
    if slope:
        _stairs(t)
    elif t.p.y>.05:
        _box("banks",fp,s,b)
    elif t.room:
        _drain_node(t)
    elif network.has(t.id):
        var width:float=WIDE_DRAIN.get(t.id,.096)
        var start:Vector3=t.s
        var span:float=t.length
        if Plan.DOORS.has(t.id):
            # Leave a flush threshold for the door to sweep over.
            _box("screed",start+t.axis*.3-UP*.09,Vector3(t.width,.18,.6),Basis(t.right,UP,-t.axis))
            start+=t.axis*.60
            span-=.6
        _trench(start,t.axis,t.width,span,width)
    else:_box("screed",fp,s,b)
    if not WARPED.has(t.id):_box("ceiling",rp,rs)
    else:_vault(t)
    if t.id=="blind":
        # A false flight continues above the last landing into the masonry.
        var p:Vector3=t.p
        for i:int in 8:
            var size:=Vector3(.158,.176*(i+1),1.03)
            var c:=p+WEST*(.211+.151*i)+NORTH*.923
            _box("banks",c+UP*size.y*.5,size)
            _collider("Concrete",c+UP*size.y*.5,Basis.IDENTITY,size)
        var beam:=p+WEST*.923+NORTH*.93+UP*2.013
        _box("plaster",beam,Vector3(1.143,1.34,1.2))
        _collider("Wall",beam,Basis.IDENTITY,Vector3(1.143,1.34,1.2))


func _stairs(t:Dictionary) -> void:
    var span:float=t.length
    var a:Vector3=t.s if t.e.y>t.s.y else t.e
    var delta:Vector3=(t.e-t.s) if t.e.y>t.s.y else (t.s-t.e)
    var axis:=delta.slide(UP).normalized()
    var right:=axis.cross(UP)
    var b:=Basis(right,UP,-axis)
    var count:=maxi(ceili(delta.y/.178),roundi(span/.341))
    var stride:=span/count
    # Tops straddle the analytic slope by half a riser, so the camera can
    # travel smoothly, with no foot clipping over the whole flight.
    for i:int in count:
        var center:=a+delta*((float(i)+.5)/count)
        _box("banks",center-UP*.092,Vector3(t.width,.184,stride+.0005),b)
        var tip:=center-axis*(stride*.5-.014)
        _box("iron",tip,Vector3(t.width-.012,.011,.029),b)
        if i%2==0:
            _box("rubber",tip+axis*.029,Vector3(t.width-.13,.008,.01),b)
    for side:int in [-1,1]:
        var foot:Vector3=a+right*(t.width*.5-.081)*side
        var end:Vector3=foot+delta
        _rod("pipe",foot+UP*.881,end+UP*.881,.026)
        _rod("wire",foot+UP*.172,end+UP*.172,.012)
        for i in 4:
            var p:Vector3=foot.lerp(end,(i+.17)/3.34)
            _rod("pipe",p-UP*.1,p+UP*.882,.018)
            _rod("bracket",p+UP*.188,p+UP*.212,.042)
    _rod("wire",a+UP*.019-right*t.width*.5,a+UP*.019+right*t.width*.5,.014)


func _drain_node(t:Dictionary) -> void:
    var p:Vector3=t.p
    var s:Vector2=t.size
    var open:Dictionary={}
    for axis:Vector3 in plan.junctions[t.id]:
        var key:String=plan.junctions[t.id][axis]
        if network.has(key) and not Plan.DOORS.has(key):open[axis]=true
    if not open.is_empty():channels.append({"p":p-EAST*.096,"dir":EAST,"len":.192,"half":.096})
    if open.is_empty():
        _box("screed",p-UP*.09,Vector3(s.x,.18,s.y))
        return
    const GAP:=.096
    for axis:Vector3 in [NORTH,EAST,FORWARD,WEST]:
        var length_:float=(s.x*absf(axis.x)+s.y*absf(axis.z))*.5-GAP
        var stem:=p+axis*GAP
        var b:=Basis(axis.cross(UP),UP,-axis)
        if open.has(axis):
            _slot(stem,axis,length_,GAP)
        else:
            _box("screed",stem+axis*length_*.5-UP*.09,Vector3(GAP*2.,.18,length_),b)
    for i:float in [-1.,1.]:
        for j:float in [-1.,1.]:
            var xs:=s.x*.5-GAP
            var zs:=s.y*.5-GAP
            _box("screed",p+Vector3((xs*.5+GAP)*i,-.09,(zs*.5+GAP)*j),Vector3(xs,.18,zs))
    _box("sump",p-UP*.32,Vector3(GAP*2.,.04,GAP*2.))
    _box("iron",p+UP*.004,Vector3(.193,.016,.193))
    _box("bracket",p+UP*.013,Vector3(.151,.003,.151))
    for j in 4:
        _box("rubber",p+UP*.015+EAST*(j-1.5)*.032,Vector3(.018,.004,.119))


func _trench(a:Vector3,axis:Vector3,width:float,length_:float,half:float) -> void:
    var across:=axis.cross(UP)
    var b:=Basis(across,UP,-axis)
    var margin:=width*.5-half
    var p:=a+axis*length_*.5
    for side:int in [-1,1]:
        _box("screed",p+across*side*(half+.5*margin)-UP*.09,Vector3(margin,.18,length_),b)
    _slot(a,axis,length_,half)


func _slot(a:Vector3,axis:Vector3,span:float,half:float) -> void:
    if span<=.01:return
    var across:=axis.cross(UP)
    var b:=Basis(across,UP,-axis)
    var p:=a+axis*.5*span
    var width:=half*2.
    var bars:=maxi(2,roundi(span/(.096 if half>.2 else .081)))
    channels.append({"p":a,"dir":axis,"len":span,"half":half})
    _box("sump",p-UP*.286,Vector3(width+.003,.016,span),b)
    for side:int in [-1,1]:
        _box("sump",p+across*(half-.004)*side-UP*.141,Vector3(.01,.287,span),b)
        _box("iron",p+across*(half-.004)*side,Vector3(.037,.022,span),b)
        _box("steel",p+across*(half+.013)*side+UP*.004,Vector3(.005,.014,span),b)
        if half>.2:
            _box("sump",p+axis*side*(span*.5-.005)-UP*.135,Vector3(width,.29,.01),b)
    for j in bars:
        var loc:=a+axis*(j+.5)*span/bars
        var wide:=j%11==0
        var thick:=.032 if wide else (.013 if half>.2 else .021)
        _box("bracket",loc-UP*.014,Vector3(width-.008,.051,thick),b)
        if wide:
            for d:int in [-1,1]:
                var bolt:=loc+across*float(d)*(half-.009)
                _rod("iron",bolt+UP*.008,bolt+UP*.017,.011,"hex")
    if half>.2:
        var count:=roundi(width/.072)
        for j in range(1,count):
            var thick:=.017 if j%5==0 else .009
            _box("iron",p+across*(float(j)/count-.5)*width-UP*.006,Vector3(thick,.038,span),b)


func _boundary(t:Dictionary,edge:Vector3,n:Vector3,length_:float,height:float) -> void:
    if WARPED.has(t.id):
        _arched_side(t,n)
        return
    super._boundary(t,edge,n,length_,height)
    if height<2.1 or edge.y>.05:return
    var x:=n.cross(UP)
    var a:=edge-x*length_*.5
    var b:=edge+x*length_*.5
    footings.append(Vector4(a.x,a.z,b.x,b.z))
    inwards.append(-n)


func _distortion(t:Dictionary,u:float) -> float:
    var factor:=1. if t.id in ["tilt-heel","flap-tilt","warp-curve"] else .71
    return factor*sin(PI*u)*(.904+.096*cos(TAU*u*1.847))


func _edge(t:Dictionary,u:float,n:Vector3,y:float) -> Vector3:
    var at:Vector3=t.s.lerp(t.e,u)
    var bend:=_distortion(t,u)
    var hand:float=n.dot(t.right)
    var curl:=sin(u*TAU*1.361+.161)
    var h:=y/H
    var x:float=.5*t.width+bend*(.252+.604*hand*curl)*h+.064*bend*sin(y*3.-u*5.)
    return at+n*x+UP*y


func _warped_tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,n:Vector3) -> void:
    var axis:=(b-a).cross(c-a).normalized()
    if axis.dot(n)<.0:axis=-axis
    var forward:=axis.cross(UP if absf(axis.y)<.96 else FORWARD).normalized()
    var normal:=Plane(forward,1.)
    st.set_tangent(normal)
    st.set_normal(axis)
    for p:Vector3 in ([a,b,c] if (b-a).cross(c-a).dot(axis)<.0 else [a,c,b]):
        st.set_uv(Vector2(p.dot(forward),-p.y))
        st.add_vertex(p)


func _arched_side(t:Dictionary,n:Vector3) -> void:
    var count:=maxi(4,ceili(t.length/.284))
    for j in count:
        var a:=float(j)/count
        var b:=(j+1.)/count
        for r in 6:
            var y0:=H*r/6.
            var y1:=H*(r+1.)/6.
            var s:=_edge(t,a,n,y0)
            var e:=_edge(t,b,n,y0)
            var high:=_edge(t,b,n,y1)
            _warped_tri(tilted,s,e,high,-n)
            _warped_tri(tilted,s,high,_edge(t,a,n,y1),-n)
    # The upper contact shell tilts about the same spine as the visual
    # surface. A palm or bullet meets the skew, not a flat hidden corridor.
    var pieces:=ceili(t.length/.857)
    for j in pieces:
        var mid:=(j+.5)/pieces
        for r in 2:
            var y0:=H*r*.5
            var y1:=H*(r+1)*.5
            var lo:=_edge(t,mid,n,y0)
            var hi:=_edge(t,mid,n,y1)
            var tangent:=(_edge(t,(j+1.)/pieces,n,(y0+y1)*.5)-_edge(t,float(j)/pieces,n,(y0+y1)*.5)).normalized()
            var up:=(hi-lo).normalized()
            var normal:=up.cross(tangent).normalized()
            if normal.dot(n)<0.:normal=-normal
            var b:=Basis(normal.cross(up),up,-normal)
            var at:=(lo+hi)*.5+normal*.106
            _collider("Skew",at,b,Vector3(t.length/pieces+.107,lo.distance_to(hi)+.018,.216))
    var a:Vector3=t.s+n*t.width*.5
    var z:Vector3=t.e+n*t.width*.5
    footings.append(Vector4(a.x,a.z,z.x,z.z))
    inwards.append(-n)


func _rib(t:Dictionary,u:float,f:float) -> Vector3:
    var center:Vector3=t.s.lerp(t.e,u)
    var bend:=_distortion(t,u)
    var angle:=PI*.5*f
    var y:=H-.68*bend*(1.-cos(angle))-.017
    var far:=_edge(t,u,t.right*signf(f),y) if absf(f)>.0 else center+UP*y
    var base:=center+UP*y
    var lean:Vector3=t.right*.498*bend*sin(u*TAU*1.361+.161)
    return base.lerp(far,absf(sin(angle)))+lean*cos(angle)*.583


func _vault(t:Dictionary) -> void:
    var count:=maxi(4,ceili(t.length/.251))
    for j in count:
        var a:=float(j)/count
        var b:=(j+1.)/count
        for k:int in range(-9,9):
            var start:=_rib(t,a,k/9.)
            var end:=_rib(t,b,k/9.)
            var far:=_rib(t,b,(k+1.)/9.)
            _warped_tri(_arching,start,end,far,-UP)
            _warped_tri(_arching,start,far,_rib(t,a,(k+1.)/9.),-UP)
        if j%5==1:
            for k:int in range(-8,8):
                var p:=_rib(t,b,k/8.)
                var q:=_rib(t,b,(k+1.)/8.)
                var dir:=(p-q).normalized()
                var xf:=Basis(dir,t.axis.cross(dir),t.axis)
                _box("bracket",(p+q)*.5,Vector3(p.distance_to(q)+.004,.032,.061),xf)
    # The paired conduits roll with the ribs all the way to the plaster.
    for side:float in [-1.,1.]:
        for j in count:
            var lo:=float(j)/count
            var hi:=float(j+1)/count
            var u:=(j+.5)/count
            var f:=side*.34+.21*sin(TAU*lo)
            var g:=side*.34+.21*sin(TAU*hi)
            var start:=_rib(t,lo,f)-UP*.105
            var end:=_rib(t,hi,g)-UP*.105
            var axis:=(end-start).normalized()
            _rod("oxide",start-axis*.009,end+axis*.009,.046)
            if j%6==0:_rod("bracket",start-axis*.024,start+axis*.03,.062)


var _arching:=SurfaceTool.new()


func _curved_materials() -> void:
    for row:Array in [[tilted,materials.plaster,"SkewWall"],[_arching,materials.ceiling,"Vault"]]:
        var st:SurfaceTool=row[0]
        st.index()
        var shell:=MeshInstance3D.new()
        shell.mesh=st.commit()
        shell.material_override=row[1]
        shell.name=row[2]
        surfaces.add_child(shell)
        shell.owner=scene


func _bank_field() -> void:
    const MIN_PT:=Vector2(-54.,-25.)
    const SCALE:=24.
    const MAX_DIST:=.72
    const RES:=Vector2i(117*24,79*24)
    var img:=Image.create(RES.x,RES.y,false,Image.FORMAT_R8)
    img.fill(Color.WHITE)
    for e:Vector4 in footings:
        var a:=Vector2(e.x,e.y)
        var b:=Vector2(e.z,e.w)
        var lo:=Vector2i(((a.min(b)-MIN_PT-Vector2.ONE*MAX_DIST)*SCALE).floor()).max(Vector2i.ZERO)
        var hi:=Vector2i(((a.max(b)-MIN_PT+Vector2.ONE*MAX_DIST)*SCALE).ceil()).min(RES)
        for j in range(lo.y,hi.y):
            for i in range(lo.x,hi.x):
                var p:=MIN_PT+Vector2(i+.5,j+.5)/SCALE
                var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))/MAX_DIST
                if img.get_pixel(i,j).r>d:img.set_pixel(i,j,Color(d,d,d))
    var texture:=ImageTexture.create_from_image(img)
    for mat:ShaderMaterial in [materials.screed,materials.banks]:
        mat.set_shader_parameter("bank_atlas",Vector4(MIN_PT.x,MIN_PT.y,SCALE/RES.x,SCALE/RES.y))
        mat.set_shader_parameter("bank_field",texture)


func _localize() -> void:
    # Split large repeated metal batches into cells. The layer remains
    # compatible with ballistics and contact shadows. Floor updates use
    # the one shared material local to the chapter.
    for node:MultiMeshInstance3D in fittings.get_children():
        var original:=node.multimesh
        var tag:=String(node.name)
        if tag=="screed_block" or original.instance_count<48:continue
        var groups:Dictionary={}
        for xf:Transform3D in batches[tag]:
            var cell:=Vector2i(floori(xf.origin.x/9.),floori(xf.origin.z/9.))
            if not groups.has(cell):groups[cell]=[]
            groups[cell].append(xf)
        if groups.size()<2:continue
        var first:=true
        for entries:Array in groups.values():
            var subset:=MultiMesh.new()
            subset.mesh=original.mesh
            subset.transform_format=MultiMesh.TRANSFORM_3D
            subset.instance_count=entries.size()
            for i in entries.size():subset.set_instance_transform(i,entries[i])
            var target:=node if first else MultiMeshInstance3D.new()
            if not first:
                target.name=tag
                target.material_override=node.material_override
                target.cast_shadow=node.cast_shadow
                fittings.add_child(target,true)
                target.owner=scene
            first=false
            target.multimesh=subset
            if tag.begins_with("wire_"):target.visibility_range_end=23.
    Sections._walls(scene)
    scene.set_meta("channels",channels)

