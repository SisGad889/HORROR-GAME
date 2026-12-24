extends Node
## Aiming and commitment for the two load-bearing hands. This controller
## may give up a support, or request an impulse from Traction. Only the
## contact solver can plant a hand and only Traction moves the body.

const Arm=preload("res://creature/limb.gd")
const Contacts=preload("res://creature/contacts.gd")
const Query=preload("res://creature/solid_queries.gd")
const UP:=Vector3.UP
enum Style { CLUTCH, RAKE, SWEEP, SLAM }
enum Stage { CHASE, FASTEN, CROUCH, RELEASE, FLIGHT, RECOVER }

@export var enabled:=true
@export var seed_value:=56018
@export_group("Forepaw")
@export var grab_enabled:=true
@export_range(3.,16.,.01) var reach_interval:=7.94
@export_range(.0,.74,.01) var scapula_glide:=.693
@export_range(1.38,3.8,.01) var rush_multiplier:=2.958
@export_range(.1,1.34,.01) var imbalance:=1.
@export_range(.12,.45,.01) var raise_time:=.298
@export_range(.134,.34,.001) var sweep_time:=.216
@export_range(2.,17.,.1) var paw_speed:=14.83
@export_range(.05,.46,.01) var lead_time:=.169
@export_group("Pounce")
@export var pounce_enabled:=true
@export_range(.048,.36,.005) var jump_height:=.287
@export_range(.2,2.1,.01) var forward_kick:=1.52
@export_range(2.,14.,.1) var pounce_interval:=6.34
@export_range(.08,.35,.01) var preload_time:=.154

@onready var actor: CharacterBody3D=get_parent()
@onready var feet: Contacts=$"../Contacts"
@onready var motor: Node=$"../Traction"
@onready var frenzy: Node=$"../Frenzy"
@onready var behavior: Node=$"../Behavior"
@onready var layers: Node=$"../Coordination"
@onready var hammer: Node=$Hammer
var solid:=Query.new()
var clock:=.0
var random:=RandomNumberGenerator.new()
var stage:=Stage.CHASE
var age:=.0
var next_grab:=.0
var next_jump:=.0
var reaching: Arm
var door_search:RefCounted
var last_hand:=-1
var style:=Style.CLUTCH
var previous_style:=-1
var grab_mask:=0
var hand_mask:=0
var grabs:=0
var lunges:=0
var landings:=0
var aborts:=0
var drive:=.0
var cutting:=false
var unbalanced:=false
var rake_twist:=.0
var intercept:=Vector3.ZERO
var prior_advance:=.0
var strike_query:=PhysicsShapeQueryParameters3D.new()
var strike_shape:=SphereShape3D.new()
var struck:=false
var tracked:=PackedVector3Array()
var hits:=0
signal hand_contact(point:Vector3,speed:float)
var swipes:=0
var height:=.0
var duration:=.0
var commit:=.0
var takeoff:=Vector3.ZERO
var apex:=.0
var preload_fraction:=.0
var spring:=.0
var flight_seconds:=.0
var impact_speed:=.0
var gaze:=Vector3.ZERO
var lift:=.0
var push:=.0
var landing_shock:=.0
var reach_bias:=.0
var face_offset:=Vector3.ZERO
var landing_progress:=.0
signal stretched(index: int, mode: int)
signal clenched(index: int)
signal launched(position: Vector3)
signal landed(position: Vector3, speed: float)


func reset() -> void:
    hammer.reset()
    clock=.0
    random.seed=seed_value
    stage=Stage.CHASE
    age=.0
    reaching=null
    door_search=null
    next_grab=random.randf_range(5.58,7.44)
    next_jump=random.randf_range(3.21,3.83)
    last_hand=-1
    previous_style=-1
    grabs=0
    lunges=0
    landings=0
    aborts=0
    grab_mask=0
    hand_mask=0
    drive=.0
    cutting=false
    swipes=0
    hits=0
    rake_twist=.0
    prior_advance=.0
    tracked.clear()
    strike_query.shape=strike_shape
    strike_query.collision_mask=4
    lift=.0
    push=.0
    apex=.0
    reach_bias=.0
    face_offset=Vector3.ZERO
    landing_shock=.0
    preload_fraction=.0
    feet.brace=false
    feet.airborne=false
    feet.allow_cross_step=false


