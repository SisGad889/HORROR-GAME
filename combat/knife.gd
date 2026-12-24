extends RefCounted
## The tip and belly of the same knife that is drawn on screen sweep the
## posed body. An embedded blade is held by a material point of that mesh.
const Spall=preload("res://combat/effects/spall.gd")
enum Phase { IDLE, DRAW_BACK, DRIVE, LODGED, CROSS, RETRACT, RECOVER }
const STAB:=1
const SLASH:=2
const TIP:=Vector3(.0,.0043,-.219)
const HEEL:=Vector3(.0,-.0158,-.026)
const BELLY:=[TIP,Vector3(0.,-.0061,-.198),Vector3(0.,-.0117,-.177),
    Vector3(0.,-.0149,-.160),Vector3(0.,-.0167,-.14),Vector3(0.,-.0174,-.115),
    Vector3(0.,-.0174,-.093),Vector3(0.,-.0175,-.068),Vector3(0.,-.017,-.046),HEEL]
var reach:=.0
var tension:=.48
var phase:=Phase.IDLE
var age:=.0
var kind:=0
var anchor:=-1
var inserted:=.0
var depth:=.0
var stuck:=false
var cuts:=0
var draws:=0
var strikes:=0
var scrapes:=0
var misses:=0
var snags:=0
var last:Dictionary={}
var dice:=RandomNumberGenerator.new()
var host:Node
var rig:Node
var damage:Node
var eye:Camera3D
var previous:=Transform3D.IDENTITY
var pulled:=Transform3D.IDENTITY
var pose:=Transform3D.IDENTITY
var contact_angle:=Basis.IDENTITY
var drive:=.0
var pull_time:=.0
var resistance:=.0
var extraction:=.0
var start_insert:=.0
var raised:=false
var pending:=0
var buffer:=.0
var swing:=1.
var sweep_sign:=1.
var twist:=.0
var fatigue:=.0
var rigid_stop:=false
const SOCKET:=Vector3(.188,-.204,.068)
var grasp:Vector3
var lever:Vector3


func _init(world:Node) -> void:
    host=world
    rig=world.rig
    damage=world.trauma
    eye=rig._eyes
    grasp=rig.arms.LIB.frame("Knife",.0,56).origin
    var elbow:Vector3=rig.arms.LIB.frame("Knife",.0,20).origin
    lever=grasp-TIP+(elbow-grasp)*.21
    dice.seed=95593


func _queue(method:int) -> void:
    if phase!=Phase.IDLE and phase!=Phase.RECOVER:return
    pending=method
    buffer=.152


func stab(held:bool) -> void:
    raised=held
    if held:_queue(STAB)


func slice(held:bool) -> void:
    if held:_queue(SLASH)


func _detach() -> void:
    if anchor<0:return
    damage.withdraw(anchor)
    anchor=-1
    draws+=1
    inserted=.0
    stuck=false


func suspend() -> void:
    # Pausing releases the button but must not unseal a wound or play a
    # withdrawal sound before the next live physics step.
    raised=false
    pending=0
    buffer=.0


func cancel() -> void:
    _detach()
    phase=Phase.IDLE
    raised=false
    buffer=.0
    pending=0
    reach=.0
    tension=.48


func _transition(state:Phase) -> void:
    phase=state
    age=.0


func _start(idle:Transform3D) -> void:
    _transition(Phase.DRAW_BACK)
    kind=pending
    strikes+=1
    pending=0
    drive=.0
    pose=idle
    rigid_stop=false
    twist=dice.randf_range(-.159,.153)
    if kind==SLASH:
        swing=sweep_sign
        sweep_sign*=-1.
    fatigue=rig.motion.fatigue
    resistance=.0


func _grip(point:Vector3,angle:Basis) -> Transform3D:
    # As the arm extends, roll the grip about the pinned point so the
    # knuckles, elbow and shoulder can line up without dragging the wound.
    if kind==STAB:
        var reach_to:=SOCKET-point
        var extended:=smoothstep(.64,.99,reach_to.length())
        if extended>.0:
            var align:=Quaternion((angle*lever).normalized(),reach_to.normalized())
            var limit:=minf(1.,.52/maxf(.001,align.get_angle()))
            angle=Basis(Quaternion.IDENTITY.slerp(align,limit*extended))*angle
    return Transform3D(angle,point-angle*TIP)


func _arc(u:float) -> Transform3D:
    # Blade curves in from the right, settles on the sight line and stays
    # edge-on to its velocity. A second cut travels in the opposite direction.
    var q:=u*u*(3.-2.*u)
    var point:Vector3
    var angle:Basis
    if kind==STAB:
        var thrust:=smoothstep(.0,.378,q)
        point=Vector3(.143*(1.-thrust),-.088*(1.-thrust),-.398-.533*q)
        angle=Basis.from_euler(Vector3(.224+.256*(1.-q),.21+.162*(1.-q),-.526-.51*q+twist))
        point.x+=sin(u*PI)*.012*twist
    else:
        var t:=(.5-q)*2.*swing
        point=Vector3(.418*t,.128*t-.012,-.896+.287*t*t)
        var roll:float=(-1.281 if swing>0 else 1.862)+twist*.841+.21*t
        angle=Basis.from_euler(Vector3(.157-.085*t,.219-.739*t,roll))
    var recoil:Basis=rig.motion.direction
    return _grip(recoil*point,recoil*angle)


