extends Node
## Short-lived muscle commands. The mandible, neck and torso have separate
## responses to the same impulse. This node cannot change the root transform
## or hit a target. Propulsion is still limited by the actual hand forces.

const Voice=preload("res://creature/voice.gd")
enum Reflex { QUIET, INHALE, REACH, CLACK, REST, RETCH, SPIT }
enum Tic { CANT, PECK, SHAKE, FLINCH, GRIND }
@export var enabled:=true
@export var seed_value:=309375
@export_group("Drive")
@export_range(.0,1.5,.01) var exertion:=1.
@export_range(.0,.56,.01) var surge:=.393
@export_range(.0,.22,.005) var stumble:=.105
@export_range(.0,.12,.005) var shoulder_drop:=.074
@export_range(.0,1.4,.01) var hand_spasms:=1.
@export_group("Muzzle")
@export_range(.1,2.4,.01) var aggression:=1.
@export_range(.05,.46,.005) var maximum_extension:=.397
@export_range(.0,29.,.5) var roll_limit:=21.
@export_range(.0,1.8,.01) var tic_intensity:=1.
@export_range(.15,5.,.01) var pause_min:=1.05
@export_range(.4,7.,.01) var pause_max:=2.68
@export_range(1,6) var maximum_burst:=4
@export_group("Vocalisation")
@export var roar_enabled:=true
@export_range(.0,1.,.01) var double_chance:=.496
@export_range(.097,.284,.001) var gasp_min:=.162
@export_range(.126,.418,.001) var gasp_max:=.237
@export_range(.68,1.56,.01) var scream_min:=.997
@export_range(.78,1.68,.01) var scream_max:=1.363
@export_range(.0,5.,.05) var shudder_degrees:=2.17
@export_range(4.,15.,.1) var shudder_hz:=8.79
@export_range(2.,21.,.1) var roar_interval:=8.6
@export_group("Regurgitation")
@export var spit_enabled:=true
@export_range(2.,40.,.1) var interval_min:=9.4
@export_range(2.,60.,.1) var interval_max:=18.2

signal bark(strength: float)
signal chatter(strength: float)
signal exhaled
signal inrush
signal roared(seconds: float)
signal retching
signal expulsion(strength: float)
var random:=RandomNumberGenerator.new()
var voice:=Voice.new()
var clock:=.0
var state:=Reflex.QUIET
var age:=.0
var duration:=.0
var arousal:=.0
var remaining:=0
var next_burst:=.0
var next_spit:=.0
var fury:=.0
var next_roar:=.0
var roars:=0
var roar_strength:=.0
var vibration:=Vector3.ZERO
var phase:=.0
var inhale_pressure:=.0
var movement_block:=false
var recovering:=false
var next_tic:=.0
var next_push:=.0
var tic:=Tic.CANT
var tic_time:=.0
var tic_target:=Vector3.ZERO
var bias:=.0
var intensity:=.0
var neck:=.0
var neck_speed:=.0
var jaw:=.0
var bite_effort:=.0
var head:=Vector3.ZERO
var head_speed:=Vector3.ZERO
var muscles:=Vector3.ZERO
var muscles_velocity:=Vector3.ZERO
var pulse:=.0
var power:=.0
var power_target:=.0
var weight_bias:=.0
var breathing_cost:=.0
var attempts:=0
var volleys:=0
var jerks:=0
var spits:=0
var turn_reaction:=.0
var pattern_mask:=0
var trauma:=Vector3.ZERO


