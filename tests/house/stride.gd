extends SceneTree
## The rigid belly fits even when the soft flanks hook behind the jamb.
## Walk the actual creature into the drying run and measure the skin tethers.
func _initialize() -> void:
    call_deferred("_sample")


func _sample() -> void:
    var scene=preload("res://level/house/House.tscn").instantiate()
    root.add_child(scene)
    await physics_frame
    scene.get_node("Director").set_physics_process(false)
    var hunter:CharacterBody3D=scene.get_node("Hunter")
    var edge:Dictionary=scene.plan.links["dry-cloth"]
    var axis:Vector3=edge.axis
    var start:Vector3=scene.plan.centers.dry-axis*1.44+Vector3.UP*.004
    var target:Vector3=scene.plan.centers.cloth-axis*.39
    hunter.reset_at(Transform3D(Basis.looking_at(-axis),start))
    hunter.stop=false
    hunter.can_see_target=false
    hunter.behavior.visible_player=false
    hunter.stop_distance=.41
    hunter.goal_override=target
    hunter.look_at_memory=target
    var drift:=.0
    var squeeze:=.0
    var steps:=0
    for i in 860:
        await physics_frame
        var tissue:Node=hunter.tissue
        for j in [54,62]:
            var lag:float=tissue.position[j].distance_to(tissue.anchor[j])
            if not is_finite(lag):lag=INF
            drift=maxf(drift,lag)
        squeeze+=hunter.contacts.squeeze
        steps+=1
        if hunter.position.distance_to(target)<.86:break
    var reached:=hunter.position.distance_to(target)<.86
    var mean:=squeeze/steps
    print("dry-cloth / width %.2f m / progress %.2f m / peak flank drift %.3f m / mean squeeze %.3f / reached %s"%
        [edge.width,(hunter.position-start).dot(axis),drift,mean,reached])
    scene.queue_free()
    await process_frame
    await process_frame
    quit(0 if reached and drift<.65 and mean<.12 else 1)

