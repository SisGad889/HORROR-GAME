extends RefCounted
## Physical layers above the source actions. The shoulder girdle takes
## the ground impulse first. Each carried mass trails it independently.
## All positions are in metres, all angles in camera-local radians.
const Recoil=preload("res://combat/recoil.gd")
const Spring=Recoil.Spring

var random:=RandomNumberGenerator.new()
var shoulder:=Spring.new()
var right:=Spring.new()
var left:=Spring.new()
var swivel:=Spring.new()
var lantern:=Spring.new()
var rotation:=Vector3.ZERO
var position:=Vector3.ZERO
var view:=Vector3.ZERO
var light_position:=Vector3.ZERO
var light_rotation:=Vector3.ZERO
var right_pole:=Vector3.ZERO
var left_pole:=Vector3.ZERO
var clip_weight:=1.
var running:=.0
var exertion:=.0
var _respiration:=.0
var _effort:=Spring.new()
var _path:=Spring.new()
var _support:=.0
var _error:=Vector3.ZERO
var _style:=Vector3.ZERO
var _placement:=Vector3.ZERO
var _change:=Vector3.ZERO
var _last:=Vector3.ZERO
var _loads:=Vector3.ZERO
var _foot:=-1
var _job:=-1
var _work:=Spring.new()
var _lift:=Spring.new()
var _presenting:=false
var _rate:=1.
var _arc:=Vector3.ZERO
var _ready:=false


func raise_weapon(dt:float,wants:bool,low:float,heavy:bool,strain:float) -> float:
    if wants!=_presenting:
        _presenting=wants
        if wants:
            var effort:=1.+.416*clampf(low,.0,1.)+.123*running+.128*strain+(.104 if heavy else .0)
            _rate=random.randf_range(24.2,26.8)/effort
            _arc=Vector3(random.randf_range(-.005,.014),random.randf_range(-.008,.016),
                random.randf_range(-.055,.052))*effort
        else:_rate=24.8
    _path.step(dt,_arc,57.,.88)
    # Keep velocity if the button changes again before the arms arrive.
    var goal:=1. if wants else .0
    _lift.step(dt,Vector3(goal,.0,.0),_rate,.752)
    if _lift.offset.x>1. or _lift.offset.x<.0:
        _lift.offset.x=clampf(_lift.offset.x,.0,1.)
        _lift.velocity=Vector3.ZERO
    return _lift.offset.x


func _landing(index:int,speed:float,direction:Vector3,strength:float,grip:float) -> void:
    var s:=1. if index%2 else -1.
    _error=(_error*.393+Vector3(random.randfn(),random.randfn(),random.randfn())*.81).limit_length(2.34)
    var normal:=clampf(strength,.44,1.52)*speed
    var impulse:=normal*(.69+.66*running)
    # Vertical momentum, weight transfer, and heel braking. One shoulder
    # moves forward while the opposite shoulder drops into the next step.
    var side:=.168*s+.074*_error.x
    var lift:=.285+.06*_error.y
    var forward:=direction.z*.161+.081*_error.z
    shoulder.velocity+=Vector3(side,-lift,forward)*impulse
    right.velocity+=Vector3(-side*.65,lift,forward*.75+.087*s)*impulse
    left.velocity+=Vector3(-side*.76,lift*.81,forward*.68-.157*s)*impulse
    var twist:=Vector3(.51+.271*_error.y,.29*s-.273*_error.z,-.773*s+.402*_error.x)
    swivel.velocity+=twist*impulse*(1.-.387*grip)
    lantern.velocity+=Vector3(-.406,.306*s,-.62*s)*impulse
    _placement=Vector3(s*(.83+.29*_error.x),.972+.178*_error.y,.681+.281*_error.z)


func _reload(dt:float,slot:int,progress:float,effort:float,work:float) -> void:
    # Contact markers are in authored time. The seating and extraction
    # impulses follow the live time map, even during a hesitant reload.
    if work<=.0:
        _job=-1
        _loads=Vector3.ZERO
    else:
        var station:=0
        if slot==0:
            station=int(progress>.28)+int(progress>.57)+int(progress>.865)+int(progress>1.11)
        elif slot==2:
            station=int(progress>.365)+int(progress>.754)+int(progress>1.12)+int(progress>1.449)
        if station!=_job:
            _job=station
            var bias:=Vector3(random.randfn(),random.randfn(),random.randfn()).limit_length(2.13)
            var seat:=1. if station==4 else (-.72 if station==1 else .0)
            _loads=bias*(.029+.057*effort)
            _work.velocity+=Vector3(seat*1.36,-.378*seat,.49*seat)+_loads*4.6
            right.velocity+=Vector3(.024*bias.x,.118*seat,.054*bias.z)
    _work.step(dt,_loads,14.4,.684)