func _release(p:Transform3D) -> void:
    pulled=p
    _transition(Phase.RECOVER)


func _pull() -> void:
    start_insert=inserted
    extraction=(.165 if stuck else .102)*(.82+.34*resistance)
    _transition(Phase.RETRACT)


func _impulse(push:float,sign_:float) -> void:
    rig.motion.wrist.velocity+=Vector3(-.69,.351*sign_,-.33*sign_)*push
    rig.motion.arm.velocity+=Vector3(.233,.108*sign_,.137*sign_)*push
    rig.motion.travel.velocity.z+=push*.209
    rig.motion.fatigue=clampf(rig.motion.fatigue+push*.044,.0,1.)


func _scrape(hit:Dictionary,dir:Vector3,tip:Vector3) -> void:
    scrapes+=1
    var n:Vector3=hit.normal
    var point:Vector3=hit.position
    if n.is_zero_approx():n=-dir
    var obj:Node=hit.collider
    var substance:int=host.material_at(hit)
    if obj is RigidBody3D:obj.apply_impulse(dir*.98,point-obj.global_position)
    if substance==Spall.Surface.TIMBER:
        host.props.noise.emit("wood",point,2.69)
        host.powder.dust(point,n,.33,.091,3,Color(.311,.176,.073,.0))
    elif substance==Spall.Surface.SOFT:
        host.events.emit_at("dust",point,-13.1,.94,.096)
    else:
        host.powder.sparks(point+n*.009,(dir.slide(n)+n*.81).normalized(),7,2.316,.65,.089)
        host.powder.dust(point,n,.48,.128,3)
        host.events.emit_at("chip",point,1.82,.687,.076)
        host.events.emit_at("ratchet",point,-2.61,.812,.103)
    var stop:=pose
    stop.origin+=eye.global_basis.inverse()*(point+n*.006-tip)
    rigid_stop=true
    _impulse(1.71,swing)
    _release(stop)


func _edge_contact(current:Transform3D) -> Dictionary:
    var rays:=PackedVector3Array()
    for v:Vector3 in BELLY:
        rays.append(previous*v)
        rays.append(current*v)
        if kind==STAB:break
    rays.append(current*HEEL)
    rays.append(current*TIP)
    return damage.sweep_edge(rays)


func _strike(dt:float,arms) -> void:
    var frame:=eye.global_transform*pose
    var tip:=frame*TIP
    var start:=previous*TIP
    var speed:=(tip-start)/dt
    var normal:=-frame.basis.z
    var eye_point:=eye.global_position
    var to_tip:=tip-eye_point
    var wall:Dictionary=host.barrier(eye_point,to_tip.normalized(),to_tip.length()+.002)
    var contact:=_edge_contact(frame)
    if wall and (contact.is_empty() or eye_point.distance_to(wall.position)<eye_point.distance_to(contact.point)):
        _scrape(wall,normal,tip)
        return
    if contact.is_empty():return
    var point:Vector3=contact.point
    # When the hand crosses a corner, the blade must not reach around it.
    var path:=point-eye_point
    var cover:Dictionary=host.barrier(eye_point,path.normalized(),path.length())
    if cover:
        _scrape(cover,normal,tip)
        return
    var edge:Vector3=frame.basis.y
    if kind==SLASH:
        edge=speed.slide(contact.normal)
        if edge.length_squared()<.001:edge=-frame.basis.y
        normal=-contact.normal
    elif contact.normal.dot(normal)>-.132:
        normal=(normal*.438-contact.normal*.796).normalized()
    var force:=clampf(.674+speed.length()*.078-fatigue*.17,.56,1.41)
    var cut:Dictionary=damage.damage(point-normal*.017,normal,.038,kind,force,edge.normalized(),kind==STAB)
    if cut.is_empty():return
    last=cut
    cuts+=1
    depth=clampf(cut.channel,.016,.176)
    arms.wet_blade(depth,force)
    _impulse(.657+.298*force,swing)
    if kind==SLASH:
        _transition(Phase.CROSS)
        return
    anchor=cut.anchor
    var contact_frame:Transform3D=cut.entry
    var relative:=contact_frame.basis.inverse()*frame.basis
    contact_angle=Basis(Vector3.BACK,atan2(relative.x.y,relative.x.x))
    var slack:float=maxf(.0,.998-eye_point.distance_to(contact_frame.origin))
    depth=minf(depth,maxf(.012,slack))
    start_insert=clampf((tip-contact_frame.origin).dot(-contact_frame.basis.z),.0,depth*.614)
    inserted=start_insert
    resistance=clampf(.081+depth*2.15+(.393 if cut.bone_hit else .0)-(.276 if cut.through else .0),.06,.877)
    stuck=depth>.066 and cut.eye<0 and not cut.tooth and dice.randf()<resistance*.764
    if stuck:snags+=1
    pull_time=.109+(.221+.201*resistance if stuck else .0)
    _transition(Phase.LODGED)
    pose=_follow(arms)


