extends SceneTree
## -- --test --audio-test. Dry sources are routed through the actual room.
const LAB=preload("res://combat/Gallery.tscn")
var failed:=0
var heard:Dictionary={}


func check(ok:bool,what:String) -> void:
    if not ok:failed+=1
    print(("PASS " if ok else "FAIL ")+what)


func _initialize() -> void:
    await process_frame
    var lab:=LAB.instantiate()
    root.add_child(lab)
    var sound=lab.get_node("Acoustics")
    if not sound.active_audio:
        push_error("Requires --audio-test")
        lab.free()
        quit(1)
        return
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    var fx=lab.get_node("Events")
    var response=sound.response
    var camera:Camera3D=p.camera
    p.enabled=false
    h.set_physics_process(false)
    sound.set_physics_process(false)
    for player in sound.get_children():player.stop()
    sound.heard.connect(func(id,pos,_dur):
        if not heard.has(id):heard[id]=[]
        heard[id].append(pos))
    var highest:=-90.
    var trigger:Vector3
    var hit:Vector3
    var clock:=0
    var first_return:=.0
    var open_return:=.0
    for i in 828:
        await physics_frame
        if i==0:
            p.position=Vector3(.32,.0,.43)
            camera.rotation=Vector3.ZERO
        if i==418:
            p.position=Vector3(9.136,.0,7.53)
            p.rotation.y=-PI*.5
        var here:=camera.global_position
        trigger=camera.to_global(Vector3(.104,-.098,-.546))
        hit=camera.to_global(Vector3(-.513,-.32,-3.84))
        response.update(here,here,1./60)
        if i in [31,129,472,484,496,508,520,532]:
            fx.emit_at("discharge",trigger)
            fx.after(.038,"cycle",trigger,-2.31)
            fx.after(.48,"brass",trigger+Vector3(.55,-1.23,.0),-2.46)
        if i in [129,355,472,496,520]:
            fx.after(.016,"spall",hit)
            fx.after(.174,"chipstone",hit,-.49)
            fx.after(.239,"chipstone",hit,-1.32,.82)
        if i in [248,355,647]:
            fx.emit_at("magnum",trigger)
            fx.after(.152,"ratchet",trigger,-1.7)
        if i in [484,508,532]:
            fx.after(.017,"pierce",hit)
            fx.after(.042,"tear",hit-camera.global_basis.z*.246)
        if i==647:
            fx.after(.016,"pierce",hit)
            fx.after(.031,"fracture",hit)
            fx.after(.054,"rend",hit)
            fx.after(.096,"strip",hit)
            fx.after(.142,"spray",hit)
        if i==716:
            fx.emit_at("unlock",trigger)
            fx.after(.282,"empty",trigger)
            fx.after(.687,"loadsix",trigger)
            fx.after(1.146,"close",trigger)
        highest=maxf(highest,AudioServer.get_bus_peak_volume_left_db(0,0))
        if i==81:open_return=response.longest
        if i==418:response.longest=.0
        if i==649:first_return=response.longest
        clock+=1
    for id in ["Muzzle","Tissue","Rubble"]:
        check(response.effects[id].processed()>0,"%s bus received samples"%id)
    check(open_return>.045 and first_return>.035 and response.arrivals>100,"Reflections %.4f, %.4f s"%( [open_return,first_return] ))
    for id in ["discharge","magnum","rend","tear","spray","ratchet","spall","chipstone","close"]:
        check(heard.get(id,[]).size()==fx.amounts.get(id,-1),"Emitted all %s takes"%id)
    check(highest<.1 and highest> -31.,"Mixer peak %.2f dB"%highest)
    print("CUES ",sound.cue_count," ticks ",clock)
    await sound.stop_and_drain()
    for i in 10:await physics_frame
    lab.free()
    quit(1 if failed>0 else 0)