func reset() -> void:
    random.seed=seed_value
    voice.reset(seed_value)
    clock=.0
    state=Reflex.QUIET
    age=.0
    duration=.0
    remaining=0
    next_burst=random.randf_range(.57,1.03)
    next_spit=random.randf_range(3.13,5.49)
    next_tic=random.randf_range(.13,.41)
    next_roar=random.randf_range(2.29,3.02)
    roars=0
    phase=.0
    roar_strength=.0
    inhale_pressure=.0
    vibration=Vector3.ZERO
    movement_block=false
    recovering=false
    next_push=.22
    tic_time=.0
    arousal=.0
    tic_target=Vector3.ZERO
    jaw=.0
    bite_effort=.0
    neck=.0
    neck_speed=.0
    head=Vector3.ZERO
    head_speed=Vector3.ZERO
    muscles=Vector3.ZERO
    muscles_velocity=Vector3.ZERO
    pulse=.0
    power=.0
    power_target=.0
    weight_bias=.0
    breathing_cost=.0
    intensity=.0
    attempts=0
    volleys=0
    jerks=0
    spits=0
    turn_reaction=.0
    pattern_mask=0
    trauma=Vector3.ZERO


func plant(index: int, speed: float) -> void:
    if not enabled or clock<.13 or speed<.14: return
    var strength:=clampf(speed*.76,.0,1.34)*exertion
    var side:=1. if index%2==1 else -1.
    if index<2:
        muscles_velocity+=Vector3(-.72,.34,-side*1.13)*strength
        head_speed.z+=side*.411*strength
        weight_bias=side*random.randf_range(.57,1.)*strength
        pulse=maxf(pulse,strength)
    elif index<4:
        muscles_velocity.z-=side*.28*strength


func flinch(local_impulse: Vector3) -> void:
    if not enabled: return
    trauma=(trauma+local_impulse).limit_length(1.45)
    head_speed+=Vector3(-trauma.y+trauma.z,trauma.x,-trauma.x)*3.46
    muscles_velocity+=Vector3(-.7,trauma.z*.33,-trauma.x)*.91


func _begin(reflex: int, seconds: float) -> void:
    state=reflex
    age=.0
    duration=seconds


func _inhale() -> void:
    remaining-=1
    intensity=random.randf_range(.68,1.08)
    bias=random.randf_range(-1.,1.)
    _begin(Reflex.INHALE,random.randf_range(.084,.164))


func owns_mouth() -> bool:
    return state in [Reflex.RETCH,Reflex.SPIT]


func cry(paired: int=-1) -> void:
    if not owns_mouth():voice.begin(self,paired)


func snap_burst(count:int) -> void:
    if not enabled or owns_mouth() or count<1:return
    remaining=count
    volleys+=1
    _inhale()


func retch() -> void:
    if not enabled or not spit_enabled or owns_mouth():return
    remaining=0
    _begin(Reflex.RETCH,random.randf_range(.32,.54))
    retching.emit()


func _schedule(can_reach: bool, sees: bool, dt: float) -> void:
    age+=dt*(1.+.139*fury) if state not in [Reflex.RETCH,Reflex.SPIT] else dt
    if not can_reach:
        remaining=0
        if state!=Reflex.QUIET:
            _begin(Reflex.QUIET,.0)
            next_burst=clock+random.randf_range(.34,.95)
        return
    if state==Reflex.QUIET:
        if movement_block or voice.active(): return
        if spit_enabled and clock>=next_spit:
            retch()
        elif clock>=next_burst and sees and not recovering:
            snap_burst(random.randi_range(1 if maximum_burst==1 or random.randf()<.17 else 2,maximum_burst))
        return
    if age<duration: return
    match state:
        Reflex.INHALE:
            _begin(Reflex.REACH,random.randf_range(.11,.188))
            neck_speed+=1.36*intensity
            head_speed+=Vector3(-1.06,bias*1.17,bias*1.24)*intensity
            muscles_velocity.y-=.53
            attempts+=1
            bark.emit(intensity)
        Reflex.REACH:
            _begin(Reflex.CLACK,random.randf_range(.072,.127))
            neck_speed-=1.57*intensity
            head_speed+=Vector3(1.85,-bias*1.62,-bias*1.14)*intensity
            chatter.emit(intensity)
        Reflex.CLACK:
            _begin(Reflex.REST,random.randf_range(.057,.163))
        Reflex.REST:
            if remaining>0 and sees:
                _inhale()
            else:
                next_burst=clock+random.randf_range(pause_min,maxf(pause_max,pause_min))/aggression
                _begin(Reflex.QUIET,.0)
        Reflex.RETCH:
            _begin(Reflex.SPIT,random.randf_range(1.158,1.306))
            intensity=random.randf_range(.84,1.27)
            next_spit=clock+random.randf_range(interval_min,maxf(interval_min,interval_max))
            muscles_velocity.y+=.31
            head_speed.x+=1.18
            neck_speed+=.48
            spits+=1
            expulsion.emit(intensity)
        Reflex.SPIT:
            _begin(Reflex.REST,.19)
            muscles_velocity.x-=.52