func _follow(arms) -> Transform3D:
    if anchor<0 or anchor>=damage.frames.size():
        _detach()
        _release(pose)
        return pose
    var xf:Transform3D=damage.frames[anchor]
    var local:Transform3D=eye.global_transform.affine_inverse()*xf
    var withdrawing:=phase==Phase.RETRACT
    var pressure:=smoothstep(.0,.079,age)
    var turn:=twist*.187
    if withdrawing:
        pressure=1.-smoothstep(.0,extraction,age)
        inserted=start_insert*pressure
        turn+=sin(age*PI/extraction)*(.11+.246*resistance)
    else:
        inserted=lerpf(start_insert,depth,pressure)
        turn+=sin(age*32.)*.034*resistance
    # Twist around the piercing axis while the guard follows the tissue.
    var angle:=local.basis*Basis(Vector3.BACK,turn)*contact_angle
    # Slide out along the actual channel as a moving target pulls away.
    var axial:=local.basis.z
    var to_shoulder:=SOCKET-local.origin
    var allowance:=1.032
    var margin:=allowance*allowance-to_shoulder.slide(axial).length_squared()
    var available:=sqrt(maxf(.0,margin))-to_shoulder.dot(axial)
    inserted=minf(inserted,maxf(.0,available))
    var point:=local.origin-axial*inserted
    var result:=_grip(point,angle)
    var wrist:Vector3=result*grasp
    var extension:=wrist.distance_to(SOCKET)
    reach=clampf(extension/.665,.0,1.)
    tension=.812+.134*pressure+.053*resistance
    var blocked:Dictionary=host.barrier(eye.global_position,(xf.origin-eye.global_position).normalized(),
        eye.global_position.distance_to(xf.origin))
    if available<.0 or extension>.688 or point.z>-.249 or local.origin.z>-.23 or blocked:
        _detach()
        _impulse(1.47,-swing)
        _release(pose)
        return pose
    if withdrawing and age>=extraction:
        _detach()
        _impulse(.92+.69*resistance,-swing)
        _release(result)
    elif not withdrawing and (extension>.667 or age>pull_time+(.177 if raised else .0)):
        _pull()
    return result


func tick(dt:float,idle:Transform3D,arms,enabled:bool) -> Transform3D:
    if not enabled:
        if phase!=Phase.IDLE or pending:cancel()
        return rig._clearance(idle,dt)
    if pending and phase==Phase.IDLE:_start(idle)
    buffer=maxf(.0,buffer-dt)
    if buffer<=.0:pending=0
    age+=dt
    if phase==Phase.IDLE:
        pose=rig._clearance(idle,dt)
        reach=.0
        tension=.47
    elif phase==Phase.DRAW_BACK:
        var t:=smoothstep(.0,.136 if kind==STAB else .171,age)
        reach=.159*t
        tension=.51+.29*t
        pose=idle.interpolate_with(_arc(.0),t)
        pose=rig._clearance(pose,dt)
        if t>=1.:
            _transition(Phase.DRIVE)
            host.events.emit_at("whip",eye.global_transform*(pose*TIP),.0,.962 if kind==STAB else .87,.087)
    elif phase==Phase.DRIVE or phase==Phase.CROSS:
        var rate:=1./(.146 if kind==STAB else .226)
        if phase==Phase.CROSS:rate*=lerpf(.43,1.,smoothstep(.0,.116,age))
        drive=minf(1.,drive+dt*rate)
        pose=_arc(drive)
        reach=smoothstep(.04,.788,drive) if kind==STAB else sin(PI*drive)
        tension=.76+.216*reach
        if phase==Phase.DRIVE:_strike(dt,arms)
        else:pose=rig._clearance(pose,dt)
        if drive>=1. and phase in [Phase.DRIVE,Phase.CROSS]:
            if phase==Phase.DRIVE:misses+=1
            _release(pose)
    elif phase in [Phase.LODGED,Phase.RETRACT]:
        pose=_follow(arms)
    elif phase==Phase.RECOVER:
        var u:=smoothstep(.0,.223 if rigid_stop else .261,age)
        pose=pulled.interpolate_with(idle,u)
        reach=lerpf(reach,.0,u)
        tension=lerpf(tension,.516,u)
        if u>=1.:_transition(Phase.IDLE)
    if phase==Phase.RECOVER:
        pose=rig._clearance(pose,dt)
    previous=eye.global_transform*pose
    return pose
