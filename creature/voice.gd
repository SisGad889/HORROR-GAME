extends RefCounted
## Respiration has its own clock. A jaw lock can muffle the cry but cannot
## stop the chest, head shake or the recoil between two successive calls.
enum Stage { SILENT, INTAKE, EXHALE, GASP, RECOVER }
var stage:=Stage.SILENT
var remaining:=0
var age:=.0
var length:=.0
var phase:=.0
var bias:=.0
var intensity:=.0
var pitch:=.0
var pressure:=.0
var vibration:=Vector3.ZERO
var aperture:=.0
var pull:=.0
var aim:=Vector3.ZERO
var effort:=.0
var breath:=.0
var gap:=.0
var two:=false
var second:=false
var pairs:=0
var random:=RandomNumberGenerator.new()


func reset(seed_value:int) -> void:
    random.seed=seed_value+187307
    stage=Stage.SILENT
    age=.0
    phase=.0
    vibration=Vector3.ZERO
    aim=Vector3.ZERO
    effort=.0
    breath=.0
    pull=.0
    pressure=.0
    two=false
    second=false
    pairs=0


func active() -> bool:
    return stage!=Stage.SILENT


func _step(target:Stage,seconds:float) -> void:
    stage=target
    age=.0
    length=seconds


func begin(f,paired:int=-1) -> void:
    if active() or not f.roar_enabled or not f.enabled:return
    two=random.randf()<f.double_chance+f.fury*.209 if paired<0 else paired>0
    second=false
    remaining=2 if two else 1
    bias=random.randf_range(-1.,1.)
    intensity=random.randf_range(.832,1.108)
    _step(Stage.INTAKE,random.randf_range(.181,.312))
    f.inrush.emit()


func _out(f) -> void:
    second=two and remaining==1
    remaining-=1
    var duration:=random.randf_range(f.scream_min,maxf(f.scream_max,f.scream_min))
    if two:
        if second:
            pairs+=1
            bias=-signf(bias)*random.randf_range(.42,1.)
            intensity=random.randf_range(.986,1.155)
            duration*=random.randf_range(.92,1.124)
        else:
            duration=random.randf_range(.572,.782)
    _step(Stage.EXHALE,duration)
    phase=random.randf()*TAU
    f.roars+=1
    f.head_speed+=Vector3(-1.07,bias*.73,-bias)*(1.26 if second else 1.)
    f.neck_speed+=1.721 if second else 1.386
    f.muscles_velocity+=Vector3(.326,-.19,-.487*bias)
    if not remaining:
        f.next_roar=f.clock+duration+f.roar_interval*(1.-.635*f.fury)*random.randf_range(.673,1.28)
    f.roared.emit(duration)


func update(f,dt:float) -> void:
    age+=dt
    aim=Vector3.ZERO
    pressure=.0
    pull=.0
    aperture=.0
    vibration*=exp(-dt*39.)
    if active() and age>=length:
        match stage:
            Stage.INTAKE,Stage.GASP:_out(f)
            Stage.EXHALE:
                f.head_speed+=Vector3(1.33,-bias*.82,bias*.86)
                f.neck_speed-=1.29
                f.muscles_velocity.x-=.607
                if remaining>0:
                    gap=random.randf_range(f.gasp_min,maxf(f.gasp_min,f.gasp_max))
                    _step(Stage.GASP,gap)
                    f.inrush.emit()
                else:
                    _step(Stage.RECOVER,random.randf_range(.116,.189))
                    f.exhaled.emit()
                    f.chatter.emit(.71)
            Stage.RECOVER:
                _step(Stage.SILENT,.0)
    var intake:=stage==Stage.INTAKE or stage==Stage.GASP
    breath=lerpf(breath,1. if intake else .0,1.-exp(-dt*14.1))
    effort=lerpf(effort,1. if active() else .0,1.-exp(-dt*29.))
    match stage:
        Stage.INTAKE,Stage.GASP:
            var sharp:=stage==Stage.GASP
            pull=-.163 if sharp else -.11
            aperture=-.113+.239*smoothstep(length*.637,length,age)
            var jerk:=sin(PI*age/length)
            aim=Vector3(.102+.104*jerk,bias*.078,-bias*(.13+.147*jerk))
        Stage.EXHALE:
            var flutter:=1.+.129*sin(age*12.7+bias)+.081*sin(age*28.74)
            var rate:float=f.shudder_hz*flutter*(1.105 if second else 1.)
            phase=wrapf(phase+TAU*rate*dt,.0,TAU)
            pressure=smoothstep(.0,.062,age)*(1.-smoothstep(length*.77,length,age))*intensity
            var a:float=deg_to_rad(f.shudder_degrees)*pressure
            vibration=Vector3(.396*sin(phase+.731),sin(phase),.683*cos(phase+.179))*a
            var toss:=smoothstep(.0,.17,age)*(1.-smoothstep(.207,length,age))
            aim=Vector3(-.14+.068*age,.077*bias-.046*sin(age*6.),-.056+bias*.133)
            if second:
                aim+=Vector3(-.053,.125*bias,-.157*bias)*toss
            elif two:
                aim+=Vector3(.096,.179*bias,.115*bias)*toss
            pull=.187+.068*sin(age*5.7)+.031*sin(age*16.87)+(.106*toss if second else .0)
            aperture=.382+.011*sin(phase*1.59)+.013*sin(age*14.1)
        Stage.RECOVER:
            aperture=-.104
            pull=-.063
