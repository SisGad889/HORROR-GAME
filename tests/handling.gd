extends SceneTree
## Measure the gun's projected outline on a 16:9 canvas using the same Rig
## transform as the game. Keep player movement out of the impulse experiment.
const Rig=preload("res://combat/rig.gd")
const Recoil=preload("res://combat/recoil.gd")
const SAMPLES:=12
var trials:=0
var rejected:=0


func check(ok:bool,what:String) -> void:
    trials+=1
    if not ok:
        rejected+=1
        print("FAIL ",what)


func project(point:Vector3,fov:float) -> Vector2:
    var factor:=-.5/(point.z*tan(deg_to_rad(fov*.5)))
    return Vector2(.5,.5)+Vector2(point.x*.5625,-point.y)*factor


func read_pose(rig:Rig,fov:float) -> Vector3:
    var pose:=rig._idle()
    var slot:=rig.slot
    var top:=Vector3(.0,Rig.SIGHTS[slot],Rig.TIPS[slot].z+.012)
    var base:=Vector3(.0,Rig.SIGHTS[slot],.0)
    # The same visible vertex at the base of the right thumb in the
    # mounted Grip and Wheel grips (source arm mesh, vertex 287).
    var thumb:=Vector3(-.008076,-.043303,.057302)
    if slot==2:thumb=Vector3(.006203,-.008999,.119920)
    var front:=project(pose*top,fov)
    return Vector3(front.y,project(pose*thumb,fov).y,project(pose*base,fov).x)


func trace(slot:int,paired:bool,ads:bool,seed_:int,hz:int,verbose:=false) -> Dictionary:
    var rig:=Rig.new()
    var hold:=1. if paired else .0
    var aim:=1. if ads else .0
    var fov:=Rig.FOCUS_FOV if ads else 58.5
    rig.slot=slot
    rig.aim=aim
    rig._support=hold
    rig._offset=hold*aim*Rig.CANT
    var motion:=rig.motion
    motion.random.seed=seed_
    motion.heavy=slot==2
    motion.lift.offset=Vector3(.0,hold,aim)
    var dt:=1./hz
    for i in hz/2:
        motion.tick(dt,hold,aim,.0,Vector2.ZERO,.0,.0)
    var rest:=read_pose(rig,fov)
    var peak:=Vector3.ZERO
    var hand_at_peak:=.0
    var settle:=.0
    var maximum:=.0
    var height:=.0
    var peak_angular:=.0
    var neutral:=motion.direction.z
    motion.shot()
    motion.impulse(slot==2)
    for i in range(1,ceili(.78*hz)):
        motion.pull=clampf((.084-i*dt)*22.,.0,1.)
        motion.tick(dt,hold,aim,.0,Vector2.ZERO,.0,.0)
        var displacement:=rest-read_pose(rig,fov)
        var angular:=neutral.angle_to(motion.direction.z)
        if displacement.x>peak.x:
            maximum=i*dt
            hand_at_peak=displacement.y
        if absf(displacement.x)>.02 or absf(displacement.y)>.02:settle=(i+1)*dt
        height=displacement.x
        peak=peak.max(Vector3(displacement.x,displacement.y,absf(displacement.z)))
        peak_angular=maxf(peak_angular,angular)
        if verbose and i*dt<.245:
            print("  %4.1f ms  tip %+.4f thumb %+.4f rear %+.4f  bore %.2f°  arm %.2f°  rotation %.2f°"%[
                1000.*i*dt,displacement.x,displacement.y,displacement.z,
                rad_to_deg(angular),rad_to_deg(motion.arm.offset.x),rad_to_deg(motion.wrist.offset.x)])
    var r:={"peak":peak,"hand_at_peak":hand_at_peak,"settle":settle,"maximum":maximum,
        "height":height,"angle":peak_angular}
    rig.free()
    return r


