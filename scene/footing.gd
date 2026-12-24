extends RefCounted
## A new support foot is chosen after covering its stride in the world.
## Footfalls also drive the camera, arm load, sound and water contact.

var random:=RandomNumberGenerator.new()
var phase:=.0
var count:=0
var run:=.0
var bearing:=Vector2.ZERO
var contact:=Vector3.ZERO
var weight:=.0
var camera_pos:=Vector3.ZERO
var roll:=.0
var _load:=Vector3.ZERO
var _next:=Vector3.ZERO
var _bob:=Vector3.ZERO
var _speed:=.0
var _progress:=.0
var _length:=.59
var _planted:=false


func _plant(player:CharacterBody3D,axis:Vector3,speed:float) -> void:
    count+=1
    var side:=1. if count%2 else -1.
    _planted=true
    _progress-=1.
    _load=_next
    # Longer and wider strides cost more on the next transfer. Mix a
    # persistent component with new stride error, once per landing.
    var variation:=Vector3(random.randfn(),random.randfn(),random.randfn()).limit_length(2.42)
    _next=(_load*.42+variation*.87).clamp(Vector3.ONE*-1.94,Vector3.ONE*1.94)
    var scale:=smoothstep(.0,1.9,speed)
    var crab:=absf(bearing.x)
    _length=(.56+.42*scale+.224*run)*(1.+_next.z*.068+.021*side)
    _length*=1.-.132*crab-.101*maxf(.0,bearing.y)
    var across:=player.global_basis.x
    var spread:=(.152+_next.x*.022+.028*crab)*side
    var reach:=minf(.347,speed*(.09+.011*_next.z))
    contact=player.global_position+across*spread+axis*reach
    weight=clampf((.41+.56*scale+.43*run)*(1.+.139*_next.y),.26,1.76)


func advance(player:CharacterBody3D,dt:float,walk:float,bob:float) -> void:
    var velocity:=player.get_real_velocity().slide(Vector3.UP)
    var speed:=velocity.length()
    var local:=player.global_basis.transposed()*velocity
    var pace:=clampf(speed/walk,.0,1.)
    run=lerpf(run,smoothstep(1.01,1.57,speed/walk),1.-exp(-dt*12.7))
    _speed=lerpf(_speed,pace,1.-exp(-dt*12.2))
    bearing=bearing.lerp(Vector2(local.x,local.z).normalized(),1.-exp(-dt*10.4))
    if player.is_on_floor() and speed>.051:
        _progress+=dt*minf(speed,5.86)/_length
        if _progress>=1.:_plant(player,velocity/speed,speed)
    elif _planted and _speed<.037:
        # Resume on the free foot. A stop mid-transfer shortens the
        # first step instead of resetting left/right alternation.
        _planted=false
        _length=minf(.69,_length)
    phase=PI*(count+_progress)
    var loading:=_load.lerp(_next,smoothstep(.0,.62,_progress))
    var swing:=sin(phase-.104)
    var strike:=cos(phase*2.-.74)
    var push:=.918+.142*loading.y+.274*run
    var side:=swing*(1.+loading.x*.205)+.37*bearing.x*strike
    var target:=Vector3(side,-strike*push,-.22*strike-.123*loading.z)
    _bob=_bob.lerp(target*_speed,1.-exp(-dt*35.))
    camera_pos=_bob*bob
    roll=-.0093*_bob.x*(1.+.36*run)

