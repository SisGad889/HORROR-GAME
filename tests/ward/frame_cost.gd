extends "res://tests/ward/combat.gd"
## Play the whole fight with real pickups, shots, wounds and audio.
## Buffer a row per rendered frame. Wall time includes all catch-up physics steps.
const HEADER:="tick,wall,steps,physics,gpu,render,blood,surface,props,skin,tissue,flow,rebuild,particles,triangles,marks,hits,shots,calls,tris,video,active,nodes,range_m,fluid,frame,visible,shadow,vcalls,scalls,compile,tiles,tests,pairs,hitcount,coated,deposited,airborne,prediction,film,coating,bounds,coupling,sweeping,extract,surface_net,posing,contact,contacts,size,touched"
var samples:=PackedStringArray([HEADER])
var wall_only:=false
var intervals:=PackedInt64Array()
var cursor:=0
var started:=0
var stamp:=0
var ticks:=0
var drawing:=true
var viewport:RID
var blood:Node
var debris:Node
var wounds:Node
var path:="user://ward-cost.csv"
var capture:=""
var remaining:Array[int]=[510,1020,1150,1177,1203,1254,1291,1355,1461,1580,1625,1691]
var requested_dlss:=-1


func route() -> void:
    if not args.has("--test"):
        quit(2)
        return
    for arg in args:
        if arg.begins_with("--csv="):path=arg.trim_prefix("--csv=")
    wall_only=args.has("--wall-only")
    if wall_only:
        # Profiling a worker can join it. Measure the actual player-facing
        # cadence without rendering queries or a per-frame allocation.
        intervals.resize(8192*6)
        samples[0]="tick,wall,steps,physics,hits,shots,frame"
    var options:=root.get_node("Options")
    for arg in args:
        if arg.begins_with("--scale="):options.scale_percent=clampi(int(arg.trim_prefix("--scale=")),50,100)
        if arg.begins_with("--dlss="):
            requested_dlss=clampi(int(arg.trim_prefix("--dlss=")),0,3)
            options.set("dlss",requested_dlss)
        if arg.begins_with("--stills-dir="):capture=arg.trim_prefix("--stills-dir=")
    options.cap=60 if args.has("--limit") else 241
    options.fov=64.5
    player.camera.fov=options.fov
    options.bind_world(stage.get_node("World"))
    options.apply_video()
    viewport=root.get_viewport_rid()
    drawing=DisplayServer.get_name()!="headless"
    if not capture.is_empty() and drawing:
        DirAccess.make_dir_recursive_absolute(capture)
        RenderingServer.frame_post_draw.connect(_capture)
    if drawing and not wall_only:RenderingServer.viewport_set_measure_render_time(viewport,true)
    blood=actor.blood
    debris=stage.get_node("Debris")
    wounds=stage.get_node("Trauma")
    print("WARD PROFILE ",root.size," ",DisplayServer.get_name()," release=",not OS.is_debug_build(),
        " audio=",stage.room.active_audio," cap=",Engine.max_fps," physics=",Engine.physics_ticks_per_second,
        " scale=",root.scaling_3d_scale," fov=",player.camera.fov)
    stamp=Time.get_ticks_usec()
    physics_frame.connect(begin)
    process_frame.connect(end)
    await super.route()
    physics_frame.disconnect(begin)
    process_frame.disconnect(end)
    if RenderingServer.frame_post_draw.is_connected(_capture):
        RenderingServer.frame_post_draw.disconnect(_capture)
    if requested_dlss>=0:
        var service:=Engine.get_singleton("BasementDLSS") if Engine.has_singleton("BasementDLSS") else null
        var count:int=service.get_evaluated_frames() if service else 0
        print("UPSCALER requested=",requested_dlss," active=",options.get("dlss"),
            " evaluated=",count," status=",service.get_status() if service else "stock")
        if requested_dlss>0 and (count<100 or options.get("dlss")!=requested_dlss):
            failures+=1
            push_error("No sustained DLSS evaluation")
    if wall_only:
        for i in range(0,cursor,6):
            samples.append(",".join([intervals[i],intervals[i+1],intervals[i+2],intervals[i+3],
                intervals[i+4],intervals[i+5],int(i/6)+1]))
    var file:=FileAccess.open(path,FileAccess.WRITE)
    if not file:
        push_error("Could not save frame times")
        failures+=1
        return
    file.store_line("\n".join(samples))
    file.close()
    print("COST ",samples.size()-1," frames at ",ProjectSettings.globalize_path(path))


func _capture() -> void:
    if remaining.is_empty() or clock<remaining[0]:return
    remaining.pop_front()
    if root.get_texture().get_image().save_png(capture.path_join("%04d.png"%clock))!=OK:
        failures+=1


func begin() -> void:
    if ticks==0:started=Time.get_ticks_usec()
    ticks+=1


func end() -> void:
    var now:=Time.get_ticks_usec()
    if wall_only:
        if cursor+6>intervals.size():intervals.resize(intervals.size()*2)
        intervals[cursor]=clock
        intervals[cursor+1]=now-stamp
        intervals[cursor+2]=ticks
        intervals[cursor+3]=now-started if ticks else 0
        intervals[cursor+4]=stage.vitals.hits
        intervals[cursor+5]=stage.vitals.shots
        cursor+=6
        stamp=now
        ticks=0
        return
    var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(viewport) if drawing else .0
    var cpu:=RenderingServer.viewport_get_measured_render_time_cpu(viewport) if drawing else .0
    var m:Dictionary=blood.solver.metrics(false)
    samples.append(",".join([clock,now-stamp,ticks,now-started if ticks else 0,roundi(gpu*1000.),roundi(cpu*1000.),
        blood.elapsed_usec,blood.surface_usec,debris.cost,debris.contact.last_usec,actor.tissue.solver_usec,
        wounds.flow_usec,wounds.refresh_usec,m.particles,blood.surface_triangles,wounds.paint.marks,
        stage.vitals.hits,stage.vitals.shots,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
        roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.),
        Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
        snappedf(player.position.distance_to(actor.position),.01),snappedf(blood.flux_ml,.01),Engine.get_frames_drawn(),
        RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
        RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
        RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
        RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
        Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),m.tiles,m.tests,m.pairs,m.hits,m.coatings,m.deposited,m.airborne]
        +Array(blood.solver.budget())+Array(debris.contact.cloud.budget())))
    stamp=now
    ticks=0
