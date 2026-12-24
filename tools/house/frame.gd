extends "res://tools/build_basement.gd"
## Shared solid shell. The playable blockout uses exactly the final body's
## dimensions. Box and cylinder signatures are also consumed by ContactSkin.
const Plan=preload("res://level/house/plan.gd")
const SAVE_PATH:="res://level/house/Basement.scn"
const H:=Plan.ROOF
var plan:=Plan.new()
var walls:Array[Dictionary]=[]
var blockout:=true
var parts:Dictionary={}
var pockets:Array[Dictionary]=[]
var steps:Array[Dictionary]=[]


func _initialize() -> void:
    _structure()
    _batch()
    _save()


func _structure() -> void:
    rng.seed=27300
    scene.name="Corridor"
    solids.name="Collision"
    fittings.name="Surfaces"
    lights.name="Luminaires"
    for parent:Node in [solids,fittings,lights]:
        scene.add_child(parent)
        parent.owner=scene
    _materials()
    for tile in plan.tiles:
        _section(tile)
    for key:String in Plan.FURNITURE:
        var row:Array=Plan.FURNITURE[key]
        var base:=Vector3(row[0],row[1],row[2])
        var size:=Vector3(row[3],row[4],row[5])
        var n:=Vector3(row[6],0.,row[7])
        var dims:=Vector3(absf(n.z)*size.x+absf(n.x)*size.z,size.y,absf(n.z)*size.z+absf(n.x)*size.x)
        parts[key]={"p":base,"s":dims,"b":Basis(UP.cross(n),UP,n),"n":n,"bounds":size}
        var at:=base+UP*size.y*.5
        var solid:=_collider("Equipment"+key,at,Basis.IDENTITY,size)
        if key in ["Cot","Washtub","Washing","Lockers","Bicycle","Fuses","Sediment","Stove","ToolBins","Compressor","Locker"]:
            solid.set_meta(&"steel",true)
        else:
            solid.set_meta(&"timber",true)
        if blockout:_box("steel",at,size)
    _collider("Postal",plan.mailboxes+Vector3.BACK*.1,Basis.IDENTITY,Vector3(1.307,.697,.2)).set_meta(&"steel",true)
    _collider("Radiator",Vector3(-48.555,1.27,35.825),Basis.IDENTITY,Vector3(1.09,1.34,.27)).set_meta(&"steel",true)
    _collider("Hooks",Vector3(-51.41,1.89,35.86),Basis.IDENTITY,Vector3(1.16,1.21,.34))
    _collider("Bucket",Vector3(-1.18,.16,-2.),Basis.IDENTITY,Vector3(.65,.32,.49)).set_meta(&"steel",true)
    _collider("Landing",parts.Steps.p+Vector3(.0,.665,.63),Basis.IDENTITY,Vector3(1.65,1.33,.53))
    # A raised curb beside the vertical return pipe keeps the wheel inside
    # the turning pocket. The passage remains clear on either side.
    _collider("Manifold",Plan.TAP-UP*.015+Vector3.LEFT*.19,Basis.IDENTITY,Vector3(.269,2.32,.42)).set_meta(&"steel",true)
    if blockout:_box("mortar",Plan.TAP,Vector3(.25,.36,.36))
    var boxes:Array[AABB]=[]
    for key in ["bed","three","bend","kitchen","gauge","tilt"]:
        var p:Vector3=plan.centers[key]+UP*1.3
        var span:=Vector3(10.,3.18,10.)
        boxes.append(AABB(p-span*.5,span))
    scene.set_meta("captures",boxes)
    scene.set_meta("blockout",blockout)


func _save() -> void:
    var pack:=PackedScene.new()
    var result:=pack.pack(scene)
    if result==OK:result=ResourceSaver.save(pack,SAVE_PATH,ResourceSaver.FLAG_COMPRESS)
    print("House 3 / blockout=",blockout," / ",plan.nodes.size()," nodes / ",plan.links.size(),
        " passages / ",solids.get_child_count()," solids / ",fittings.get_child_count()," batches / ",
        lights.get_child_count()," lamps / ",error_string(result))
    scene.free()
    quit(result)


