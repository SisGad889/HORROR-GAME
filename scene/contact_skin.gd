extends RefCounted
## Transfer a weighted sample of the actual skin velocity to a movable
## object. Whole-body velocity alone cannot account for a slapping wrist.
const Part=preload("res://scene/loose_body.gd")
const UP:=Vector3.UP
var cloud:=ContactSkin.new()
var sample_count:=0
var actor:CharacterBody3D
var normal:=Vector3.ZERO
var motion:=PhysicsShapeQueryParameters3D.new()
var space:PhysicsDirectSpaceState3D
var worst:=.0
var pushes:=0
var last_clock:=-1.
var last_normal:={}
var floor_depth:=.0
var last_usec:=0
var corrections:=PackedVector3Array()
var peak:=.0
var frames:=0
var active:=PackedInt32Array()
var flexibility:=PackedFloat32Array()
var flexing:=0
var pending:Array[CollisionShape3D]=[]


func setup(crawler:CharacterBody3D) -> void:
    actor=crawler
    var node:MeshInstance3D=actor.get_node("Crawler/Skeleton3D/Dermis")
    var arrays:=node.mesh.surface_get_arrays(0)
    var bones:=PackedInt32Array()
    for i in node.skin.get_bind_count():
        bones.append(actor.skeleton.find_bone(node.skin.get_bind_name(i)))
    sample_count=cloud.bind_surface(arrays[0],arrays[Mesh.ARRAY_BONES],arrays[Mesh.ARRAY_WEIGHTS],bones,.021)
    if sample_count<1:push_error("No weighted contact samples")
    motion.collision_mask=1|2
    flexibility.resize(actor.pose.frames.size())
    for arm in actor.contacts.arms:
        for i in arm.joints:flexibility[i]=.33
        flexibility[arm.palm]=.45
        if arm.roll>0:flexibility[arm.roll]=.32
        for finger in arm.fingers:
            for i in finger.joints:flexibility[i]=1.
    for i in actor.pose.tissue.size():
        if actor.tissue.zone[i]<actor.tissue.ZYGOMA:
            flexibility[actor.pose.tissue[i]]=.788
    cloud.compliance(flexibility)
    var walls:Array[Transform3D]=[]
    var sizes:=PackedVector3Array()
    for part in actor.get_node("../Corridor/Collision").get_children():
        for c in part.get_children():
            if not c is CollisionShape3D or c.disabled:continue
            if c.shape is BoxShape3D:sizes.append(c.shape.size*.5)
            elif c.shape is CylinderShape3D:sizes.append(Vector3(-c.shape.radius,c.shape.height*.5,c.shape.radius))
            else:continue
            walls.append(c.global_transform)
    cloud.configure_barriers(walls,sizes)


func unload() -> void:
    # Cached contact targets and the free-space hand solution stay in
    # material coordinates, independent of last tick's compressive load.
    for j in active:
        actor.pose.frames[j].origin-=corrections[j]
    active.clear()


func fit(dt:float) -> void:
    cloud.barriers(actor.motor.center)
    # Always retain a locked carpus in world space. A mobile support may
    # carry the whole hand, but only the soft web and free digits compress.
    var weights:=flexibility.duplicate()
    for arm in actor.contacts.arms:
        if not arm.planted() or flexing&(1<<arm.id):continue
        weights[arm.palm]=.0
        for finger in arm.fingers:
            if finger.locked and finger.surface:weights[finger.joints[-1]]=.0
    cloud.compliance(weights)
    var last:=corrections
    corrections=cloud.project(actor.pose.parents,dt)
    # A loaded wrist can compress the web by a few centimetres. A rolling
    # obstacle that needs more room breaks the purchase on the next step.
    for arm in actor.contacts.arms:
        if not arm.planted() or arm.palm>=corrections.size():continue
        var v:=corrections[arm.palm]
        var start:Vector3=last[arm.palm] if arm.palm<last.size() and arm.age>.001 else Vector3.ZERO
        var elastic:=start.move_toward(v,dt*3.47).limit_length(.066)
        if v.length_squared()>.004356:
            arm.displaced=elastic
        corrections[arm.palm]=elastic
    for i in corrections.size():
        var v:=corrections[i]
        if v.length_squared()<.00000004:continue
        active.append(i)
        peak=maxf(peak,v.length())
        actor.pose.frames[i].origin+=v
    if not active.is_empty():frames+=1


func begin(dt:float) -> void:
    space=actor.get_world_3d().direct_space_state
    flexing=0
    pending.clear()
    cloud.start_update(actor.pose.frames,dt,last_clock<0. or actor.clock<last_clock)
    last_clock=actor.clock


func _advance_available(c:CollisionShape3D,way:Vector3) -> float:
    if way.length_squared()<.000001:return 1.
    motion.shape=c.shape
    motion.transform=c.global_transform
    motion.transform.origin.y+=.004
    motion.motion=way
    return space.cast_motion(motion)[0]


