extends RefCounted
## Motor units fire in short volleys. The elbow leads, the slack hand
## follows, and the flexor tendons take up the remaining movement.
## Offsets are in body axes. The solver still owns all distances and pins.

var rng:=RandomNumberGenerator.new()
var clock:=.0
var fire_in:=.0
var spasm:=.0
var wave:=.0
var speed:=.0
var twitch:=Vector3.ZERO
var wrist:=Vector3.ZERO
var velocity:=Vector3.ZERO
var torque:=Vector3.ZERO
var flex:=.0
var fingers:=PackedFloat32Array()
var free_time:=.0
var offset:=Vector3.ZERO
var elbow:=Vector3.ZERO
var bend:=Basis.IDENTITY
var weight:=.0
var firings:=0


func _init(sequence: int,index: int,count: int) -> void:
    rng.seed=sequence+530683*(index+1)
    wave=rng.randf()*TAU
    speed=rng.randf_range(38.,64.)
    fire_in=rng.randf_range(.017,.144)
    fingers.resize(count)


func advance(side: float, drive: float, gain: float, loose: bool, dt: float) -> void:
    free_time=free_time+dt if loose else .0
    weight=smoothstep(.0,.093,free_time)*gain
    if not loose:
        offset=Vector3.ZERO
        elbow=Vector3.ZERO
        bend=Basis.IDENTITY
        fingers.fill(.0)
        velocity=Vector3.ZERO
        wrist=Vector3.ZERO
        torque=Vector3.ZERO
        spasm=.0
        flex=.0
        fire_in=minf(fire_in,.046)
        return
    clock+=dt
    fire_in-=dt
    if fire_in<=.0:
        firings+=1
        fire_in+=rng.randf_range(.077,.204)*(1.43-.568*drive)
        if rng.randf()<.175:fire_in+=rng.randf_range(.057,.163)
        speed=rng.randf_range(38.,65.)
        var sweep:=rng.randf_range(-.71,1.)
        var lift:=-signf(twitch.y) if absf(twitch.y)>.03 and rng.randf()<.78 else rng.randf_range(-1.,1.)
        twitch=Vector3(side*sweep,lift,rng.randf_range(-.88,.97)).normalized()
        spasm=rng.randf_range(.63,1.27)
    spasm*=exp(-dt*8.15)
    wave=wrapf(wave+dt*speed,.0,TAU)
    var excitation:=twitch*spasm
    var shake:=Vector3(sin(wave)*side,cos(clock*35.7+side),cos(wave+.71))
    var tension:=excitation+shake*(.16+.124*spasm)
    # A substepped damped oscillator keeps the forearm moving through a
    # reversal. Never feed these offsets back into the locomotion target.
    for i in 3:
        velocity+=((tension-wrist)*1720.-velocity*37.)*(dt/3.)
        wrist+=velocity*(dt/3.)
    torque=torque.lerp(Vector3(wrist.y-wrist.z*.52,wrist.x,-side*wrist.y*.747+wrist.z*.32),1.-exp(-dt*28.))
    var amp:=weight*(.361+.745*drive)
    elbow=(excitation*.483+wrist*.159)*amp
    offset=((wrist*.104+shake*.014)*amp).limit_length(.136)
    bend=Basis.from_euler(torque*amp*.297)
    flex=lerpf(flex,spasm,1.-exp(-dt*14.))
    for j in fingers.size():
        var phase:=1.154*j+1.069*side
        var clutch:=flex*(.82+.53*cos(phase+clock*18.6))+sin(wave-phase)*.209
        fingers[j]=clampf(clutch*amp,-.198,.91)
