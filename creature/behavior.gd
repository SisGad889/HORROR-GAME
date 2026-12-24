extends Node
## Oculomotor tracking, respiration, face muscles and a cancellable jaw strike.
## The bite query is mounted between the two deformed tooth rows.

const Pose = preload("res://creature/pose.gd")
const Query = preload("res://creature/solid_queries.gd")
const UP := Vector3.UP
# Paired temporal spurs and ears overhang the central cranium.
const SIDE_PROBES:=[Vector3(-.553,-.26,.152),Vector3(.565,-.26,.152)]
const SIDE_RADII:=[.197,.213]
const NAPE:=[Vector3(-.584,1.51,.281),Vector3(.641,1.51,.256)]
const NAPE_RADII:=[.222,.226]
const RIGHT := Vector3.RIGHT
const FORWARD := Vector3.BACK
enum Strike { WATCH, GAPE, LUNGE, CLOSE, RELEASE }

@export_group("Attention")
@export_range(1.,60.,.5) var head_turn_limit := 29.
@export_range(1.,35.,.5) var nod_limit := 14.
@export_range(.1,10.,.1) var blink_minimum := 1.65
@export_range(.3,12.,.1) var blink_maximum := 5.85
@export_range(.08,1.3,.01) var respiratory_rate := .341
@export_group("Cervical limits")
@export_range(.12,.42,.005) var lateral_flex:=.286
@export_range(.1,.45,.005) var cranial_excursion:=.297
@export_range(1.,6.,.01) var neck_speed_limit:=3.79
@export_range(1.,10.,.01) var neck_turn_limit:=6.67
@export_range(.12,.62,.005) var throat_slack:=.296
@export_group("Jaws")
@export var can_bite := true
@export_range(1.6,3.8,.01) var windup_range := 2.67
@export_range(.05,.46,.005) var head_reach := .338
@export_range(.5,4.,.05) var recovery_time := 1.46
@export_range(.1,.42,.005) var impact_radius := .151
@export_range(.0,.34,.005) var open_angle := .259
@export_range(-.36,-.03,.005) var snap_angle := -.262
@export var random_seed := 612107

var random := RandomNumberGenerator.new()
var clock := .0
var breath_time := .0
var breath := .0
var blink := .0
var blinks := 0
var next_blink := 1.93
var next_saccade := .41
var saccade := Vector2.ZERO
var eye_angles := [Vector2.ZERO,Vector2.ZERO]
var lost_eyes:=0
var pain_rotation:=Vector3.ZERO
var pain_shift:=Vector3.ZERO
var pain_jaw:=.0
var pain_twist:=.0
var pain_lid:=.0
var skull_angles := Vector2.ZERO
var head_speed := Vector2.ZERO
var jaw_angle := .0
var thrust := .0
var recoil_start := Vector2.ZERO
var strike := Strike.WATCH
var contact_extension:=.0
var age := .0
var lockout := .0
var latched := false
var visible_player := false
var hits := 0
var attempts := 0
var closing_distance := INF
var upper_tooth := Vector3.ZERO
var lower_tooth := Vector3.ZERO
var skull_position := Vector3.ZERO
var mouth := Vector3.ZERO
var bite_frame := Transform3D.IDENTITY
var bite_volume := CapsuleShape3D.new()
var bite_query := PhysicsShapeQueryParameters3D.new()
var sight := PhysicsRayQueryParameters3D.new()
var solid := Query.new()
@onready var rush: Node=$"../BiteRush"
@onready var balance_control: Node=$"../Balance"
@onready var layers: Node=$"../Coordination"
var scrape_time:=.0
var tracking:=.0
var previous_neck:=Transform3D.IDENTITY
var last_center:=Vector3.ZERO
var prior_rotation:=Basis.IDENTITY
var jaw_avoidance:=Vector3.ZERO
var previous_head:=Basis.IDENTITY
var mandible_lift:=.0
var underside:=PhysicsRayQueryParameters3D.new()
const BEARD:=[Vector3(-.173,.526,1.224),Vector3(-.036,.504,1.308),Vector3(.048,.489,1.331),
    Vector3(.198,.502,1.33),Vector3(.318,.535,1.229),Vector3(.089,.615,1.418)]
var knock_point:=Vector3.ZERO
var knock_normal:=Vector3.ZERO
var knock_speed:=.0
@onready var assault: Node=$"../Assault"
@onready var frenzy: Node=$"../Frenzy"

