extends "res://tests/capture.gd"
## Run with -- --test --props --breach. Add --long to cover the turn.
## Omitting --breach or adding --no-breach checks the bare gallery.
const GALLERY=preload("res://combat/Gallery.tscn")
const Masonry=preload("res://combat/props/masonry.gd")
const WALL:=128
const RUBBLE:=256
const Z:=Masonry.Z
var checks:=0
var failures:=0
var args:=OS.get_cmdline_user_args()
var lab:Node3D
var player:CharacterBody3D
var hunter:CharacterBody3D
var wall:Node3D
var shots:Node3D
var releases:Dictionary={}
var signals_received:=0
var duplicates:=0


func _check(condition:bool,label:String) -> void:
    checks+=1
    if not condition:failures+=1
    print(("PASS " if condition else "FAIL ")+label)


func _spawn() -> void:
    if is_instance_valid(lab):lab.free()
    lab=GALLERY.instantiate()
    root.add_child(lab)
    player=lab.get_node("Player")
    hunter=lab.get_node("Hunter")
    wall=lab.get_node("Breach")
    shots=lab.get_node("Ballistics")
    wall.detached.connect(_loose)
    wall.fractured.connect(_impact)
    signals_received=0
    duplicates=0
    releases.clear()


func _impact(_point:Vector3,_speed:float) -> void:
    signals_received+=1


func _loose(body:RigidBody3D,_point:Vector3) -> void:
    if releases.has(body):duplicates+=1
    releases[body]=wall.elapsed


func _ray(x:float,y:float) -> Dictionary:
    var origin:=Vector3(x,y,Z+.31)
    var query:=PhysicsRayQueryParameters3D.create(origin,origin+Vector3.FORWARD*.62,WALL)
    return player.get_world_3d().direct_space_state.intersect_ray(query)


func _disabled() -> void:
    _check(not wall.enabled_here and not wall.is_physics_processing(),"Breach inactive")
    _check(wall.wall.blocks.is_empty() and wall.furniture.bodies.is_empty(),"No extra physics bodies")
    _check(not (player.collision_mask&WALL) and not (hunter.behavior.sight.collision_mask&WALL),
        "Player and crawler masks untouched")
    _check(_ray(.1,1.52).is_empty(),"No partition blocking the bare gallery")


func _geometry() -> void:
    var count:=0
    var area:=.0
    var mass:=.0
    var connected:=true
    var ready:=true
    for block in wall.wall.blocks:
        if block.fixed:continue
        count+=1
        area+=block.area
        mass+=block.mass
        if not block.freeze or block.collision_layer!=WALL or not block.shell.shape is ConvexPolygonShape3D:
            ready=false
        if block.links.is_empty():connected=false
        for id in block.links:
            if block.id not in wall.wall.blocks[id].links:connected=false
    _check(ready and count==Masonry.PIECES and area>7. and mass>320.,
        "%d intact convex cells cover %.2f m² and weigh %.1f kg"%[count,area,mass])
    _check(connected,"Each fracture edge has a matching neighbor")
    var missed:=0
    for row in 13:
        for col in 18:
            if _ray(-1.39+col*.18,.097+row*.194).is_empty():missed+=1
    _check(missed==0,"%d rays leaked through the intact joints"%missed)
    _check((player.collision_mask&WALL)!=0 and (hunter.behavior.sight.collision_mask&WALL)!=0,
        "An intact wall blocks movement and vision")


func _shoot(at:Vector3,energy:float) -> Object:
    var start:Vector3=player.camera.global_position
    var direction:Vector3=(at-start).normalized()
    var hit:Dictionary=shots.barrier(start,direction,20.)
    if hit.is_empty():return null
    if shots.strike(hit,direction,energy)!="breach":return null
    return hit.collider


func _shots() -> void:
    hunter.stop=true
    for i in 106:await physics_frame
    _check(wall.released==0 and wall.first_contact<.0 and wall.clouds==0 and signals_received==0,
        "Stationary hunter causes no timed collapse")
    var stable:=true
    for prop in wall.furniture.bodies:
        if prop.travel>.017 or prop.side>.001:stable=false
    _check(stable,"Bench, chair, chest and tin rest on their supports")
    _geometry()
    _check(not wall.strike(player,player.global_position,Vector3.UP,Vector3.DOWN,1.),
        "An unrelated collider passes through to Ballistics")
    var target:=Vector3(.34,1.56,Z)
    var body:=_shoot(target,.25)
    _check(body is Masonry.Block and body.freeze and body.damage>0. and wall.released==0,
        "A knife chips the plaster without removing the cell")
    await physics_frame
    _check(_shoot(target,1.)==body and wall.released==0,"First pistol hit weakens the struck cell")
    await physics_frame
    _check(_shoot(target,1.)==body and wall.released==1,"Repeated pistol fire detaches the struck cell")
    var second:=Vector3(-.04,1.50,Z)
    var large:=_shoot(second,3.24)
    _check(large is Masonry.Block and large!=body and wall.released==2,"A revolver dislodges one more cell")
    for i in 62:await physics_frame
    var apertures:=true
    for point in [target,second]:
        var start:Vector3=player.camera.global_position
        var ray:Dictionary=shots.barrier(start,(point-start).normalized(),7.)
        if not ray.is_empty():apertures=false
    _check(apertures and not _ray(1.05,1.43).is_empty(),"Both bullet paths open, neighboring cells remain solid")
    _check(wall.shots==4 and not wall.broken and wall.chips>=16 and wall.clouds>=16,
        "Local spall, dust and damage leave the main supports intact")
    var before:int=shots.powder.burning
    var tin:RigidBody3D=wall.furniture.paint_tin
    _check(_shoot(tin.global_position,1.)==tin and shots.powder.burning>before,
        "Hitting the paint tin produces metal sparks")
    for i in 8:await physics_frame
    _check(tin.linear_velocity.length()>.4,"The struck tin has its own rigid body")
    # Remove every direct support from one intact cell by shooting its
    # neighbors. It should fall without an impact on the cell itself.
    var island:Masonry.Block=wall.wall.blocks[25]
    for id in island.links:
        var cell:Masonry.Block=wall.wall.blocks[id]
        if not cell.freeze:continue
        var center:=Vector2.ZERO
        for vertex in cell.polygon:center+=vertex/cell.polygon.size()
        var hit:=_ray(center.x,center.y)
        if not hit.is_empty():shots.strike(hit,Vector3.FORWARD,3.24)
        await physics_frame
    _check(island.damage==.0 and not island.freeze and not wall.broken,
        "An unsupported cell drops without a direct shot or a global collapse")
    hunter.stop=false
    for i in 140:await physics_frame
    _check(signals_received==1 and wall.released==Masonry.PIECES and duplicates==0,
        "The crawler breaches a perforated partition without releasing any piece twice")


