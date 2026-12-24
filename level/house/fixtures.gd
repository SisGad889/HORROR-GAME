extends RefCounted
## Reuse one baked shell per fitting. Only a moving leaf updates its
## blood-field transform; closed doors stay in the static broad phase.
const Catalog=preload("res://level/house/Fittings.scn")
const Leaf=preload("res://level/house/leaf.gd")
const Spall=preload("res://combat/effects/spall.gd")
const UP=Vector3.UP
const Z=Vector3.BACK
var machines:Node3D
var library:Dictionary={}
var bolts:Dictionary={}
var animations:Array[Dictionary]=[]
var unlatched:Dictionary={}
var blood:Node
var fragments:Node3D
var _links:Dictionary={}


func setup(host:Node3D) -> void:
    machines=host
    var props:=Catalog.instantiate()
    for model:MeshInstance3D in props.get_children():library[String(model.name)]=model.mesh
    props.free()
    blood=host.actor.blood
    fragments=host.get_node("../Ballistics").spall
    for key:String in host.leaves:
        var leaf:Leaf=host.leaves[key]
        leaf.skin.mesh=library[key]
        leaf.body.set_meta("timber",true)
        leaf.body.set_meta("steel",true)
        if not key.contains("flat") and key!="tilt-wrong":
            var bolt:=_instance(leaf.skin,"Bolt")
            bolt.position=Vector3(-leaf.hinge_side*(leaf.width*.5-.19),.236,-.059)
            bolts[key]=bolt
            bolt.position.x+=(-.082 if leaf.bolted else .082)*leaf.hinge_side
            unlatched[key]=not leaf.bolted
        _bind(leaf.body)
        leaf.motion.connect(_moved.bind(leaf.body))
    for key:String in host.shutters:
        var body:AnimatableBody3D=host.shutters[key].body
        body.get_node("Shield").mesh=library[key]
        body.set_meta(&"steel",true)
        _bind(body)
    host.pressure_grille.get_node("Shield").mesh=library.Exit
    host.pressure_grille.set_meta(&"steel",true)
    _bind(host.pressure_grille)
    _instance(host.valve,"Wheel")


func _instance(parent:Node,key:String) -> MeshInstance3D:
    var node:=MeshInstance3D.new()
    node.mesh=library[key]
    node.name=key
    parent.add_child(node)
    return node


func _bind(body:AnimatableBody3D) -> void:
    blood.register_solid(body)
    _links[body]=blood.collision_shapes[body][0]


func _moved(linear:Vector3,spin:Vector3,body:AnimatableBody3D) -> void:
    blood.solver.move_rigid(_links[body],body.global_transform,linear,spin)


func raised(body:AnimatableBody3D,t:float) -> void:
    if t>=1.:blood.set_solid(body,false)
    else:_moved(UP*8.637*t*(1.-t),Vector3.ZERO,body)


func latch(leaf:Leaf) -> void:
    var key:=String(leaf.id)
    if not unlatched.has(key) or unlatched[key] or leaf.bolted:return
    var bolt:MeshInstance3D=bolts[key]
    animations.append({"node":bolt,"from":bolt.position,"to":bolt.position+Vector3.RIGHT*.164*leaf.hinge_side,
        "duration":.196,"time":.0})
    unlatched[key]=true


func impact(leaf:Leaf,at:Vector3,kind:StringName) -> void:
    if kind!=&"break" and kind!=&"thud":return
    if not is_instance_valid(leaf.body):return
    var material:=Spall.Surface.TIMBER
    var front:=leaf.body.global_basis.z
    if (machines.actor.global_position-at).dot(front)<.0:front=-front
    if kind==&"thud":
        if machines.actor.global_position.distance_squared_to(at)<8.7:
            fragments.fracture(leaf.skin,at,front,-front,.32,material)
        return
    blood.set_solid(leaf.body,false)
    var base:=Node3D.new()
    base.transform=leaf._pose(.0)
    machines.add_child(base)
    var rail:=_instance(base,"Buckle"+str(-leaf.hinge_side))
    rail.position.x=leaf.hinge_side*(leaf.width*.5-.028)
    rail.scale.y=leaf.height/1.94
    var axis:=leaf.body.global_basis.x
    for d:float in [-.27,.0,.27]:
        fragments.fracture(leaf.skin,at+axis*d,front,-front,1.87,material)
    leaf.body.hide()


func move(key:String,bell:bool) -> void:
    var fixture:=machines.get_node_or_null("../Corridor/Switches/"+key) as Node3D
    if not fixture:return
    var step:Vector3=fixture.get_meta(&"throw")
    animations.append({"node":fixture,"from":fixture.position,"to":fixture.position+step,
        "duration":.21 if bell else .48,"time":.0,"back":true})


func update(dt:float,_venting:float) -> void:
    for i:int in range(animations.size()-1,-1,-1):
        var tween:Dictionary=animations[i]
        tween.time+=dt
        var f:=clampf(tween.time/tween.duration,.0,1.)
        var w:=sin(f*PI) if tween.get("back",false) else smoothstep(.0,1.,f)
        tween.node.position=tween.from.lerp(tween.to,w)
        if f>=1.:animations.remove_at(i)

