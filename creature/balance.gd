extends Node
## Roll about the long axis. Positive tilt is a fall towards local +X.
## The shoulder girdle, skull and dragging belly have different response times.

const Arm=preload("res://creature/limb.gd")
const Feet=preload("res://creature/contacts.gd")
const UP:=Vector3.UP
@export var enabled:=true
@export var seed_value:=15798
@export_range(.01,.36,.005) var catch_angle:=.139
@export_range(.15,.55,.005) var tilt_limit:=.357
@export_range(.0,2.,.01) var inertia:=1.0
@export_range(.0,2.,.01) var clumsiness:=1.0
@export_range(.0,2.,.01) var reach_assist:=1.0
@export_range(.04,1.,.01) var bump_threshold:=.31
@export_group("Footing")
@export_range(.0,1.6,.01) var stagger:=1.
@export_range(.12,.9,.01) var transfer_min:=.267
@export_range(.21,1.5,.01) var transfer_max:=.583
@export_range(.0,1.4,.01) var head_lag:=1.
@onready var actor: CharacterBody3D=$".."
@onready var feet: Feet=$"../Contacts"
@onready var motor: Node=$"../Traction"
@onready var attack: Node=$"../Assault"
var rng:=RandomNumberGenerator.new()
var tilt:=.0
var rate:=.0
var neck:=.0
var neck_speed:=.0
var weight:=.0
var brace:=.0
var hand:=-1
var earlier:=0
var anchor_side:=.0
var loaded:=false
var timer:=.0
var refractory:=.0
var knocks:=0
var attempts:=0
var catches:=0
var throw_count:=0
var bump_cooldown:=.0
var bump_speed:=.0
var bump_position:=Vector3.ZERO
var bump_normal:=Vector3.ZERO
var next_slip:=.0
var slip:=.0
var last_side:=.0
var transfers:=0
var stumble:=.0
var bank_target:=.0
var follow:=.0
var turn_acceleration:=.0
var last_velocity:=Vector3.ZERO
signal bumped(point: Vector3, normal: Vector3, speed: float)
signal braced(index: int, point: Vector3, force: float)


func reset() -> void:
    rng.seed=seed_value
    tilt=.0
    rate=.0
    neck=.0
    neck_speed=.0
    weight=.0
    brace=.0
    anchor_side=.0
    timer=.0
    hand=-1
    loaded=false
    knocks=0
    attempts=0
    catches=0
    throw_count=0
    refractory=.0
    bump_cooldown=.0
    next_slip=rng.randf_range(.17,.61)
    last_side=.0
    transfers=0
    stumble=.0
    turn_acceleration=.0
    bank_target=.0
    bump_position=Vector3.ZERO
    bump_normal=Vector3.ZERO
    bump_speed=.0
    slip=.0
    follow=.0
    last_velocity=Vector3.ZERO


func commit(side: float, swing: float) -> void:
    # Abrupt change in angular momentum as the free hand reaches full span.
    if not enabled:return
    var impulse:=side*clampf(swing,.41,1.34)
    rate+=impulse*2.213
    follow=impulse*.455
    neck_speed-=impulse*.637
    throw_count+=1


func _pick_hand(side: float) -> int:
    var best:=-1
    var score:=-INF
    # Prefer the nearest open web. When the wall drops away at an outside
    # corner a grounded forelimb can take an extra step underneath the mass.
    for a in feet.arms:
        if a.side!=side or a.phase in [Arm.Phase.SNATCH,Arm.Phase.AIR]:continue
        if feet.blocked & (1<<a.id):continue
        if a.kind==Arm.Kind.HAUL and (feet.brace or feet.planted_haulers<2):continue
        var gain:float=[.15,.85,.58][a.kind]
        if a.kind!=Arm.Kind.HAUL:
            var delta:=feet.room[a.id%2]-absf((a.socket-feet.root.origin).dot(feet.lateral))
            if delta>a.reach+.392 and a.kind==Arm.Kind.HOOK:continue
        if a.phase==Arm.Phase.TRANSFER:gain+=.91
        elif a.phase==Arm.Phase.SEARCH:gain+=.61
        elif a.planted():gain+=minf(.421,a.stride)-a.load
        if gain>score:
            score=gain
            best=a.id
    return best


func _catch(prediction: float,dt: float) -> void:
    refractory-=dt
    if hand<0 and absf(prediction)>catch_angle and refractory<.0 and not feet.airborne:
        var side:=signf(prediction)
        var candidate:=_pick_hand(side)
        if candidate>=0:
            attempts+=1
            hand=candidate
            anchor_side=side
            earlier=feet.arms[hand].placements
            timer=.0
            loaded=false
    if hand>=0:
        timer+=dt
        var a:=feet.arms[hand]
        # Only a measured contact can oppose the fall. The old grip may
        # help, but is never counted as a new catch.
        if a.planted() and a.placements>earlier and a.load>.015 and not loaded:
            loaded=true
            catches+=1
            braced.emit(hand,a.hold.point,a.load*motor.mass*9.81)
        var away:=anchor_side*tilt<.036 and anchor_side*rate<.064
        if feet.airborne or timer>.734 or (timer>.148 and loaded and away):
            hand=-1
            anchor_side=.0
            refractory=.235
    feet.catch_hand=hand
    feet.catch_age=timer
    feet.catch_side=anchor_side
    feet.catch_load=clampf(absf(prediction)/.215,.39,1.) if hand>=0 else .0