signal teeth_closed(point: Vector3, force: float)
var clacks:=0
var separated:=false

signal windup
signal snapped(caught: bool, point: Vector3)


func _ready() -> void:
    bite_volume.radius=impact_radius
    bite_volume.height=.421
    bite_query.shape=bite_volume
    bite_query.collision_mask=4
    sight.collision_mask=3
    reset()


func reset() -> void:
    random.seed=random_seed
    clock=.0
    breath=.0
    blink=.0
    saccade=Vector2.ZERO
    age=.0
    breath_time=.0
    next_blink=1.93
    next_saccade=.41
    strike=Strike.WATCH
    skull_angles=Vector2.ZERO
    mandible_lift=.0
    underside.collision_mask=64
    scrape_time=.0
    tracking=.0
    previous_neck=Transform3D.IDENTITY
    last_center=Vector3.ZERO
    prior_rotation=Basis.IDENTITY
    jaw_avoidance=Vector3.ZERO
    previous_head=Basis.IDENTITY
    head_speed=Vector2.ZERO
    eye_angles=[Vector2.ZERO,Vector2.ZERO]
    jaw_angle=.0
    separated=false
    clacks=0
    thrust=.0
    lockout=.0
    latched=false


func _line(start: Vector3,end: Vector3) -> bool:
    sight.from=start
    sight.to=end
    return solid.space.intersect_ray(sight).is_empty()


func _perception(dt: float,rig: Pose,target: Vector3,compression: float) -> void:
    var root:=rig.root_frame
    var to_player:=root.affine_inverse()*target-Vector3(.048,1.573,.733)*Pose.size
    var azimuth:=atan2(to_player.x,maxf(.084,to_player.z))
    var elevation:=atan2(-to_player.y,maxf(.34,Vector2(to_player.x,to_player.z).length()))
    var range_y:=deg_to_rad(head_turn_limit)*(1.-compression*.60)
    var range_x:=deg_to_rad(nod_limit)
    var goal:=Vector2(clampf(elevation*.59,-range_x,range_x),clampf(azimuth*.74,-range_y,range_y))
    if not visible_player:
        goal*=.46
    goal+=Vector2(.016*sin(clock*1.63+breath_time*.46),.021*sin(clock*.97)+.013*sin(clock*2.33))
    var omega:=9.4
    head_speed+=((goal-skull_angles)*omega*omega-1.67*omega*head_speed)*dt
    skull_angles+=head_speed.limit_length(1.64)*dt
    if clock>=next_saccade:
        next_saccade=clock+random.randf_range(.27,1.21)
        saccade=Vector2(random.randfn(0,.026),random.randfn(0,.041))
    var blink_age:=clock-next_blink
    if blink_age>.264:
        next_blink=clock+(random.randf_range(.19,.42) if random.randf()<.14 else random.randf_range(blink_minimum,blink_maximum))
        blinks+=1
        blink_age=-1.
    blink=smoothstep(.0,.059,blink_age)*(1.-smoothstep(.087,.243,blink_age))


func _recoil() -> void:
    recoil_start=Vector2(thrust,jaw_angle)
    strike=Strike.RELEASE
    age=.0


func _attack(dt: float,near: bool) -> void:
    age+=dt*(1.+frenzy.fury*.131)
    lockout-=dt*(1.+frenzy.fury*.302)
    match strike:
        Strike.WATCH:
            var request:bool=layers.take_bite_request()
            if can_bite and (request or (not assault.reaching and near)) and visible_player and lockout<=.0 and not frenzy.owns_mouth():
                strike=Strike.GAPE
                attempts+=1
                age=.0
                latched=false
                windup.emit()
        Strike.GAPE:
            if not visible_player or not can_bite:
                _recoil()
            elif age>.317:
                strike=Strike.LUNGE
                age=.0
        Strike.LUNGE:
            if age>.213:
                strike=Strike.CLOSE
                contact_extension=head_reach
                age=.0
        Strike.CLOSE:
            if age>.148:
                if not latched: snapped.emit(false,mouth)
                _recoil()
        Strike.RELEASE:
            if age>.412:
                strike=Strike.WATCH
                lockout=recovery_time*random.randf_range(.82,1.32)
                age=.0
    var gape:=.053+.066*breath+.022*sin(clock*4.74)+.011*sin(clock*7.82)
    match strike:
        Strike.WATCH:
            thrust=.0
            jaw_angle=gape
        Strike.GAPE:
            var u:=smoothstep(.0,.303,age)
            jaw_angle=lerpf(gape,open_angle,u)
            thrust=-.077*u
        Strike.LUNGE:
            thrust=lerpf(-.077,head_reach,smoothstep(.0,.193,age))
            jaw_angle=open_angle
        Strike.CLOSE:
            thrust=contact_extension*(1.-.05*smoothstep(.079,.148,age))
            jaw_angle=lerpf(open_angle,snap_angle,smoothstep(.0,.087,age))
        Strike.RELEASE:
            var u:=smoothstep(.0,.389,age)
            jaw_angle=lerpf(recoil_start.y,gape,smoothstep(.048,.36,age))
            thrust=recoil_start.x*(1.-u)


