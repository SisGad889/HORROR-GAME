extends SceneTree
## Only the camera and button presses drive these attacks. Verify penetration
## against the actual end of the rendered blade as the target moves.
const GALLERY=preload("res://combat/Gallery.tscn")
var failed:=0
var checks:=0

func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failed+=1
    print("PASS " if ok else "FAIL ",what)


func _initialize() -> void:
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var rig=lab.get_node("Weapons")
    var d=lab.get_node("Trauma")
    var events=lab.get_node("Events")
    var a=lab.get_node("Acoustics")
    var args:=OS.get_cmdline_user_args()
    var k=rig.knife
    if not k:
        push_error("Use --combat")
        quit(2)
        return
    var folder:="res://.work/cutting"+args[-1]+"/"
    var visible:=DisplayServer.get_name()!="headless"
    var stills:=visible and args.has("--stills")
    if stills:DirAccess.make_dir_recursive_absolute(folder)
    var eye:Camera3D=p.camera
    p.set_physics_process(false)
    p.set_lamp(true)
    h.frenzy.next_spit=55.
    h.frenzy.next_roar=52.
    h.frenzy.next_burst=30.
    h.rush.next_rush=16.
    h.assault.next_grab=35.
    h.assault.next_jump=17.
    var old_cuts:=0
    var pin:=-1
    var path:=.0
    var held:=0
    var last:=Vector3.ZERO
    var max_shoulder:=.0
    var pulls:=0
    var variance:=.0
    var penetration:=.0
    var blades:=0
    var slashes:=0
    var nape:=0
    var last_phase:=-1
    var frames:=[39,112,185,253,311]
    var target:=Vector3(.595,.946,.861)
    var shift:=Vector3(.574,.185,.739)
    if args.has("--front"):
        target=Vector3(.304,1.43,1.319)
        shift=Vector3(.318,.127,.735)
    for i in 435:
        await physics_frame
        var tip:Vector3=rig.arms.models[1].to_global(rig.TIPS[1])
        if i==4:rig.select(1)
        if i==16:k.dice.seed=249
        var mat:Transform3D=h.pose.frames[h.pose.ids[&"Skull"]]
        var focus:=mat*target
        var where:=mat*(target+shift)
        p.position=h.position+Vector3(.0,.0,3.98)
        eye.global_position=where
        eye.look_at(focus)
        if i>=358 and i<379:
            eye.global_position+=Vector3.UP*2.
        if i>=379:
            eye.global_position=Vector3(-1.,1.3,-1.3)
            eye.look_at(eye.global_position+Vector3.LEFT)
        if i in frames:
            if i>=253:rig.sight(true)
            else:rig.squeeze(true)
        if i-4 in frames:
            rig.squeeze(false)
            rig.sight(false)
        if i==19 or i in frames:
            var test:Dictionary=d.trace(where,focus-where,1.4)
            if test:print("Target ",i," zone ",test.zone," distance ",test.distance," rest ",test.rest)
        if i==383:rig.squeeze(true)
        if i==388:rig.squeeze(false)
        if i==423:rig.select(0)
        if last_phase!=k.phase:
            print("Blade ",i," phase ",k.phase," jam ",k.stuck," anchor ",k.anchor)
            last_phase=k.phase
        if k.cuts!=old_cuts:
            old_cuts=k.cuts
            if k.last.method==1:blades+=1
            if k.last.method==2:slashes+=1
            if k.last.zone==4:nape+=1
            print("Cut ",i," method ",k.last.method," position ",k.last.rest," zone ",k.last.zone,
                " channel ",k.last.channel," removed ",k.last.removed," stuck ",k.stuck)
        if k.anchor>=0:
            var xf:Transform3D=d.frames[k.anchor]
            var deviation:=tip.distance_to(xf.origin-xf.basis.z*k.inserted)
            variance=maxf(variance,deviation)
            penetration=maxf(penetration,k.inserted)
            if k.anchor==pin:path+=last.distance_to(xf.origin)
            else:
                check(not d.mesh.feed(k.anchor,1.,.04,Vector3.ZERO),"Channel occluded while blade is held")
            held+=1
            pin=k.anchor
            last=xf.origin
            max_shoulder=maxf(max_shoulder,rig.arms.primary.shoulder.distance_to(Vector3(.188,-.204,.068)))
        if k.draws>pulls:
            pulls=k.draws
            check(not k.stuck and k.anchor<0,"Released anchor once")
        if stills and i in [31,43,50,53,55,58,65,68,72,80,89,99,125,133,145,160,197,208,223,243,263,269,273,277,287,312,328,336,346,361,399,407]:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(folder+"f%03d.png"%i)
    print("Measurements hits ",k.cuts," slashes ",slashes," nape ",nape," pulls ",pulls,
        " snags ",k.snags," max embedded ",penetration," path ",path," max error ",variance," shoulder ",max_shoulder,
        " scrapes ",k.scrapes," blood ",d.blood_ml)
    check(blades>=2 and k.draws==blades,"Thrust and extraction counts agree")
    check(slashes==2,"Both directions cut")
    check(held>=15 and path>.27 and variance<.001 and penetration>.085,"Moving anchor agreement under 1 mm")
    check(k.snags>0 and k.snags<blades,"Tissue can let go or snag")
    check(max_shoulder<.212,"Shoulder remains within reach")
    check(events.amounts.get("out",0)==k.draws and events.amounts.get("whip",0)==k.strikes,"Exactly one cue per swing and pull")
    check(rig.arms.blade_length>.08 and rig.arms.blood>.17,"Blade and fingers retain blood")
    check(lab.get_node("Ballistics").shots==0,"No gunshots on blade inputs")
    if not args.has("--front"):check(nape>=2,"Neck cut on both visits")
    check(k.scrapes==1,"Wall stops the tip")
    check(k.anchor<0 and rig.slot==0,"No plug after switching")
    print("Knife ",checks-failed,"/",checks)
    h.set_physics_process(false)
    await a.stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(1 if failed else 0)