func tick(dt:float,p:CharacterBody3D,motion:Recoil,turn:Vector2,grip:float,
          slot:int,working:float,progress:float,effort:float) -> void:
    var speed:float=p.speed_fraction
    var phase:float=p.phase
    var index:=floori(phase/PI)
    var aim:=motion.focused
    var balance:=motion.balance
    var heavy:=1. if slot==2 else .0
    var rot:=p.global_basis.transposed()
    var velocity:Vector3=p.get_real_velocity() if p.enabled and p.is_physics_processing() else p.velocity
    velocity.y=.0
    if not _ready:
        _ready=true
        _foot=index
        _last=velocity
    var g:=(rot*(velocity-_last)/maxf(dt,.001)).limit_length(26.)/9.81
    _change=_change.lerp(g,1.-exp(-dt*20.))
    _last=velocity
    running=lerpf(running,maxf(p.feet.run,smoothstep(1.05,1.62,velocity.length()/p.walk_speed)),1.-exp(-dt*18.))
    if _foot!=index:
        var strength:float=p.feet.weight if index==p.feet.count else .95
        _landing(index,speed,balance,strength,grip)
        _foot=index
    _style=_style.lerp(_error,1.-exp(-dt*9.5))
    # A supporting palm arriving at or leaving the grip changes the load
    # at the right wrist. Pace and effort outlast the last complete stride.
    var support_change:=grip-_support
    _support=grip
    right.velocity+=Vector3(.049,.031,-.056)*support_change
    swivel.velocity+=Vector3(.17,-.251,.47)*support_change
    var burst:=clampf(.164*speed+.774*running+.128*_change.length()+p.jolt*4.,.0,1.)
    exertion=lerpf(exertion,burst,1.-exp(-dt*(1.46 if burst>exertion else .572)))
    _respiration+=dt*(1.92+2.58*exertion+.195*_style.y)
    var breath:=sin(_respiration)+.23*sin(2.*_respiration-.86)
    var uneven:=Vector3(.012*breath,.007*cos(_respiration*.94),-.011*breath)
    uneven+=Vector3(.006*_style.x,-.008*_style.z,.008*_style.y)
    _effort.step(dt,uneven*exertion,12.06,.782)
    _reload(dt,slot,progress,effort,working)
    # Continuous transfer between planted feet. Distinct trajectories when
    # side-stepping, reversing and moving in an arc at the same speed.
    var weight:=sin(phase-.091)
    var lift:=-cos(2.*phase-.419)
    var rock:=_placement.x*absf(weight)
    var pace:=speed*(1.+.77*running)
    var forward:=-balance.z
    var along:=Vector3(-balance.x,.0,forward)
    var turn_speed:=clampf(turn.x/maxf(.001,dt),-3.1,3.1)
    var load:=_change+Vector3(turn_speed*pace*.092,.0,.0)
    var sway:=Vector3((weight+rock)*.0084,lift*.015*_placement.y,.006*rock)
    sway+=along*.009*lift*_placement.z
    shoulder.step(dt,sway*pace-load*.0087,18.75,.739)
    var draw:=Vector3(-rock*.014,-.011*lift*_placement.y,.031*weight*forward)
    draw+=Vector3(.017*balance.x,-.008*absf(balance.x),.011*balance.x)*rock
    var target:=shoulder.offset-load*.011
    var carry:=Vector3(-balance.x*.016,-.009*absf(balance.x),balance.z*.015)
    var pendulum:=draw*pace
    right.step(dt,target+carry+pendulum*(1.-grip*.527),15.1+grip*4.6+aim*9.-heavy*1.3,.694+aim*.133)
    left.step(dt,target-carry*.17-pendulum*.993,13.3+grip*6.1,.635)
    var rotation_goal:=Vector3(.022*lift*_placement.y,-.034*rock,.061*weight)
    rotation_goal+=Vector3(.008*rock*balance.x,.012*lift,.025*lift)*forward
    rotation_goal*=pace
    rotation_goal+=Vector3(.025*forward,-.024*balance.x,-.048*balance.x)
    rotation_goal+=Vector3(-.029*load.z,.026*load.x,.052*load.x)
    var check:=Vector3(.423*right.offset.y,-.517*right.offset.x,-1.13*right.offset.x)
    swivel.step(dt,rotation_goal+check,18.2+grip*2.7+aim*7.-heavy*1.4,.681+aim*.163)
    lantern.step(dt,-.594*rotation_goal+Vector3(-.61*left.offset.y,-.889*left.offset.x,.0),13.3,.72)
    # The left arm can support the gun or move the torch independently.
    # Aiming damps disturbances, without freezing the joints in mid-step.
    var free:=1.-working*.56
    var settle:=(1.-aim*(.748-.241*running))*(1.-grip*.267)*free
    var lifting:=aim*(1.-aim)*4.
    var easing:=_work.offset*working
    var arc:=lifting*_path.offset
    var roll:=_style.z*.096
    position=right.offset*settle+Vector3(arc.x,arc.y,arc.y*.44)
    position+=Vector3(easing.y*.155,easing.x*.149,easing.z*.076)
    position+=Vector3(.025,.018,.019)*running*(1.-aim)*free
    position=position.limit_length(.126)
    var turn_up:=Vector3(-.117+.065*_style.y,.243+.096*_style.x,-.254+roll)*running*free*(1.-aim)
    rotation=(swivel.offset+_effort.offset)*settle+turn_up+Vector3(arc.y,-arc.x,arc.z)+easing
    rotation=rotation.limit_length(.55)
    view=Vector3(shoulder.offset.y*.85,shoulder.offset.x*1.32,.0).limit_length(.049)
    light_position=(left.offset+Vector3(-.013,-.029,.026)*running).limit_length(.093)
    light_rotation=(lantern.offset-_effort.offset*.81).limit_length(.152)
    right_pole=(right.offset*2.58+swivel.offset*.644+_effort.offset*5.).limit_length(.34)
    left_pole=(left.offset*2.54+lantern.offset*.861-_effort.offset*4.).limit_length(.34)
    clip_weight=clampf(1.-running*.56+speed*_style.y*.08,.32,1.137)

