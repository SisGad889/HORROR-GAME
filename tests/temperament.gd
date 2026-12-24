extends SceneTree
## The observation camera follows at a fixed distance. Switching off Frenzy
## reproduces the calm controller for side-by-side inspection.
const SCENE:=preload("res://Main.tscn")

func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var args:=OS.get_cmdline_user_args()
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    var sound=lab.get_node("Acoustics")
    if p.mouse_control:
        push_error("Use -- --test for observer mode")
        quit(1)
        return
    var calm:=args.has("--calm")
    var isolate:=args.has("--mouth-only")
    h.rush.enabled=false
    h.assault.enabled=false
    var f=h.frenzy
    var t=h.tissue
    if calm:
        f.enabled=false
        t.shear_compliance=.00156
        t.fascia=.81
        t.malar_fascia=.82
        t.damping=8.25
        t.impact_response=.0
    f.spit_enabled=not isolate
    var visible:=DisplayServer.get_name()!="headless"
    var d:="res://.work/" + ("calm" if calm else "rabid")+"/"
    if visible: DirAccess.make_dir_recursive_absolute(d)
    p.enabled=false
    p.camera.get_node("Grip").visible=false
    p.camera.rotation.x=-.056
    p.camera.fov=49.5
    var fastest:=.0
    var slowest:=5.
    var cheek:=.0
    var excursion:=.0
    var peak:=.0
    var tilt:=.0
    var jaw_min:=0.
    var jaw_max:=0.
    var last:=Vector3.ZERO
    var last_burst:=0
    var opening:=0
    var quiet:=0
    for i in 612:
        await physics_frame
        p.position.z=h.position.z+4.59
        if i==0: p.reset_physics_interpolation()
        if i<2: continue
        if f.attempts!=last_burst:
            print("Snap at ",i," distance ",p.position.distance_to(h.position))
            last_burst=f.attempts
        if i>42:
            fastest=maxf(fastest,h.motor.velocity.length())
            slowest=minf(slowest,h.motor.velocity.length())
            peak=maxf(peak,last.distance_to(h.behavior.mouth))
        last=h.behavior.mouth
        excursion=maxf(excursion,h.behavior.thrust)
        tilt=maxf(tilt,absf(f.head.z))
        jaw_min=minf(jaw_min,h.behavior.jaw_angle)
        jaw_max=maxf(jaw_max,h.behavior.jaw_angle)
        cheek=maxf(cheek,t.max_cheek_lag)
        if f.state==0: quiet+=1
        if f.state==2: opening+=1
        if visible and args.has("--stills") and (i%24==4 or i in [51,54,56,60,64,67,86,94,96,98,367,372,375,381,394,430]):
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(d+"f%03d.png"%i)
    print("Sprints %.3f..%.3f m/s, peak cheek %.3f m, neck %.3f, mouth step %.3f m, roll %.1f deg jaw %.2f..%.2f"%[slowest,fastest,cheek,excursion,peak,rad_to_deg(tilt),jaw_min,jaw_max])
    print("Bursts %d, air snaps %d, impulses %d, retches %d, tic mask %02x, lunge %d quiet %d"%[f.volleys,f.attempts,f.jerks,f.spits,f.pattern_mask,opening,quiet])
    var passed: bool=h.behavior.hits==0 and p.impact_count==0 and h.behavior.attempts==0 and peak<.187 and cheek<.191
    if calm:
        passed=passed and f.attempts==0 and excursion<.01
    else:
        passed=passed and f.attempts>=4 and f.volleys>=2 and jaw_min<-.18 and jaw_max>.25 and tilt>.17 and excursion>.28
        passed=passed and quiet>160 and opening>=20 and fastest-slowest>.38 and f.jerks>6 and (isolate or f.spits>0)
    print("TEMPERAMENT ", "PASS" if passed else "FAIL")
    if args.has("--audio-test"):
        sound.silence()
        h.set_physics_process(false)
        for i in 12: await physics_frame
    lab.free()
    quit(0 if passed else 1)
