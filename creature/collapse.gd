extends RefCounted
## A fatal impact releases the holds. Preserve the struck pose, slide the
## massive core to rest and let each forearm fall independently. Reuse
## the joint limits, skin contact solver and soft volume constraints.

const Solid=preload("res://creature/solid_queries.gd")
const Arm=preload("res://creature/limb.gd")
const Pose=preload("res://creature/pose.gd")
const UP:=Vector3.UP
var actor:CharacterBody3D
var age:=.0
var finished:=false
var _source:=Transform3D.IDENTITY
var _frames:Array[Transform3D]=[]
var _jaws:=PackedInt32Array()
var _sockets:=PackedVector3Array()
var _velocity:=PackedVector3Array()
var _mouth:=Vector3.ZERO
var _top:=Vector3.ZERO
var _bottom:=Vector3.ZERO
var _cranium:=Vector3.ZERO
var _sideline:=.0
var _roll:=.0
var _gravity:=.0
var _fall:=.0
var _stop:=.0
var _jaw:=.0
var _drop:=.0
var _contact:=false
var _query:=Solid.new()
var _stopped:=false


func begin(body:CharacterBody3D,axis:Vector3,magnum:bool) -> void:
    actor=body
    var pose:Pose=actor.pose
    _source=actor.global_transform
    _frames=pose.frames.duplicate()
    var face:Node=actor.behavior
    _mouth=face.mouth
    _top=face.upper_tooth
    _bottom=face.lower_tooth
    _cranium=face.skull_position
    _jaw=clampf(.096-face.jaw_angle,-.202,.296)
    for i in pose.frames.size():
        var j:int=i
        while j>=0:
            if j==pose.ids[&"Jaw"]:
                _jaws.append(i)
                break
            j=pose.parents[j]
    _query.ball_query.collision_mask=1|2|64
    _query.space=actor.get_world_3d().direct_space_state
    _sideline=signf(.46*actor.balance.tilt+axis.dot(_source.basis.x)*.22+.076*actor.balance.rate)
    if _sideline==.0:_sideline=-1.
    _roll=_sideline*clampf(.192-absf(actor.balance.tilt)*.288,.057,.192)
    _stop=clampf(minf(_bottom.y-_source.origin.y-.247,_cranium.y-_source.origin.y-.789),.112,.557)
    _gravity=clampf(.744*actor.motor.vertical_speed,-1.34,.0)
    actor.velocity=actor.motor.velocity.slide(UP)+UP*actor.motor.vertical_speed
    actor.velocity+=axis*(.17 if magnum else .078)
    actor.floor_snap_length=.131
    actor.ik.fasciculation=.0
    for a:Arm in actor.contacts.arms:
        _sockets.append(a.socket)
        _velocity.append(actor.velocity*.427+_source.basis.x*a.side*.232)
        a.phase=Arm.Phase.SEARCH
        a.hold=null
        a.grip=.0
        a.load=.0
        a.force=Vector3.ZERO
        for finger in a.fingers:finger.locked=false
    actor.contacts.planted_haulers=0
    actor.contacts.valid_count=0
    actor.rush.reset()
    actor.behavior.can_bite=false
    actor.frenzy.enabled=false
    actor.assault.enabled=false
    actor.motor.jump_request=Vector2.ZERO
    actor.motor.requested_speed=.0
    actor.balance.enabled=false


func _sink(dt:float) -> void:
    var was_grounded:=actor.is_on_floor()
    var v:=actor.velocity
    if was_grounded:v=v.move_toward(Vector3.ZERO,dt*6.86)
    v.y-=9.81*dt
    actor.velocity=v
    actor.move_and_slide()
    actor.motor.velocity=actor.velocity.slide(UP)
    actor.motor.in_flight=not actor.is_on_floor()
    if actor.is_on_floor() and not was_grounded and v.y<-.68:
        actor.player.ground_impact(actor.global_position,minf(3.9,-v.y))
    _gravity+=dt*8.46
    _fall+=_gravity*dt
    if _fall>=_stop:
        if not _contact:
            _contact=true
            actor.player.ground_impact(actor.global_position,_gravity*.76)
            actor.assault.landed.emit(actor.global_position,_gravity*.81)
        _fall=_stop
        _gravity=-_gravity*.159 if _gravity>.72 else .0
    _drop=clampf(_fall/_stop,.0,1.)