func _twitch() -> void:
    var direction:=1. if random.randf()>.5 else -1.
    var a:=random.randf_range(.53,1.22)*tic_intensity
    tic=(tic+random.randi_range(1,4))%5
    pattern_mask|=1<<tic
    jerks+=1
    next_tic=clock+random.randf_range(.34,1.11)/aggression
    tic_time=random.randf_range(.066,.237)
    match tic:
        Tic.CANT:
            tic_target=Vector3(-.027,direction*.08,-direction*.37)*a
        Tic.PECK:
            tic_target=Vector3(.207,direction*.065,direction*.058)*a
            neck_speed+=1.57*a
        Tic.SHAKE:
            tic_target=Vector3(-.03,direction*.23,-direction*.163)*a
            head_speed-=tic_target*12.
        Tic.FLINCH:
            tic_target=Vector3(-.172,direction*.12,direction*.187)*a
            muscles_velocity.x+=.64
        Tic.GRIND:
            tic_target=Vector3(.035,-direction*.149,-direction*.127)*a
            chatter.emit(.34*a)


static func contraction(t:float) -> float:
    return smoothstep(.0,.132,t)*(1.-smoothstep(.161,.349,t))+.778*smoothstep(.316,.516,t)*(1.-smoothstep(.547,.827,t))


func _gait(dt: float, strength: float, pressure: float, movement: float, turn: float) -> void:
    if clock>=next_push:
        if power_target>.1:
            power_target=-random.randf_range(.57,1.05)
            next_push=clock+random.randf_range(.163,.342)
        else:
            power_target=random.randf_range(.55,1.11)
            next_push=clock+random.randf_range(.265,.654)
    power=lerpf(power,power_target*strength*(1.-pressure*.83),1.-exp(-dt*12.7))
    pulse*=exp(-dt*10.4)
    weight_bias*=exp(-dt*3.84)
    turn_reaction=lerpf(turn_reaction,turn,1.-exp(-dt*6.2))
    var scale:=movement*exertion*(1.-pressure*.64)*(1.+fury*.481)
    var target:=Vector3(shoulder_drop*(power-.65*pulse),-.032*power+.031*pulse,-stumble*weight_bias-.047*turn_reaction)*scale
    if state==Reflex.RETCH:
        var brace:=smoothstep(.0,.204,age)
        target+=Vector3(.034,-.034,.029)*brace
        inhale_pressure+=brace*.866
    elif state==Reflex.SPIT:
        var fold:=contraction(age)
        target+=Vector3(-.055,.052,-.026)*fold
        inhale_pressure-=fold*.851
    muscles_velocity+=((target-muscles)*153.-muscles_velocity*10.7)*dt
    muscles+=muscles_velocity.limit_length(1.48)*dt
    muscles.x=clampf(muscles.x,-.094,.093)
    muscles.y=clampf(muscles.y,-.072,.075)
    muscles.z=clampf(muscles.z,-.124,.124)
    breathing_cost=clampf((power*.34+.56*strength+.14*pulse),.0,1.2)


