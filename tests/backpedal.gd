extends SceneTree
## Exercise the same movement loop as mouse input, including a real ceiling.
const PLAYER=preload("res://scene/Player.tscn")
var passed:=0
var failed:=0
var player:CharacterBody3D


func check(ok:bool,what:String) -> void:
    if ok:passed+=1
    else:
        failed+=1
        print("FAIL ",what)


func slab(p:Vector3,size:Vector3) -> void:
    var body:=StaticBody3D.new()
    var shape:=CollisionShape3D.new()
    var box:=BoxShape3D.new()
    body.position=p
    box.size=size
    shape.shape=box
    body.add_child(shape)
    root.add_child(body)


func run(input:Vector2,sprint:=false,low:=false) -> float:
    player.test_input=input
    player.test_sprint=sprint
    player.test_crouch=low
    for i in 30:await physics_frame
    var a:=player.global_position
    for i in 24:await physics_frame
    return (player.global_position-a).slide(Vector3.UP).length()*2.5


func _initialize() -> void:
    await process_frame
    slab(Vector3(0.,-.1,0.),Vector3(40.,.2,40.))
    slab(Vector3(8.,1.47,.0),Vector3(3.,.298,3.98))
    player=PLAYER.instantiate()
    player.mouse_control=false
    root.add_child(player)
    var forward:=await run(Vector2.UP)
    var back:=await run(Vector2.DOWN)
    var quick:=await run(Vector2.DOWN,true)
    var sprint:=await run(Vector2.UP,true)
    var side:=await run(Vector2.RIGHT,true)
    var diagonal:=await run(Vector2(1.,1.).normalized(),true)
    var crouch:=await run(Vector2.DOWN,true,true)
    print("SPEED forward=%.4f back=%.4f shift_back=%.4f run=%.4f side=%.4f diagonal=%.4f low=%.4f"%[
        forward,back,quick,sprint,side,diagonal,crouch])
    check(absf(forward-2.67)<.006,"walk pace")
    check(absf(sprint-4.2987)<.006,"sprint untouched")
    check(back>forward*.84 and back<forward*.923,"slower reverse")
    check(quick>forward*1.25 and quick<sprint*.93,"back boost")
    check(diagonal>quick and diagonal<side and side<sprint,"no diagonal bonus")
    check(crouch<back*.51 and crouch>.8,"quiet retreat")
    player.global_position=Vector3(8.,.003,.0)
    await run(Vector2.ZERO)
    check(player.crouch>.78 and player.capsule.shape.height<1.32,"stay under lintel")
    await run(Vector2.RIGHT)
    await run(Vector2.RIGHT)
    await run(Vector2.ZERO)
    check(player.crouch==.0 and absf(player.capsule.shape.height-1.71)<.002,"rise once clear")
    player.queue_free()
    print("BACKPEDAL ",passed,"/",passed+failed)
    quit(1 if failed>0 else 0)

