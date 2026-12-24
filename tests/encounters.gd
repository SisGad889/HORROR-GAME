extends "res://tests/capture.gd"
## Vary *decisions* and the real player's route. Replay via --first=N --cases=1.
var failed:=0
var sessions:=0
var swings:=0
var slams:=0
var paired:=0
var doubles:=0
var catches:=0
var bumps:=0
var replies:=0
var peak_delta:=.0
var peak_step:=.0
var fastest_turn:=.0
var invalid_hit:=false
var last_bump:=-1.
var minimum_speed:=INF
var current_actor

func _bumped(where:Vector3,n:Vector3,_speed:float) -> void:
    var ray=current_actor.contacts._cast(where+n*.046,where-n*.062)
    # At a convex edge the sphere normal bisects two faces. A ray returns
    # either face, so also check the contact position and the outward side.
    if not ray or ray.position.distance_to(where)>.009 or absf(n.y)>.69 or n.dot(ray.normal)<=.0:invalid_hit=true
    last_bump=current_actor.clock


func _route(id:int) -> void:
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    current_actor=h
    h.balance.bumped.connect(_bumped)
    var scenario:=id%6
    var encounter:=411071+id*919
    p.enabled=false
    guided_speed=.0
    var top:=.0
    var flip:=.0
    var low:=1.
    var high:=1.
    var worst:=.0
    var last:=Vector3.INF
    var tick_of_step:=0
    var before:=0
    var error:=""
    var peak:=.0
    var paired_before:=0
    last_bump=-1.
    invalid_hit=false
    var steps:=474
    match scenario:
        0,1:
            p.enabled=true
            p.position.z=-4.23 if scenario==1 else -.5
        2:
            p.position=Vector3(17.7,0.,7.5)
            h.reset_at(Transform3D(Basis.IDENTITY,Vector3(.0,.0,1.67)))
            steps=601
        3:
            h.reset_at(Transform3D(Basis(Vector3.UP,-PI/2.),Vector3(6.11,.0,7.5)))
            p.position=Vector3(0.,0.,-12.5)
            steps=649
        4:
            h.reset_at(Transform3D(Basis(Vector3.UP,PI/2.),Vector3(4.5,.0,7.5)))
            p.position=Vector3(19.,0.,7.5)
            steps=801
        5:
            p.enabled=true
            p.position=Vector3(.0,.0,-3.3)
    h.layers.choose_encounter(encounter)
    var last_tips:={}
    var volumes:=Vector2(INF,-INF)
    # Do not score a falling paw as a missed slam at the sampling cutoff.
    # Allow at most the remaining fall and contact interval to finish.
    for i in steps+36:
        if i>=steps and not h.assault.hammer.falling:break
        await physics_frame
        var now:=i/60.
        match scenario:
            0:
                drive(p,h,now+3.4)
            1:
                p.test_input=Vector2(.58*cos(now*3.1),.69+.19*sin(now*4.8))
            5:
                p.test_input=Vector2(.79*sin(now*2.7),lerpf(.147,.857,smoothstep(.53,2.1,now)))
        if i<2:continue
        if not h.global_transform.is_finite() or not h.motor.velocity.is_finite() or not h.tissue.center.is_finite():
            error="Nonfinite coordinates"
            break
        if h.contacts.valid_count==0 and not h.motor.motor_force.is_zero_approx():error="Force without support"
        if h.rush.volleys!=before:
            before=h.rush.volleys
            paired_before=h.layers.paired_paws
        if h.rush.active() and h.layers.paired_paws>paired_before+1:error="Multiple arms in one volley"
        if h.assault.hits>h.assault.swipes or h.assault.swipes>h.assault.grabs or h.assault.hammer.impacts>h.assault.hammer.falls:
            error="Multiple hits in one attack"
        for a in h.contacts.arms:
            if a.planted() and a.wrist.distance_to(a.last_lock)>.00015:error="Lost wrist purchase"
            if not a.wrist.is_finite() or not a.points[-1].is_finite():error="Nonfinite arm"
            for finger in a.fingers:
                if last_tips.has(finger):
                    var length:float=finger.tip.distance_to(last_tips[finger])
                    if length>top:
                        top=length
                        tick_of_step=i
                last_tips[finger]=finger.tip
        volumes.x=minf(volumes.x,h.tissue.volume_ratio)
        volumes.y=maxf(volumes.y,h.tissue.volume_ratio)
        low=minf(low,h.tissue.min_ratio)
        high=maxf(high,h.tissue.max_ratio)
        peak=maxf(peak,absf(h.balance.tilt))
        if last.is_finite():worst=maxf(worst,last.distance_to(h.behavior.mouth))
        last=h.behavior.mouth
        flip=maxf(flip,absf(h.motor.yaw_speed))
        if last_bump>0. and h.clock-last_bump<.29 and h.route.remaining>3.64:
            minimum_speed=minf(minimum_speed,h.motor.velocity.length())
    if invalid_hit:error="No corresponding Jolt surface at head impact"
    if (scenario==2 and h.position.x<4.2) or (scenario==3 and h.position.z>2.9) or (scenario==4 and h.position.x<12.1):
        error="Did not complete pursuit"
    if low<.15 or high>1.82 or volumes.x<.935 or volumes.y>1.064:error="Invalid soft-body volume"
    if top>.496 or worst>.378:error="Motion discontinuity"
    if h.balance.transfers<3:error="No staggering"
    print("%s Run %02d seed %d route %d at (%.2f %.2f) knocks %d catches %d swats %d/%d pairs %d double %d tilt %.1f mouth %.3f claw %.3f tick %d %s"%[
        "PASS" if error.is_empty() else "FAIL",id,encounter,scenario,h.position.x,h.position.z,h.balance.knocks,h.balance.catches,h.assault.hammer.impacts,h.assault.swipes,h.layers.paired_paws,h.frenzy.voice.pairs,rad_to_deg(peak),worst,top,tick_of_step,error])
    if not error.is_empty():failed+=1
    sessions+=1
    swings+=h.assault.swipes
    slams+=h.assault.hammer.impacts
    paired+=h.layers.paired_paws
    doubles+=h.frenzy.voice.pairs
    catches+=h.balance.catches
    bumps+=h.balance.knocks
    replies+=h.balance.transfers
    peak_delta=maxf(peak_delta,worst)
    peak_step=maxf(peak_step,top)
    fastest_turn=maxf(fastest_turn,flip)
    lab.free()


func _initialize() -> void:
    await process_frame
    var first:=0
    var count:=6
    for option in OS.get_cmdline_user_args():
        if option.begins_with("--first="):first=option.trim_prefix("--first=").to_int()
        if option.begins_with("--cases="):count=option.trim_prefix("--cases=").to_int()
    for i in range(first,first+count):await _route(i)
    if sessions!=count or not sessions:failed+=1
    if count>=6 and (bumps==0 or catches<3 or fastest_turn<.45 or not is_finite(minimum_speed) or minimum_speed<.19 or replies<count*3):
        failed+=1
        print("FAIL Incomplete corner response")
    if count>=6 and (swings<1 or paired<1 or doubles<1 or slams*2<=swings):
        failed+=1
        print("FAIL Incomplete layered attacks")
    print("ENCOUNTERS sessions=%d failures=%d slams=%d/%d paired=%d double=%d catches=%d knocks=%d min post-impact speed=%.3f jaw=%.3f tip=%.3f"%[sessions,failed,slams,swings,paired,doubles,catches,bumps,minimum_speed,peak_delta,peak_step])
    quit(1 if failed>0 else 0)