func _hands(change:Transform3D,dt:float) -> void:
    for a:Arm in actor.contacts.arms:
        a.socket=change*_sockets[a.id]
        var velocity:=_velocity[a.id]
        velocity+=Vector3.DOWN*dt*9.81
        var wrist:=a.wrist+velocity*dt
        var reach:=wrist-a.socket
        if reach.length()>a.reach*.964:
            wrist=a.socket+reach.limit_length(a.reach*.964)
            velocity=velocity.slide(reach.normalized())
        var push:=_query.sphere_push(wrist,a.palm_size*.914)
        if push.length_squared()>.000001:
            wrist+=push.limit_length(.087)
            var n:=push.normalized()
            velocity=velocity.slide(n)*.793+n*maxf(.0,-velocity.dot(n)*.146)
        _velocity[a.id]=velocity*exp(-dt*1.67)
        a.wrist=wrist
        a.age+=dt
        a.reflex.offset=a.reflex.offset.move_toward(Vector3.ZERO,dt*.337)
        a.reflex.bend=a.reflex.bend.slerp(Basis.IDENTITY,dt*3.4)
        a.curl=lerpf(a.curl,.627,dt*4.3)
    actor.ik.solve(actor.contacts.arms,_query.space,actor.pose,actor.contacts.squeeze,dt)
    actor.grasp.solve(actor.contacts.arms,_query.space,actor.pose,dt)


func update(dt:float) -> void:
    if finished:return
    var pose:Pose=actor.pose
    age+=dt
    _sink(dt)
    var t:=smoothstep(.0,.624,age)
    var pivot:=_source*Vector3(.0,.65,-.102)
    var twist:=Basis(_source.basis.z,-_roll*t)*Basis(_source.basis.x,_fall*.553)
    var delta:=actor.global_position-_source.origin
    var push:=Vector3.DOWN*_fall*.39+_source.basis.x*_sideline*t*.058
    var change:=Transform3D(twist,pivot-twist*pivot+delta+push)
    change.origin+=_query.sphere_push(change*_cranium,.649).limit_length(.186)
    pose.root_frame=actor.global_transform
    for i in range(1,_frames.size()):pose.frames[i]=change*_frames[i]
    pose.frames[0]=pose.root_frame
    var jaw:int=pose.ids[&"Jaw"]
    var lower:=pose.joint(jaw)
    var rotation:=Basis(pose.frames[jaw].basis.x,_jaw*(1.-exp(-age*5.31)))
    var slack:=Transform3D(rotation,lower-rotation*lower)
    for j in _jaws:pose.frames[j]=slack*pose.frames[j]
    var face:Node=actor.behavior
    face.skull_position=change*_cranium
    face.upper_tooth=change*_top
    face.lower_tooth=slack*(change*_bottom)
    face.mouth=(change*_mouth as Vector3).lerp(slack*(change*_mouth),.5)
    actor.motor.center=actor.global_position+UP*.619
    _hands(change,dt)
    actor.tissue.simulate(_query.space,pose,.0,dt,actor.contacts.arms,actor.contacts.squeeze)
    if actor.debris:actor.debris.prepare_coupling(dt)
    actor.saliva.simulate(_query.space,pose,dt)
    if actor.debris:actor.debris.couple(dt)
    pose.submit()
    if age>.48 and not _stopped:
        _stopped=true
        actor.ik.dynamic.collision_layer=0
        actor.collision_layer=0
        actor.player.remains=actor
    if age>2.66 and actor.is_on_floor():
        finished=true
        actor.velocity=Vector3.ZERO
        actor.motor.velocity=Vector3.ZERO

