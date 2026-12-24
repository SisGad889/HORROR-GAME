extends RefCounted
## Only the house director installs this controller. The rig, neck limits,
## Jolt sweeps and the six existing contact chains remain authoritative.
const Arm=preload("res://creature/limb.gd")
const Feet=preload("res://creature/contacts.gd")
const Motor=preload("res://creature/traction.gd")
const Plan=preload("res://level/house/plan.gd")
const UP:=Vector3.UP
const FORWARD:=Vector3.BACK

var active_id:=""
var amount:=.0
var roll:=.0
var ceiling:=INF
var low_hands:=false
var limp:=.0
var released:=0
var last_limb:=-1
var capacity:=PackedFloat32Array()

var _actor:CharacterBody3D
var _feet:Feet
var _motor:Motor
var _beams:Array[Dictionary]=[]
var _ray:=PhysicsRayQueryParameters3D.new()
var _axis:=Vector3.ZERO
var _center:=Vector3.ZERO
var _side:=.0
var _height:=.0
var _lean:=.0
var _blocked:=0
var _rest:=PackedFloat32Array()
var _strength:=PackedFloat32Array()


func setup(hunter:CharacterBody3D,plan:RefCounted) -> void:
    if is_instance_valid(_feet):
        _feet.blocked&=~_blocked
        _feet.underpass=null
        _motor.underpass=null
        _actor.clearance=null
    _actor=hunter
    _feet=hunter.contacts
    _motor=hunter.motor
    hunter.clearance=self
    _feet.underpass=self
    _motor.underpass=self
    _ray.collision_mask=1
    _beams.clear()
    for key:String in Plan.LOW:
        var edge:Dictionary=plan.links[key]
        if edge.width>=2.:_beams.append(edge)
    reset()


func reset() -> void:
    _feet.blocked&=~_blocked
    _blocked=0
    capacity.resize(_feet.arms.size())
    capacity.fill(1.)
    _rest.resize(capacity.size())
    _rest.fill(.0)
    _strength.resize(capacity.size())
    _strength.fill(.0)
    active_id=""
    amount=.0
    roll=.0
    ceiling=INF
    low_hands=false
    _side=.0
    _height=.0
    _lean=.0
    limp=.0
    released=0
    last_limb=-1


func _probe(space:PhysicsDirectSpaceState3D,edge:Dictionary) -> bool:
    # Plan positions only narrow the search. An absent bundle, a different
    # floor or an unrelated ceiling must never trigger the manoeuvre.
    var p:Vector3=edge.p
    _ray.from=p+UP*.88
    _ray.to=p+UP*2.56
    var hit:=space.intersect_ray(_ray)
    if not hit or hit.normal.y>-.65 or not (hit.collider.collision_layer&2):return false
    var bottom:float=hit.position.y
    if absf(bottom-p.y-float(Plan.LOW[edge.id]))>.11:return false
    _axis=edge.right
    _center=p
    # Side runs can project a little past the plaster. Measure at the jaw
    # and dome, and centre in the narrower of the two openings.
    for sign_:float in [-1.,1.]:
        var gap:float=edge.width*.5
        for y:float in [.72,1.34]:
            _ray.from=p+UP*y
            _ray.to=_ray.from+_axis*sign_*(gap+.06)
            var wall:=space.intersect_ray(_ray)
            if wall:gap=minf(gap,_ray.from.distance_to(wall.position))
        _center+=_axis*(sign_*.5*gap)
    var room:=clampf((bottom-p.y-1.92)/.12,.0,1.)
    _height=p.y+.962+.057*room
    ceiling=bottom
    active_id=edge.id
    # Commit to one shoulder until completely clear, even if reversing.
    var side:=(_actor.global_position-_center).dot(_actor.global_basis.x)
    if absf(side)<.021:side=_actor.balance.tilt
    roll=deg_to_rad(lerpf(74.,66.,room))*(-1. if side<.0 else 1.)
    return true


func advance(dt:float,space:PhysicsDirectSpaceState3D) -> void:
    if last_limb>=0:_recover(dt)
    var p:=_actor.global_position
    var target:=.0
    for edge:Dictionary in _beams:
        var delta:Vector3=edge.p-p
        if delta.length_squared()>23.04:continue
        if absf(delta.y)>.68 or absf(delta.dot(edge.right))>edge.width*.5:continue
        var distance:=absf(delta.dot(edge.axis))
        var front:=delta.dot(_actor.global_basis.z)
        var lead:=clampf(absf(_motor.velocity.dot(edge.axis))*.31,.0,1.19)
        var ahead:=smoothstep(-1.3,1.3,front)
        var demand:=1.-smoothstep(1.43+.58*ahead,2.96+(.62+lead)*ahead,distance)
        if demand<=target:continue
        if edge.id!=active_id:
            if amount>.0 or not _probe(space,edge):continue
        target=demand
    if amount==.0 and target==.0:return
    var pace:=3.15 if target>amount else 1.94
    amount=move_toward(amount,target,dt*pace) if _feet.initialized else target
    if amount<=.0:
        active_id=""
        ceiling=INF
        low_hands=false
        roll=.0
        return
    var x:=_actor.global_basis.x
    var offset:=(_center-p).dot(_axis)*_axis.dot(x)
    # The open jaw extends about 8 cm farther than the dome on its side.
    _side=clampf(offset-.08*signf(roll),-.249,.249)
    if amount>.17:
        _actor.assault.next_jump=maxf(_actor.assault.next_jump,_actor.assault.clock+.18)
    if not low_hands and amount>.21:
        low_hands=true
        for arm in _feet.arms:
            if arm.kind==Arm.Kind.HAUL or not arm.hold:continue
            if arm.hold.wrist.y>ceiling-.51 and arm.phase in [Arm.Phase.SUPPORT,Arm.Phase.TRANSFER]:
                _feet.recoil_hand(arm,.017 if arm.side*roll<.0 else .109)
    elif amount<.09:
        low_hands=false