func _displace(body:Part,c:CollisionShape3D,probe:PackedVector3Array,dt:float) -> void:
    var f:=actor.global_basis.z
    var incident:=probe[2]
    var speed:=probe[3].y
    var depth:=probe[3].x
    worst=maxf(worst,depth)
    var center:=body.global_position
    var offset:=probe[0]-center
    var prev:Vector3=last_normal.get(body,Vector3.ZERO)
    var approach:=probe[1].slide(UP).normalized()
    var launch:Vector3=(incident+actor.motor.velocity).slide(UP).normalized()
    var lateral:=actor.global_basis.x
    var transverse:=(center-actor.global_position).dot(lateral)
    var outward:=lateral*signf(transverse)*smoothstep(.057,.692,absf(transverse))
    var longitudinal:=(center-actor.global_position).dot(f)
    var rear:=1.-smoothstep(.451,1.128,longitudinal)
    # A roll trapped by both haulers and a converging wall must slide
    # along that wall. Let the next pull continue the squeeze, instead of
    # letting an alternating contact normal drag it back under the chest.
    var wedged:float=smoothstep(.22,.87,actor.contacts.squeeze)*smoothstep(.395,.925,longitudinal)
    var glide:=f.slerp(launch,.128) if launch.length_squared()>.8 else f
    var through:=smoothstep(.046,.089,depth)
    var best:=INF
    var push:=Vector3.ZERO
    var direction:=Vector3.ZERO
    var dense:=probe[3].z>=384 and (body.shell.depth()>0. or body.shell.reduction()>0.)
    var moves:=PackedVector3Array()
    var axes:=PackedVector3Array()
    var scores:=PackedFloat64Array()
    # Prefer the nearest exit, with some persistence to prevent alternating
    # directions at a seam. A blocked exit cannot push the drum into a wall.
    for i in range(4,probe.size()):
        var step:=probe[i].length()
        var axis:=probe[i]/step
        var distance:=maxf(.0,step-.00001)
        var score:=distance+.016*(1.-axis.dot(approach))+.013*(1.-axis.dot(launch))+.022*(1.-axis.dot(prev))+.026*(1.-axis.dot(f)*(1.-2.*rear))+.031*(1.-axis.dot(outward))
        var backwards:=maxf(.0,.71-glide.dot(axis))
        score+=wedged*backwards*(.247+through*.764)
        if score>=best:continue
        var path:=axis*(minf(.194,distance)+.009)
        var allowance:=_advance_available(c,path)
        var candidate:=axis*minf(minf(allowance*path.length(),distance),.099)
        if dense:
            moves.append(candidate)
            axes.append(axis)
            scores.append(score)
            scores.append((1.-allowance)*.147)
            continue
        score+=(1.-allowance)*.147+cloud.conflict(candidate)*4.88
        if score<best:
            best=score
            direction=axis
            push=candidate
    if dense:
        var conflicts:=cloud.conflicts(moves)
        for i in moves.size():
            var price:=scores[2*i]+(scores[2*i+1]+conflicts[i]*4.88)
            if price<best:
                best=price
                direction=axes[i]
                push=moves[i]
    if not direction.is_finite() or direction.is_zero_approx():return
    last_normal[body]=direction
    var need:=maxf(.0,incident.dot(direction)-body.linear_velocity.dot(direction))
    var overlap:=maxf(.0,depth+.003)
    var force:=minf(4.39,need*.94+speed*.24+overlap/dt*.31)
    if depth<-.012 and speed<.078:return
    var lever:=offset.limit_length(.391)
    if depth>-.022:
        # Split the recovery from the velocity impulse, as with a contact
        # constraint. Only the approaching angular/linear speed adds energy.
        var adjust:=push
        if adjust.length_squared()>.000004:
            body.global_position+=adjust
            cloud.displaced(adjust)
        if force>.16 and actor.clock-body.last_push>.071:
            # Account for the momentum already passed to the object. A
            # second blow can accelerate it again once it has separated.
            force=minf(force,maxf(.0,4.14-body.linear_velocity.dot(direction)))
            var align:=(direction+outward*.453*(1.-wedged)).normalized()
            if wedged>0.:
                align=align.lerp(f,wedged*.772).normalized()
                force=maxf(force,(actor.motor.velocity.dot(f)-body.linear_velocity.dot(f))*wedged)
            var j:=align*force*body.mass
            if probe[1].y>.2:j.y+=minf(1.39,probe[1].y*force)*body.mass
            body.apply_impulse(j,lever*.68)
            if body.impact<force:
                body.last_surface=8
                body.contact_normal=probe[1]
                body.contact_point=probe[0]
            body.impact=maxf(body.impact,force)
            body.last_push=actor.clock
            pushes+=1