func _head_contact(center:Vector3,offset:Vector3,radius:float,dt:float,prior:=Vector3.INF) -> void:
    var pairs:=solid.sphere_contacts(center,radius+.003)
    if not prior.is_finite():prior=skull_position+previous_head*offset
    var incoming:=(center-prior)/dt
    for i in range(0,pairs.size(),2):
        var n:=(pairs[i+1]-pairs[i]).normalized()
        var speed:=-incoming.dot(n)
        if absf(n.y)>.686 or speed<=knock_speed:continue
        knock_speed=speed
        knock_point=pairs[i+1]
        knock_normal=n


func _head(rig: Pose, compression: float, balance: float, dt:float) -> void:
    var neck:=rig.ids[&"Neck"]
    var skull:=rig.ids[&"Skull"]
    var jaw:=rig.ids[&"Jaw"]
    var lean := .058*sin(.73*clock)+.032*sin(.33*clock-.76)+balance*.46
    var pitch := skull_angles.x - .21*thrust + breath*.029
    var turn := skull_angles.y
    if frenzy.enabled:
        var scale:=1.-.53*compression
        pitch=clampf(pitch+frenzy.head.x*scale,-.314,.312)
        turn=clampf(turn+frenzy.head.y*scale,-.571,.571)
        lean+=frenzy.head.z*scale
        pitch+=frenzy.vibration.x
        turn+=frenzy.vibration.y
        lean+=frenzy.vibration.z
    if rush.active():
        var aim: Vector3=rush.attitude*rush.effort
        pitch+=aim.x
        turn+=aim.y
        lean+=aim.z
    var pull := Vector3(.026*sin(1.3*clock),.029*breath+.104*compression,.34*thrust)
    var offset:=Vector3.ZERO
    if assault.reaching:
        # Keep the face clear of the sweeping humerus, then follow it.
        turn+=assault.rake_twist*.875
        lean-=assault.rake_twist*.46
        var phase:float=(assault.reaching.age-assault.duration)/assault.commit
        var dip:=smoothstep(-.85,.158,phase)*(1.-smoothstep(1.45,2.57,phase))
        offset=Vector3(-assault.reaching.side*.224,.084,-.106)*dip
        if assault.style==assault.Style.SLAM:
            offset*=.61
    assault.face_offset=assault.face_offset.move_toward(offset,dt*2.71)
    pull+=assault.face_offset
    pitch+=assault.hammer.reaction.y*.66
    if balance_control.enabled:
        # Bring the teeth back over the line of sight as they close
        # without cancelling the roll of the skull or the body.
        var reaching:bool=rush.phase in [rush.Phase.OPEN,rush.Phase.DRIVE,rush.Phase.CLAMP] or strike in [Strike.GAPE,Strike.LUNGE,Strike.CLOSE]
        tracking=move_toward(tracking,1. if reaching else .0,dt*6.86)
        pull.x+=balance_control.neck*(1.-tracking*.86)
        lean+=balance_control.neck*.497-balance_control.tilt*.33
        turn+=clampf(-balance_control.rate*.072,-.166,.166)*(1.-tracking*.91)
    var guard:=1.-.53*compression
    pitch+=pain_rotation.x*guard
    turn+=pain_rotation.y*guard
    lean+=pain_rotation.z*guard
    pull+=pain_shift*guard
    # Share a finite excursion between thrust, dodging the rising paw
    # and roll. The chest still carries the head through the turn.
    pull.x=lateral_flex*tanh(pull.x/lateral_flex)
    pull=pull.limit_length(lateral_flex)
    rig.offset(neck,Basis(UP,turn*.34)*Basis(RIGHT,pitch*.33)*Basis(FORWARD,lean*.41),pull)
    var nframe:=rig.frames[neck]
    var underpass:RefCounted=get_parent().clearance
    if underpass and underpass.amount<=.0:underpass=null
    if underpass:nframe=underpass.neck(nframe,rig.rest[skull])
    var requested:=nframe
    # The temporal buds are rooted at the neck. Test them in the parent
    # frame, before the cranium can counter-rotate or retract separately.
    for i in NAPE.size():
        nframe.origin+=solid.sphere_push(nframe*(NAPE[i]*Pose.size),NAPE_RADII[i]*Pose.size)
    rig.frames[neck]=nframe
    var rot:=nframe.basis*Basis(UP,turn*.66)*Basis(RIGHT,pitch*.67)*Basis(FORWARD,lean*.59)
    if underpass:rot=underpass.head(rot,nframe.basis)
    var base:=nframe*rig.rest[skull]
    var local_rotation:=rig.root_frame.basis.transposed()*rot
    if not last_center.is_zero_approx():
        var arc:=prior_rotation.get_rotation_quaternion().angle_to(local_rotation.get_rotation_quaternion())
        if arc>neck_turn_limit*dt:
            local_rotation=prior_rotation.slerp(local_rotation,neck_turn_limit*dt/arc).orthonormalized()
            rot=rig.root_frame.basis*local_rotation
    prior_rotation=local_rotation
    var wanted:=base+rot*Vector3(.0,.012*breath+thrust*.077,thrust*.559)
    var avoid:=Vector3.ZERO
    # A planted palm takes precedence over a sagging jowl. Estimate the
    # lower muzzle against both hands before solving the room contacts.
    for i in 2:
        var a=assault.feet.arms[i]
        var side:Vector3=rig.root_frame.basis.x*a.side
        var pad:Vector3=a.wrist+a.orientation*Vector3(-a.side*.139,.066,.148)
        var chin:=wanted+rot*Vector3(.059,-.356,.464)*Pose.size
        var d:=chin-pad
        var inside:=.806*.806-d.slide(side).length_squared()
        # A palm crossing the side of the projected disc used to change
        # the correction from full scale to zero within one tick. Blend
        # the true signed separation over the rounded edge of the pad.
        if inside>-.178:
            var depth:=sqrt(maxf(.0,inside))+d.dot(side)
            var gain:=smoothstep(-.178,.154,inside)*smoothstep(-.019,.246,depth)
            avoid+=(-side*.842+UP*.438)*gain*clampf(depth,.0,.228)
    jaw_avoidance=jaw_avoidance.move_toward(avoid,dt*1.632)
    wanted+=jaw_avoidance
    var carrier:=rig.frames[rig.parents[neck]]
    if underpass:carrier=underpass.neck(carrier,rig.rest[skull])
    var sternum:=carrier*rig.rest[skull]
    var demand:=wanted-sternum
    var along:=rig.root_frame.basis.z
    if demand.dot(along)>cranial_excursion:
        wanted-=along*(demand.dot(along)-cranial_excursion)
    wanted=sternum+(wanted-sternum).limit_length(.436)
    # The larynx is tied to both shoulders. Limit displacement of the
    # lower side of the cranium as well as that of its centre, or a head
    # turn in the opposite direction to the chest stretches the whole fold.
    var allowance:=throat_slack+.083*tracking
    var correction:=Vector3.ZERO
    for side:float in [-1.,1.]:
        var tether:=Vector3(.048+side*.433,.626,.784)*Pose.size
        var span:=wanted+rot*(tether-rig.rest[skull])-carrier*tether
        var distance:=span.length()
        var snap:=smoothstep(allowance-.126,allowance+.015,distance)
        var tension:=span.normalized()*maxf(.0,distance-allowance+.051)*snap
        if tension.length_squared()>correction.length_squared():correction=tension
    wanted-=correction
    if underpass:wanted=underpass.fit(wanted)
    var local:=rig.root_frame.affine_inverse()*wanted
    if not last_center.is_zero_approx():
        local=last_center.move_toward(local,neck_speed_limit*dt)
        wanted=rig.root_frame*local
    var intended:=wanted
    var sweep_end:=wanted+rot*Vector3(.0,.174,.0)*Pose.size
    var sweep_origin:=rig.root_frame*(Vector3(0.,1.51,.19)*Pose.size)
    if underpass:sweep_origin=underpass.sweep_origin(sweep_origin)
    var fraction:=solid.sphere_sweep(sweep_origin,sweep_end,.585*Pose.size)
    if fraction<1.:
        sweep_end=sweep_origin.lerp(sweep_end,fraction)
        wanted=sweep_end-rot*Vector3(0.,.174,.0)
    var correct:=solid.sphere_push(sweep_end,.614*Pose.size)
    wanted+=correct
    # The posterior dome rises above the central skull collider when the
    # neck throws back. Give that part a separate curved ceiling contact.
    var crown:=wanted+rot*Vector3(-.017,.38,-.214)*Pose.size
    wanted+=solid.sphere_push(crown,.642*Pose.size)
    var muzzle:=wanted+rot*Vector3(.05,-.288,.53)*Pose.size
    wanted+=solid.sphere_push(muzzle,.349*Pose.size)
    for i in SIDE_PROBES.size():
        wanted+=solid.sphere_push(wanted+rot*SIDE_PROBES[i]*Pose.size,SIDE_RADII[i]*Pose.size)
    var displacement:=wanted-intended+nframe.origin-requested.origin
    if displacement.length_squared()>.000001 and clock>.1:
        # Use the obstacle side of a Jolt contact pair. A change of pose,
        # glancing slide or repeated pressure is not a second collision.
        knock_speed=.0
        _head_contact(intended+rot.y*(.174*Pose.size),UP*(.174*Pose.size),.614*Pose.size,dt)
        _head_contact(crown,Vector3(-.017,.38,-.214)*Pose.size,.642*Pose.size,dt)
        _head_contact(muzzle,Vector3(.05,-.288,.53)*Pose.size,.349*Pose.size,dt)
        for i in SIDE_PROBES.size():
            _head_contact(intended+rot*SIDE_PROBES[i]*Pose.size,SIDE_PROBES[i]*Pose.size,SIDE_RADII[i]*Pose.size,dt)
        for i in NAPE.size():
            _head_contact(requested*(NAPE[i]*Pose.size),Vector3.ZERO,NAPE_RADII[i]*Pose.size,dt,previous_neck*(NAPE[i]*Pose.size))
        if knock_speed>.0:
            if scrape_time<=.0:balance_control.head_impact(knock_point,knock_normal,minf(knock_speed,5.7))
            scrape_time=.084
    else:
        scrape_time-=dt
    previous_neck=nframe
    previous_head=rot
    # The swinging mandible is below the cranium proxy. A plank beneath the
    # chin lifts the skull at the neck instead of stretching the teeth apart.
    if get_parent().debris and get_parent().debris.enabled_here:
        var joint:=wanted+rot*(rig.rest[jaw]-rig.rest[skull])
        var distal:=rot*Basis(RIGHT,jaw_angle)
        var rise:=.0
        for marker:Vector3 in BEARD:
            var pad:=joint+distal*(marker*Pose.size-rig.rest[jaw])
            if pad.y>.73:continue
            underside.from=pad+UP*.216
            underside.to=pad-UP*.029
            var prop:=solid.space.intersect_ray(underside)
            if prop and prop.normal.y>.29:rise=maxf(rise,prop.position.y+.028-pad.y)
        mandible_lift=move_toward(mandible_lift,minf(rise,.191),dt*(1.75 if rise>mandible_lift else 1.014))
        wanted.y+=mandible_lift
    skull_position=wanted
    last_center=rig.root_frame.affine_inverse()*wanted
    rig.set_frame(skull,wanted,rot)
    rig.offset(jaw,Basis(RIGHT,jaw_angle)*Basis(UP,.009*sin(clock*3.1)+pain_twist),Vector3(.0,-.013*maxf(0.,jaw_angle),.024*jaw_angle))
    var tension:=jaw_angle/open_angle if open_angle>.001 else 0.
    rig.offset(rig.ids[&"Chin"],Basis(RIGHT,.026*sin(clock*5.)),Vector3(0.,-.015*tension,.012*breath))
    rig.offset(rig.ids[&"LipSuperior"],Basis.IDENTITY,Vector3(.005*sin(clock*4.),.023*tension+.004*sin(clock*11.),.005*breath))
    rig.offset(rig.ids[&"LipInferior"],Basis.IDENTITY,Vector3(-.004*sin(clock*6.),-.012*tension,.011*breath))
    var protrusion:=maxf(.0,breath*.033+.021*sin(3.43*clock))
    rig.offset(rig.ids[&"Tongue"],Basis(RIGHT,.087*sin(clock*4.17)),Vector3(.011*sin(clock*2.93),.01,.018+protrusion))
    rig.offset(rig.ids[&"TongueTip"],Basis(UP,.091*sin(clock*2.78)),Vector3(.013*sin(clock*3.16),.023*sin(clock*4.15),protrusion*.8))
    for i in 2:
        var sign_:=2.*i-1.
        rig.offset(rig.ids["Brow%d"%i],Basis.IDENTITY,UP*(.008*breath-.008*blink+.012*tension))
        rig.offset(rig.ids["Ear%d"%i],Basis(UP,sign_*.055*sin(clock*3.9)))
        rig.offset(rig.ids["Bud%d"%i],Basis(FORWARD,.065*sin(6.7*clock+i)))
        rig.offset(rig.ids["Vestige%d"%i],Basis(RIGHT,.157*sin(5.1*clock+i)),Vector3(.0,.008*cos(clock*5.1),.012*sin(clock*3.013)))
        rig.offset(rig.ids["Gland%d"%i],Basis(RIGHT,sign_*.063*sin(5.71*clock)),Vector3(.0,.016*breath,.014*sin(clock*6.37)))
    upper_tooth=rig.frames[skull]*(Vector3(.082,1.224,1.418)*Pose.size)
    lower_tooth=rig.frames[jaw]*(Vector3(.082,1.019,1.365)*Pose.size)
    mouth=upper_tooth.lerp(lower_tooth,.5)
    bite_frame=Transform3D(Query.along(rot.x),mouth+rot.z*.046)