func _free(arm: Arm,phase: Arm.Phase) -> void:
    if arm.planted():
        feet.valid_count-=1
        if arm.grounded():feet.planted_haulers-=1
    feet._release(arm,false)
    arm.phase=phase
    arm.source=arm.wrist
    arm.source_basis=arm.orientation


func _grab(arm: Arm) -> void:
    reaching=arm
    last_hand=arm.id
    style=random.randi_range(0,2) as Style
    if style==previous_style:
        style=((int(style)+random.randi_range(1,2))%3) as Style
    if hammer.probability>.0 and random.randf()<hammer.probability:
        style=Style.SLAM
    previous_style=style
    height=random.randf_range(.947,1.051)
    duration=raise_time*random.randf_range(.823,1.169)
    commit=sweep_time*random.randf_range(.896,1.115)
    if style==Style.RAKE:
        height+=.062
        commit*=.913
    cutting=false
    struck=false
    unbalanced=false
    tracked.clear()
    prior_advance=.0
    actor.rush.next_rush=maxf(actor.rush.next_rush,clock+2.336)
    next_jump=maxf(next_jump,clock+1.566)
    grab_mask|=1<<int(style)
    hand_mask|=1<<arm.id
    grabs+=1
    _free(arm,Arm.Phase.SNATCH)
    arm.clench=.0
    arm.spread=.0
    arm.grip=.72
    feet.allow_cross_step=true
    frenzy.weight_bias-=arm.side*.79
    frenzy.muscles_velocity.z+=arm.side*.766
    drive=.0
    if style==Style.SLAM:hammer.begin(arm,random)
    layers.on_paw(style==Style.SLAM)


func _drag_paw(arm: Arm,point: Vector3,orientation: Basis,dt: float,limit: float=-1.) -> float:
    var step:=dt*(paw_speed if limit<.0 else limit)
    var aim:=arm.wrist.move_toward(point,step)
    var direction:=arm.orientation.slerp(orientation,1.-exp(-dt*27.)).orthonormalized()
    # The broad inner metacarpal must pass outside the jaw on a hook.
    # Limit the palm, leaving the teeth, lips and cheeks free to move.
    if arm.phase==Arm.Phase.SNATCH:
        var side:=feet.lateral*arm.side
        var chin: Vector3=behavior.mouth-UP*.188-feet.forward*.174
        var cheek: Vector3=behavior.skull_position+side*.372+feet.forward*.374-UP*.236
        var lateral:=.0
        for offset in [arm.finger_base(arm.fingers[0]),arm.fingers[0].local_tip,arm.finger_base(arm.fingers[1])]:
            var behind: Vector3=aim+direction*offset
            var delta: Vector3=behind-chin
            var radius:=.432 if arm.side>.0 else .358
            var extent:=radius*radius-delta.slide(side).length_squared()
            if extent>.0:lateral=maxf(lateral,sqrt(extent)-delta.dot(side))
            delta=behind-cheek
            extent=.341*.341-delta.slide(side).length_squared()
            if extent>.0:lateral=maxf(lateral,sqrt(extent)-delta.dot(side))
        aim+=side*minf(lateral,.125)
        aim=arm.wrist.move_toward(aim,step)
    if arm.phase in [Arm.Phase.SNATCH,Arm.Phase.AIR]:
        # Limit the velocity at the ends of the turning fan, including
        # rotation of the carpus. A single wrist speed is insufficient.
        var amount:=1.
        for finger in arm.fingers:
            var delta:=aim-arm.wrist+direction*finger.local_tip-arm.orientation*finger.local_tip
            var tip_speed:=12.36 if style==Style.SLAM else 12.69
            if arm.phase==Arm.Phase.AIR:tip_speed=11.26
            amount=minf(amount,dt*tip_speed/maxf(.001,delta.length()))
        aim=arm.wrist.lerp(aim,amount)
        direction=arm.orientation.slerp(direction,amount)
    var fraction:=solid.sphere_sweep(arm.wrist,aim,.188)
    # The long outside spur is behind the wrist in some rotations.
    for i in [0,5,6]:
        var root:=arm.finger_base(arm.fingers[i])
        var p:=arm.wrist+arm.orientation*root
        var q:=aim+direction*root
        fraction=minf(fraction,solid.sphere_sweep(p,q,.076))
    arm.wrist=arm.wrist.lerp(aim,fraction)
    if fraction<.5:
        # Keep sliding along a blocking surface if one outer claw clips
        # the wall. A failed component may not freeze the whole arm.
        var candidate:=arm.wrist+(aim-arm.wrist)*(1.-fraction)
        var pose:=arm.orientation.slerp(direction,1.-fraction)
        for i in [0,5,6]:
            candidate+=solid.sphere_push(candidate+pose*arm.finger_base(arm.fingers[i]),.087)
        var safe:=solid.sphere_sweep(arm.wrist,candidate,.188)
        for i in [0,5,6]:
            var root:=arm.finger_base(arm.fingers[i])
            safe=minf(safe,solid.sphere_sweep(arm.wrist+arm.orientation*root,candidate+pose*root,.075))
        arm.wrist=arm.wrist.lerp(candidate,safe)
        direction=pose
        fraction=safe
        arm.orientation=arm.orientation.slerp(direction,fraction).orthonormalized()
        return .0
    arm.orientation=arm.orientation.slerp(direction,fraction).orthonormalized()
    return fraction


