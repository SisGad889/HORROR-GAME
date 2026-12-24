extends RefCounted
## The director supplies sampled evidence. No position from the actor's target
## is queried here. A sound can start a search, never certify a crossing.
const Leaf=preload("res://level/house/leaf.gd")
const Arm=preload("res://creature/limb.gd")
const Assault=preload("res://creature/assault.gd")
const UP:=Vector3.UP
const BLOCKS:=1|2|64|128|256
enum Phase { FREE, APPROACH, LISTEN, LIFT, REACH, WITHDRAW }

var goal:=Vector3.ZERO
var look:=Vector3.ZERO
var halt:=false
var phase:=Phase.FREE
var door:Leaf
var witnessed:=false
var visits:=0
var listens:=0
var probes:=0
var impacts:=0
var breaches:=0
var deepest:=.0
var contact_mask:=-1

var _hunter:CharacterBody3D
var _doors:Array
var _attack:Assault
var _rng:=RandomNumberGenerator.new()
var _ray:=PhysicsRayQueryParameters3D.new()
var _sweep:=PhysicsShapeQueryParameters3D.new()
var _clock:=.0
var _seen:=Vector3.INF
var _seen_at:=-100.
var _continuous:=false
var _sound:=Vector3.INF
var _expiry:=.0
var _avoid:Dictionary[int,float]={}
var _age:=.0
var _wait:=.0
var _anchor:Vector3
var _stalled:=.0
var _inward:=Vector3.ZERO
var _side:=Vector3.ZERO
var _preferred:=0
var _arm:Arm
var _tries:=0
var _strike:=false
var _touched:=false
var _entered:=false
var _open_depth:=.0
var _lane:=Vector3.ZERO
var _ready:=Vector3.ZERO
var _duration:=.0
var _previous:=PackedVector3Array()


func setup(hunter:CharacterBody3D,doors:Array,seed:int) -> void:
    if is_instance_valid(_attack):_finish()
    _hunter=hunter
    _attack=hunter.assault
    _doors=doors
    _rng.seed=seed
    _ray.collision_mask=BLOCKS
    _ray.hit_from_inside=true
    var ball:=SphereShape3D.new()
    ball.radius=.121
    _sweep.shape=ball
    _sweep.collision_mask=BLOCKS
    _clock=.0
    _seen_at=-100.
    _continuous=false
    _sound=Vector3.INF
    _avoid.clear()
    visits=0
    listens=0
    probes=0
    impacts=0
    breaches=0
    deepest=.0


func _trace(a:Vector3,b:Vector3) -> Dictionary:
    _ray.from=a
    _ray.to=b
    return _hunter.get_world_3d().direct_space_state.intersect_ray(_ray)


func _crossed(leaf:Leaf,point:Vector3) -> bool:
    if leaf.broken or leaf.aperture()<.17:return false
    var a:=(_seen-leaf.center).dot(leaf.through)
    var b:=(point-leaf.center).dot(leaf.through)
    if a*b>.0 or absf(b)<.0001:return false
    var side:=signf(b)
    if (_hunter.global_position-leaf.center).dot(leaf.through)*side>-.33:return false
    var cut:=_seen.lerp(point,a/(a-b))-leaf.center
    if absf(cut.y)>.54 or absf(cut.dot(UP.cross(leaf.through)))>leaf.width*.5-.065:return false
    # The segment must pass through the clear aperture, not through the
    # stone beside it or across a panel which swung in between samples.
    return _trace(_seen+UP*.88,point+UP*.88).is_empty()


