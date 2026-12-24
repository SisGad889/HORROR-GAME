extends SceneTree
## Trigger decisions in isolation, not transforms or prerecorded poses.
## Use -- --test --audio-test --shot=swipe with --write-movie for a take.
const MAIN=preload("res://Main.tscn")
var failed:=0
var checks:=0
var shot:=""
var lab
var h
var p
var f
var a
var b
var rush

func check(passed: bool,label: String) -> void:
    checks+=1
    if not passed:failed+=1
    print(("PASS " if passed else "FAIL ")+label)


func fresh(distance: float) -> void:
    if is_instance_valid(lab):lab.free()
    lab=MAIN.instantiate()
    root.add_child(lab)
    h=lab.get_node("Hunter")
    p=lab.get_node("Player")
    f=h.frenzy
    a=h.assault
    h.layers.enabled=false
    a.hammer.probability=.0
    b=h.behavior
    rush=h.rush
    p.position=h.position+Vector3.BACK*distance
    p.enabled=true
    p.camera.fov=55.
    p.camera.rotation.x=-.063
    p.reset_physics_interpolation()
    f.next_burst=15.
    f.next_spit=15.
    f.next_roar=15.
    rush.next_rush=15.
    a.next_grab=15.
    a.next_jump=15.


func series(count: int, retreat: bool) -> void:
    fresh(4.64 if retreat else 4.46)
    rush.fourth_bite_chance=1. if count==4 else .0
    rush.next_rush=.711
    var low:=1.
    var high:=-1.
    var opens:=0
    var clicks:=0
    var speed:=.0
    var missed_clacks:=false
    var loaded:=true
    var was_open:=false
    var contact:=0
    var impulses:=0
    var stamps:=PackedInt32Array()
    for i in 185:
        await physics_frame
        if retreat and i>13 and i<136:p.test_input=Vector2.DOWN*.725
        else:p.test_input=Vector2.ZERO
        if rush.active():
            speed=maxf(speed,h.motor.velocity.length())
            if h.contacts.valid_count==0 and not h.motor.motor_force.is_zero_approx():loaded=false
            low=minf(low,rush.attitude.z)
            high=maxf(high,rush.attitude.z)
            if b.jaw_angle>.191 and not was_open:
                was_open=true
                opens+=1
            if b.clacks!=clicks:
                missed_clacks=missed_clacks or not was_open or b.jaw_angle>-.143
                was_open=false
                clicks=b.clacks
                stamps.append(i)
            contact=b.hits
            impulses=p.impact_count
    var cadence:=true
    for i in range(1,stamps.size()):
        if stamps[i]-stamps[i-1]<10 or stamps[i]-stamps[i-1]>24:cadence=false
    check(rush.completed==1 and rush.volleys==1 and rush.closures==count and opens==count and a.swipes==0,"One rush with %d complete bites, %d openings, no swats"%[rush.closures,opens])
    check(cadence and clicks==count and not missed_clacks,"Tooth closures match the jaw, ticks %s"%str(stamps))
    check(high-low>.24 and speed>1.82 and loaded,"Opposing tilts %.2f..%.2f deg, contact-driven speed %.2f m/s"%[rad_to_deg(low),rad_to_deg(high),speed])
    if retreat:check(contact==0 and not p.impact_count,"All distant snaps missed")
    else:check(contact>0 and contact<=count and impulses==contact,"Physical jaw catches %d, player reactions %d during the rush"%[contact,impulses])