func _section(t:Dictionary) -> void:
    var slope:bool=not t.room and not is_equal_approx(t.s.y,t.e.y)
    var base:Vector3=t.p
    var slab:=Vector3(t.size.x,.18,t.size.y)
    var basis:=Basis.IDENTITY
    var rise:=.0
    if slope:
        var travel:Vector3=t.e-t.s
        var across:Vector3=t.right
        var along:=travel.normalized()
        basis=Basis(across,across.cross(along),-along)
        slab=Vector3(t.width,.18,travel.length())
        rise=absf(travel.y)
        steps.append(t)
    var floor_p:=base-basis.y*.09
    _collider("Floor",floor_p,basis,slab)
    var roof_p:=base+UP*(H+.12+rise*.5)
    var roof_s:=Vector3(t.size.x+.006,.24,t.size.y+.006)
    _collider("Roof",roof_p,Basis.IDENTITY,roof_s)
    _slabs(t,slope,floor_p,basis,slab,roof_p,roof_s)
    if t.room:
        for n:Vector3 in [Vector3.RIGHT,Vector3.FORWARD,Vector3.LEFT,Vector3.BACK]:
            var along:=n.cross(UP)
            var half:float=absf(n.x)*t.size.x*.5+absf(n.z)*t.size.y*.5
            var span:float=absf(along.x)*t.size.x+absf(along.z)*t.size.y
            var id:String=plan.junctions[t.id].get(n,"")
            var gap:float=.0 if id.is_empty() else plan.links[id].width
            var p:=base+n*half
            if gap<.0001:
                _boundary(t,p,n,span,H)
            elif gap< span-.004:
                for side in [-1,1]:
                    _boundary(t,p+along*(side*(span+gap)*.25),n,(span-gap)*.5,H)
        return
    for side in [-1,1]:
        var out:Vector3=t.right*side
        var at:Vector3=base+out*t.width*.5-UP*rise*.5
        _boundary(t,at,out,t.length,H+rise)
    if slope:
        # Close only the vertical difference above the lower landing.
        var lower:Vector3=t.s if t.s.y<t.e.y else t.e
        var n:Vector3=t.axis if t.s.y<t.e.y else -t.axis
        _boundary(t,lower+UP*H,-n,t.width,rise)
    if Plan.DOORS.has(t.id):_opening(t)
    if Plan.LOW.has(t.id):_low_clearance(t)


func _slabs(_t:Dictionary,_slope:bool,fp:Vector3,b:Basis,s:Vector3,rp:Vector3,rs:Vector3) -> void:
    _box("screed",fp,s,b)
    _box("ceiling",rp,rs)


func _boundary(t:Dictionary,edge:Vector3,n:Vector3,length_:float,height:float) -> void:
    var b:=Basis(n.cross(UP),UP,-n)
    var p:=edge+n*.097+UP*height*.5
    var s:=Vector3(length_+.001,height+.007,.194)
    _collider("Wall",p,b,s)
    var wall:={"t":t,"id":t.id,"edge":edge,"n":n,"length":length_,"b":b,"p":p,"s":s,"h":height}
    walls.append(wall)
    _finish_wall(wall)


func _finish_wall(w:Dictionary) -> void:
    _box("plaster",w.p,w.s,w.b)


func _opening(t:Dictionary) -> void:
    var leaf:Array=Plan.DOORS[t.id]
    var b:=Basis(t.right,UP,-t.axis)
    var w:float=leaf[0]
    var h:float=leaf[1]
    var p:Vector3=t.threshold
    for side in [-1,1]:
        var pos:Vector3=p+t.right*side*(t.width+w)*.25+UP*h*.5
        var size:=Vector3((t.width-w)*.5,h,.147)
        _collider("Jamb",pos,b,size)
        _box("plaster",pos,size,b)
    var lintel:=p+UP*(H+h)*.5
    var block:=Vector3(t.width,H-h,.149)
    _collider("Lintel",lintel,b,block)
    _box("plaster",lintel,block,b)


func _low_clearance(t:Dictionary) -> void:
    var bottom:float=Plan.LOW[t.id]
    var axle:Vector3=t.right
    for r:float in [.13,.1075,.1075]:
        var p:Vector3=t.p+UP*(bottom+r)
        var s:=Vector3(2.*r,t.width+.08,2.*r)
        var facing:=_along(axle)
        _collider("Pipe",p,facing,s,true).collision_layer=1|2
        _shape("tube","pipe",p,s,facing)
        bottom+=2.*r+.021
    if bottom<H:
        var pos:Vector3=t.p+UP*(bottom+H)*.5
        var size:=Vector3(t.width,H-bottom,.211)
        var b:=Basis(t.right,UP,-t.axis)
        _collider("Beam",pos,b,size)
        _box("iron",pos,size,b)

