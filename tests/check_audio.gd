extends SceneTree
## Use real time, including on the Dummy driver. The captured WAV stays in .work.
func _initialize() -> void:
    await process_frame
    var lab:=preload("res://Main.tscn").instantiate()
    root.add_child(lab)
    var sound=lab.get_node("Acoustics")
    var p=lab.get_node("Player")
    var hunter=lab.get_node("Hunter")
    var capture:=AudioEffectRecord.new()
    capture.format=AudioStreamWAV.FORMAT_16_BITS
    AudioServer.add_bus_effect(0,capture)
    capture.set_recording_active(true)
    var ok:=AudioServer.bus_count>=6
    var peak:=-160.
    var start:=Time.get_ticks_msec()
    for i in 550:
        await physics_frame
        if i==60 or i==90:p.set_lamp(not p.lamp_on)
        if i==399:p.test_input=Vector2.DOWN
        peak=maxf(peak,AudioServer.get_bus_peak_volume_left_db(0,0))
    capture.set_recording_active(false)
    var recording:=capture.get_recording()
    var duration: float=(Time.get_ticks_msec()-start)*.001
    print("Audio events %d, peak %.2f dB, elapsed %.2f s, captured %.2f s, hits %d"%[sound.event_count,peak,duration,recording.get_length(),hunter.behavior.hits])
    ok=ok and recording.get_length()>8. and peak> -26. and peak<-.5 and sound.event_count>15
    DirAccess.make_dir_recursive_absolute("res://.work")
    ok=ok and recording.save_to_wav("res://.work/mix.wav")==OK
    sound.silence()
    hunter.set_physics_process(false)
    AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    await create_timer(.21).timeout
    lab.free()
    if not ok: push_error("Master mix, event count or loop playback check failed.")
    quit(0 if ok else 1)
