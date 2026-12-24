extends SceneTree
## Three separate insertions into the same deforming side of the neck.
## The outlet must stay on the wound while the actor advances and rolls.
const LAB=preload("res://combat/Gallery.tscn")
var errors:=0
var checks:=0

func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:errors+=1
    print(("PASS " if ok else "FAIL ")+what)


func _initialize() -> void:
    await process_frame
    var lab:=LAB.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var d=lab.get_node("Trauma")
    var cues=lab.get_node("Events")
    p.set_physics_process(false)
    h.frenzy.next_spit=55.
    h.frenzy.next_roar=52.
    h.frenzy.next_burst=30.
    h.rush.next_rush=16.
    h.assault.next_grab=35.
    h.assault.next_jump=17.
    var first:=[21,63,105]
    var anchor:=-1
    var depth_error:=.0
    var volume_error:=.0
    var fast:=PackedFloat32Array()
    var begin:=.0
    var held:=.0
    var initial_area:=0
    var wet_peak:=0
    var peak:=0
    var end_mass:=.0
    var start:Vector3=h.global_position
    var path_length:=.0
    var old_grip:=Vector3.ZERO
    # Worst case after a release is 3.8 decay constants plus the
    # last parcel's remaining surface lifetime (at most 1.584 s).
    var end_tick:int=first[-1]+14+ceili((1.793*3.8+1.584)*60.)+4
    for i in end_tick:
        p.position=h.position+Vector3(.0,.0,3.98)
        await physics_frame
        if i in first:
            var at:Vector3=h.pose.frames[h.pose.ids[&"Skull"]]*Vector3(.595,.946,.861)
            var focus:Vector3=h.pose.frames[h.pose.ids[&"Skull"]]*Vector3(.596,.845,.842)
            var eye:Vector3=h.position+Vector3(1.46,1.203,1.842)
            if anchor>=0:at=d.frames[anchor].origin+Vector3(.028,-.06,.032)
            var edge:=Basis.looking_at(focus-eye)*Vector3(1.,.51,.023)
            var shot:Dictionary=d.damage(eye,at-eye,2.,1,1.,edge,true)
            check(not shot.is_empty() and shot.zone==4 and shot.removed>0,"Thrust at tick %d cuts the neck"%i)
            if shot.is_empty():break
            anchor=shot.anchor
            if i==first[0]:initial_area=d.mesh.census().wet_pixels
            old_grip=shot.entry.origin
        if anchor>=0:
            var grip:Transform3D=d.frames[anchor]
            path_length+=grip.origin.distance_to(old_grip)
            old_grip=grip.origin
        if first.has(i-14):
            if i==first[0]+14:held=d.blood_ml
            check(not d.mesh.feed(anchor,13.,.087,Vector3.ZERO),"Blade occludes the outlet at tick %d"%i)
            begin=d.blood_ml
            d.withdraw(anchor)
            d.withdraw(anchor)
        if first.has(i-32):fast.append(d.blood_ml-begin)
        if i==206:
            end_mass=d.blood_ml
            check(h.global_position.distance_to(start)>2.7 and path_length>3.1,"Moving wound travelled %.3f m"%path_length)
            h.set_physics_process(false)
        var s=d.mesh.census()
        var m=h.blood.solver.metrics(false)
        wet_peak=maxi(wet_peak,s.fluid_pixels)
        peak=maxi(peak,s.attached)
        var balance:float=s.sheet_ml+s.runoff_ml+s.retained_ml-s.feed_ml
        depth_error=maxf(depth_error,absf(balance))
        volume_error=maxf(volume_error,absf(d.blood_ml-m.injected-s.sheet_ml-s.retained_ml))
    var s=d.mesh.census()
    check(cues.amounts.get("out",0)==3,"Exactly one withdrawal cue per release")
    check(held<32. and fast.size()==3 and fast[0]>446. and fast[1]>fast[0] and fast[2]>fast[0]*1.3,
        "Release volumes over 0.30 s %s ml, held %.1f ml"%[str(fast),held])
    check(end_mass>5050. and end_mass<13000.,"First 3.43 s produced %.2f litres"%(end_mass*.001))
    check(peak<=296 and peak>38 and wet_peak>1332 and s.wet_pixels>initial_area*2.7,"Contact atlas %d to %d texels, %d moving, %d parcels"%[initial_area,s.wet_pixels,wet_peak,peak])
    check(depth_error<.012 and volume_error<.048,"Skin and world agree within %.6f and %.6f ml"%[depth_error,volume_error])
    check(s.sheet_ml<.001 and s.attached==0 and s.feed_ml>7960. and s.runoff_ml>s.feed_ml*.84 and s.retained_ml>90.,"Sheet drained %.1f ml, residual %.1f ml, mobile %.2f ml"%[s.runoff_ml,s.retained_ml,s.sheet_ml])
    check(d.trails.is_empty() and s.fluid_pixels==0,"No active emitters after the last pulse")
    print("Neck ",checks-errors,"/",checks)
    lab.free()
    quit(1 if errors else 0)