func observe(point:Vector3) -> void:
    if not point.is_finite():return
    var gap:=_clock-_seen_at
    if _continuous and gap<=.26 and point.distance_to(_seen)<=.19+7.5*gap:
        for leaf:Leaf in _doors:
            if not is_instance_valid(leaf) or not _crossed(leaf,point):continue
            var normal:=leaf.through*signf((point-leaf.center).dot(leaf.through))
            _begin(leaf,normal,true)
            break
    _seen=point
    _seen_at=_clock
    _continuous=true
    _sound=Vector3.INF
    if not is_instance_valid(door):return
    var local:=point-door.center
    # A visible exit or a new sighting elsewhere cancels even a wind-up.
    if local.dot(_inward)<-.04 or local.dot(_inward)>5.2 or absf(local.dot(_side))>2.86:
        _finish()


func heard(point:Vector3) -> void:
    if point.is_finite() and not witnessed:_sound=point


func _by_sound(at:Vector3) -> void:
    var best:Leaf
    var toward:=Vector3.ZERO
    var cost:=INF
    for leaf:Leaf in _doors:
        if not is_instance_valid(leaf) or _avoid.get(leaf.get_instance_id(),.0)>_clock:continue
        var distance:=(_hunter.global_position-leaf.center).dot(leaf.through)
        if absf(distance)<.34:continue
        var normal:=-leaf.through*signf(distance)
        var local:=at-leaf.center
        var inside:=normal.dot(local)
        var lateral:=absf(local.dot(normal.cross(UP)))
        if inside<-.24 or inside>3.64 or lateral>leaf.width*.5+1.26 or absf(local.y)>leaf.height:continue
        var rank:=absf(inside)+lateral*1.53
        if rank>=cost:continue
        # Reject a source around the corner in another room. A sound from
        # the handle itself is valid even when the panel is fully closed.
        if inside>.48:
            var obstruction:=_trace(leaf.center+UP*.89+normal*.105,at.slide(UP)+UP*(leaf.center.y+.89))
            if obstruction and obstruction.collider!=leaf.body:continue
        best=leaf
        cost=rank
        toward=normal
    if best:
        if best!=door:_begin(best,toward,false)
    elif door and at.distance_squared_to(door.center)>6.25:
        _finish()


func _begin(leaf:Leaf,normal:Vector3,proof:bool) -> void:
    if door==leaf and _inward.dot(normal)>.99:
        if proof and not witnessed:
            witnessed=true
            _expiry=_clock+13.
            _wait=minf(_wait,_age+.3)
        return
    if door:_finish()
    visits+=1
    door=leaf
    witnessed=proof
    _inward=normal
    _side=UP.cross(normal)
    _preferred=1 if normal.dot(leaf.through)*leaf.hinge_side>.0 else 0
    if _hunter.contacts.arms[_preferred].missing:_preferred=1-_preferred
    # The side entrances are 1.53–1.80 m from the main corridor axis.
    # Stop in the wide corridor and reach into the narrow vestibule.
    # Leave room for the head alongside the working wrist.
    goal=leaf.center-normal*1.72-_side*((_preferred*2.-1.)*.39)
    look=leaf.center+normal*1.16
    _expiry=_clock+(13. if proof else 10.)
    _anchor=_hunter.global_position
    _stalled=.0
    _tries=0
    _age=.0
    _wait=.0
    halt=false
    phase=Phase.APPROACH
    _attack.door_search=self
    _hunter.route.timer=.0


func _release(interrupted:bool) -> void:
    if not _arm:return
    if _attack.reaching==_arm:
        _attack.reaching=null
        _attack.drive=.0
        _attack.cutting=false
        _attack.tracked.clear()
        _attack.feet.allow_cross_step=false
        _attack.next_grab=maxf(_attack.next_grab,_attack.clock+.48)
        _arm.clench=.0
        _arm.spread=.0
        if _arm.phase==Arm.Phase.SNATCH and not _arm.missing:
            if interrupted:_attack.feet._release(_arm,false)
            else:_attack._return_to_ground(_arm,false)
    _arm=null
    contact_mask=-1