func _return_to_ground(arm: Arm,failed: bool) -> void:
    arm.clench=.0
    arm.spread=.0
    var fresh:=feet.find_hold(arm)
    if fresh:
        feet._launch(arm,fresh)
        arm.arc=feet.forward*.078+UP*maxf(.025,arm.arc.y if arm.arc.y>.286 else .025)
        arm.duration=clampf(arm.wrist.distance_to(fresh.wrist)/4.3,.157,.304)
    else:
        feet._release(arm,failed)
    feet.allow_cross_step=false


func _snatch(dt: float,allowed: bool) -> void:
    var a:=reaching
    var x:=feet.lateral*a.side
    var forward:=feet.forward
    var root:=feet.root
    var wind_time:=a.age/duration
    var cock:=smoothstep(.0,.934,wind_time)
    var crossing:=(a.age-duration)/commit
    var cut:=smoothstep(.124,1.103,crossing)
    var unfurl:=smoothstep(-.17,.657,crossing)
    var through:=smoothstep(.919,1.416,crossing)
    var recover:=smoothstep(1.23,2.69,crossing)
    var predicted: Vector3=gaze+actor.player.velocity*lead_time
    var local:=root.affine_inverse()*predicted
    if not cutting:
        # Keep tracking during the wind-up. Once the arm starts to fly,
        # only a small correction remains possible.
        intercept=predicted
    var aim:Vector3=root.affine_inverse()*intercept.lerp(predicted,.156)
    var track:=clampf(aim.x*a.side*.268,-.103,.164)
    var level:=clampf(height+.371*(local.y-1.27),.819,1.12)
    var outside:=minf(1.354,feet.room[a.id]-.519)
    var inside:=.467+track
    var incline:=.0
    var yaw:=.107
    var pronation:=.471
    var overreach:=1.
    match style:
        Style.CLUTCH:
            inside+=.073
            yaw=-.025
            pronation=.631
            overreach=1.061
        Style.RAKE:
            incline=-.115
            yaw=.188
            overreach=.955
        Style.SWEEP:
            inside-=.033
            incline=.062
            pronation=.29
    # Draw back beside the ribs, advancing the shoulder before the elbow
    # straightens. The target lies on the outer limit of the current arm's
    # reach sphere, even if the player is still well beyond the fingertips.
    var carry:=(root.origin-a.old_root).limit_length(.69)
    var wind:=root.origin+forward*.802+x*outside+UP*level
    var point:=(a.source+carry).lerp(wind,cock)
    var protract:=unfurl*(1.-recover)
    a.advance=overreach*scapula_glide*protract-.014*cock*(1.-unfurl)
    var socket:=a.socket+forward*(a.advance-prior_advance)
    prior_advance=a.advance
    var shoulder:=root.affine_inverse()*socket
    var across:=lerpf(outside,inside,cut)
    var y:=level+incline*cut-.146*through
    var horizontal:=across-a.side*shoulder.x
    var max_span:=a.reach*.997+.068
    var extent:=sqrt(maxf(.04,max_span*max_span-horizontal*horizontal-(y-shoulder.y)*(y-shoulder.y)))
    var z:=maxf(1.538,shoulder.z+extent)
    # Take the inside line only when the hand is in front of the teeth.
    var line:=root.origin+forward*z+x*across+UP*y
    point=point.lerp(line,unfurl)
    var fall:=root.origin+forward*1.286+x*1.136+UP*.487
    point=point.lerp(fall,recover)
    point+=x*.185*sin(recover*PI)
    point+=forward*.314*sin(recover*PI)
    var turn_in:=smoothstep(.376,1.153,crossing)
    var sweep_yaw:=lerpf(yaw,-1.019 if style==Style.SWEEP else -.891,turn_in)
    var pitch:=clampf(-atan2(aim.y-level,maxf(.53,aim.z-z)),-.278,.145)+incline*cut
    pitch+=.131*through
    var desired:=root.basis*Basis(UP,sweep_yaw*a.side)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,-a.side*pronation)
    var pose:=a.source_basis.slerp(desired,cock).slerp(root.basis,recover).orthonormalized()
    if not cutting and crossing>=.0 and allowed:
        cutting=true
        swipes+=1
        stretched.emit(a.id,int(style))
        frenzy.muscles_velocity.z-=a.side*.817
        frenzy.muscles_velocity.y-=.46
    if cutting and not unbalanced and crossing>=.516:
        unbalanced=true
        var gain:float=clampf((motor.velocity.length()*.32+.31)*overreach,.642,1.236)
        actor.balance.commit(a.side,gain*imbalance)
    a.spread=cock*(1.-smoothstep(.632,1.244,crossing))
    var clench:=smoothstep(.822,1.395,crossing)*(1.-recover)
    if clench>=.5 and a.clench<.5:
        clenched.emit(a.id)
        frenzy.muscles_velocity.y+=.31
    a.clench=clench
    a.grip=.96-.71*clench
    a.last_normal=UP
    var overbalance:=smoothstep(.341,.882,crossing)
    reach_bias=a.side*lerpf(-.148,.377*imbalance,overbalance)*cock*(1.-recover)
    rake_twist=a.side*lerpf(.221,-.286,cut)*cock*(1.-recover)
    # Force is still limited at every contact by the normal load. Only
    # the supported arm can convert preload into the forward rush.
    drive=smoothstep(.096,.873,wind_time)*(1.-smoothstep(.914,1.942,crossing))
    _drag_paw(a,point,pose,dt)
    if not allowed or crossing>=2.69:
        _return_to_ground(a,not allowed)
        drive=.0
        cutting=false
        next_grab=clock+reach_interval*(1.-frenzy.fury*.217)*random.randf_range(.778,1.327)
        reaching=null