func drive() -> void:
    # Modulate demand only. Pull and braking are still limited by the
    # friction and normal force at each actual support point.
    var speed:=_motor.requested_speed
    speed=lerpf(speed,minf(speed*.79,1.86),amount)
    _motor.requested_speed=speed*(1.-limp*.37)


func effort(original:Vector3) -> Vector3:
    var response:=original+Vector3(-.092*limp,.047*limp,-.114*_lean)
    if amount<=.0:return response
    var pressed:=Vector3(-.184-_motor.heave+response.x*.18,
        .025-_motor.pitch+response.y*.17,.081*roll-_motor.roll+response.z*.12)
    return response.lerp(pressed,amount)


func shoulder(arm:Arm,pivot:Vector3) -> Vector3:
    # The upper pair folds into the sides of the chest while the two front
    # palms keep their stride. The IK solver keeps every segment length.
    if arm.kind==Arm.Kind.HAUL:return pivot
    var hook:=arm.kind==Arm.Kind.HOOK
    var limit:=ceiling-(.59 if hook else .85)+.066*arm.side*signf(roll)
    pivot.y=lerpf(pivot.y,minf(pivot.y,limit),amount)
    return pivot-_feet.lateral*arm.side*amount*(.108 if hook else .051)


func wrist_limit(arm:Arm) -> float:
    return ceiling-(.607 if arm.kind==Arm.Kind.HOOK else .667)


func neck(frame:Transform3D,skull:Vector3) -> Transform3D:
    # Pivot about the cranium rather than interpolating affine origins.
    # Split the twist across neck and skull, with the same target for the
    # laryngeal tethers so a side roll cannot pull the face back upright.
    var root:=_actor.global_transform
    var b:=frame.basis.slerp(root.basis*Basis(FORWARD,roll*.72),amount).orthonormalized()
    var target:=root*Vector3(_side,.0,skull.z)
    target.y=_height
    var center:Vector3=(frame*skull).lerp(target,amount)
    return Transform3D(b,center-b*skull)


func head(rot:Basis,collar:Basis) -> Basis:
    var tilt:=collar*Basis(FORWARD,roll*.28)
    var residual:Basis=Basis.IDENTITY.slerp(collar.transposed()*rot,.093)
    return rot.slerp(tilt*residual,amount).orthonormalized()


func fit(center:Vector3) -> Vector3:
    # Keep one small degree of freedom for jaw motion and wound reactions.
    # Rate limits, solid geometry and collision impulses are applied next.
    var x:=_actor.global_basis.x
    var delta:float=(center-_actor.global_position).dot(x)-_side
    var limit:=smoothstep(.38,.96,amount)
    center+=x*((clampf(delta,-.023,.023)-delta)*limit)
    center.y=lerpf(center.y,clampf(center.y,_height-.027,_height+.026),limit)
    return center


func sweep_origin(point:Vector3) -> Vector3:
    # A cast starting above the folded head would already overlap the pipe.
    point.y=lerpf(point.y,_height+.066,amount)
    return point


func support_lost(arm:Arm,impulse:float) -> void:
    # Called only for a bullet striking an attached, planted limb. The
    # regular wound response may already have released it this same tick.
    var i:=arm.id
    var bit:=1<<i
    if arm.missing or (_feet.blocked&bit):return
    var floor_paw:=arm.kind==Arm.Kind.HAUL
    var load:=clampf(arm.load/(.255 if floor_paw else .092),.0,1.)
    var amount_hit:=clampf(.23+impulse*.31+load*.43,.36,1.)
    var pause:=(.38+.35*amount_hit) if floor_paw else (.22+.29*amount_hit)
    if arm.planted():_feet.recoil_hand(arm,pause)
    arm.cooldown=maxf(arm.cooldown,pause)
    _rest[i]=pause
    _strength[i]=amount_hit*(1. if floor_paw else .63)
    capacity[i]=1.-.78*amount_hit
    _blocked|=bit
    _feet.blocked|=bit
    _actor.balance.rate+=arm.side*_strength[i]*1.37
    released+=1
    last_limb=i


func _recover(dt:float) -> void:
    var weight:=.0
    var side:=.0
    var healing:=false
    for i in capacity.size():
        if _strength[i]<=.0:continue
        var arm:=_feet.arms[i]
        _rest[i]=maxf(.0,_rest[i]-dt)
        var bit:=1<<i
        if _rest[i]<=.0 or arm.missing:
            if _blocked&bit:
                _feet.blocked&=~bit
                _blocked&=~bit
            capacity[i]=move_toward(capacity[i],1.,dt*.72) if not arm.missing else 1.
            if capacity[i]>=1.:
                _strength[i]=.0
                continue
        healing=true
        # The slump is deepest as weight transfers back onto the injured
        # palm. A swing or a different supporting hand changes its rhythm.
        var pressure:=clampf(arm.load*3.3,.0,1.) if arm.planted() else .0
        var stress:=_strength[i]*(1.-capacity[i])*(.86+.56*pressure)
        weight+=stress
        side+=arm.side*stress
    limp=move_toward(limp,minf(1.,weight),dt*6.6)
    _lean=move_toward(_lean,clampf(side,-1.,1.),dt*6.6)
    if not healing and limp==.0 and _lean==.0:last_limb=-1