func _finish() -> void:
    _release(true)
    if is_instance_valid(door):_avoid[door.get_instance_id()]=_clock+_rng.randf_range(3.2,6.1)
    if _attack.door_search==self:_attack.door_search=null
    door=null
    witnessed=false
    halt=false
    phase=Phase.FREE
    _age=.0


func _facing() -> bool:
    var to:=(door.center-_hunter.global_position).slide(UP)
    if to.dot(_inward)<.92 or to.length_squared()>4.89:return false
    if _hunter.global_basis.z.dot(to.normalized())<.78:return false
    var hit:=_trace(_hunter.global_position+UP*.87,door.center+UP*.86-_inward*.09)
    return hit.is_empty() or hit.collider==door.body


func update(dt:float,has_sight:bool) -> bool:
    _clock+=dt
    if not has_sight:_continuous=false
    if _hunter.dead or _hunter.passive:
        if phase!=Phase.FREE:_finish()
        _sound=Vector3.INF
        _continuous=false
        return false
    if _sound.is_finite():
        if not has_sight and not witnessed:_by_sound(_sound)
        _sound=Vector3.INF
    if phase==Phase.FREE:return false
    if not is_instance_valid(door) or _attack.door_search!=self or _clock>=_expiry:
        _finish()
        return false
    _age+=dt
    var here:=_hunter.global_position
    var to:=(door.center-here).slide(UP)
    if to.dot(_inward)<.62:
        _finish()
        return false
    if phase==Phase.APPROACH:
        if here.distance_squared_to(_anchor)>.043:
            _anchor=here
            _stalled=.0
        else:_stalled+=dt
        if (here-goal).slide(UP).length_squared()<.24 or (_stalled>.57 and to.length_squared()<4.25):
            phase=Phase.LISTEN
            _age=.0
            halt=true
            listens+=1
            _wait=_rng.randf_range(.27,.58) if witnessed else _rng.randf_range(.84,1.71)
            if not witnessed and _rng.randf()<.32:_wait+=_rng.randf_range(1.13,2.65)
        elif _stalled>2.65:
            _finish()
            return false
    elif phase==Phase.LISTEN:
        # Keep the gaze low and searching, without looking through the wall
        # at a moving character. A confirmed sighting can shorten the wait.
        var sweep:=sin(_age*3.47+visits)*.21
        look=door.center+_inward*(.91+.26*cos(_age*2.6))+_side*sweep-UP*.15
        if _age>_wait+2.65:
            _finish()
            return false
    elif _arm and (_arm.missing or _arm!=_attack.reaching or _arm.phase!=Arm.Phase.SNATCH):
        _finish()
        return false
    return true


# Try lanes from the near side of the jamb through to the room. Query the
# moving geometry, not an angle-to-width approximation of the open door.
func _opening(hand:Arm,height:float) -> bool:
    _open_depth=.0
    var space:=_hunter.get_world_3d().direct_space_state
    for offset:float in [.0,.174*hand.side,-.174*hand.side]:
        var at:=door.center+UP*height+_side*offset
        _sweep.transform=Transform3D(Basis.IDENTITY,at-_inward*.31)
        _sweep.motion=Vector3.ZERO
        if not space.intersect_shape(_sweep,1).is_empty():continue
        _sweep.motion=_inward*1.23
        var span:=1.23*space.cast_motion(_sweep)[0]-.31
        if span>_open_depth:
            _open_depth=span
            _lane=at
        if span>.9:break
    return _open_depth>.24


