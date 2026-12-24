extends SceneTree
## Drop isolated bodies onto bare screed. The test only supplies their initial
## conditions. All contact, rebound, fracture and loop cues come from the scene.
const SCENE=preload("res://Main.tscn")
var ticks:=0
var first:Dictionary={}
var failures:=0
var hits:Array[String]=[]


func check(condition:bool,what:String) -> void:
    if condition:return
    print("FAIL ",what)
    failures+=1


func cue(id:String,position:Vector3,duration:float) -> void:
    if id not in ["concrete","drum","rim","wood","rock","endgrain","splinter","nail"]:return
    if not first.has(id):
        print("HEARD ",ticks," ",id," ",position," ",snappedf(duration,.001),"s")
        first[id]=ticks
    hits.append(id)
    check(position.is_finite() and duration>.178 and duration<2.31,"Invalid material cue "+id)


func drop(body:RigidBody3D,at:Vector3,angle:float,v:Vector3,spin:float) -> void:
    body.global_transform=Transform3D(Basis(Vector3.BACK,angle),at)
    body.reset_physics_interpolation()
    body.sleeping=false
    body.linear_velocity=v
    body.angular_velocity=Vector3.RIGHT*spin


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var d=lab.get_node("Debris")
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var sound=lab.get_node("Acoustics")
    if not d.enabled_here or not sound.active_audio:
        push_error("Use -- --test --props --audio-test")
        lab.free()
        quit(1)
        return
    h.stop=true
    h.set_physics_process(false)
    p.enabled=false
    sound.next_moan=20.
    sound.heard.connect(cue)
    for emitter:AudioStreamPlayer3D in sound.loops:
        var sample:=emitter.stream as AudioStreamWAV
        check(sample.loop_mode==AudioStreamWAV.LOOP_FORWARD,"Unlooped rolling or scraping track")
    var peaks:={}
    var capture:=AudioEffectRecord.new()
    var record:=OS.get_cmdline_user_args().has("--wav")
    if record:
        AudioServer.add_bus_effect(0,capture)
        capture.set_recording_active(true)
    var stopped:=0
    var friction:=0
    var quiet:=0
    var peak:=-160.
    for i in 550:
        await physics_frame
        ticks=i
        match i:
            30:drop(d.get_node("Lath"),Vector3(-.821,.96,-1.62),.0,Vector3(.34,.0,-.43),.0)
            104:drop(d.get_node("Chip60"),Vector3(1.,1.24,-1.43),.55,Vector3(-.23,.0,-.08),.5)
            168:drop(d.get_node("Cleft"),Vector3(-1.06,1.42,-.652),1.061,Vector3(.046,.0,-.35),.44)
            242:drop(d.get_node("Oxide"),Vector3(.22,1.51,-2.116),PI*.5,Vector3(.0,.0,1.327),4.47)
            325:drop(d.get_node("Enamel"),Vector3(1.151,1.48,-2.31),-.44,Vector3(.0,.0,.61),.38)
            423:drop(d.get_node("Dock"),Vector3(.034,1.33,-3.18),.214,Vector3(.0,.0,.41),.32)
        if i<49:quiet=hits.size()
        if sound.loops[0].playing or sound.loops[1].playing:friction+=1
        if i>505 and not sound.loops[0].playing and not sound.loops[1].playing:stopped+=1
        for bus:StringName in [&"Timber",&"Steel",&"Stone",&"Master"]:
            var index:=AudioServer.get_bus_index(bus)
            var gain:=maxf(AudioServer.get_bus_peak_volume_left_db(index,0),AudioServer.get_bus_peak_volume_right_db(index,0))
            peaks[bus]=maxf(peaks.get(bus,-160.),gain)
            if index==0:peak=maxf(peak,gain)
    if record:
        capture.set_recording_active(false)
        var wav:=capture.get_recording()
        DirAccess.make_dir_recursive_absolute("res://.work")
        check(wav.save_to_wav("res://.work/falling.wav")==OK,"Could not save material test")
        AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    check(sound.cue_count.get("dent",0)>0 and d.dents>0,"Only yielding metal produces creases")
    for id in ["concrete","wood","rock","drum","rim","endgrain","splinter","nail"]:
        check(first.has(id),"Missing "+id)
    check(quiet==0 and first.get("concrete",0) in range(53,63),"Time of flight before contact with concrete")
    check(first.get("wood",0) in range(53,63) and first.get("endgrain",0) in range(189,202),"Flat board versus end grain")
    check(first.get("drum",0) in range(268,280) and first.get("rim",0) in range(348,362),"Shell and rim at first contact")
    check(d.broken>0 and d.ground_strikes>4,"Physical impact on concrete and joint separation")
    check(friction>11 and stopped>3,"Friction loop attack and decay")
    for bus in peaks:
        check(peaks[bus]> -41.,"No measurable signal through "+bus)
    check(peak<-.46,"Master headroom exhausted")
    print("FALLING failures=%d cues=%d impacts=%d friction=%d quiet_end=%d peaks=%s"%[failures,hits.size(),d.ground_strikes,friction,stopped,peaks])
    sound.silence()
    for i in 10:await physics_frame
    lab.free()
    quit(1 if failures>0 else 0)