func _eyes(rig: Pose, target: Vector3, dt: float) -> void:
    var skull:=rig.frames[rig.ids[&"Skull"]]
    for i in 2:
        var eye:=rig.ids["Eye%d"%i]
        if lost_eyes&(1<<i):
            # Keep the socket on the cranium after the globe has gone.
            rig.offset(eye,Basis.IDENTITY)
            rig.offset(rig.ids["LidUpper%d"%i],Basis(RIGHT,.016*sin(clock*20.)))
            rig.offset(rig.ids["LidLower%d"%i],Basis.IDENTITY)
            continue
        var local:=skull.affine_inverse()*target-rig.rest[eye]
        var gaze:=Vector2(-atan2(local.y,maxf(.01,Vector2(local.x,local.z).length())),atan2(local.x,maxf(.01,local.z)))
        gaze+=saccade+Vector2(.017*sin(clock*6.+i*1.41),.012*cos(clock*3.217))
        gaze.x=clampf(gaze.x,-.367,.214)
        gaze.y=clampf(gaze.y,-.491,.491)
        eye_angles[i]=eye_angles[i].lerp(gaze,1.-exp(-dt*23.))
        rig.offset(eye,Basis(UP,eye_angles[i].y)*Basis(RIGHT,eye_angles[i].x))
        var local_blink:=pow(blink,1.+i*.24)
        var axis:=RIGHT.rotated(FORWARD,.126)
        var squint:=maxf(.0,-jaw_angle)*.28
        rig.offset(rig.ids["LidUpper%d"%i],Basis(axis,.765*local_blink+.17*gaze.x+squint))
        rig.offset(rig.ids["LidLower%d"%i],Basis(axis,-.271*local_blink+.04*gaze.x-.27*squint))