func _free_board(body:Part,c:CollisionShape3D,probe:PackedVector3Array,dt:float) -> void:
    # Let loose timber bounce away before projecting residual pressure
    # onto the bones. Limit the correction by measured impact velocity.
    var travel:=minf(.072,.009+dt*maxf(probe[3].y,body.linear_velocity.length()))
    var incoming:=probe[1]
    var lowest:=maxf(.0,body.floor_distance(body.global_transform)+.002)
    var best:=cloud.conflict(Vector3.ZERO)
    if best<.002:return
    var push:=Vector3.ZERO
    for i in range(4,probe.size()):
        var step:=probe[i].limit_length(travel)
        if step.y< -lowest:step*=lowest/-step.y
        if step.length_squared()<.000003:continue
        var cost:=step.length()*(.061+.063*(1.-incoming.dot(step.normalized())))
        if cost+cloud.conflict(step)>best:continue
        step*=_advance_available(c,step)
        cost+=cloud.conflict(step)
        if cost<best:
            best=cost
            push=step
    if push.length_squared()>.000004:
        body.global_position+=push
        cloud.displaced(push)


func _skid(body:Part,probe:PackedVector3Array) -> void:
    # Once on its broad face a collapsed drum can slip under the load.
    # Friction transmits shear at the surface, never a second launch.
    if actor.clock-body.last_push<.115 or probe[3].x<-.001:return
    var shear:=(probe[2]-body.linear_velocity).slide(UP)
    var dv:=shear.limit_length(.84)*minf(.734,.156+.071*probe[3].y)
    if dv.length_squared()<.008:return
    body.apply_central_impulse(dv*body.mass)
    var arm:=(probe[0]-body.global_position).slide(UP).limit_length(.195)
    body.apply_torque_impulse(arm.cross(dv)*(.32*body.mass))
    body.last_push=actor.clock
    pushes+=1


# Collect in the original reverse body order. Only native snapshots go to the
# workers. The physics server and Jolt remain on the main thread.
func plan(body:Part) -> void:
    if body.global_position.distance_squared_to(actor.global_position)>13.26:return
    var round_body:=body.kind==Part.Kind.DRUM
    var need_exit:=not body.crushing if round_body else body.members.size()==1
    for c in body.members:
        var ext:=body.shell.bounds() if round_body else (c.shape.size*.5 as Vector3)
        var v:=body.linear_velocity+body.angular_velocity.cross(c.global_position-body.global_position)
        pending.append(c)
        cloud.queue_probe(c.global_transform,ext,round_body,actor.global_basis.z,actor.global_basis.x,v,
            body.angular_velocity,.027 if round_body else .016,body.shell,need_exit)


func touch(dt:float) -> void:
    var f:=actor.global_basis.z
    var lateral:=actor.global_basis.x
    while true:
        var index:=cloud.next_probe(pending.size())
        if index<0:break
        var c:=pending[index]
        var body:=c.get_parent() as Part
        var round_body:=body.kind==Part.Kind.DRUM
        var ext:=body.shell.bounds() if round_body else (c.shape.size*.5 as Vector3)
        var offset:=c.global_position-body.global_position
        var v:=body.linear_velocity+body.angular_velocity.cross(offset)
        # Compound boards transfer the impact to the whole assembly.
        # Only a loose board or a mobile drum can use separation paths.
        var need_exit:=not body.crushing if round_body else body.members.size()==1
        var probe:=cloud.probe(c.global_transform,ext,round_body,f,lateral,v,body.angular_velocity,.027 if round_body else .016,body.shell,need_exit)
        if probe.size()<4:continue
        if probe[3].x>-.016:
            # A second object may slide under a planted pad. Preserve the
            # ground target while the soft palm locally rides over it.
            for i in 2:
                var a=actor.contacts.arms[i]
                # The average of two contacts may lie well outside either
                # palm. Test the actual box footprint under each wrist.
                var local:=c.to_local(a.wrist) as Vector3
                var delta:=local-local.clamp(-ext,ext)
                if a.planted() and (probe[0].distance_squared_to(a.wrist)<1.07 or delta.length_squared()<.53):
                    flexing|=1<<i
        if round_body:
            if body.crushing:continue
            if body.flattened():_skid(body,probe)
            elif not actor.debris.press_contact(body,probe):_displace(body,c,probe,dt)
            continue
        if probe.size()>4 and body.members.size()==1:
            _free_board(body,c,probe,dt)
        var depth:=probe[3].x
        var speed:=probe[3].y
        if depth<-.004 or speed<.36:continue
        var point:=probe[0]
        var axis:=probe[1]
        var relative:=probe[2]-v
        var slide:=relative.slide(UP)
        var normal_speed:=maxf(.0,axis.dot(relative))
        var leverage:=(point-body.global_position).limit_length(.47)
        var velocity:=(axis*normal_speed*.615+slide*.363).limit_length(3.393)
        var portion:=minf(body.mass,body.part_masses[body.members.find(c)]*2.7)
        var force:=speed*minf(15.,portion*1.46)
        if body.members.size()>1:body.strain(point,axis,force)
        if axis.y<-.4:velocity.y=maxf(velocity.y,-.086)
        if actor.clock-body.last_push>.109 and velocity.length()>.495:
            body.apply_impulse(velocity*portion,leverage)
            if body.impact<velocity.length():
                body.last_surface=16
                body.contact_normal=axis
                body.contact_point=point
            body.impact=maxf(body.impact,velocity.length())
            body.last_push=actor.clock
            pushes+=1
