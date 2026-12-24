extends "res://tests/locomotion.gd"
## Follow the same corridor in reverse. This exchanges the hands gripping the
## pipes and forces the creature to leave a restriction before taking a turn.

func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    p.enabled=false
    h.reset_at(Transform3D(Basis(Vector3.UP,-PI/2.),Vector3(16.48,0.,7.5)))
    p.position=Vector3(0.,0.,-12.5)
    var pipe_mask:=0
    var observed_bend:=false
    var last_frames:={}
    var max_turn:=.0
    var worst_tip:=.0
    for i in 2050:
        await physics_frame
        if i<2: continue
        step=i
        inspect_body(h)
        inspect_arms(h)
        if h.position.z<6. and h.position.x<1.6: observed_bend=true
        for arm in h.contacts.arms:
            if arm.planted() and arm.hold.pipe: pipe_mask|=1<<arm.id
            for finger in arm.fingers:
                if last_frames.has(finger):
                    worst_tip=maxf(worst_tip,finger.tip.distance_to(last_frames[finger]))
                last_frames[finger]=finger.tip
                for index in finger.joints:
                    var r: Basis=h.pose.frames[index].basis
                    if last_frames.has(index):
                        var before: Basis=last_frames[index]
                        max_turn=maxf(max_turn,before.get_rotation_quaternion().angle_to(r.get_rotation_quaternion()))
                    last_frames[index]=r
    check(compromised.is_empty(),"Valid force and pose samples on reverse route "+compromised)
    check(observed_bend and h.position.z< -10.2 and absf(h.position.x)<.26 and h.motor.velocity.length()<.05,"Reached opposite end, centre "+str(h.position))
    check((pipe_mask&48)==48 and support_mask==63,"Both upper arms caught a pipe during return")
    check(squeeze_ticks>80 and pressure>4 and narrow_width<1.9 and initial_width>2.47,"Recovered after reverse squeeze %.3f -> %.3f m"%[narrow_width,initial_width])
    check(min_cell>.21 and max_cell<1.49 and min_volume>.94 and max_volume<1.049,"Volume %.4f..%.4f, minimum cell %.4f"%[min_volume,max_volume,min_cell])
    check(locked_ticks>2800 and slips<.00015 and lock_error<.00015 and tip_slip<.00015,"Reversed wrist lock and tip slip %.5f, %.5f mm"%[1000.*slips,1000.*tip_slip])
    check(worst_tip<.23 and rad_to_deg(max_turn)<74.,"No direction flips. Peak tip step %.1f mm, peak joint turn %.1f deg"%[worst_tip*1000.,rad_to_deg(max_turn)])
    print("RETURN_PATH failures=%d"%failed)
    lab.free()
    quit(1 if failed>0 else 0)
