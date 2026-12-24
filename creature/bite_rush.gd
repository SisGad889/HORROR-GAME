extends Node
## A short ground rush. Propulsion is a request to Traction. Each bite has
## a new aim, actual opening and closing thresholds and a physical hit test.

enum Phase { IDLE, LOAD, OPEN, DRIVE, CLAMP, RECOVER }

@export var enabled:=true
@export var seed_value:=54716
@export_range(2.,21.,.1) var interval:=7.16
@export_range(1.3,2.7,.01) var charge_speed:=2.17
@export_range(.68,1.33,.01) var tempo:=1.
@export_range(4.,28.,.25) var tilt_limit:=18.5
@export_range(.0,1.,.01) var fourth_bite_chance:=.55
@export_range(.8,2.4,.01) var recovery_time:=.86
@onready var actor: CharacterBody3D=get_parent()
@onready var feet: Node=$"../Contacts"
@onready var attack: Node=$"../Assault"
@onready var face: Node=$"../Behavior"
@onready var frenzy: Node=$"../Frenzy"
@onready var motor: Node=$"../Traction"

var rng:=RandomNumberGenerator.new()
var clock:=.0
var next_rush:=.0
var phase:=Phase.IDLE
var age:=.0
var progress:=.0
var duration:=.0
var number:=0
var count:=0
var volleys:=0
var completed:=0
var closures:=0
var interrupted:=0
var caught:=false
var initial_distance:=.0
var reach:=.0
var gape:=.0
var neck:=.0
var jaw:=.0
var thrust:=.0
var effort:=.0
var bias:=1.
var attitude:=Vector3.ZERO
var angular_velocity:=Vector3.ZERO
var direction:=Vector3.ZERO
var stationary:=.0
var in_passage:=false
var narrow_volleys:=0

signal started(bites: int, distance: float)
signal closed(index: int, caught_target: bool)
signal ended(bites: int, interrupted_early: bool)


func reset() -> void:
    rng.seed=seed_value
    clock=.0
    phase=Phase.IDLE
    age=.0
    next_rush=rng.randf_range(.874,1.292)
    count=0
    number=0
    volleys=0
    narrow_volleys=0
    in_passage=false
    completed=0
    closures=0
    interrupted=0
    thrust=.0
    effort=.0
    stationary=.0
    attitude=Vector3.ZERO
    angular_velocity=Vector3.ZERO
    direction=Vector3.ZERO


func active() -> bool:
    return phase!=Phase.IDLE


func can_contact() -> bool:
    return (phase==Phase.DRIVE and face.thrust>reach*.641) or (phase==Phase.CLAMP and age<.06)


func _step(target: Phase, length: float) -> void:
    phase=target
    age=.0
    duration=length/(tempo*(1.+frenzy.fury*.174))


func _begin(distance: float) -> void:
    count=4 if rng.randf()<fourth_bite_chance else 3
    number=0
    volleys+=1
    initial_distance=distance
    caught=false
    stationary=.0
    neck=face.thrust
    jaw=face.jaw_angle
    _step(Phase.LOAD,rng.randf_range(.112,.183))
    bias=1. if rng.randf()<.5 else -1.
    direction=Vector3(.102,-bias*.084,bias*.178)
    attack.next_jump=maxf(attack.next_jump,clock+1.86)
    attack.next_grab=maxf(attack.next_grab,clock+2.55)
    feet.brace=false
    frenzy.muscles_velocity.x-=.67
    frenzy.inrush.emit()
    actor.layers.on_rush()
    started.emit(count,distance)


func _open() -> void:
    number+=1
    face.latched=false
    face.attempts+=1
    bias=-bias if rng.randf()<.86 or number==2 else bias
    var last:=number==count
    var roll:=deg_to_rad(tilt_limit)*bias*rng.randf_range(.47,1.01)
    direction=Vector3(rng.randf_range(-.158,-.047),-bias*rng.randf_range(.038,.145),roll)
    reach=face.head_reach*(rng.randf_range(.98,1.16) if last else rng.randf_range(.738,1.065))
    gape=rng.randf_range(.315,.398) if last else rng.randf_range(.23,.369)
    _step(Phase.OPEN,rng.randf_range(.066,.113))
    frenzy.head_speed+=Vector3(-.48,.65*bias,-.137*bias)
    frenzy.muscles_velocity+=Vector3(.337,-.249,.71*bias)
    frenzy.bark.emit(rng.randf_range(.492,.838))