func check_impulse(heavy:bool,hold:float,established:=false) -> void:
    var rig:=Rig.new()
    var m:=rig.motion
    m.held=hold
    m.focused=1.
    m.random.seed=613
    if established:
        m.heavy=heavy
        for i in 30:m.tick(1./60.,hold,1.,.0,Vector2.ZERO,.0,.0)
    m.impulse(heavy)
    var b:=m.body
    var ratio:=hold*(1.-b.pressure_shift)/(1.+hold)
    var pin:=(b.right+m.load_bias).lerp(b.left,ratio)
    var reach:=(b.main_reach+m.load_bias).lerp(b.off_reach,ratio)
    var elbow:=m.elbow.velocity*m.elbow_mass()
    # Evaluate the instantaneous impulse before the shoulder applies a
    # restoring force. All angular momenta refer to the same origin.
    var angular:=b.momentum(m.wrist.velocity)+m.arm.velocity*m.arm_inertia()
    angular+=(pin-reach).cross(elbow)
    check((m.travel.velocity*b.mass+elbow-b.impulse).length()<.00002,"Linear impulse shared by arms")
    check((angular-b.recoil_torque).length()<.00002,"Angular impulse includes forearms and slide")
    var palm:=m.travel.velocity+m.wrist.velocity.cross(pin)-b.centre_rate()
    var joint:=m.elbow.velocity+m.arm.velocity.cross(reach)
    check(palm.distance_to(joint)<.00002,"No instantaneous slip at the pressure centre")
    # During recovery the two springs act at separate points. Transport
    # their opposite torques from each elbow to the moving centre of mass.
    var residual:=.0
    var off_peak:=.0
    var force_error:=.0
    for i in 72:
        var displacement:=m.travel.offset-m.elbow.offset
        m.tick(1./720.,hold,1.,.0,Vector2.ZERO,.0,.0)
        var torque:=b.moment+b.arm_moment
        torque+=(displacement+b.main_reach-b.right).cross(b.main_force)
        torque+=(displacement+b.off_reach-b.left).cross(b.off_force)
        residual=maxf(residual,torque.length())
        off_peak=maxf(off_peak,b.off_force.length())
        force_error=maxf(force_error,b.reaction.distance_to(b.main_force+b.off_force))
    check(residual<.0002,"Grip forces and rotary couples balance through the stroke")
    check(force_error<.0001 and (off_peak>1. if hold>.0 else off_peak==.0),
        "Support transfers load only while holding the frame")
    rig.free()


func check_grip_change(heavy:bool) -> void:
    var rig:=Rig.new()
    var m:=rig.motion
    var b:=m.body
    m.random.seed=151
    m.impulse(heavy)
    m.tick(.008,.0,.63,.0,Vector2.ZERO,.0,.0)
    # Catch the moving frame with a stationary hand. Its mass joins with
    # zero momentum while the pistol slide is still in motion.
    m.arm.velocity=Vector3.ZERO
    m.elbow.velocity=Vector3.ZERO
    var origin:=m.travel.offset+b.translation()
    var centre:=m.travel.offset+b.centre
    var linear:=m.travel.velocity*b.mass
    var angular:=b.spin
    m.held=1.
    m._load()
    var delta:=m.travel.offset+b.centre-centre
    check(linear.distance_to(m.travel.velocity*b.mass)<.00002,"Catch conserves linear momentum")
    check(angular.distance_to(b.momentum(m.wrist.velocity)+delta.cross(linear))<.00002,
        "Catch conserves angular momentum about the previous centre")
    check(origin.distance_to(m.travel.offset+b.translation())<.000001,"Grip change preserves position")
    var speed:=m.travel.velocity-b.centre_rate()
    var rate:=m.wrist.velocity
    m.held=.0
    m._load()
    check(rate.distance_to(m.wrist.velocity)<.00002 and
        speed.distance_to(m.travel.velocity-b.centre_rate()+rate.cross(delta))<.00002,
        "Releasing the supporting hand preserves the local frame velocity")
    rig.free()


