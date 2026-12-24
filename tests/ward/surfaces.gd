extends SceneTree
## Run with -- --test --combat --shift [--draft]. Uses the actual chapter
## collision world, equipment, moving mechanisms and impact effects.
var world:Node3D
var shots:Node
var fittings:Node3D
var checks:=0
var failures:=0


func check(ok:bool,label:String) -> bool:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL ",label)
    return ok


func ray(node:Node3D,a:Vector3,b:Vector3) -> Dictionary:
    var segment:=node.global_basis*(b-a)
    return shots.barrier(node.to_global(a),segment.normalized(),segment.length())


func impact(node:Node3D,a:Vector3,b:Vector3,expected:String) -> Dictionary:
    var hit:=ray(node,a,b)
    if not check(not hit.is_empty(),"%s missing hit from %s"%[node.name,a]):return {}
    var direction:Vector3=(node.global_basis*(b-a)).normalized()
    var sparks:int=shots.powder.burning
    var slivers:int=shots.spall.splinters
    var stone:int=shots.spall.chips
    var surface:String=shots.strike(hit,direction,1.)
    check(surface==expected,"%s from %s expected %s, got %s on %s at %s"%[
        node.name,a,expected,surface,hit.collider.name,hit.position])
    check(direction.dot(hit.normal)<.0,"%s normal faces the shot"%node.name)
    check((shots.powder.burning>sparks)==(expected=="steel"),"%s sparks"%node.name)
    check((shots.spall.splinters>slivers)==(expected=="wood"),"%s splinters"%node.name)
    check((shots.spall.chips>stone)==(expected in ["concrete","ceramic"]),"%s chips"%node.name)
    if shots.spall.display:
        var mark:MeshInstance3D=shots.spall.stickers.back()
        check(mark.get_parent()==hit.collider and mark.global_position.distance_to(hit.position)<.003,
            "%s contact mark"%node.name)
    return hit


func furniture() -> void:
    var bench:MeshInstance3D=fittings.get_node("bench")
    check(ray(bench,Vector3(0,.224,.4),Vector3(0,.224,-.4)).is_empty(),"Clear under the bench")
    check(ray(bench,Vector3(.1,.55,.0),Vector3(.1,.393,.0)).is_empty(),"Gap between boards")
    var seat:=impact(bench,Vector3(.1,.58,.051),Vector3(.1,.35,.051),"wood")
    # The 450 mm movement box includes the bolt heads above the boards.
    var fixing:=impact(bench,Vector3(.587,.58,.051),Vector3(.587,.35,.051),"steel")
    if seat and fixing:
        var top:=bench.to_local(seat.position).y
        check(absf(top-.4474)<.0005 and bench.to_local(fixing.position).y>top,"Exposed board and bolt")
    impact(bench,Vector3(.2,.139,.23),Vector3(.2,.139,-.04),"steel")
    var cases:=fittings.get_node("crates")
    impact(cases,Vector3(.18,.2,.4),Vector3(.18,.2,.0),"wood")
    impact(cases,Vector3(.081,.571,.4),Vector3(.081,.571,.0),"steel")
    for kind in ["shelf","rack"]:
        var piece:MeshInstance3D=fittings.get_node(kind)
        var open:=ray(piece,Vector3(.0,1.005,.38),Vector3(.0,1.005,-.269))
        check(open.is_empty(),"%s shelf void"%kind)
        var far:=ray(piece,Vector3(.0,1.005,.38),Vector3(.0,1.005,-.81))
        check(far and far.collider.name.begins_with("Wall"),"%s wall behind the shelf"%kind)
    var pump:=impact(fittings.get_node("motor"),Vector3(0,.66,.85),Vector3(0,.66,-.3),"steel")
    if pump:check(fittings.get_node("motor").to_local(pump.position).z<.4,"Motor hit behind box front")
    impact(fittings.get_node("tank"),Vector3(.0,1.205,.95),Vector3(.0,1.205,.0),"steel")
    impact(fittings.get_node("lockers"),Vector3(.0,.97,.45),Vector3(.0,.97,.0),"steel")
    impact(fittings.get_node("desk"),Vector3(0,.778,.5),Vector3(0,.778,.0),"steel")
    impact(fittings.get_node("cart"),Vector3(0,.49,.5),Vector3(0,.49,.0),"steel")
    impact(fittings.get_node("console"),Vector3(.0,.71,.52),Vector3(.0,.71,.0),"steel")
    impact(fittings.get_node("screen"),Vector3(.0,.91,.44),Vector3(.0,.91,-.44),"soft")
    impact(fittings.get_node("sink"),Vector3(.12,.83,.44),Vector3(.12,.83,.0),"ceramic")
    var sheets:=ray(fittings.get_node("forms"),Vector3.UP*.1,Vector3.DOWN*.1)
    check(sheets and sheets.collider.name.begins_with("Floor"),"Decorative paper does not mask the floor")
    var stand:=ray(fittings.get_node("iv"),Vector3(.0,1.,.26),Vector3(.0,1.,-.26))
    check(stand.is_empty(),"IV pole does not take a projectile")


