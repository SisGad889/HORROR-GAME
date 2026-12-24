extends SceneTree
## Deterministic system tests of contact loss, inertia, obstruction, player
## controls and attacks. Every case gets a fresh copy of the playable scene.
const SCENE = preload("res://Main.tscn")
var failed:=0
var checks:=0
var lab
var p
var h

func check(passed: bool, label: String) -> void:
    checks+=1
    if not passed: failed+=1
    print(("PASS " if passed else "FAIL ")+label)


func fresh() -> void:
    if is_instance_valid(lab):
        lab.free()
    lab=SCENE.instantiate()
    root.add_child(lab)
    p=lab.get_node("Player")
    h=lab.get_node("Hunter")


func ticks(n: int) -> void:
    for _i in n:
        await physics_frame


func barrier(z: float) -> StaticBody3D:
    var wall:=StaticBody3D.new()
    var plane:=CollisionShape3D.new()
    var shape:=BoxShape3D.new()
    shape.size=Vector3(3.91,3.,.13)
    plane.shape=shape
    wall.add_child(plane)
    wall.position=Vector3(0,1.48,z)
    lab.add_child(wall)
    return wall


func loss_and_stop() -> void:
    fresh()
    await ticks(5)
    var pipe=lab.get_node("Corridor/Collision/Pipe/Shape")
    var hook=h.contacts.arms[4]
    check(hook.planted() and hook.hold.pipe,"Left claw actually holds the long pipe")
    var losses: int=hook.losses
    pipe.disabled=true
    await ticks(2)
    check(hook.losses>losses and not hook.planted(),"Removing the Jolt shape breaks the hold")
    await ticks(46)
    check(hook.hold!=null and not hook.hold.pipe,"Seeks the wall after losing its pipe")
    pipe.disabled=false
    await ticks(83)
    check(hook.pipe_grabs>=2,"Reacquired pipe %d times"%hook.pipe_grabs)
    var velocity: float=h.motor.velocity.length()
    var start: Vector3=h.position
    h.contacts.blocked=63
    await ticks(3)
    var coast_speed: float=h.motor.velocity.length()
    check(h.contacts.valid_count==0 and h.motor.motor_force.is_zero_approx() and h.motor.thrust<.001,"No hand force with all six grasps disabled")
    check(coast_speed>.25 and coast_speed<velocity and h.position.z>start.z,"Inertial coast %.3f -> %.3f m/s"%[velocity,coast_speed])
    await ticks(127)
    var drift: float=h.position.distance_to(start)
    check(h.motor.velocity.length()<.042 and drift<1.,"Belly friction dissipates motion in %.3f m"%drift)
    h.contacts.blocked=0
    var rest: Vector3=h.position
    await ticks(85)
    check(h.contacts.valid_count>=2 and h.position.z>rest.z+.61 and h.contacts.resettled>=5,"Regained supports and advanced %.2f m"%(h.position.z-rest.z))
    h.stop=true
    await ticks(78)
    rest=h.position
    var placements:=0
    for a in h.contacts.arms: placements+=a.placements
    await ticks(100)
    for a in h.contacts.arms: placements-=a.placements
    check(h.motor.velocity.length()<.02 and rest.distance_to(h.position)<.004 and placements==0,"Stop settled, drift %.4f mm, %d extra steps"%[rest.distance_to(h.position)*1000.,-placements])
    # The faster rush can leave the hunter within biting distance here.
    # Withdraw the target before asking for full pursuit speed.
    p.test_input=Vector2.DOWN
    await ticks(44)
    p.test_input=Vector2.ZERO
    check(h.motor.velocity.length()<.02 and rest.distance_to(h.position)<.004,"Halt holds when the target backs away")
    h.stop=false
    await ticks(39)
    check(h.motor.velocity.length()>.75 and h.position.distance_to(rest)>.212,"Motion resumes after explicit stop")


func collision() -> void:
    fresh()
    await ticks(12)
    var wall:=barrier(-5.3)
    await ticks(185)
    var where: float=h.position.z
    var travel: float=h.motor.velocity.z
    var cranium=h.get_node("Cranium")
    var mandible=h.get_node("Mandible")
    var forward: float=maxf(cranium.global_position.z+cranium.shape.radius,mandible.global_position.z+mandible.shape.radius)
    check(h.motor.collisions>0 and where< -6.21 and travel<.03 and forward< -5.34,"Compound hull stopped by a cross-wall, z=%.3f, front=%.3f, contacts=%d"%[where,forward,h.motor.collisions])
    check(h.tissue.volume_ratio>.91 and h.tissue.min_ratio>.12,"Tissue remained stable against barrier")
    wall.free()
    await ticks(103)
    check(h.position.z>where+.82,"Unblocked body resumes pursuit")


