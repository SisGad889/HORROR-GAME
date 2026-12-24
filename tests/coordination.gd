extends "res://tests/assault.gd"
## Arrange opportunities, never animate a joint from the test.
## --shot=volley|leap|single|left|abort|retch selects a single take.

var L
var hammer
var collisions:=0
var valid_surface:=true
var movable:=false
var speed_at_contact:=.0
var struck_piece:CollisionShape3D
var contact_pose:Transform3D
var heard:=PackedFloat32Array()
var speeds:=PackedFloat32Array()


func _slammed(index:int,point:Vector3,n:Vector3,v:Vector3,rid:RID) -> void:
    collisions+=1
    movable=h.debris and h.debris.registers.has(rid)
    speed_at_contact=v.length()
    if movable:
        # The rigid pallet is destroyed when its nails break. Its slats
        # retain their own collider and transform across the split.
        var body:RigidBody3D=h.debris.registers[rid]
        var best:=INF
        for c in body.members:
            var offset:float=c.global_position.distance_squared_to(point)
            if offset<best:
                best=offset
                struck_piece=c
        contact_pose=struck_piece.global_transform
    var ray=h.contacts._cast(point+n*.12,point-n*.12,h.contacts.GROUND if movable else h.contacts.WORLD)
    if not ray or ray.rid!=rid or ray.position.distance_to(point)>.004:
        valid_surface=false
    if index<0 or index>1 or not v.is_finite() or v.dot(n)>=-.1:
        valid_surface=false


func _heard(seconds:float) -> void:
    heard.append(seconds)
    speeds.append(h.motor.velocity.length())


func stage_case(which:String) -> void:
    fresh(5.58 if which=="leap" else 4.93)
    L=h.layers
    L.enabled=true
    L.bite_during_slam=1. if which=="single" else .0
    L.paw_during_bites=1.
    L.scream_during_bites=1.
    L.scream_during_strike=1. if which=="single" else .0
    L.scream_on_leap=1.
    L.air_bites_on_leap=1.
    L.snap_during_strike=.0
    L.retch_on_effort=1. if which=="retch" else .0
    f.double_chance=1.
    f.next_spit=19.
    f.next_burst=19.
    f.next_roar=19.
    heard.clear()
    speeds.clear()
    collisions=0
    valid_surface=true
    movable=false
    speed_at_contact=.0
    struck_piece=null
    f.roared.connect(_heard)
    hammer=a.hammer
    hammer.probability=1.
    hammer.slammed.connect(_slammed)
    match which:
        "volley":
            rush.fourth_bite_chance=1.
            rush.next_rush=.711
        "leap":
            a.next_jump=1.041
        _:
            a.next_grab=3.46 if which=="retch" else .644
            a.last_hand=1 if which=="left" else 0
            a.random.seed=5197 if which=="left" else 86
    p.camera.fov=61.
    p.camera.rotation.x=-.106


