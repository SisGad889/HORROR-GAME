extends SceneTree
## Exercise real movement, acceleration, grounding, both grips and ADS
## together. All measurements use the rendered weapon's rigid transform.
const LAB=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
var good:=0
var bad:=0
var length_error:=.0
var hand_gap:=.0
var rig:Rig
var p:CharacterBody3D
var lab:Node
var roll_peak:=.0
var samples:=0


func check(ok:bool,label:String) -> void:
    if ok:
        good+=1
    else:
        bad+=1
        print("FAIL ",label)


func tick(count:=1) -> void:
    for i in count:
        await physics_frame
        var hand:=rig.arms
        if hand.active<0:continue
        samples+=1
        var gun:=hand.models[hand.active]
        var error:float=gun.basis.get_scale().distance_to(Vector3.ONE)
        for limb in [hand.primary,hand.assisting]:
            error=maxf(error,absf(limb.wrist.distance_to(limb.elbow)-hand.FOREARM))
            error=maxf(error,absf(limb.shoulder.distance_to(limb.elbow)-hand.UPPER))
        length_error=maxf(length_error,error)
        if hand.handshake>.999:
            hand_gap=maxf(hand_gap,hand.assisting.wrist.distance_to(gun.transform*hand.hold[28].origin))
        roll_peak=maxf(roll_peak,absf(p.camera.rotation.z))


func present(title:String) -> float:
    rig.sight(true)
    var lo:=-1
    var upper:=-1
    var full:=-1
    var frames:=PackedFloat32Array()
    for i in range(1,34):
        await tick()
        var gun:=rig.arms.models[0]
        var point:Vector3=gun.transform*Vector3(.0,Rig.SIGHTS[0],.0)
        var height:=.5+.5*point.y/(point.z*tan(deg_to_rad(p.camera.fov)*.5))
        frames.append(snappedf(height,.001))
        if rig.aim>=.1 and lo<0:lo=i
        if rig.aim>=.9 and upper<0:upper=i
        if rig.aim==1. and full<0:full=i
    var time:=(upper-lo)/60.
    print("Presentation ",title," t10-90 %.3f, settles %.3f s "%[time,full/60.],frames)
    check(lo>0 and upper>lo+3 and time<=.241 and full>0 and full<=22,"Fast, continuous presentation "+title)
    check(absf(frames[-1]-.5)<.136,"Sight in field of view "+title)
    rig.sight(false)
    return time


func lap(fast:bool,paired:bool) -> Dictionary:
    p.test_input=Vector2.ZERO
    p.test_sprint=false
    p.position=Vector3(.0,.002,5.25)
    p.velocity=Vector3.ZERO
    rig.brace(paired)
    await tick(58)
    var start:int=p.feet.count
    p.test_input=Vector2.UP
    p.test_sprint=fast
    var heights:=PackedFloat32Array()
    var swings:=PackedFloat32Array()
    var force:=PackedFloat32Array()
    var contacts:=PackedVector3Array()
    var contact:=start
    var deviations:=PackedFloat32Array()
    var previous:=.0
    var n:=167 if not fast else 132
    for i in n:
        await tick()
        var gun:=rig.arms.models[0]
        var pitch:=gun.rotation.x
        var foot:int=p.feet.count
        if foot>contact:
            force.append(p.feet.weight)
            contacts.append(p.feet.contact)
            contact=foot
        if i>=30:
            heights.append(gun.position.y)
            swings.append(pitch)
            deviations.append(absf(pitch-previous))
        previous=pitch
    var speed:=p.get_real_velocity().length()
    var height:=heights.size()
    var spread:=heights[0]
    var top:=spread
    var lower:=swings[0]
    var upper:=lower
    var max_step:=.0
    var min_force:=1e6
    var max_force:=.0
    var gaps:=PackedFloat32Array()
    for i in height:
        top=maxf(top,heights[i])
        spread=minf(spread,heights[i])
        upper=maxf(upper,swings[i])
        lower=minf(lower,swings[i])
        max_step=maxf(max_step,deviations[i])
    for i in force.size():
        max_force=maxf(force[i],max_force)
        min_force=minf(force[i],min_force)
        if i>0:gaps.append(snappedf(contacts[i-1].z-contacts[i].z,.001))
    var label:=("run" if fast else "walk")+(" 2H" if paired else " 1H")
    print("%s %.3f m/s; vertical range %.3f m; pitch %.2f deg; peak delta %.2f deg"%[
        label,speed,top-spread,rad_to_deg(upper-lower),rad_to_deg(max_step)],"  steps ",gaps)
    check(speed>3.9 if fast else speed>2.42 and speed<2.8,"Actual travel "+label)
    check(force.size()>=5 and max_force-min_force>.085,"Varied step loads "+label)
    check(top-spread>.016 and max_step<.129,"Bounded carried movement "+label)
    var raise:=await present(label)
    p.test_input=Vector2.ZERO
    p.test_sprint=false
    await tick(48)
    var count:int=p.feet.count
    await tick(22)
    check(p.feet.count==count and rig.stride.position.length()<.001,"No ghost step or drift "+label)
    return {"span":upper-lower,"raise":raise,"height":top-spread}


func _initialize() -> void:
    await process_frame
    lab=LAB.instantiate()
    root.add_child(lab)
    var h:=lab.get_node("Hunter")
    h.set_physics_process(false)
    p=lab.get_node("Player")
    rig=lab.get_node("Weapons")
    rig.reseed(67236)
    await tick(72)
    check(InputMap.has_action("sprint"),"Shift binding")
    var ready:=await present("planted")
    for paired in [false,true]:
        var walk:=await lap(false,paired)
        var run:=await lap(true,paired)
        check(run.span>walk.span*1.1 and run.height>walk.height*1.035,"Higher energy of sprint")
        check(ready<walk.raise and ready<run.raise,"Longer lift from low carriage")
    p.position=Vector3(.0,.005,.0)
    var permit:=true
    for i in 160:
        p.test_input=Vector2.RIGHT if i<68 else Vector2.LEFT
        p.test_sprint=true
        rig.sight(i%20<9)
        var prev:=rig.aim
        await tick()
        permit=permit and absf(rig.aim-prev)<.254
        if i==42:
            var count:int=p.feet.count
            await tick(28)
            check(count==p.feet.count and p.feet.run<.031,"Hard wall stops the stride")
    check(permit,"Rapidly changing ADS preserves velocity")
    check(length_error<.00002 and hand_gap<.001,"Length and support contacts")
    check(roll_peak<.19,"Camera remains controllable")
    print("Footwork %d/%d, frames %d, max scale or bone error %.7f, offhand %.3f mm, roll %.1f deg"%[
        good,good+bad,samples,length_error,hand_gap*1000.,rad_to_deg(roll_peak)])
    lab.free()
    quit(1 if bad else 0)

