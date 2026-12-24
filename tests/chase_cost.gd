extends "res://tests/capture.gd"
## Run at one physics step per frame with audio and all breakable props.
## Buffer the CSV in memory. A disk write or a screenshot during the run
## would count as an artificial frame stall.
const LENGTH:=1720
const SKIP:=51
const COLUMNS:="tick,wall_us,physics_us,gpu_us,blood_us,mesh_us,props_us,skin_us,tissue_us,particles,triangles,coated_tiles,broken,dents,hunter_x,pairs,tests"


func summary(label:String,samples:PackedInt64Array) -> void:
    if samples.is_empty():return
    samples.sort()
    var n:=samples.size()
    print("%s  n=%d  median=%.2f ms  p95=%.2f ms  max=%.2f ms"%[
        label,n,samples[n/2]*.001,samples[ceili(n*.95)-1]*.001,samples[-1]*.001])


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    if DisplayServer.get_name()=="headless" or not args.has("--test") or not args.has("--props"):
        push_error("Use a rendering device and -- --test --props --audio-test")
        quit(2)
        return
    var output:="user://chase-cost.csv"
    for arg in args:
        if arg.begins_with("--csv="):output=arg.trim_prefix("--csv=")
    var file:=FileAccess.open(output,FileAccess.WRITE)
    if not file:
        push_error("Cannot write "+output)
        quit(2)
        return
    var vp:=root.get_viewport_rid()
    RenderingServer.viewport_set_measure_render_time(vp,true)
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var debris=lab.get_node("Debris")
    var sound=lab.get_node("Acoustics")
    var blood=h.blood
    h.frenzy.next_spit=1.48
    h.frenzy.next_roar=5.56
    h.rush.next_rush=6.9
    h.assault.next_grab=3.82
    h.assault.next_jump=7.24
    var rows:=PackedStringArray([COLUMNS])
    var route:=PackedInt64Array()
    var flow:=PackedInt64Array()
    var press:=PackedInt64Array()
    var last:=Time.get_ticks_usec()
    var initial:=Engine.get_physics_frames()
    var peak:=0
    var faces:=0
    print("Chase ",root.size," ",DisplayServer.get_name()," release=",not OS.is_debug_build()," audio=",sound.active_audio)
    for i in LENGTH:
        await physics_frame
        var now:=Time.get_ticks_usec()
        var wall:=now-last
        last=now
        drive(p,h,i/60.+3.69)
        await process_frame
        var physics:=Time.get_ticks_usec()-now
        var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(vp)*1000.
        var m:Dictionary=blood.solver.metrics(false)
        # Mesh generation and the frame interval refer to the last draw.
        rows.append(",".join([i,wall,physics,gpu,blood.elapsed_usec,blood.surface_usec,debris.cost,
            debris.contact.last_usec,h.tissue.solver_usec,m.particles,blood.surface_triangles,m.tiles,
            debris.broken,debris.dents,h.position.x,m.pairs,m.tests]))
        peak=maxi(peak,m.particles)
        faces=maxi(faces,blood.surface_triangles)
        if i<SKIP:continue
        route.append(wall)
        if m.particles>400 or blood.surface_triangles>3650:flow.append(wall)
        if i>=337 and i<363:press.append(wall)
    var ticks:=Engine.get_physics_frames()-initial
    var ok:bool=ticks==LENGTH and peak>900 and faces>3000 and debris.broken>0 and far_x>12.
    file.store_line("\n".join(rows))
    file.close()
    print("Physics ticks ",ticks," peak ",peak," triangles ",faces," breaks ",debris.broken," x ",far_x)
    print("Log ",ProjectSettings.globalize_path(output))
    summary("Route",route)
    summary("Outpour",flow)
    summary("First drum",press)
    h.set_physics_process(false)
    p.set_physics_process(false)
    if sound.active_audio:await sound.stop_and_drain()
    lab.free()
    quit(0 if ok else 1)