func verify_hit(dt:float) -> void:
    if not reaching:return
    if door_search:door_search.inspect_paw(self,dt)
    var a:=reaching
    var active:=cutting and (a.age-duration)<commit*1.412 and not struck
    var i:=0
    for f in a.fingers:
        var tip:=f.tip
        if active and not f.missing and tracked.size()>i and (not door_search or (door_search.contact_mask&(1<<i))):
            var before:=tracked[i]
            var delta:=tip-before
            if delta.length_squared()>.000001:
                strike_shape.radius=.057
                strike_query.transform=Transform3D(Basis.IDENTITY,before)
                strike_query.motion=delta
                var contact:=solid.space.cast_motion(strike_query)
                if contact[0]<1. or not solid.space.intersect_shape(strike_query,1).is_empty():
                    var point:=before+delta*contact[0]
                    var aim:=delta.normalized()
                    if not solid.trace(before,point):
                        var v:=minf(delta.length()/dt,23.)
                        var impulse:Vector3=(feet.forward*.827+aim*.796-feet.lateral*a.side*.126).normalized()
                        actor.player.struck(impulse,v)
                        struck=true
                        hits+=1
                        active=false
                        actor.balance.rate-=a.side*.681
                        hand_contact.emit(point,v)
        if tracked.size()<=i:tracked.append(tip)
        else:tracked[i]=tip
        i+=1