func swat(right: bool) -> void:
    fresh(4.48)
    a.next_grab=.644
    a.last_hand=0 if right else 1
    a.random.seed=86 if right else 5197
    var leftmost:=4.
    var rightmost:=-4.
    var height:=.0
    var from:=Vector3.ZERO
    var speed:=.0
    var peak:=.0
    var frames:=0
    var grip:=.0
    var width:=.0
    var impacts:=0
    var straight:=.0
    var reach:=.0
    var tilt:=.0
    var correction_speed:=10.
    var travel:=.0
    var off_axis:=.0
    var pivot:=Vector3.ZERO
    var recovery:=0
    var return_tilt:=.0
    var catch:=false
    for i in (214 if not shot.is_empty() else 323):
        await physics_frame
        if i>11 and i<146:p.test_input=Vector2.DOWN*.684
        else:p.test_input=Vector2.ZERO
        if a.cutting or (a.swipes and recovery<64):
            tilt=maxf(tilt,absf(h.motor.trunk.basis.get_euler().z))
            catch=catch or h.balance.catches>0
            if a.swipes and not a.reaching:
                if not recovery:pivot=h.position
                recovery+=1
                travel=h.position.distance_to(pivot)
                correction_speed=minf(correction_speed,h.motor.velocity.length())
                return_tilt=absf(h.balance.tilt)
            off_axis=maxf(off_axis,absf(h.motor.velocity.dot(h.basis.x)))
        if not a.reaching:continue
        impacts=p.impact_count
        var arm=a.reaching
        var middle: Vector3=h.to_local(arm.fingers[2].tip)
        var wrist: Vector3=h.to_local(arm.points[-1])
        speed=maxf(speed,h.motor.velocity.length())
        if a.cutting and arm.age<a.duration+1.018*a.commit:
            if frames==0:from=wrist
            frames+=1
            straight=maxf(straight,arm.points[0].distance_to(arm.points[-1])/arm.reach)
            reach=maxf(reach,middle.z)
            height=maxf(height,absf(wrist.y-from.y))
            leftmost=minf(leftmost,middle.x)
            rightmost=maxf(rightmost,middle.x)
            width=maxf(width,absf(wrist.x-from.x))
        grip=maxf(grip,arm.clench)
        peak=maxf(peak,h.tissue.peak_indent)
    check(a.grabs==1 and a.swipes==1 and a.lunges==0 and speed>2.42,"Only one committed sweep, peak %.2f m/s, hand %d"%[speed,a.last_hand])
    check(rightmost-leftmost>1.233 and width>.732 and height<width*.347 and frames>6,"Horizontal tip %.3f m, carpus %.3f m across / %.3f m vertical, %d ticks"%[rightmost-leftmost,width,height,frames])
    check(straight>.982 and straight<1.014 and reach>2.69,"Reach %.3f m at %.2f%% span"%[reach,straight*100.])
    check(catch and tilt>.266 and return_tilt<.173 and travel>.994 and correction_speed>.786 and off_axis>.205,"Catch and righting on move, %.1f deg to %.1f, path %.2f m, speed min %.2f, lateral %.2f"%[rad_to_deg(tilt),rad_to_deg(return_tilt),travel,correction_speed,off_axis])
    check(grip>.854 and peak>.021 and not impacts,"Flexor response %.2f, peak local tissue deflection %.3f m, missed"%[grip,peak])


func claw_contact() -> void:
    fresh(4.12)
    a.next_grab=.644
    a.last_hand=0
    a.random.seed=86
    var speed:=.0
    var hit_at:=.0
    var offset:Vector3=p.position
    for i in 168:
        await physics_frame
        if a.cutting:
            speed=maxf(speed,h.motor.velocity.length())
            if a.struck and hit_at==.0:hit_at=h.position.distance_to(p.position)
    check(a.hits==1 and p.swipe_impacts==1 and a.swipes==1 and hit_at>1.9,"One swept claw contact at %.2f m, speed %.2f m/s"%[hit_at,speed])
    check(p.position.distance_to(offset)>.31,"Knockback after contact, %.2f m"%p.position.distance_to(offset))


func leap() -> void:
    fresh(5.37)
    a.next_jump=1.041
    var airborne:=0
    var blocked:=0
    var spring:=.0
    var accepted:=false
    var shake:=.0
    var before:=Vector3.ZERO
    var shift:=.0
    for i in 222:
        await physics_frame
        var m=h.motor
        spring=maxf(spring,a.spring)
        if m.launch_impulse.y>1.:
            accepted=h.contacts.planted_haulers==2 and h.contacts.arms[0].force.y>1. and h.contacts.arms[1].force.y>1.
            before=h.position
        elif m.in_flight:
            airborne+=1
            if h.contacts.valid_count>0 or not m.motor_force.is_zero_approx():blocked+=1
            shift=maxf(shift,absf(h.position.z-before.z))
        shake=maxf(shake,absf(p.tremor.x))
    check(accepted and spring>.198 and a.lunges==1 and a.landings==1 and a.apex>.159,"Two palms load the leap, apex %.3f m, landing speed %.3f m/s"%[a.apex,a.impact_speed])
    check(airborne>15 and not blocked and shift>.643,"Airborne for %d ticks with no pulling, %.2f m forward"%[airborne,shift])
    check(shake>.003 and shake<.041 and p.tremor.length()<.001,"Landing vibration %.2f mm settles"%[shake*1000.])


func missing_hands() -> void:
    fresh(7.5)
    h.contacts.blocked=3
    a.next_jump=.315
    a.next_grab=.19
    for i in 133:await physics_frame
    check(a.lunges==0 and a.grabs==0 and h.contacts.planted_haulers==0,"No leap or sweep without lower hand purchase")


func _initialize() -> void:
    await process_frame
    for opt in OS.get_cmdline_user_args():
        if opt.begins_with("--shot="):shot=opt.trim_prefix("--shot=")
    if shot=="" or shot=="swipe":await swat(false)
    if shot=="" or shot=="other":await swat(true)
    if shot=="" or shot=="touch":await claw_contact()
    if shot=="" or shot=="four":await series(4,true)
    if shot=="" or shot=="three":await series(3,false)
    if shot=="" or shot=="leap":await leap()
    if shot=="":await missing_hands()
    if checks==0:
        push_error("Unknown shot")
        quit(1)
        return
    print("ASSAULT checks=%d failures=%d"%[checks,failed])
    if OS.get_cmdline_user_args().has("--audio-test"):
        lab.get_node("Acoustics").silence()
        h.set_physics_process(false)
        for i in 10:await physics_frame
    lab.free()
    quit(0 if failed==0 else 1)
