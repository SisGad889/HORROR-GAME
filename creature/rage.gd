extends RefCounted
## The first overflow at the moving lip starts the second phase. The chase
## still runs in real time. Only recruitment, coordination and the reflex
## clocks change. A missed support cannot generate forward momentum.

signal started(point:Vector3)
signal stumbled(point:Vector3, force:float)

var actor:CharacterBody3D
var is_active:=false
var armed:=false
var level:=.0
var age:=.0
var rng:=RandomNumberGenerator.new()
var stumbles:=0
var shocks:=0
var trip:=.0
var injured_side:=.0
var strain:=.0
var capacity:=.0
var cool:=.0
var step_cool:=.0
var demand:=1.
var pace:=.0


func setup(body:CharacterBody3D) -> void:
    actor=body
    actor.blood.overflow.connect(_on_overflow)
    actor.balance.bumped.connect(_on_head_contact)


func reset() -> void:
    armed=false
    is_active=false
    level=.0
    age=.0
    stumbles=0
    shocks=0
    trip=.0
    injured_side=.0
    strain=.0
    capacity=.0
    cool=.0
    step_cool=.0
    demand=1.
    pace=.0
    rng.seed=actor.balance.seed_value^0x4ab3d9


func _on_overflow(at:Vector3) -> void:
    if is_active or not armed or actor.dead:return
    is_active=true
    capacity=rng.randf_range(1.47,2.38)
    # Reserve room for the first inhale after the throat clears.
    var rush:Node=actor.rush
    rush.next_rush=minf(rush.next_rush,rush.clock+rng.randf_range(1.03,1.66))
    var mood:Node=actor.frenzy
    mood.next_roar=minf(mood.next_roar,mood.clock+.76)
    started.emit(at)


func _shock(at:Vector3,intensity:float) -> void:
    var player:CharacterBody3D=actor.player
    if not player.enabled or player.tremor_scale<=.0:return
    var local:=player.to_local(at)
    var d:=local.length()
    if d>13.5:return
    # Ground-borne vibration remains perceptible behind the nearest wall.
    var gain:=intensity*player.tremor_scale*(1.-smoothstep(1.5,13.5,d)) as float
    if not player.is_on_floor():gain*=.23
    if gain<.006:return
    var lean:=clampf(local.x/maxf(d,.35),-.87,.87)
    var impulse:=Vector2(-1.,lean*.54+.164*sin(47.98*age+at.z*.58))*gain
    player.tremor_velocity=(player.tremor_velocity+impulse).limit_length(2.15*player.tremor_scale)
    shocks+=1


func _on_head_contact(at:Vector3,_normal:Vector3,speed:float) -> void:
    if level<.05:return
    var hit:=smoothstep(.31,2.93,speed)*level
    _shock(at,.196+.539*hit)
    strain+=hit*.314
    # Rubbing the wall does not reset a stumble.
    trip=maxf(trip,.393*hit)


func plant(index:int,point:Vector3) -> void:
    if pace<.023 or index>1 or step_cool>.0:return
    var arm=actor.contacts.arms[index]
    if not arm.grounded():return
    step_cool=.102
    var speed:float=actor.motor.velocity.length()
    var weight:=clampf(.55+float(arm.side)*actor.balance.tilt,.12,1.)
    _shock(point,pace*(.082+.086*weight+.129*smoothstep(1.21,3.04,speed)))


func _trip(corner:float) -> void:
    var b:Node=actor.balance
    var motor:Node=actor.motor
    # A heavily loaded palm slides out when the torso overtakes it. Carry
    # the existing roll into the next placement and drop that shoulder.
    injured_side=signf(.67*b.tilt+.087*b.rate-.089*corner+b.weight*.13)
    if injured_side==.0:injured_side=1. if rng.randf()<.5 else -1.
    var force:=clampf(.3+motor.velocity.length()*.189+.072*absf(corner),.35,1.)*level
    trip=force
    var roll:=force*injured_side*(1.-actor.contacts.squeeze*.448) as float
    b.stumble+=.713*roll
    b.slip+=.323*roll
    b.rate=clampf(b.rate+1.48*roll,-3.12,3.12)
    b.neck_speed-=1.409*roll
    actor.frenzy.muscles_velocity+=Vector3(.533*force,-.948*force,-.992*roll)
    cool=rng.randf_range(.62,1.31)
    strain=.0
    capacity=rng.randf_range(1.38,2.23)
    stumbles+=1
    var point:Vector3=motor.center+actor.global_basis.x*injured_side*.65
    point.y=.064
    stumbled.emit(point,force)
    _shock(point,force*.618)


func advance(dt:float) -> void:
    if not is_active or actor.dead:return
    age+=dt
    level=smoothstep(.03,.784,age)
    var motor:Node=actor.motor
    var balance:Node=actor.balance
    var speed:float=motor.velocity.length()
    var velocity:=smoothstep(.174,1.58,speed)
    pace=level*velocity if not actor.stop else .0
    step_cool-=dt
    cool-=dt
    trip=move_toward(trip,.0,dt*1.72)
    var corner:float=motor.yaw_speed*speed
    if not actor.stop and not motor.in_flight and actor.is_on_floor() and cool<=.0:
        var asymmetry:=absf(balance.weight)+.48*absf(balance.tilt)+.089*absf(balance.rate)
        var support:=1.-minf(1.,actor.contacts.valid_count*.25)
        var load:=.163+.92*asymmetry+.144*absf(corner)+.441*support
        strain+=speed*dt*load*pace
        if strain>capacity and actor.contacts.valid_count>0 and speed>1.17:
            _trip(corner)
    # Aim for a sprint. During a stumble the supporting pair has to brake
    # the body under real load before it can pull forward again.
    var tilt_loss:=smoothstep(.173,.444,absf(balance.tilt))
    var brake:=minf(.73,.692*trip+.128*tilt_loss+.077*absf(corner))
    demand=(1.+1.195*level)*(1.-level*brake)