func _request_grab() -> void:
    if feet.planted_haulers<2: return
    var desired:=random.randi_range(0,1) if last_hand<0 or random.randf()<.287 else 1-last_hand
    if feet.room[desired]<1.629:
        next_grab=clock+.234
        return
    var a:=feet.arms[desired]
    if not a.planted() or a.age<.057:return
    var other:=feet.arms[1-desired]
    if not other.planted():return
    _grab(a)
    a.old_root=feet.root.origin
    feet.brace=false


func _brace_possible() -> bool:
    if feet.planted_haulers<2:return false
    for i in 2:
        var a:=feet.arms[i]
        if not a.planted() or a.hold.normal.y<.815 or a.age<.023:
            return false
    return true


func _transition(target: Stage) -> void:
    stage=target
    age=.0


func _interrupt() -> void:
    aborts+=1
    feet.brace=false
    next_jump=clock+.97
    _transition(Stage.CHASE)


func bite_lane() -> bool:
    # Fold the elbows and drive between the two low contacts. The skull
    # and keel must fit. A jump with spread arms still needs the full lane.
    var p:=feet.root.origin
    var f:=feet.forward
    var belly:=p+UP*.814
    var crown:=p+UP*1.482+f*.42
    if solid.sphere_sweep(belly,belly+f*1.35,.657)<.997:return false
    return solid.sphere_sweep(crown,crown+f*1.313,.53)>=.997


func _clear_lane() -> bool:
    # Separate casts at the clavicles and the belly. A tall lintel or a
    # dead end vetoes the impulse without reading any level coordinates.
    var p:=feet.root.origin
    var f:=feet.forward
    for side in [-.76,.76]:
        var start: Vector3=p+feet.lateral*side+UP*.83
        if solid.sphere_sweep(start,start+f*2.65,.477)<.999:return false
    var crown:=p+UP*1.887+f*.42
    return solid.sphere_sweep(crown,crown+f*1.64,.626)>=.997


func _prepare_jump(dt: float,permitted: bool) -> void:
    if not permitted or (stage==Stage.FASTEN and age>.432):
        _interrupt()
        return
    if stage==Stage.FASTEN:
        if _brace_possible():
            _transition(Stage.CROUCH)
            spring=.0
            lift=jump_height*random.randf_range(.741,1.118)
            push=forward_kick*random.randf_range(.823,1.131)
    elif not _brace_possible():
        _interrupt()
    else:
        preload_fraction=smoothstep(.0,preload_time,age)
        var bearing:=.0
        for i in 2:
            var a:=feet.arms[i]
            bearing+=a.load*a.hold.normal.y
        spring+=maxf(bearing,.0)*dt/preload_time
        if age>=preload_time:
            if spring<.198 or not _clear_lane():
                _interrupt()
                return
            # Elastic work is bounded by the integrated normal load.
            var effort:=clampf(spring/.412,.0,1.12)
            motor.request_jump(Vector2(push*effort,sqrt(19.62*lift*effort)))
            takeoff=feet.root.origin
            _transition(Stage.RELEASE)


func _detach() -> void:
    flight_seconds=maxf(.1,2.*motor.initial_vertical/9.81)
    feet.brace=false
    feet.airborne=true
    for a in feet.arms:
        _free(a,Arm.Phase.AIR)
        a.grip=.0
        if a.intent: a.intent.spring()
    _transition(Stage.FLIGHT)