func _prepare(hand:Arm) -> bool:
    var height:=clampf(door.height*.423+_rng.randf_range(-.088,.044),.69,1.04)
    _strike=not _opening(hand,height)
    if _strike:
        if not witnessed or door.broken or door.aperture()>.49:return false
        var from:=_hunter.global_position+UP*height+_side*(hand.side*.41)
        var at:=door.body.global_position+_side*(hand.side*.083)
        at.y=height+door.center.y
        var tap:=_trace(from,at)
        if tap.is_empty() or tap.collider!=door.body:return false
        _lane=tap.position
    var a:=_attack
    _arm=hand
    contact_mask=0
    _touched=false
    _entered=false
    _tries+=1
    _previous.resize(hand.fingers.size())
    for i in hand.fingers.size():_previous[i]=hand.fingers[i].tip
    _duration=_rng.randf_range(.29,.39) if _strike else _rng.randf_range(.38,.54)
    a.duration=_duration
    a.commit=.28 if _strike else .79
    a.style=Assault.Style.RAKE if _strike else Assault.Style.CLUTCH
    a.reaching=hand
    a.last_hand=hand.id
    a.cutting=false
    a.struck=false
    a.drive=.0
    a.tracked.clear()
    a.feet.brace=false
    a._free(hand,Arm.Phase.SNATCH)
    a.frenzy.weight_bias-=hand.side*.48
    var lateral:=clampf(a.feet.room[hand.id]-.33,.48,.96)
    _ready=_hunter.global_transform*Vector3(hand.side*lateral,height+.083,.42)
    phase=Phase.LIFT
    _age=.0
    return true


func _withdraw() -> void:
    phase=Phase.WITHDRAW
    _age=.0
    _attack.cutting=false


func _guide(dt:float) -> void:
    var a:=_attack
    var hand:=_arm
    var twist:=Basis(_side,UP,_inward)*Basis(Vector3.RIGHT,-.056)*Basis(Vector3.BACK,-hand.side*1.19)
    var wrist:=_ready
    var target:=twist
    var speed:=3.6
    var reach:=.0
    if phase==Phase.LIFT:
        var lift:=smoothstep(.0,_duration,_age)
        wrist=hand.source.lerp(_ready,lift)
        target=hand.source_basis.slerp(twist,lift)
        hand.clench=.56*lift
        a.rake_twist=hand.side*.133*lift
        if _age>=_duration:
            _age=.0
            phase=Phase.REACH
            a.stretched.emit(hand.id,int(a.style))
    elif phase==Phase.REACH:
        var t:=_age/a.commit
        reach=smoothstep(.0,.68 if _strike else .59,t)
        var depth:=.19 if _strike else minf(.88,_open_depth-.025)
        var feel:=.0 if _strike else smoothstep(.44,.89,t)
        var around:=_side*(.107*hand.side*sin(t*5.7)*feel)-UP*(.184*feel)
        var tip:=_lane+_inward*depth+around
        var longest:=Vector3.ZERO
        for f in hand.fingers:
            if not f.missing and f.local_tip.z>longest.z:longest=f.local_tip
        wrist=_ready.lerp(tip-twist*longest,reach)
        hand.clench=.56*(1.-smoothstep(.0,.46,t))+.34*feel
        hand.spread=(.13 if _strike else .045)*reach
        speed=6.9 if _strike else 3.85
        a.rake_twist=hand.side*lerpf(.133,-.20,reach)
        a.reach_bias=hand.side*(.29*reach-.08)
        if t>=1. or (_strike and (_touched or not witnessed or door.moving or door.broken)):
            _withdraw()
    else:
        var back:=smoothstep(.0,.32,_age)
        hand.clench=.47*(1.-back)
        hand.spread=.0
        target=twist.slerp(_hunter.global_basis,back)
        wrist=_ready.lerp(_hunter.global_transform*Vector3(.774*hand.side,.41,.76),back)
        speed=4.49
        if back>=1.:
            _release(false)
            # The occupant can pull the panel shut behind the claws. Only a
            # witnessed crossing warrants a follow-up when the hand clears it.
            var closing:=witnessed and not door.broken and (door.moving or door.aperture()<.49)
            if _tries>=5 or (not _strike and not closing and (_entered or _tries>=2)):
                _finish()
            else:
                phase=Phase.LISTEN
                _age=.0
                _wait=_rng.randf_range(.16,.42)
            return
    hand.grip=1.-hand.clench*.7
    hand.last_normal=UP
    # Use the same scapular slide and palm sweeps as a real grab. The IK
    # solver still constrains the elbow, cuff and every digit afterwards.
    var original:=hand.socket-a.feet.forward*hand.advance
    hand.advance=move_toward(hand.advance,a.scapula_glide*reach,dt*3.86)
    var socket:=original+a.feet.forward*hand.advance
    wrist=socket+(wrist-socket).limit_length(hand.reach*.997)
    a._drag_paw(hand,wrist,target,dt,speed)