func controls() -> void:
    fresh()
    h.stop=true
    await ticks(4)
    var binding_ok:=true
    for pair in [["left",KEY_A],["right",KEY_D],["forward",KEY_W],["back",KEY_S]]:
        var events:=InputMap.action_get_events(pair[0])
        if events.is_empty() or events[0].physical_keycode!=pair[1]:
            binding_ok=false
    check(binding_ok,"WASD physical bindings")
    p.test_input=Vector2.RIGHT
    await ticks(76)
    check(p.position.x>1.49 and p.position.x<1.58,"Player capsule stops against wall x=%.3f"%p.position.x)
    p.test_input=Vector2.LEFT
    await ticks(24)
    p.test_input=Vector2.UP
    await ticks(24)
    check(p.position.z<-.71 and p.position.x<1.03,"Walk and strafe")
    p.test_input=Vector2.DOWN
    await ticks(34)
    check(p.position.z>-.04,"Backpedal")
    var event:=InputEventKey.new()
    event.pressed=true
    event.physical_keycode=KEY_F
    p.mouse_control=true
    p._unhandled_input(event)
    var off: bool=not p.light.visible and not p.lamp_on
    p._unhandled_input(event)
    p.mouse_control=false
    check(off and p.lamp_on and p.light.visible,"Flashlight off/on")
    var debug=lab.get_node("Hunter/Diagnostics")
    var state: bool=not debug.supports and not debug.volumes
    for key in [KEY_F3,KEY_F4]:
        event.physical_keycode=key
        debug._unhandled_key_input(event)
    check(state and debug.supports and debug.volumes,"Debug layers start off, F3 and F4 toggle independently")


func attacks() -> void:
    fresh()
    await ticks(2)
    var b=h.behavior
    h.reset_at(Transform3D(Basis.IDENTITY,Vector3(0,0,-2.62)))
    await ticks(8)
    p.test_input=Vector2.RIGHT
    await ticks(29)
    p.test_input=Vector2.ZERO
    await ticks(16)
    check(b.attempts==1 and b.hits==0 and p.impact_count==0,"Stepping out of reach dodges a committed strike")
    p.position=Vector3.ZERO
    p.velocity=Vector3.ZERO
    h.reset_at(Transform3D(Basis.IDENTITY,Vector3(0,0,-2.62)))
    await ticks(12)
    var wall:=barrier(-.52)
    await ticks(46)
    check(b.attempts==2 and b.hits==0 and not b.visible_player,"Barrier interrupts windup, zero through-wall hits")
    wall.free()
    fresh()
    b=h.behavior
    var mucus=h.saliva
    var moving:=false
    var movement_at_impact:=.0
    var distance:=INF
    var gape:=.0
    var closed:=.0
    var previous_blinks:=0
    var intervals:=PackedInt32Array()
    var low:=1.
    var high:=-1.
    var hits:=0
    var recoil:=.0
    for i in 762:
        await physics_frame
        if b.strike==1 and h.motor.velocity.length()>.3:
            moving=true
        if b.hits>hits:
            hits=b.hits
            distance=minf(distance,b.closing_distance)
            movement_at_impact=maxf(movement_at_impact,h.motor.velocity.length())
        if b.blinks>previous_blinks:
            intervals.append(i)
            previous_blinks=b.blinks
        low=minf(low,b.breath)
        high=maxf(high,b.breath)
        recoil=maxf(recoil,p.jolt)
        gape=maxf(gape,b.jaw_angle)
        closed=minf(closed,b.jaw_angle)
    check(moving and hits>0 and movement_at_impact>.02,"Strike during pursuit, %.3f m/s on contact"%movement_at_impact)
    check(hits==p.impact_count and hits<=b.attempts and distance<.512 and recoil>.045,"One impulse per successful bite, %d/%d, closest %.3f m"%[hits,b.attempts,distance])
    check(gape>.22 and closed<-.19 and intervals.size()>=2 and high-low>1.91,"Jaw range %.3f..%.3f, blink ticks %s, breathing range %.2f"%[closed,gape,intervals,high-low])
    check(mucus.breaks>=5 and mucus.drips>=14 and mucus.landings>10 and mucus.landings<=mucus.drips,"Saliva breaks %d, drops %d, impacts %d"%[mucus.breaks,mucus.drips,mucus.landings])
    fresh()
    h.stop=true
    p.enabled=false
    p.position=Vector3(1.25,0,-5.7)
    await ticks(50)
    var look_right: float=h.behavior.skull_angles.y
    var eye_right: float=h.behavior.eye_angles[0].y
    p.position.x=-1.25
    await ticks(56)
    check(look_right>.14 and h.behavior.skull_angles.y<-.14 and h.behavior.eye_angles[0].y<eye_right-.12,"Head and left eye follow a change of side")


func _initialize() -> void:
    await process_frame
    if OS.get_cmdline_user_args().has("--prove-failure"):
        check(false,"Intentional negative control")
    else:
        await controls()
        await loss_and_stop()
        await collision()
        await attacks()
    if is_instance_valid(lab): lab.free()
    print("SCENARIOS checks=%d failures=%d"%[checks,failed])
    quit(1 if failed>0 else 0)