func run_case(which:String) -> void:
    stage_case(which)
    var airborne:=0
    var overlap:=0
    var simultaneous:=0
    var start:=0
    var contact:=0
    var locked:=0
    var step_count:=0
    var close:=0
    var interrupts:=0
    var previous:=Vector3.INF
    var last_jaw:=.0
    var jump:=.0
    var heights:=Vector2(INF,-INF)
    var fall_speed:=.0
    var gasp:=0
    var clicks:=0
    var roll:=.0
    var fastest:=.0
    var moving:=.0
    var current:=0
    var jaw_conflicts:=0
    var last_impact:=Vector3.ZERO
    var moved:=.0
    var last_hold
    var later_load:=0
    var sprayed:=PackedInt32Array([0,0])
    var drops:=0
    var frame_count:=344 if which=="retch" else 238
    for i in frame_count:
        await physics_frame
        if i>11 and i<frame_count-32:
            p.test_input=Vector2.DOWN*(.551 if which=="retch" else .728)
        else:p.test_input=Vector2.ZERO
        var vocal:bool=f.roar_strength>.063
        var effort:bool=a.reaching or h.motor.in_flight
        if f.voice.stage==f.voice.Stage.GASP and f.roar_strength==.0:gasp+=1
        if vocal:
            if effort:overlap+=1
            if h.motor.in_flight:airborne+=1
            sprayed[int(f.voice.second)]+=h.saliva.sprayed-drops
        drops=h.saliva.sprayed
        if last_jaw>.0 and b.jaw_angle<=.0:close+=1
        if b.clacks>clicks:
            clicks=b.clacks
            if vocal:interrupts+=1
        last_jaw=b.jaw_angle
        if previous.is_finite():jump=maxf(jump,previous.distance_to(b.mouth))
        if i>1:previous=b.mouth
        if effort:
            if not start:start=i
            if b.strike!=0 or rush.active() or f.owns_mouth():simultaneous+=1
            fastest=maxf(fastest,h.motor.velocity.length())
        if a.reaching:
            var y:float=a.reaching.points[-1].y
            heights=Vector2(minf(heights.x,y),maxf(heights.y,y))
            if hammer.falling:
                step_count+=1
                fall_speed=maxf(fall_speed,hammer.approach_speed)
                if which=="abort":
                    h.contacts.blocked|=1<<a.last_hand
        if collisions and not contact:
            contact=i
            last_impact=h.contacts.arms[a.last_hand].wrist
        if contact and i-contact<77 and movable:
            var arm=h.contacts.arms[a.last_hand]
            if is_instance_valid(struck_piece):
                moved=maxf(moved,struck_piece.global_position.distance_to(contact_pose.origin))
            if arm.planted() and arm.load>.01 and arm.hold==last_hold and arm.wrist.distance_to(arm.hold.wrist)<.00015:
                later_load+=1
            last_hold=arm.hold
        if contact and i-contact<27:
            var arm=h.contacts.arms[a.last_hand]
            if arm.planted() and arm.load>.01 and arm.wrist.distance_to(last_impact)<.00015:locked+=1
            roll=maxf(roll,absf(h.motor.trunk.basis.get_euler().z))
            moving+=h.motor.velocity.length()/60.
        if f.state==f.Reflex.SPIT and b.jaw_angle>.17:current+=1
        if f.owns_mouth() and (b.strike!=b.Strike.WATCH or rush.active() or vocal):
            jaw_conflicts+=1
    print("COMBO ",which," start ",start," overlap ",overlap," concurrent ",simultaneous," contact ",contact," jaw step ",jump," spray ",sprayed," clacks ",clicks," roars ",heard)
    check(jump<.241 and h.pose.frames[0].is_finite(),"Continuous jaw and valid rig in "+which)
    if which=="abort":
        check(hammer.falls==1 and step_count>0 and hammer.impacts==0 and collisions==0 and not a.reaching,"Interrupted drop has no phantom hit")
        return
    if which!="leap":
        check(collisions==1 and valid_surface and hammer.impacts==1 and a.swipes==1 and a.grabs==1,"Exactly one measured palm collision, "+which)
        # A glancing impact with a pallet edge has a large tangential
        # component. Check its actual incoming speed, impulse and recovery.
        var speed:float=speed_at_contact if movable else hammer.hit_speed
        check(heights.y>1.65 and heights.y-heights.x>1.29 and step_count>=6 and step_count<20 and speed>7.5,"Apex %.2f m, descent %d ticks, impact %.2f m/s"%[heights.y,step_count,speed])
        if movable:
            check(h.debris.walloped==1 and hammer.hit_speed>.8 and moved>.004 and later_load>=5 and moving>.35 and roll>.077,
                "Freight travel %.2f m, normal approach %.2f m/s, recovered load %d ticks, advanced %.2f m"%[moved,hammer.hit_speed,later_load,moving])
        else:
            check(locked>=5 and moving>.35 and roll>.077,"Load on a stationary palm %d ticks, roll %.1f deg, advanced %.2f m"%[locked,rad_to_deg(roll),moving])
    if which in ["volley","single","leap"]:
        check(heard.size()==2 and heard[0]<heard[1] and speeds[0]>.37 and speeds[1]>.37 and gasp>=9 and gasp<=15 and f.voice.pairs==1,"Two cries in pursuit separated by %d ticks of inhalation"%gasp)
        check(overlap>=4 and sprayed[0]>11 and sprayed[1]>36 and f.roars==2,"Effort during exhalation and spray on both calls")
    match which:
        "volley":
            check(simultaneous>15 and L.paired_paws==1 and rush.volleys==1 and rush.closures==4 and clicks==4 and interrupts>0,"Only one swat in four snapping bites with a double cry")
        "single":
            check(simultaneous>6 and b.attempts==1 and b.hits==0 and clicks==1 and b.strike==0,"Aimed bite over a slam closes once, cannot hit across a gap")
        "leap":
            check(a.lunges==1 and a.landings==1 and airborne>5 and f.attempts>=1 and clicks>0,"Two hands launched, jaw snapped and voice continued in flight")
        "left":
            check(a.last_hand==0 and hammer.hit_normal.y>.99,"Left palm found the floor under the long pipe")
        "retch":
            check(simultaneous>9 and current>20 and f.spits==1 and jaw_conflicts==0 and heard.is_empty(),"Retch retains control of the mouth through a slap, %d ticks, %d conflicts"%[current,jaw_conflicts])


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    for arg in args:
        if arg.begins_with("--shot="):shot=arg.trim_prefix("--shot=")
    for which in ["single","left","volley","leap","abort","retch"]:
        if shot=="" or shot==which:await run_case(which)
    print("COORDINATION checks=%d failures=%d"%[checks,failed])
    if checks==0:
        quit(1)
        return
    if args.has("--audio-test"):
        lab.get_node("Acoustics").silence()
        h.set_physics_process(false)
        for i in 10:await physics_frame
    lab.free()
    quit(0 if not failed else 1)