func _flight(dt: float) -> void:
    var t:=clampf(age/flight_seconds,.0,1.)
    var extend:=smoothstep(.0,.453,t)*(1.-smoothstep(.58,1.,t))
    var from:=actor.global_position-takeoff
    for a in feet.arms:
        var side:=feet.lateral*a.side
        var trail:=a.source+from
        if a.kind==Arm.Kind.HAUL:
            var open:=extend*(.354+.113*a.side)
            var target:=feet.root*Vector3(a.side*1.118,.322+open,1.172+.293*extend)
            var aim:=trail.lerp(target,smoothstep(.0,.5,t))
            a.advance=.292*extend
            a.spread=extend
            var basis:=feet.root.basis*Basis(UP,a.side*(.08-.285*extend))*Basis(Vector3.RIGHT,-.181*extend)
            _drag_paw(a,aim,a.source_basis.slerp(basis,smoothstep(.0,.56,t)),dt)
        else:
            var gather:=a.socket+feet.forward*(.197 if a.kind==Arm.Kind.HOOK else .233)+side*.496
            gather.y+=.266 if a.kind==Arm.Kind.HOOK else -.161
            var kick:=a.intent.flight
            # Free the webbing from the wall before rotating the palm.
            # Fold the top claws while the shoulders rise into the soffit.
            var cock:=smoothstep(.0,.215+.19*a.intent.delay,t)
            var gather_at:=smoothstep(.39*a.intent.delay,.536+.53*a.intent.delay,t)
            var twist:=sin(gather_at*PI)
            if a.kind==Arm.Kind.HOOK:
                trail.y-=maxf(.0,from.y)*.87
                gather.y-=.139
            else:
                trail-=side*(.196*cock)
            gather+=side*kick.x+UP*kick.y+feet.forward*kick.z
            var target:=trail.lerp(gather,gather_at)+feet.forward*(kick.z*twist)
            var delta:=(target-a.wrist).limit_length(dt*4.8)
            a.wrist+=delta*solid.sphere_sweep(a.wrist,a.wrist+delta,.124)
            var bend:=feet.root.basis*Basis(UP,kick.z*1.72)*Basis(Vector3.BACK,kick.y*2.8)
            a.orientation=a.orientation.slerp(bend,1.-exp(-dt*(3.52+6.34*gather_at))).orthonormalized()
    apex=maxf(apex,from.y)


func _touchdown(a: Arm) -> void:
    a.clench=.0
    var where:=a.wrist+feet.forward*.357
    var hit:=feet._cast(where+UP*.11,where-UP*.78)
    if hit and hit.normal.y>feet.minimum_normal and not (feet.blocked&(1<<a.id)):
        var hold:=feet._pose(a,hit,feet.forward,feet.root.origin)
        if hold and hold.wrist.distance_to(a.wrist)<.302:
            feet._launch(a,hold)
            a.arc=UP*.007
            a.duration=.077+.014*a.side
            return
    _return_to_ground(a,true)


func _settle() -> void:
    feet.airborne=false
    for a in feet.arms:
        a.advance=.0
        a.spread=.0
        if a.kind==Arm.Kind.HAUL:
            _touchdown(a)
        else:
            feet._release(a,false)
            a.cooldown=random.randf_range(.0,.085)
    landings+=1
    landing_shock=clampf(impact_speed/2.1,.27,1.24)
    frenzy.muscles_velocity+=Vector3(-1.32,.81,random.randf_range(-.72,.72))*landing_shock
    frenzy.head_speed.x+=1.36*landing_shock
    actor.tissue.slam(feet.root,impact_speed)
    actor.saliva.ripple_at(actor.global_position+feet.forward*.151,1.67)
    landed.emit(actor.global_position,impact_speed)
    next_jump=clock+random.randf_range(.718,1.27)*pounce_interval*(1.-.233*frenzy.fury)
    next_grab=maxf(next_grab,clock+.824)
    _transition(Stage.RECOVER)


func before_contacts(dt: float,space: PhysicsDirectSpaceState3D) -> void:
    clock+=dt
    age+=dt
    solid.space=space
    hammer.tick(dt)
    landing_shock*=exp(-dt*11.)
    reach_bias*=exp(-dt*13.)
    rake_twist*=exp(-dt*16.)
    if stage!=Stage.CROUCH:
        preload_fraction*=exp(-dt*19.)
    if stage==Stage.RELEASE:
        if motor.in_flight:
            _detach()
        else:
            _interrupt()
    if stage==Stage.FLIGHT:
        if not motor.in_flight:
            _settle()
        else:
            _flight(dt)
    if stage==Stage.RECOVER and age>.406:_transition(Stage.CHASE)
    frenzy.movement_block=stage in [Stage.CROUCH,Stage.RELEASE,Stage.FLIGHT] or reaching!=null
    if stage==Stage.CHASE:
        var offset: Vector3=feet.root.affine_inverse()*(actor.target_position())
        var arming: bool=enabled and grab_enabled and frenzy.enabled and not actor.stop and behavior.visible_player
        var paired:bool=actor.rush.active() and layers.ready_for_paw()
        var available:bool=paired or (clock>=next_grab and not actor.rush.active())
        arming=arming and available and offset.z>(2.83 if paired else 3.01) and offset.z<9.6 and absf(motor.steering)<.32
        arming=arming and not reaching and not frenzy.owns_mouth() and feet.blocked==0 and feet.squeeze<.175
        feet.brace=arming and absf(motor.yaw_speed)<.527 and absf(offset.x)*1.84<offset.z and behavior.strike==0


