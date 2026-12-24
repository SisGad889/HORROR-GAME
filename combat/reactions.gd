extends RefCounted
## Short, additive responses. The pose, support solver and mandible still
## own their ranges of motion. A hit never moves the actor's root.
const Arm=preload("res://creature/limb.gd")

class Spring:
    var position:=Vector3.ZERO
    var speed:=Vector3.ZERO
    var peak:=.0

    func impulse(momentum:Vector3,limit:float) -> void:
        speed=(speed+momentum).limit_length(limit)

    func advance(dt:float,frequency:float,damping:float,limit:float) -> void:
        var steps:=maxi(1,ceili(dt*180.))
        var h:=dt/float(steps)
        for k in steps:
            speed-=(position*frequency*frequency+speed*(2.*frequency*damping))*h
            position=(position+speed*h).limit_length(limit)
        peak=maxf(peak,position.length())

var skull:=Spring.new()
var shoulder:=Spring.new()
var recoil:=Spring.new()
var jaw:=Spring.new()
var strain:=.0
var lid:float
var rage:=.0
var yelp_delay:=-1.
var silence:=.0
var voice:=0
var side:float
var pulses:=0
var arm_hits:=0
var age:=10.
var release_count:=0
var yelps:=0
var rng:=RandomNumberGenerator.new()


func _init() -> void:
    rng.seed=2983741


func strike(actor,result:Dictionary,incident:Vector3,energy:float) -> void:
    pulses+=1
    var zone:int=result.zone
    var head:bool=zone in [1,2,3,4] or zone>=50
    var orbital:bool=result.get("eyes",0)!=0 or result.eye>=0
    var throat:bool=zone==4
    var mouth:bool=zone in [2,3] or zone>=100
    var limb:int=zone%10 if zone>=10 and zone<36 else -1
    var cut:bool=result.method==2
    var dir:Vector3=actor.global_basis.inverse()*incident
    var local:Vector3=actor.to_local(result.point)
    var center:Vector3=actor.to_local(actor.behavior.skull_position) if head else Vector3(.0,.871,.029)
    var arm:Vector3=(local-center).limit_length(.86)
    var impulse:=clampf(sqrt(energy)*.558+sqrt(minf(result.torn_area,.24))*1.28,.377,1.58)
    if result.tooth:impulse*=.65
    if result.method==1:impulse*=.766
    var twist:Vector3=arm.cross(dir)
    side=clampf(arm.x*2.15+dir.x*.39,-1.,1.)
    if absf(side)<.16:side=rng.randf_range(-.29,.29)
    age=.0
    strain=maxf(strain,impulse)
    rage=minf(1.38,rage+impulse*.441)
    lid=1. if orbital else clampf(impulse*(.877 if head else .362),.24,.941)
    var turn:=Vector3(twist.x*.71-.523*dir.y+dir.z*(.33 if mouth else .542),
        twist.y+dir.x*.71+.243*side, -twist.z-.532*side)
    if cut:turn.z+=rng.randf_range(-.71,.71)
    skull.impulse(turn*(8.78*impulse if head else 3.64*impulse),11.95)
    recoil.impulse((dir+Vector3(.144*side,.17 if head else -.36,.0))*impulse*(4.4 if head else 1.86),4.45)
    jaw.impulse(Vector3(1. if not throat else -.43,side*.294 if mouth else .142*side,.0)*impulse*(16.7 if mouth else 10.77),21.)
    var shake:float=1. if not head or throat else .683
    shoulder.impulse(Vector3(-.844,-.614+twist.x*.54,twist.z-.789*side)*impulse*(2.35*shake),3.54)
    actor.balance.rate+=clampf(-side*.398*impulse,-.56,.56)
    actor.frenzy.flinch((dir+Vector3(side*.39,.068,.0))*impulse*(.23 if head else .148))
    if limb>=0 and limb<actor.contacts.arms.size():
        arm_hits+=1
        var a:Arm=actor.contacts.arms[limb]
        if a.phase not in [Arm.Phase.SNATCH,Arm.Phase.AIR]:
            var carrying:=a.planted()
            var strong:=impulse>.47 or zone>=20
            if strong and (not a.grounded() or actor.contacts.planted_haulers>1 or impulse>1.08):
                actor.contacts.recoil_hand(a,clampf(.164+impulse*.145,.226,.389))
                release_count+=1
            if carrying and result.method==0 and actor.clearance:
                actor.clearance.support_lost(a,impulse)
            a.pain=maxf(a.pain,clampf(impulse,.49,1.))
            a.pain_age=.0
    if silence<=.0 and yelp_delay<.0:
        yelp_delay=rng.randf_range(.047,.094)
        voice=2 if throat or orbital else 1 if impulse>.962 else 0
    for i in actor.tissue.position.size():
        var where:Vector3=actor.tissue.position[i]
        var d:=where.distance_squared_to(result.point)
        if d<1.46:
            actor.tissue.velocity[i]+=incident*exp(-d*5.61)*2.12*impulse


func withdraw() -> void:
    skull.impulse(Vector3(.93,-side*1.81,side*1.94),6.34)
    recoil.impulse(Vector3(.0,.32,1.81),2.72)
    jaw.impulse(Vector3(9.46,.0,.0),15.1)
    strain=maxf(strain,.571)
    age=.0


func advance(actor,dt:float) -> void:
    age+=dt
    silence-=dt
    if yelp_delay>=.0:
        yelp_delay-=dt
        if yelp_delay<.0:
            silence=rng.randf_range(.511,.852)
            var room:Node=actor.get_node_or_null("../Acoustics")
            if room and room.active_audio and not actor.frenzy.voice.active():
                var cue:String=["bark","sob","moan"][voice]
                room.spatial_cue(cue,actor.behavior.mouth,-7.4+minf(1.,strain),rng.randf_range(.88,1.147),&"Throat")
                yelps+=1
    if age>1.94 and strain<.001:return
    skull.advance(dt,22.94,.496,.313)
    shoulder.advance(dt,14.06,.511,.142)
    recoil.advance(dt,23.44,.598,.147)
    jaw.advance(dt,27.61,.451,.631)
    strain*=exp(-dt*5.151)
    rage*=exp(-dt*2.89)
    var tremor:=Vector3(sin(age*78.),cos(age*65.),sin(age*91.))*(.016*strain)
    var face=actor.behavior
    face.pain_rotation=skull.position+tremor
    face.pain_shift=recoil.position
    face.pain_lid=lid*smoothstep(.0,.038,age)*(1.-smoothstep(.082,.263,age))
    face.pain_jaw=jaw.position.x+sin(age*56.)*strain*.071+rage*.137*smoothstep(.095,.237,age)
    face.pain_twist=jaw.position.y
    actor.motor.pain=shoulder.position
    if age>1.9:
        face.pain_rotation=Vector3.ZERO
        face.pain_shift=Vector3.ZERO
        face.pain_twist=.0
        face.pain_jaw=.0
        actor.motor.pain=Vector3.ZERO

