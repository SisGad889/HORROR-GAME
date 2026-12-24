extends SceneTree
# One short traversal to catch wedged capsules, not a timed playthrough.
func _initialize() -> void:
    call_deferred("_sample")


func _sample() -> void:
    var scene:Node=load("res://level/house/House.tscn").instantiate()
    root.add_child(scene)
    var hunter:CharacterBody3D=scene.get_node("Hunter")
    var control:Node=scene.get_node("Director")
    await physics_frame
    control.set_physics_process(false)
    hunter.reset_at(Transform3D(Basis.IDENTITY,Vector3(41.,.005,20.61)))
    hunter.passive=false
    hunter.stop=false
    hunter.can_see_target=false
    hunter.behavior.visible_player=false
    hunter.hunt_pace=1.
    hunter.stop_distance=.41
    hunter.goal_override=Vector3(41.,.0,30.)
    hunter.look_at_memory=hunter.goal_override
    var roll:=.0
    var high:=-INF
    var under:=0
    for i in 860:
        await physics_frame
        if i%120==0:print("z %.3f, speed %.2f of %.2f, direction %s, stop %s"%[hunter.position.z,hunter.motor.velocity.length(),hunter.motor.requested_speed,hunter.global_basis.z,hunter.stop])
        var skull:Transform3D=hunter.pose.frames[hunter.pose.ids[&"Skull"]]
        var dome:CollisionShape3D=hunter.get_node("Cranium")
        if absf(dome.global_position.z-25.)<.31:
            under+=1
            high=maxf(high,dome.global_position.y+dome.shape.radius)
            roll=maxf(roll,absf(asin(clampf(skull.basis.y.normalized().x,-1.,1.))))
        if hunter.global_position.z>28.8:break
    print("Pipe clearance / z %.2f / actual head roll %.1f / dome %.3f / %d frames / recovery %.2f"%[
        hunter.global_position.z,rad_to_deg(roll),high,under,hunter.clearance.amount])
    var reached:=hunter.global_position.z>28.3 and under>0 and roll>.42
    scene.queue_free()
    await process_frame
    await process_frame
    quit(0 if reached else 1)