func _contact(player: CharacterBody3D) -> void:
    # Once the incisors themselves reach the target, contact starts
    # closure even if the body is still travelling through the air.
    var touching:=strike==Strike.LUNGE and thrust>head_reach*.67
    var lunging: bool=rush.can_contact()
    if latched or (strike!=Strike.CLOSE and not touching and not lunging) or not can_bite:
        return
    bite_query.transform=bite_frame
    var query:=solid.space.intersect_shape(bite_query,2)
    var chest:=player.global_position
    chest.y=mouth.y
    if not query or not visible_player or not _line(mouth,chest):
        return
    for hit in query:
        if hit.collider==player:
            if lunging:rush.caught_target()
            elif touching:
                strike=Strike.CLOSE
                contact_extension=thrust
                age=.0
            latched=true
            hits+=1
            closing_distance=(mouth-player.global_position).slide(UP).length()
            var push: Vector3=(player.global_position-mouth).slide(UP)
            var relative: Vector3=get_parent().velocity-player.velocity
            player.bitten(push,relative.dot(push.normalized()))
            snapped.emit(true,mouth)
            break


func update(dt: float, state: PhysicsDirectSpaceState3D, rig: Pose, player: CharacterBody3D, squeeze: float, load: float, lean: float) -> void:
    solid.space=state
    clock+=dt
    var panting: float=frenzy.breathing_cost*.145 if frenzy.enabled else .0
    breath_time+=dt*TAU*(respiratory_rate+.026*sin(clock*.8)+.052*clampf(load,.0,1.)+panting)
    breath=sin(breath_time)+.166*sin(breath_time*2.14+.68)
    var hunter:CharacterBody3D=get_parent()
    var eye:Vector3=player.get_node("Eyes").global_position if hunter.can_see_target else hunter.target_position()+UP*1.287
    var origin:=rig.root_frame*Vector3(0.,1.44,.36)
    visible_player=hunter.can_see_target and _line(origin,eye)
    _perception(dt,rig,eye,squeeze)
    blink=maxf(blink,pain_lid)
    var offset:Vector3=rig.root_frame.affine_inverse()*hunter.target_position()
    var predicted_range: float=windup_range+maxf(.0,assault.leap_reach()-.388)
    var ready_to_bite:=offset.z>.7 and absf(offset.x)<.876 and offset.slide(UP).length()<predicted_range
    var old_thrust:=thrust
    var old_jaw:=jaw_angle
    if rush.active():
        lockout-=dt
        jaw_angle=lerpf(.065+.058*breath,rush.jaw,rush.effort)
        thrust=rush.neck*rush.effort
    else:
        _attack(dt,ready_to_bite)
    if frenzy.enabled and strike==Strike.WATCH and not rush.active():
        jaw_angle=lerpf(jaw_angle,frenzy.jaw,frenzy.bite_effort)
        thrust=frenzy.neck*(1.-squeeze*.39)
        if not frenzy.owns_mouth() and not layers.layered and not frenzy.voice.active():
            var effort: Vector3=assault.jaws()
            jaw_angle=lerpf(jaw_angle,effort.x,effort.z)
            thrust=lerpf(thrust,effort.y,effort.z)
    if frenzy.enabled and frenzy.voice.active():
        # The breath and cervical vibration continue through a clamp.
        # Only the mandible takes precedence for those few ticks.
        var vocal:float=frenzy.voice.effort
        if strike in [Strike.CLOSE,Strike.RELEASE] or rush.phase==rush.Phase.CLAMP or frenzy.state==frenzy.Reflex.CLACK or frenzy.owns_mouth():
            vocal=.0
        elif rush.active() or strike!=Strike.WATCH:
            vocal*=.47 if frenzy.voice.pressure>.0 else .0
        if strike==Strike.RELEASE and age>.086 and not frenzy.owns_mouth():
            vocal=smoothstep(.086,.257,age)*frenzy.voice.effort
        jaw_angle=lerpf(jaw_angle,frenzy.voice.aperture,vocal)
    # Ownership may pass between a reflex, a pounce and a targeted
    # strike mid-extension. Keep the neck continuous across the handoff.
    if pain_jaw!=.0:
        var clamping:bool=strike==Strike.CLOSE or rush.phase==rush.Phase.CLAMP
        if not clamping:jaw_angle=clampf(jaw_angle+pain_jaw,-.223,open_angle+.026)
    thrust=move_toward(old_thrust,thrust,dt*3.771)
    jaw_angle=move_toward(old_jaw,jaw_angle,dt*11.87)
    _head(rig,squeeze,lean,dt)
    _eyes(rig,eye,dt)
    _contact(player)
    if jaw_angle>.097:separated=true
    if separated and jaw_angle<-.154 and not get_parent().injuries.jaw_missing:
        separated=false
        clacks+=1
        teeth_closed.emit(mouth,clampf((old_jaw-jaw_angle)/dt*.132,.52,1.3))
