extends SceneTree
## Use -- --test --audio-test. A short in-engine audition. The camera moves
## around the return wall while the source stays at the same elevation.
const SCENE=preload("res://Main.tscn")
var failures:=0
var order:=PackedStringArray()
var sound
var h


func cue(id:String,_position:Vector3,duration:float) -> void:
    if id not in ["yelp","gasp","answer","roar","inrush"]:return
    order.append(id)
    var error:float=absf(h.frenzy.voice.length-duration)
    if error>.0003:failures+=1
    print("CUE %.3f %s %.3f s delay error %.4f"%( [h.clock,id,duration,error] ))


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var p=lab.get_node("Player")
    h=lab.get_node("Hunter")
    sound=lab.get_node("Acoustics")
    if not sound.active_audio:
        push_error("Use -- --test --audio-test")
        lab.free()
        quit(1)
        return
    h.stop=true
    h.layers.enabled=false
    h.rush.enabled=false
    h.assault.grab_enabled=false
    h.assault.pounce_enabled=false
    h.frenzy.next_roar=22.
    h.frenzy.next_spit=22.
    h.frenzy.next_burst=22.
    p.enabled=false
    h.reset_at(Transform3D(Basis.IDENTITY,Vector3(0.,0.,1.271)))
    h.stop=true
    p.position=Vector3(.0,.0,7.61)
    sound.heard.connect(cue)
    var shadow:=0
    var direct:=0
    var samples:=0
    var strength:=.0
    var high:=-100.
    var low:=-100.
    var response=sound.response
    for i in 749:
        await physics_frame
        if i==37 or i==504:h.frenzy.cry(0)
        if i==224:h.frenzy.cry(1)
        if i>=123 and i<=201:
            p.position.z=lerpf(7.61,4.827,smoothstep(123.,201.,i))
        if i>349:
            p.position.z=lerpf(4.827,7.469,smoothstep(349.,438.,i))
            p.position.x=5.1*smoothstep(416.,520.,i)
            p.rotation.y=1.311*smoothstep(421.,517.,i)
        if i>10:
            shadow+=int(response.occluded)
            direct+=int(not response.occluded)
        if h.frenzy.voice.stage==h.frenzy.voice.Stage.EXHALE:
            if absf(sound.cry.pitch_scale-sound.chest.pitch_scale)>.0005:failures+=1
            if h.frenzy.voice.age>.148 and h.frenzy.voice.age<h.frenzy.voice.length*.86:
                samples+=1
                strength+=float(sound.cry.playing and sound.chest.playing)
        var level:=AudioServer.get_bus_peak_volume_left_db(0,0)
        if i>=235 and i<=369:high=maxf(high,level)
        if i>=521 and i<=611:low=maxf(low,level)
        if i%90==0:print("AUDIO ",i," direct ",not response.occluded," peak dB ",level)
    var expected:=PackedStringArray(["inrush","roar","inrush","yelp","gasp","answer","inrush","roar"])
    if sound.cue_count.get("release",0)!=3 or sound.cue_count.get("moan",0)<1:failures+=1
    print("STRAIN ",sound.cue_count.get("moan",0)," releases ",sound.cue_count.get("release",0))
    var rendered:int=response.effects[&"Throat"].processed()
    if order!=expected or response.longest<.034 or response.direct_minimum>.48 or shadow<93 or direct<120:failures+=1
    if rendered<10000 or high< -23. or low>high-3. or strength<samples*.88:failures+=1
    print("VOICE failures=%d samples=%d agreement=%.3f near=%.2f far=%.2f occluded=%d echo=%.4f paths=%d rendered=%d"%[failures,samples,strength/maxf(1.,samples),high,low,shadow,response.longest,response.arrivals,rendered])
    sound.silence()
    h.set_physics_process(false)
    for i in 11:await physics_frame
    lab.free()
    quit(1 if failures>0 else 0)