func burst(key:int,brace_after:int,hz:int) -> Dictionary:
    # Measure lateral motion of the *bore* at 10 m. Eight 60 Hz ticks
    # between shots and a 50 ms trigger hold are exact at both rates.
    var m:=Recoil.new()
    m.random.seed=key
    m.gait_driven=true
    var dt:=1./hz
    var hold:=1. if brace_after==0 else .0
    var side:=PackedFloat32Array()
    var early:=.0
    var late:=.0
    var deviation:=.0
    var peak:=.0
    var roll:=.0
    for i in hz/2:m.tick(dt,hold,.0,.0,Vector2.ZERO,.0,.0)
    for i in 12:
        var bore:=-m.direction.z
        deviation=maxf(deviation,bore.angle_to(m.shot()))
        var x:=-10.*bore.x/bore.z
        side.append(x)
        if i==1 or i==2:early+=x*x*.5
        if i>=8:late+=x*x*.25
        m.impulse(false)
        for t in roundi(hz*8./60.):
            if brace_after>=0 and i+1>=brace_after:hold=move_toward(hold,1.,dt*6.)
            m.pull=1. if t<roundi(hz*.05) else .0
            m.tick(dt,hold,.0,.0,Vector2.ZERO,.0,.0)
            peak=maxf(peak,m.wrist.offset.length())
            roll=maxf(roll,absf(m.wrist.offset.z))
    for i in hz:m.tick(dt,hold,.0,.0,Vector2.ZERO,.0,.0)
    check(deviation<=Recoil.BORE_DEVIATION+.00001,"Spread follows the moving bore")
    check(m.direction.z.angle_to(Vector3.BACK)<.02 and peak<.74,"Bounded burst and recovery")
    return {"side":side,"early":early,"late":late,"peak":peak,"roll":roll}


func check_bursts() -> void:
    var early:=.0
    var late:=Vector3.ZERO
    for k in SAMPLES:
        var key:=203+7919*k
        var solo:=burst(key,-1,60)
        var pair:=burst(key,0,60)
        var caught:=burst(key,6,60)
        var fine:=burst(key,-1,240)
        var low:=.0
        var high:=.0
        var error:=.0
        for i in solo.side.size():
            low=minf(low,solo.side[i])
            high=maxf(high,solo.side[i])
            error=maxf(error,absf(solo.side[i]-fine.side[i]))
        check(error<.025,"Bore track remains consistent at 60 and 240 Hz")
        check(low<-1. and high>1.,"One-handed burst can yaw both ways")
        check(solo.peak>pair.peak*1.5 and solo.roll>pair.roll*2.,"Second hand arrests twist")
        early+=solo.early
        late+=Vector3(solo.late,pair.late,caught.late)
    early=sqrt(early/SAMPLES)
    for i in 3:late[i]=sqrt(late[i]/SAMPLES)
    check(late.x>early*1.4,"Lateral error builds during repeated rapid pulls")
    check(late.x>late.y*2. and late.x>late.z*2.,"Bracing during a burst restores control")
    print("Bore lateral RMS at 10 m, early solo %.3f m, late solo/pair/catch %.3f/%.3f/%.3f m"%[
        early,late.x,late.y,late.z])


func sweep(rate:float,hz:int) -> Vector3:
    var m:=Recoil.new()
    m.random.seed=203
    m.gait_driven=true
    for i in roundi(hz*.15):m.tick(1./hz,.0,.0,.0,Vector2(rate/hz,.0),.0,.0)
    m.impulse(false)
    return Vector3(m.shift.x,m.direction.z.x,m.wrist.velocity.y)


