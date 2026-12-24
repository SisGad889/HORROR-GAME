extends SceneTree
## --resolution 96x96 --fixed-fps 60 --disable-vsync --script tests/render_budget.gd -- --test
## A small presentation surface isolates the full-size GPU pass from the
## cost of copying a 720p frame into a virtual X server.

func _initialize() -> void:
    await process_frame
    if DisplayServer.get_name()=="headless":
        push_error("Use an actual rendering device for this measurement")
        quit(1)
        return
    var vp:=SubViewport.new()
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    vp.size=Vector2i(1280,720)
    vp.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
    vp.own_world_3d=true
    root.add_child(vp)
    var id:=vp.get_viewport_rid()
    RenderingServer.viewport_set_measure_render_time(id,true)
    var lab:=preload("res://Main.tscn").instantiate()
    vp.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    p.enabled=false
    h.stop=true
    for z: float in [-9.,-4.1,-2.62]:
        h.reset_at(Transform3D(Basis.IDENTITY, Vector3(0,0,z)))
        var frame:=PackedFloat32Array()
        var cpu:=PackedFloat32Array()
        var gpu:=PackedFloat32Array()
        var sim:=PackedFloat32Array()
        for i in 235:
            var start:=Time.get_ticks_usec()
            await process_frame
            if i<55: continue
            frame.append((Time.get_ticks_usec()-start)*.001)
            cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(id))
            gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(id))
            sim.append(h.tissue.solver_usec*.001)
        frame.sort()
        cpu.sort()
        gpu.sort()
        sim.sort()
        print("Z %.2f | frame median %.2f p95 %.2f | GPU %.2f p95 %.2f | render CPU %.3f | tissue %.3f | calls %d | triangles including shadows %d"%[z,frame[90],frame[171],gpu[90],gpu[171],cpu[90],sim[90],Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
    vp.free()
    quit()
