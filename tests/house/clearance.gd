extends SceneTree
## Check the baked layout without playing or scripting an encounter.
## Capsule and creature shapes come directly from the production scenes.
const Plan=preload("res://level/house/plan.gd")
const Leaf=preload("res://level/house/leaf.gd")
const UP=Vector3.UP
var plan:=Plan.new()
var world:Node3D
var actor:Node
var player:Node
var checks:=0
var bad:Dictionary={}
var space:PhysicsDirectSpaceState3D
var probe:=PhysicsShapeQueryParameters3D.new()


# Read the saved production shapes without instantiating the render
# and audio graphs. These never enter the tree during the clearance pass.
func _shapes(path:String) -> Node:
    var scene:PackedScene=load(path)
    var state:=scene.get_state()
    var root_:Node=Node.new()
    for i in state.get_node_count():
        if state.get_node_type(i)!=&"CollisionShape3D":continue
        var item:=CollisionShape3D.new()
        item.name=state.get_node_name(i)
        for j in state.get_node_property_count(i):
            item.set(state.get_node_property_name(i,j),state.get_node_property_value(i,j))
        root_.add_child(item)
    return root_


func _initialize() -> void:
    world=load("res://level/house/Basement.scn").instantiate()
    root.add_child(world)
    actor=_shapes("res://creature/Crawler.tscn")
    var navigation:=preload("res://creature/route.gd").new()
    navigation.name="Route"
    actor.add_child(navigation)
    player=_shapes("res://scene/Player.tscn")
    for id:String in Plan.DOORS:
        var leaf:=Leaf.new()
        world.add_child(leaf)
        var row:Array=Plan.DOORS[id]
        var e:Dictionary=plan.links[id]
        leaf.setup(id,e.threshold,e.axis,row[0],row[1],false,row[3],1.)
    call_deferred("_scan")


func _fit(label:String,shape:Shape3D,t:Transform3D) -> void:
    checks+=1
    if bad.has(label):return
    probe.shape=shape
    probe.transform=t
    var items:=space.intersect_shape(probe,1)
    if items.size():
        bad[label]=true
        print("BLOCK ",label," at ",t.origin," by ",items[0].collider.name)


func _scan() -> void:
    await physics_frame
    await physics_frame
    probe.collision_mask=1|2
    space=world.get_world_3d().direct_space_state
    var capsule:CapsuleShape3D=player.get_node("Capsule").shape.duplicate()
    var bodies:=[actor.get_node("Belly"),actor.get_node("Cranium"),actor.get_node("Mandible")]
    plan.route_for(actor.get_node("Route"))
    var accessible:=plan.destination.duplicate()
    var exit_path:=plan.walker.get_point_path(plan.node_ids.bed,plan.node_ids.heel)
    for key in Plan.BARS:plan.lock(key,false)
    plan.route_for(actor.get_node("Route"))
    for t:Dictionary in plan.links.values():
        var crawler:bool=plan.destination.has(t.a) and plan.destination.has(t.b) and t.width>=2.
        var start:Vector3=plan.centers[t.a]
        var end:Vector3=plan.centers[t.b]
        var dist:=start.distance_to(end)
        var n:=ceili(dist/.13)
        capsule.height=1.18 if Plan.LOW.get(t.id,3.)<1.71 else 1.71
        for i in n+1:
            var foot:=start.lerp(end,float(i)/n)
            var k:=clampf((foot-t.s).dot(t.axis)/t.length,.0,1.)
            foot.y=lerpf(t.s.y,t.e.y,k)
            var up:=.066 if t.s.y!=t.e.y else .012
            _fit(t.id,capsule,Transform3D(Basis.IDENTITY,foot+UP*(capsule.height*.5+up)))
            if not crawler:continue
            for sign_:int in [1,-1]:
                var facing:=Basis(-t.right*sign_,UP,t.axis*sign_)
                for part:CollisionShape3D in bodies:
                    var rel:=part.transform
                    if Plan.LOW.has(t.id) and part.name=="Cranium":rel.origin.y=1.16
                    # At the two ends of a dead-end branch the head stops short
                    # of the end wall. The pivot fits separately in the corner.
                    var nose:=i==0 and sign_==-1 or i==n and sign_==1
                    if nose and part.name=="Mandible":continue
                    _fit(t.id+"/"+part.name,part.shape,Transform3D(facing,foot+UP*.012)*rel)
    var return_path:=plan.walker.get_point_path(plan.node_ids.heel,plan.node_ids.light)
    print("Fits ",checks," / blocks ",bad.size()," / hunt nodes ",accessible.size()," -> ",plan.destination.size(),
        " / supply route ",exit_path.size()," / exit ",return_path.size())
    player.free()
    actor.free()
    world.free()
    quit(0 if bad.is_empty() and exit_path.size() and return_path.size() else 1)