func _close() -> void:
    direction+=Vector3(.143,.094*bias,-.186*bias)
    angular_velocity+=Vector3(1.17,bias*.93,-bias*1.52)
    frenzy.muscles_velocity+=Vector3(-.49,.308,-.538*bias)
    _step(Phase.CLAMP,rng.randf_range(.063,.097))


func caught_target() -> void:
    caught=true
    if phase==Phase.DRIVE:_close()


func _recover(aborted: bool) -> void:
    if aborted:interrupted+=1
    else:completed+=1
    next_rush=clock+interval*rng.randf_range(.743,1.24)*(1.-.619*frenzy.fury)
    face.lockout=recovery_time if caught else .246
    direction=Vector3.ZERO
    _step(Phase.RECOVER,.263)
    ended.emit(number,aborted)


func _aim(dt: float) -> void:
    var spring:=23. if phase!=Phase.RECOVER else 15.
    angular_velocity+=dt*((direction-attitude)*spring*spring-angular_velocity*spring*1.287)
    attitude+=angular_velocity.limit_length(5.61)*dt
    attitude.z=clampf(attitude.z,-deg_to_rad(tilt_limit),deg_to_rad(tilt_limit))


func advance(dt: float) -> void:
    clock+=dt
    age+=dt
    var local:=actor.to_local(actor.target_position())
    var distance:=local.slide(Vector3.UP).length()
    var tracking: bool=enabled and frenzy.enabled and attack.enabled and face.can_bite and not actor.stop and face.visible_player
    var forward: bool=local.z>1.46*absf(local.x) and absf(motor.steering)<.363
    if phase==Phase.IDLE:
        var folded:bool=frenzy.fury>.44 and feet.squeeze>.147
        var narrow:bool=folded and feet.room[0]+feet.room[1]<2.832
        var ready_at:=next_rush
        if narrow:ready_at-=.863*frenzy.fury
        if not tracking or not forward or clock<ready_at or distance<3.36-.61*frenzy.fury or distance>9.23+1.21*frenzy.fury:return
        if attack.reaching or attack.stage!=attack.Stage.CHASE or face.strike!=0 or face.lockout>.0:return
        if frenzy.owns_mouth() or feet.blocked or feet.valid_count<2:return
        if feet.planted_haulers==0 or not actor.is_on_floor():return
        if folded:
            if not attack.bite_lane():return
        elif feet.squeeze>.147 or not attack._clear_lane():return
        in_passage=narrow
        if narrow:narrow_volleys+=1
        _begin(distance)
    if phase!=Phase.RECOVER:
        stationary=stationary+dt if feet.valid_count==0 else .0
        if not tracking or stationary>.123 or (feet.squeeze>.414 and frenzy.fury<.44) or local.z<.52 or absf(motor.steering)>.761:
            _recover(true)
    progress=clampf(age/maxf(.001,duration),.0,1.)
    effort=1.
    match phase:
        Phase.LOAD:
            thrust=-.34
            neck=-.075
            jaw=-.101
            if age>=duration:_open()
        Phase.OPEN:
            thrust=1.
            jaw=gape
            neck=.011
            if age>=duration and (face.jaw_angle>=gape*.87 or age>.136):
                _step(Phase.DRIVE,rng.randf_range(.066,.106))
        Phase.DRIVE:
            thrust=1.
            jaw=gape
            neck=reach
            if age>=duration and face.thrust>reach*.832:_close()
        Phase.CLAMP:
            thrust=.886
            neck=reach*(1.-.548*smoothstep(.041,.125,age))
            jaw=face.snap_angle
            if age>=duration and (face.jaw_angle<-.171 or age>.131):
                closures+=1
                closed.emit(number,face.latched)
                if not face.latched:face.snapped.emit(false,face.mouth)
                if number<count:_open()
                else:_recover(false)
        Phase.RECOVER:
            thrust=lerpf(.72,.0,smoothstep(.0,.8,progress))
            effort=1.-smoothstep(.0,1.,progress)
            if progress>=1.:
                phase=Phase.IDLE
                thrust=.0
                effort=.0
                angular_velocity=Vector3.ZERO
                attitude=Vector3.ZERO
    _aim(dt)