func update(dt: float, offset: Vector3, sees: bool, attacking: bool, stationary: bool, squeeze: float, speed: float, turn: float) -> void:
    if not enabled: return
    clock+=dt
    var distance:=offset.slide(Vector3.UP).length()
    var watching:=sees and offset.z>.0 and offset.z>absf(offset.x)*.39
    var moving:=smoothstep(.07,.79,speed)
    var desire:=.28+.58*float(watching)+.27*moving if not stationary else .0
    arousal=lerpf(arousal,clampf(desire,.0,1.),1.-exp(-dt*(6.8 if desire>arousal else 2.3)))
    var free:=not stationary and not attacking and distance>2.87
    var reflex_ready:=recovering and distance>1.86 and spit_enabled and clock>=next_spit
    if roar_enabled and clock>=next_roar and not stationary and watching and not recovering and not voice.active() and distance>2.31 and not owns_mouth():
        cry()
    voice.update(self,dt)
    var ongoing:=owns_mouth() and not stationary
    _schedule(ongoing or ((free or reflex_ready) and (watching or state!=Reflex.QUIET)),watching,dt)
    if clock>=next_tic and not stationary and not attacking and not owns_mouth():
        _twitch()
    tic_time-=dt
    if tic_time<.0: tic_target*=exp(-dt*19.)
    if tic==Tic.SHAKE and tic_time>0. and tic_time<.067:
        tic_target.y*= -1.
        tic_target.z*= -1.
        tic_time=.0
    var look:=tic_target*arousal*(.28 if attacking else 1.)
    var thrust:=.0
    var gape:=.0
    var active:=.0
    roar_strength=voice.pressure
    phase=voice.phase
    vibration=voice.vibration
    inhale_pressure=voice.breath
    look+=voice.aim
    match state:
        Reflex.INHALE:
            thrust=-.087
            gape=.265
            active=1.
            look+=Vector3(.06,bias*.08,bias*.118)
        Reflex.REACH:
            thrust=maximum_extension*intensity
            gape=.314
            active=1.
            look+=Vector3(-.119,-bias*.056,bias*.077)
        Reflex.CLACK:
            thrust=.066
            gape=-.295
            active=1.
            look+=Vector3(.096,bias*.118,-bias*.142)
        Reflex.REST:
            thrust=-.051
            gape=-.133
            active=.63
        Reflex.RETCH:
            thrust=-.098
            gape=-.106+.13*smoothstep(duration-.122,duration,age)
            active=.847
            look+=Vector3(-.139,.053,.107)*smoothstep(.0,.146,age)
            look.z+=.046*sin(age*34.)
        Reflex.SPIT:
            var fold:=contraction(age)
            var drain:=smoothstep(.813,duration,age)
            thrust=.053+.056*fold-.068*drain
            gape=.317+.077*fold-.159*drain
            active=1.
            look+=Vector3(.131+.091*fold-.112*drain,.043-.071*fold,-.088+.087*drain)
        _:
            if tic==Tic.GRIND and tic_time>0.:
                active=.78
                gape=-.187
            elif not stationary:
                active=.36
                gape=.073+.077*sin(16.74*clock+sin(clock*7.13))
    if voice.active() and not owns_mouth():
        # A swallow or a bite can still move the larynx independently.
        var vocal:=voice.effort*(.31 if state in [Reflex.REACH,Reflex.CLACK] else 1.)
        thrust=lerpf(thrust,voice.pull,vocal)
    _gait(dt,arousal if free else .0,squeeze,moving,turn)
    var omega:=21.4 if state!=Reflex.QUIET else 16.3
    head_speed+=((look-head)*omega*omega-head_speed*omega*1.14)*dt
    head+=head_speed.limit_length(5.05)*dt
    head.x=clampf(head.x,-.198,.209)
    head.y=clampf(head.y,-.24,.24)
    head.z=clampf(head.z,-deg_to_rad(roll_limit),deg_to_rad(roll_limit))
    var stiffness:=22.8 if thrust>neck else 19.8
    neck_speed+=((thrust-neck)*stiffness*stiffness-1.42*stiffness*neck_speed)*dt
    neck=clampf(neck+clampf(neck_speed,-3.69,4.73)*dt,-.102,maximum_extension*1.08)
    jaw=lerpf(jaw,gape,1.-exp(-dt*(47. if state==Reflex.CLACK else 29.)))
    bite_effort=lerpf(bite_effort,active,1.-exp(-dt*29.))
    trauma*=exp(-dt*4.76)
