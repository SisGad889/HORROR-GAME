extends SceneTree
## Integrated walking test. Read the actual world matrices after Skeleton3D,
## not only the hand targets used internally by the reach planner.
const SCENE = preload("res://Main.tscn")
var failed:=0
var step:=0
var slips:=.0
var lock_error:=.0
var transported:=0
var pad_compression:=.0
var rendered_steps:=.0
var prior_loaded:={}
var support_ids:={}
var max_loaded_tick:=0
var locked_ticks:=0
var digits:=PackedFloat32Array()
var tip_slip:=.0
var strain:=.0
var flexion:=.0
var digit_strain:=.0
var palm_lock:={}
var fingertip_lock:={}
var contacts:=[0,0,0]
var support_mask:=0
var planted:=0
var pipe_digits:=0
var transfers:=0
var bend:=.0
var recoil:=.0
var maximum_speed:=.0
var peak_turn:=.0
var max_joint_step:=.0
var fastest_link:=""
var spikes:=PackedFloat32Array()
var previous:={}
var catch_up:=0
var min_volume:=1.
var max_volume:=1.
var min_cell:=1.
var max_cell:=1.
var total_frames:=0
var squeeze_ticks:=0
var restore_ticks:=0
var pressure:=0
var initial_width:=.0
var narrow_width:=INF
var restored_width:=.0
var wide_speed:=.0
var slow_speed:=.0
var straight_frames:=0
var fast_frames:=0
var jitter:=.0
var slowest:=INF
var fastest:=.0
var compromised:=""
var max_straight_x:=.0
var average_contacts:=.0
var shifted:=0
var air_time:=0
var touchdown_ticks:=0
var unplanned_loss:=0

func check(passed: bool, label: String) -> void:
    if not passed: failed+=1
    print(("PASS " if passed else "FAIL ")+label)


func inspect_arms(h) -> void:
    var count:=0
    var impulse:=Vector3.ZERO
    var jump:=.0
    for a in h.contacts.arms:
        if a.phase==1: transfers+=1
        # A board can move several cm under the wrist. Measure the lock in
        # that board's frame and record the rendered soft contact separately.
        var support:=Transform3D.IDENTITY
        if a.planted():
            if a.hold.deck:
                support=a.hold.support_pose.affine_inverse()
                transported+=1
            if support_ids.get(a)!=a.hold:
                palm_lock.erase(a)
                prior_loaded.erase(a)
                for f in a.fingers:fingertip_lock.erase(f)
            support_ids[a]=a.hold
            support_mask|=1<<a.id
            count+=1
            contacts[a.kind]+=1
            if a.force.length()>1.:
                impulse+=a.force
            var world: Transform3D=h.skeleton.global_transform*h.skeleton.get_bone_global_pose(a.palm)
            if prior_loaded.has(a):
                var dist:=world.origin.distance_to(prior_loaded[a])
                if dist>rendered_steps:
                    rendered_steps=dist
                    max_loaded_tick=step
            prior_loaded[a]=world.origin
            if h.debris and a.palm in h.debris.contact.active:
                var load_offset:Vector3=h.debris.contact.corrections[a.palm]
                pad_compression=maxf(pad_compression,load_offset.length())
                world.origin-=load_offset
            lock_error=maxf(lock_error,world.origin.distance_to(a.hold.wrist))
            world=support*world
            if palm_lock.has(a):
                var before: Transform3D=palm_lock[a]
                slips=maxf(slips,before.origin.distance_to(world.origin))
                slips=maxf(slips,before.basis.z.distance_to(world.basis.z)*.2)
                locked_ticks+=1
            palm_lock[a]=world
            if a.hold.pipe: pipe_digits+=h.grasp.pipe_digits
        else:
            palm_lock.erase(a)
            prior_loaded.erase(a)
            support_ids.erase(a)
            if not a.force.is_zero_approx(): compromised="Unplanted arm generated force at tick %d"%step
        for k in a.lengths.size():
            strain=maxf(strain,absf(1.-a.points[k].distance_to(a.points[k+1])/a.lengths[k]))
            if k>0:
                flexion=maxf(flexion,rad_to_deg((a.points[k]-a.points[k-1]).angle_to(a.points[k+1]-a.points[k])))
            var key: int=a.id*10+k
            if previous.has(key):
                var distance: float=previous[key].distance_to(a.points[k+1])
                jump=maxf(jump,distance)
                if distance>max_joint_step:
                    max_joint_step=distance
                    fastest_link="tick %d, arm %d, link %d"%[step,a.id,k]
            previous[key]=a.points[k+1]
        for finger in a.fingers:
            for k in finger.lengths.size():
                var length: float=finger.last[k].distance_to(finger.last[k+1])
                digit_strain=maxf(digit_strain,absf(1.-length/finger.lengths[k]))
            if a.planted() and finger.locked and finger.surface:
                digits.append(finger.tip.distance_to(finger.goal))
                if fingertip_lock.has(finger):
                    tip_slip=maxf(tip_slip,fingertip_lock[finger].distance_to(support*finger.tip))
                fingertip_lock[finger]=support*finger.tip
            else:
                fingertip_lock.erase(finger)
    spikes.append(jump)
    if count!=h.contacts.valid_count or impulse.distance_to(h.motor.motor_force)>4.:
        compromised="Support bookkeeping or net force does not match at %d"%step
    planted+=count
    if count==0:
        if h.motor.in_flight:
            air_time+=1
        elif h.is_on_floor() and (h.assault.stage==h.assault.Stage.FLIGHT or (h.assault.stage==h.assault.Stage.RECOVER and h.assault.age<.12)):
            touchdown_ticks+=1
        else:
            unplanned_loss+=1
        if not h.motor.motor_force.is_zero_approx():compromised="Thrust generated without support"
    if h.contacts.arms[0].load-h.contacts.arms[1].load>.12: shifted|=1
    if h.contacts.arms[1].load-h.contacts.arms[0].load>.12: shifted|=2