func after_contacts(dt: float) -> void:
    if door_search and door_search.move_paw(self,dt):return
    gaze=actor.target_position()+UP*1.27
    var offset: Vector3=feet.root.affine_inverse()*(gaze-UP*1.27)
    var looking: bool=enabled and frenzy.enabled and not actor.stop and behavior.visible_player and feet.blocked==0
    var distance:=offset.length()
    var aligned: bool=offset.z>absf(offset.x)*1.84 and absf(motor.steering)<.32 and absf(motor.yaw_speed)<.527
    var gathering:=stage==Stage.CROUCH or stage==Stage.FASTEN
    var compatible: bool=behavior.strike==0 or (stage==Stage.CROUCH and behavior.strike==1)
    var free: bool=looking and aligned and feet.squeeze<.175 and not frenzy.owns_mouth() and compatible
    if reaching:
        var committed:=cutting and reaching.age-duration<commit*2.69
        var allowed:bool=not actor.stop and feet.squeeze<.282 and ((looking and aligned and distance>2.064) or committed)
        if style==Style.SLAM:hammer.update(reaching,dt,allowed)
        else:_snatch(dt,allowed)
        return
    if actor.rush.active():
        if layers.ready_for_paw() and free and grab_enabled and distance>2.83 and distance<9.73:
            _request_grab()
        return
    var ready: bool=pounce_enabled and free and distance>(2.64 if gathering else 3.08) and distance<9.36 and (feet.requested_speed>.25 or stage==Stage.CROUCH)
    if stage in [Stage.FASTEN,Stage.CROUCH]:
        _prepare_jump(dt,ready)
    elif stage==Stage.CHASE:
        if ready and clock>=next_jump and actor.is_on_floor() and _clear_lane():
            feet.brace=true
            _transition(Stage.FASTEN)
        elif free and grab_enabled and clock>=next_grab and distance>3.01 and distance<9.73:
            _request_grab()


func after_move() -> void:
    if stage==Stage.RELEASE and motor.in_flight:
        lunges+=1
        frenzy.neck_speed+=1.43
        layers.on_leap()
        launched.emit(actor.global_position)
    if stage==Stage.FLIGHT and not motor.in_flight:
        impact_speed=motor.landing_speed


func posture() -> Vector3:
    var tuck:=sin(minf(1.,age/maxf(.083,flight_seconds))*PI) if stage==Stage.FLIGHT else .0
    var power:=absf(rake_twist)
    var recoil:Vector2=hammer.reaction
    var effort:=Vector3(-.106*preload_fraction-.081*landing_shock-.163*power,.056*preload_fraction+.14*tuck-.023*landing_shock-.163*power,.0)
    return effort+Vector3(.048*hammer.lift+recoil.x,-.087*hammer.lift+recoil.y,.0)


func leap_reach() -> float:
    if stage==Stage.CROUCH:return .41*push+.312*motor.velocity.length()
    return .48*motor.velocity.length() if stage in [Stage.RELEASE,Stage.FLIGHT] else .0


func jaws() -> Vector3:
    if reaching:
        var cut:float=(reaching.age-duration)/commit
        var offer:=smoothstep(.0,.85,reaching.age/duration)*(1.-smoothstep(1.48,2.57,cut))
        return Vector3(.303+.062*sin(cut*4.6),-.146+.022*smoothstep(.04,1.07,cut),offer)
    if stage in [Stage.CROUCH,Stage.RELEASE]:
        return Vector3(-.073,-.098,preload_fraction)
    if stage==Stage.FLIGHT:
        var time:=age/maxf(.1,flight_seconds)
        return Vector3(lerpf(-.073,.346,smoothstep(.0,.386,time)),lerpf(-.098,.326,smoothstep(.0,.695,time)),1.)
    if stage==Stage.RECOVER:
        var close:=smoothstep(.01,.118,age)
        return Vector3(.346-.585*close,.31-.386*close,1.-smoothstep(.131,.283,age))
    return Vector3.ZERO