func mechanisms() -> void:
    var doors:=world.get_node("Machines")
    var panel:AnimatableBody3D=doors.gate.parts.front()
    var hatch:StaticBody3D=doors.get_node("DropGate/Lock")
    impact(doors.get_node("Breaker"),Vector3(-.25,.4,.7),Vector3(-.25,.4,.0),"steel")
    impact(doors.get_node("Handle"),Vector3(.0,.0,.53),Vector3(.0,.0,.197),"steel")
    impact(doors.get_node("DropGate/Shutter"),Vector3(0,1.81,.35),Vector3(0,1.81,.0),"steel")
    impact(hatch,Vector3(.0,.11,.342),Vector3(.0,.11,-.35),"steel")
    impact(doors.lift.parts.front(),Vector3(.0,.1,.4),Vector3(.0,.1,-.4),"steel")
    var from:=Vector3(.0,.15,.4)
    var to:=Vector3(.0,.15,-.4)
    var gate:=impact(panel,from,to,"steel")
    if gate.is_empty():return
    check(gate.collider==panel,"Contact follows the moving leaf")
    var old_axis:=panel.global_basis.z
    var start:=panel.to_global(from)
    var local_hit:=panel.to_local(gate.position)
    doors.gate.set_travel(.33)
    var moved:=ray(panel,from,to)
    check(moved and panel.to_local(moved.position).distance_to(local_hit)<.001,"Partly open door")
    if shots.spall.display:
        var sticker:MeshInstance3D=shots.spall.stickers.back()
        check(sticker.global_position.distance_to(panel.to_global(local_hit))<.003,"Mark travels with the door")
    doors.gate.set_travel(1.)
    check(shots.barrier(start,-old_axis,.8).is_empty(),"Clear opening after the door slides away")


func floor_hits() -> void:
    impact(world,Vector3(3.21,.25,7.5),Vector3(3.21,-.06,7.5),"steel")
    impact(world,Vector3(.65,.25,5.3),Vector3(.65,-.06,5.3),"steel")
    impact(world,Vector3(23.66,.25,7.5),Vector3(23.66,-.06,7.5),"concrete")
    var wet:=Vector3(24.267,.0,8.716)
    var waves:int=shots.water.wet_hits
    var splash:=impact(world,Vector3(23.41,.84,8.17),wet,"concrete")
    check(splash and splash.collider.name=="Floor3","Lift slab")
    check(shots.last_wet and shots.water.wet_hits==waves+1,"Third slab splash")


func _initialize() -> void:
    await process_frame
    var draft:=OS.get_cmdline_user_args().has("--draft")
    world=load("res://.work/chapter/src.tscn" if draft else "res://level/Shift.tscn").instantiate()
    world.get_node("Water").simulate_without_display=true
    root.add_child(world)
    shots=world.get_node("Ballistics")
    fittings=world.get_node("Corridor/Equipment")
    for _i in 4:await physics_frame
    furniture()
    mechanisms()
    floor_hits()
    await world.get_node("Acoustics").stop_and_drain()
    # Let queued debris, draw calls and reflection probes finish the frame
    # before the chapter world is released, especially with a cold cache.
    for _i in 10:await physics_frame
    if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    world.queue_free()
    await process_frame
    await process_frame
    print("Chapter impact checks ",checks-failures,"/",checks)
    quit(1 if failures else 0)