# Called by Assault after the support solver, before the existing arm IK.
func move_paw(a:Assault,dt:float) -> bool:
    if a.stage!=Assault.Stage.CHASE or a.reaching!=_arm:return false
    if _arm:
        if _arm.missing or _arm.phase!=Arm.Phase.SNATCH or (a.feet.blocked&(1<<_arm.id)):
            _finish()
        else:_guide(dt)
        return true
    if phase!=Phase.LISTEN or _age<_wait or door.moving:return true
    if not a.enabled or not a.grab_enabled or a.actor.rush.active() or a.behavior.strike!=0:return true
    if a.motor.velocity.length()>.51 or absf(a.motor.yaw_speed)>.61 or not _facing():return true
    for index in [_preferred,1-_preferred]:
        var hand:=a.feet.arms[index] as Arm
        if hand.missing or hand.cooldown>.0 or (a.feet.blocked&(1<<index)):continue
        if not a.feet.arms[1-index].grounded():continue
        if hand.phase!=Arm.Phase.SEARCH and not hand.planted():continue
        if not _prepare(hand):_finish()
        return true
    return true


func _impact(finger:Arm.Finger,before:Vector3,dt:float) -> bool:
    if door.broken or door.moving or not witnessed or _clock>=_expiry:return false
    var toward:=-door.body.global_basis.z
    if toward.dot(_inward)<.0:toward=-toward
    var speed:=(finger.tip-before).dot(toward)/maxf(dt,.00001)
    if speed<.28:return false
    # Use the physical claw clearance of the moving chain and its actual
    # terminal orientation. A frame, shelf or another panel can intercept.
    var radius:=maxf(.034,finger.support(finger.last_terminal.transposed()*toward))
    var hit:=_trace(before-toward*.008,finger.tip+toward*(radius+.006))
    if hit.is_empty() or hit.collider!=door.body or hit.normal.dot(toward)>-.55:return false
    _touched=true
    impacts+=1
    _attack.frenzy.muscles_velocity.z+=_arm.side*minf(1.,speed*.18)
    _attack.frenzy.head_speed.x+=minf(.86,speed*.17)
    if door.impact(hit.position,1.):
        breaches+=1
        _tries=0
    return true


# After the full digit solve, measure where the claw actually ended up.
# No position request, wait timer or blocked sweep can count as a hit.
func inspect_paw(a:Assault,dt:float) -> void:
    if not _arm or a.reaching!=_arm:return
    a.cutting=false
    contact_mask=0
    for i in _arm.fingers.size():
        var finger:=_arm.fingers[i]
        var before:=_previous[i]
        _previous[i]=finger.tip
        if phase!=Phase.REACH or finger.missing:continue
        if _strike:
            if not _touched and _impact(finger,before,dt):return
            continue
        var offset:=finger.tip-door.center
        var depth:=offset.dot(_inward)
        if depth<.061 or absf(offset.dot(_side))>door.width*.5-.026 or offset.y<.05 or offset.y>door.height-.05:continue
        if not _trace(_arm.points[-1],finger.tip).is_empty():continue
        if not _trace(_lane-_inward*.26,finger.tip).is_empty():continue
        deepest=maxf(deepest,depth)
        if not _entered:
            probes+=1
            _entered=true
        contact_mask|=1<<i
        a.cutting=true