func check_moving_release(heavy:bool) -> void:
    # Exercise the solver past a magazine's capacity. Alternate a gradual
    # release with an abrupt loss of contact while turning and walking.
    var m:=Recoil.new()
    m.heavy=heavy
    m.gait_driven=true
    m.random.seed=315712
    var dt:=1./120.
    var interval:=40 if heavy else 14
    var hold:=1.
    var stable:=true
    var free_force:=.0
    for i in 960:
        var t:=i*dt
        var target:=1. if i%120<60 else .0
        hold=move_toward(hold,target,dt*11.) if i%240<120 else target
        m.balance=Vector3(sin(1.63*t),.0,-cos(1.63*t))
        var turn:=Vector2(2.5*sin(4.2*t),1.7*cos(1.95*t))*dt
        m.pull=1. if i%interval<6 else .0
        m.tick(dt,hold,.0,1.,turn,t*9.63,.0)
        if i%interval==0:
            m.shot()
            m.impulse(heavy)
        if hold==.0:free_force=maxf(free_force,m.body.off_force.length())
        stable=stable and m.shift.is_finite() and absf(m.direction.determinant()-1.)<.00002
        stable=stable and m.wrist.offset.length()<.8 and m.travel.offset.length()<.3
    check(stable and free_force==.0,"Sustained fire stays bounded and releases the off hand")
    m.pull=.0
    m.balance=Vector3.ZERO
    for i in 180:m.tick(dt,.0,.0,.0,Vector2.ZERO,.0,.0)
    check(m.wrist.offset.length()<.002 and m.travel.offset.length()<.001,
        "Carrier settles after moving grip changes")


func _initialize() -> void:
    check_bursts()
    for hz in [60,240]:
        var right:=sweep(-1.8,hz)
        var left:=sweep(1.8,hz)
        check(right.x<-.04 and left.x>.04 and right.y>.04 and left.y<-.04,
            "Hands lag horizontal sweeps in both directions")
        check(absf(right.z-left.z)>.25,"Sweep changes the wrist load at discharge")
    for slot:int in [0,2]:
        check_moving_release(slot==2)
        check_grip_change(slot==2)
        for hold:float in [.0,.4,1.]:check_impulse(slot==2,hold)
        check_impulse(slot==2,1.,true)
        for ads in [false,true]:
            var solo:=Vector3.ZERO
            for paired in [false,true]:
                var total:=Vector3.ZERO
                var time:=Vector3.ZERO
                for k in SAMPLES:
                    var key:=183+3571*k
                    var r:=trace(slot,paired,ads,key,60,k==0 and OS.get_cmdline_user_args().has("--trace"))
                    total+=r.peak
                    time+=Vector3(r.maximum,r.settle,r.angle)
                    check(absf(r.height)<.016 and r.settle<.65,"Settles within 650 ms")
                    check(r.maximum>0. and r.maximum<.141,"Single impulse responds promptly")
                    if slot==0 and paired and ads:
                        check(r.peak.x>.075 and r.peak.x<.14,"Front sight climbs in braced ADS")
                        check(r.hand_at_peak>.032 and r.peak.y<.09,"Knuckles rise with the sight")
                        check(r.maximum>=.03 and r.maximum<=.075 and r.settle<=.26,"ADS recoil and recovery")
                    if k==0:
                        var other:=trace(slot,paired,ads,key,240)
                        check((r.peak-other.peak).length()<.017,"Timing stability at 60 and 240 Hz")
                total/=SAMPLES
                time/=SAMPLES
                print("%s %s %s | front %.3f H hand %.3f H side %.3f W peak %.1f ms settles %.1f ms angle %.2f°"%[
                    "Pistol" if slot==0 else "Wheel","ADS" if ads else "hip","pair" if paired else "solo",
                    total.x,total.y,total.z,time.x*1000.,time.y*1000.,rad_to_deg(time.z)])
                if not paired:
                    solo=total
                else:
                    check(solo.x>total.x*1.12,"Second hand reduces visible climb")
    print("Handling: %d passed, %d failed"%[trials-rejected,rejected])
    quit(1 if rejected else 0)