func advance(dt: float) -> void:
    if not enabled:return
    bump_cooldown-=dt
    var v:Vector3=motor.velocity
    var speed:=v.length()
    var moving:=smoothstep(.26,1.24,speed) if not actor.stop else .0
    var grounded:bool=not motor.in_flight
    var effort:=moving if grounded else .0
    var fury:float=actor.rage.pace
    var space:=1.-feet.squeeze*(.636-.223*fury)
    var roll_limit:=tilt_limit*(1.+.315*fury)
    var x:=feet.lateral
    var angular:float=motor.yaw_speed
    var acceleration:=x.dot(v-last_velocity)/dt
    last_velocity=v
    var corner:=angular*speed
    turn_acceleration=lerpf(turn_acceleration,clampf(corner*.72+.28*acceleration,-3.1,3.1),1.-exp(-dt*7.26))
    # The upper mass continues outward when the contact forces change
    # the heading. Load imbalance adds a smaller, irregular side impulse.
    var moment:=.0
    var support:=.0
    for a in feet.arms:
        if not a.planted():continue
        var lever:float=(a.hold.point-motor.center).dot(x)
        moment+=a.load*lever
        if lever*tilt>.0:
            var height:=a.hold.point.y
            var normal_load:=absf(x.dot(a.hold.normal))
            support+=a.load*(absf(lever)+normal_load*height*.8)
    weight=lerpf(weight,moment,1.-exp(-dt*9.7))
    # A change of load can throw the upper mass past the supporting
    # arm. Distance travelled and real support govern the next transfer.
    var cadence:=clampf(speed*.73,.0,1.57) if grounded and not actor.stop else .0
    next_slip-=dt*cadence*(1.+.217*fury)
    if next_slip<=.0 and feet.valid_count>0 and cadence>.15:
        var outward:float=-signf(weight)
        if last_side!=.0 and (outward==.0 or rng.randf()<.71):outward=-last_side
        if absf(corner)>.438 and rng.randf()<.68:outward=-signf(corner)
        if outward==.0:outward=1. if rng.randf()<.5 else -1.
        last_side=outward
        transfers+=1
        var gain:=clampf(.56+.31*speed+.37*absf(weight),.53,1.32)
        var effort_scale:float=1.-.69*smoothstep(.03,.194,absf(follow))
        var transfer:=outward*clumsiness*stagger*gain*effort_scale*(1.+fury*.864)
        slip=transfer*rng.randf_range(.192,.428)
        rate+=slip*1.72*space
        neck_speed-=slip*1.056
        if rng.randf()<.266+.179*absf(corner)+.225*fury:
            stumble=transfer*rng.randf_range(.298,.633)
        next_slip=rng.randf_range(transfer_min,maxf(transfer_max,transfer_min))
    slip*=exp(-dt*4.86)
    stumble*=exp(-dt*2.824)
    var imbalance:float=(-turn_acceleration*.427*inertia-.18*weight+slip+.331*stumble)*effort
    var reach:float=attack.reach_bias
    # The belly has to drag a short distance on its side before the
    # supports can right it. A planted catch accelerates the recovery.
    var distance:=dt*(.31+speed*(1.243 if loaded else .923))
    follow*=exp(-distance) if grounded else .986
    var exhaustion:=smoothstep(.012,.148,absf(follow))
    bank_target=clampf((1.-.86*exhaustion)*imbalance+reach+follow,-roll_limit,roll_limit)*space
    _catch(tilt+.104*rate+.26*bank_target if effort>.05 else .0,dt)
    var restored:=clampf(support,0.,1.)
    brace=lerpf(brace,restored,1.-exp(-dt*13.8))
    var spring:=32.+brace*12.
    if loaded and hand>=0:spring+=22.4*brace
    var restoring:=tilt*(spring+brace*8.9)
    for i in 2:
        var a:=feet.arms[i]
        if a.planted() and a.hold.brace_wall:
            # Compression produces a restoring moment about the ventral
            # contact patch, proportional to height and measured reaction.
            var force:=maxf(.0,a.force.dot(a.hold.normal))
            restoring+=a.side*force*a.hold.point.y/(motor.mass*.522)
    var angular_force:=bank_target*(38.+fury*9.68)-restoring-rate*(6.85+1.84*brace-.826*fury)
    var max_rate:=2.61+fury*.813
    rate=clampf(rate+angular_force*dt,-max_rate,max_rate)
    tilt+=rate*dt
    var stop:=roll_limit*space
    if absf(tilt)>stop:
        tilt=signf(tilt)*stop
        if tilt*rate>.0:rate*=-.163
    var momentum:float=-turn_acceleration*.192*inertia*effort+slip*.637+stumble*.77
    var to:float=clampf(tilt*.786+momentum*head_lag,-.528,.528)
    neck_speed+=((to-neck)*84.-neck_speed*9.161)*dt
    neck+=clampf(neck_speed,-2.76,2.76)*dt
    if absf(neck)>.486:
        neck=signf(neck)*.486
        if neck_speed*neck>.0:neck_speed*=-.142


func drift() -> float:
    var overreach:=smoothstep(.01,.179,absf(follow))
    var fall:=tilt*(1.371+1.28*overreach)+rate*.112
    return clampf(fall,-.902,.902)*reach_assist*(1.-feet.squeeze*.93)*(1.+actor.rage.pace*.645) if enabled else .0


func head_impact(point: Vector3,normal: Vector3,speed: float) -> void:
    if not enabled or speed<bump_threshold or bump_cooldown>.0 or absf(normal.y)>.686:return
    bump_cooldown=.382
    knocks+=1
    bump_normal=normal
    bump_speed=speed
    bump_position=point
    var kick:Vector3=actor.global_basis.transposed()*normal*minf(1.7,speed*.86)
    neck_speed+=kick.x*1.86
    rate+=kick.x*.591
    actor.frenzy.flinch(kick*.731)
    bumped.emit(point,normal,speed)