func _chase(steps:int) -> void:
    _spawn()
    for arg in args:
        if arg.begins_with("--seed="):hunter.layers.choose_encounter(int(arg.get_slice("=",1)))
    var lowest:=.0
    var overlap:=.0
    var peak:=.0
    var throw_distance:=.0
    var valid:=true
    var switched:=true
    var furthest:=Z
    var spray_peak:=0
    for i in steps:
        await physics_frame
        drive(player,hunter,i/60.+3.69)
        await process_frame
        spray_peak=maxi(spray_peak,shots.powder.puffs.size())
        furthest=maxf(furthest,hunter.global_position.z)
        for block in wall.loose:
            if block.freeze or block.collision_layer!=RUBBLE:switched=false
            if block.sleeping:continue
            if not block.global_transform.is_finite() or not block.linear_velocity.is_finite():valid=false
            peak=maxf(peak,block.linear_velocity.length())
            throw_distance=maxf(throw_distance,block.position.z-Z)
            for vertex in block.hull:
                var pos:Vector3=block.global_transform*vertex
                lowest=minf(lowest,pos.y)
                overlap=maxf(overlap,maxf(-1.86-pos.x,minf(pos.x-1.86,5.64-pos.z)))
    var at:Vector3=wall.strike_point
    _check(wall.first_contact>.0 and wall.fractured_at>=wall.first_contact and wall.impacts>0
        and wall.strike_speed>0. and absf(at.z-Z)<.102 and wall.broken,
        "A moving skin contact triggered collapse at %s, %.2f m/s"%[at,wall.strike_speed])
    _check(signals_received==1 and duplicates==0 and releases.size()==Masonry.PIECES and wall.failing.is_empty(),
        "One collapse, %d distinct released solids, %d duplicate releases"%[releases.size(),duplicates])
    _check(switched and _ray(.0,1.42).is_empty() and not _ray(-1.63,.357).is_empty(),
        "The opening clears while the jambs stay anchored")
    _check(valid and lowest>-.005 and overlap<.005 and peak<10.,
        "Finite motion, lowest point %.1f mm, wall overlap %.1f mm, peak %.2f m/s"%[lowest*1000.,overlap*1000.,peak])
    _check(throw_distance>2. and wall.landed>5,
        "Furthest slab advanced %.2f m, %d hit the floor audibly"%[throw_distance,wall.landed])
    for body in wall.furniture.bodies:
        _check(body.travel>.47 and body.side>.73,"%s traveled %.2f m, tilted %.1f°"%[
            body.name,body.travel,rad_to_deg(acos(clampf(1.-body.side,-1.,1.)))])
    var amounts:Dictionary=lab.get_node("Events").amounts
    _check(amounts.get("breakwall",0)==1 and amounts.get("dust",0)>0 and amounts.get("chipstone",0)>0,
        "One break, dust and secondary chip impacts reached Events")
    _check(spray_peak>=32 and wall.chips>=17 and shots.powder.puffs.is_empty(),
        "%d dust clouds at peak, %d physical chips, all clouds expired"%[spray_peak,wall.chips])
    _check(furthest>Z+3. and player.global_position.z>1.,"Hunter and player advanced through the chase")
    if args.has("--long"):_check(far_x>12.,"Hunter rounded the corner and reached x=%.2f"%far_x)


func _initialize() -> void:
    await process_frame
    _spawn()
    await physics_frame
    if args.has("--no-breach") or (args.has("--test") and not args.has("--breach")):
        _disabled()
    else:
        _check(wall.enabled_here,"Breach active")
        if wall.enabled_here:
            await _shots()
            await _chase(1550 if args.has("--long") else 465)
    lab.free()
    print("Fracture checks %d, failures %d"%[checks,failures])
    quit(1 if failures else 0)