func inspect_body(h) -> void:
    var t=h.tissue
    var m=h.motor
    var v: float=m.velocity.length()
    if not h.global_transform.is_finite() or not t.center.is_finite() or not is_finite(t.volume_ratio) or not m.velocity.is_finite():
        compromised="Nonfinite coordinates or velocity at tick %d"%step
    if step%5==1:
        for transform in h.pose.frames:
            if not transform.is_finite() or absf(transform.basis.determinant()-1.)>.003:
                compromised="Invalid skeletal matrix at %d"%step
    min_volume=minf(min_volume,t.volume_ratio)
    max_volume=maxf(max_volume,t.volume_ratio)
    min_cell=minf(min_cell,t.min_ratio)
    max_cell=maxf(max_cell,t.max_ratio)
    maximum_speed=maxf(maximum_speed,v)
    peak_turn=maxf(peak_turn,absf(m.yaw_speed))
    bend=maxf(bend,absf(wrapf(m.spine_yaw[0]-m.spine_yaw[5],-PI,PI)))
    recoil=maxf(recoil,t.max_cheek_lag)
    if h.position.z<2. and step>60:
        initial_width=maxf(initial_width,t.width)
        wide_speed+=v
        slowest=minf(slowest,v)
        fastest=maxf(fastest,v)
        max_straight_x=maxf(max_straight_x,absf(h.position.x))
        straight_frames+=1
    if h.position.x>8.2 and h.position.x<10.78:
        narrow_width=minf(narrow_width,t.width)
        slow_speed+=v
        squeeze_ticks+=1
        pressure=maxi(pressure,t.side_count)
    if h.position.x>14.1 and h.position.x<16.:
        restored_width=maxf(restored_width,t.width)
        restore_ticks+=1
    total_frames+=1


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    check(ProjectSettings.get_setting("physics/3d/physics_engine")=="Jolt Physics","Jolt configured")
    check(absf(h.position.distance_to(p.position)-9.)<.01,"Initial distance 9 m")
    p.position=Vector3(19,0,7.5)
    p.enabled=false
    check(h.skeleton.get_bone_count()==315 and h.contacts.arms.size()==6,"315 bones, 6 arms")
    check(h.tissue.position.size()==117 and h.tissue.tets.size()==1024,"117 particles and 256 tetrahedra")
    var clock:=Time.get_ticks_msec()
    for i in 2240:
        await physics_frame
        if i<2: continue
        step=i
        inspect_body(h)
        inspect_arms(h)
        if i%180==1:
            print("  t=%05.2f x=%05.2f z=%05.2f yaw=%05.1f support=%d v=%.3f width=%.3f volume=%.3f"%[i/60.,h.position.x,h.position.z,rad_to_deg(h.rotation.y),h.contacts.valid_count,h.motor.velocity.length(),h.tissue.width,h.tissue.volume_ratio])
        if h.position.x>16.80 and h.motor.velocity.length()<.025:
            catch_up+=1
            if catch_up>=25: break
    digits.sort()
    spikes.sort()
    print("Elapsed %.2f s, simulated %.2f s, last position %s"%[(Time.get_ticks_msec()-clock)*.001,step/60.,h.position])
    print("Arm motion per tick p95 %.4f, p99 %.4f, worst %.4f (%s)"%[spikes[int(spikes.size()*.95)],spikes[int(spikes.size()*.99)],max_joint_step,fastest_link])
    print("Speeds straight %.3f..%.3f m/s; max angular rate %.3f rad/s; cheek displacement %.4f m"%[slowest,fastest,peak_turn,recoil])
    var main_speed:=wide_speed/maxi(1,straight_frames)
    var neck_speed:=slow_speed/maxi(1,squeeze_ticks)
    var digit95:=digits[int(digits.size()*.95)] if digits.size()>0 else INF
    var digit99:=digits[int(digits.size()*.99)] if digits.size()>0 else INF
    check(compromised.is_empty(),"Finite transforms, unit bases, forces only from supports "+compromised)
    check(straight_frames>200 and max_straight_x<.27 and main_speed>.7,"Straight run %.3f m/s, lateral deviation %.3f m"%[main_speed,max_straight_x])
    check(support_mask==63 and transfers>600 and shifted==3,"All 6 arms support, transfer weight and alternate. Contact samples "+str(contacts))
    check(pipe_digits>80,"Pipe hold confirmed on %d finger-ticks"%pipe_digits)
    if OS.get_cmdline_user_args().has("--props"):
        check(transported>0 and rendered_steps<.086 and pad_compression<.077,
            "Carried palm %d ticks, soft web %.2f mm, rendered movement %.2f mm at %d"%[transported,1000.*pad_compression,1000.*rendered_steps,max_loaded_tick])
    check(locked_ticks>2500 and slips<.00015 and lock_error<.00015,"Support-relative wrist slip %.5f mm, lock error %.5f mm on %d wrist-ticks"%[slips*1000.,lock_error*1000.,locked_ticks])
    check(digits.size()>7000 and tip_slip<.00015 and digit95<.011 and digit99<.025,"Locked tips n=%d, slip=%.4f mm, p95=%.2f mm, p99=%.2f mm"%[digits.size(),tip_slip*1000.,digit95*1000.,digit99*1000.])
    check(strain<.095 and digit_strain<.006 and flexion<157.,"Maximum link length change %.2f%%, finger %.3f%%, elbow flexion %.1f deg"%[100.*strain,100.*digit_strain,flexion])
    check(h.position.x>16.8 and absf(h.position.z-7.5)<.29 and absf(h.rotation.y-PI*.5)<.15 and bend>.14,"90-degree corner, maximum trailing bend %.2f deg"%rad_to_deg(bend))
    check(squeeze_ticks>60 and pressure>3 and neck_speed<main_speed*.83,"Narrowing slows to %.3f m/s, %d simultaneous wall contacts"%[neck_speed,pressure])
    check(restore_ticks>40 and initial_width-narrow_width>.14 and absf(restored_width-initial_width)<.08,"Cage width %.3f -> %.3f -> %.3f m"%[initial_width,narrow_width,restored_width])
    check(min_volume>.94 and max_volume<1.047 and min_cell>.16 and max_cell<1.6,"Total volume %.4f..%.4f, individual cells %.4f..%.4f"%[min_volume,max_volume,min_cell,max_cell])
    check(unplanned_loss==0 and touchdown_ticks<=7*h.assault.landings and air_time<=40*h.assault.lunges,"No unplanned loss of all supports. Flight %d ticks, grounded on belly %d ticks, unexpected %d"%[air_time,touchdown_ticks,unplanned_loss])
    check(catch_up>=25 and recoil>.001,"Stopped near target, mean %.2f supports"%[float(planted)/total_frames])
    print("LOCOMOTION failures=%d"%failed)
    lab.free()
    quit(1 if failed>0 else 0)
