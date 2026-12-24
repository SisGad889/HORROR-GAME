extends "res://tests/coordination.gd"
## Four actual closures during a double cry. Drop one of the remote drums
## into the flight path during the same phrase. Run on a real-time clock.
var clacks:=PackedInt32Array()
var jaw_ticks:=PackedInt32Array()
var signals_seen:Dictionary={}


func _initialize() -> void:
    await process_frame
    stage_case("volley")
    var sound=lab.get_node("Acoustics")
    var objects=lab.get_node("Debris")
    if not sound.active_audio or not objects.enabled_here:
        push_error("Use -- --audio-test --props --test")
        quit(1)
        return
    var voice:=AudioServer.get_bus_index(&"Throat")
    var peak:=-160.
    var click_peak:=-160.
    var combined:=0
    var hearing:=0
    var record:=AudioEffectRecord.new()
    var capture:=OS.get_cmdline_user_args().has("--wav")
    if capture:
        AudioServer.add_bus_effect(0,record)
        record.set_recording_active(true)
    h.behavior.teeth_closed.connect(func(_point,_force):jaw_ticks.append(Engine.get_physics_frames()))
    sound.heard.connect(func(id,_pos,_duration):
        if id=="teeth":clacks.append(Engine.get_physics_frames())
        if id in ["answer","roar","yelp","teeth","drum","rim","dent"]:
            print("CUE ",id," ",roundi(h.clock*60.))
            signals_seen[id]=h.clock
    )
    for i in 265:
        await physics_frame
        if i>11 and i<206:p.test_input=Vector2.DOWN*.728
        else:p.test_input=Vector2.ZERO
        if i==63:
            var drum:RigidBody3D=objects.get_node("Tar")
            drum.transform=Transform3D(Basis(Vector3.BACK,-1.413),p.position+Vector3(.961,1.27,-1.927))
            drum.reset_physics_interpolation()
            drum.sleeping=false
            drum.linear_velocity=Vector3(-.25,-1.01,.172)
            drum.angular_velocity=Vector3(-.341,.0,-.17)
        if not clacks.is_empty() and Engine.get_physics_frames()-clacks[-1]<7:
            hearing+=1
            if h.frenzy.voice.active():combined+=1
            click_peak=maxf(click_peak,maxf(AudioServer.get_bus_peak_volume_left_db(voice,0),AudioServer.get_bus_peak_volume_right_db(voice,0)))
        peak=maxf(peak,maxf(AudioServer.get_bus_peak_volume_left_db(0,0),AudioServer.get_bus_peak_volume_right_db(0,0)))
    if capture:
        record.set_recording_active(false)
        var wav:=record.get_recording()
        DirAccess.make_dir_recursive_absolute("res://.work")
        wav.save_to_wav("res://.work/near.wav")
        AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    check(jaw_ticks==clacks and clacks.size()>=4,"Every tooth closure triggers the sample in the exact physics frame")
    check(h.saliva.snaps==jaw_ticks.size() and h.saliva.sprayed>135,"Jaw pressure ejects saliva on each closure")
    check(combined>4 and signals_seen.has("answer") and (signals_seen.has("drum") or signals_seen.has("rim")),"Overlapping voice, teeth and barrel")
    check(click_peak> -25. and peak<-.45 and peak> -17.,"Audible closures with headroom on master")
    print("NEAR_MIX failures=%d calls=%d active=%d throat_peak=%.2fdB master=%.2fdB"%[failed,clacks.size(),hearing,click_peak,peak])
    sound.silence()
    h.set_physics_process(false)
    for i in 10:await physics_frame
    lab.free()
    quit(1 if failed>0 else 0)
