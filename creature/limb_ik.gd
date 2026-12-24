extends Node
## Circle-of-intersection IK with an obstacle-adjusted pole. The double
## hinge arms use two coupled triangles and an opposed second pole.

const Arm = preload("res://creature/limb.gd")
const Pose = preload("res://creature/pose.gd")
const Query = preload("res://creature/solid_queries.gd")
const UP := Vector3.UP
@export_group("Joint limits")
@export_range(2.,35.,.5) var minimum_flexion := 9.
@export_range(105.,171.,1.) var maximum_flexion := 151.
@export_range(30.,165.) var twist_limit := 128.
@export_range(.01,.14,.001) var shoulder_slack := .073
@export_range(1,8) var collision_iterations := 4
@export_range(.01,.11,.001) var hinge_lag := .036
@export_range(.0,.08) var fasciculation := .009
var solid := Query.new()
var solver:=ArmKinematics.new()
var collision_projections := 0
var max_penetration := .0
var clock := .0
var capsules: Array[CollisionShape3D] = []
var dynamic: AnimatableBody3D


func prepare(arms: Array) -> void:
    dynamic=AnimatableBody3D.new()
    dynamic.name="ArmVolumes"
    dynamic.collision_layer=16
    dynamic.collision_mask=0
    dynamic.sync_to_physics=false
    add_child(dynamic)
    dynamic.top_level=true
    dynamic.global_transform=Transform3D.IDENTITY
    for a: Arm in arms:
        for i in a.points.size():
            var link := CollisionShape3D.new()
            link.name="A%d_Shape%d"%[a.id,i]
            if i==a.points.size()-1:
                var palm := SphereShape3D.new()
                palm.radius=a.palm_size
                link.shape=palm
            else:
                var cap := CapsuleShape3D.new()
                cap.radius=a.radii[i]
                cap.height=2.*cap.radius+a.lengths[i]
                link.shape=cap
            link.position=a.points[i]
            capsules.append(link)
            dynamic.add_child(link)
    align_colliders(arms)


func _limb(a: Arm, rig: Pose, amount: float, dt: float) -> void:
    a.arch=amount
    var frame := rig.root_frame.basis
    var f := frame.z
    var side := frame.x*a.side
    var rot:=a.orientation*a.reflex.bend
    var goal := a.wrist+frame*a.reflex.offset
    var path := goal-a.socket
    var distance := maxf(.001,path.length())
    var dir := path/distance
    var flex := deg_to_rad(minimum_flexion)
    var last := a.reach-a.lengths[0]
    var min_length := sqrt(pow(a.lengths[0],2)+last*last+2.*a.lengths[0]*last*cos(deg_to_rad(maximum_flexion)))
    var max_length := sqrt(pow(a.lengths[0],2)+last*last+2.*a.lengths[0]*last*cos(flex))
    # The third segment can fold back alongside the humerus. No artificial
    # lower bound along an ill-defined axis at near-zero wrist distance.
    if a.kind==Arm.Kind.PAD:min_length=.0
    var slide := clampf(distance-clampf(distance,min_length,max_length),-shoulder_slack,shoulder_slack)
    var p := a.socket+dir*slide
    if a.kind==Arm.Kind.HOOK:
        # Keep a viable elbow triangle when the upper hand tucks into
        # the narrow end of a squeeze. Slide the shoulder below the wrist.
        var diff:=goal-p
        if diff.length()<min_length+.022:
            var retreat:=(-side*.65-UP*.83-f*.19).normalized()
            var b:=diff.dot(retreat)
            var room:=b+sqrt(maxf(.0,b*b+pow(min_length+.022,2)-diff.length_squared()))
            p+=retreat*minf(room,.178)
    if a.kind==Arm.Kind.PAD:
        # The fleshy cuff spans both arm roots and extends beyond the
        # capsule around the humerus. Allow a little scapular glide.
        p+=solid.sphere_push(p,.311).limit_length(.122)
        # When the wrist is close to the clavicle the intersection axis
        # can turn through half a revolution during a single load change.
        # Slide the shoulder inward to keep a viable folding plane.
        var span:=goal-p
        var slide_in:=smoothstep(.297,.0,span.length())
        p-=side*slide_in*.154
    if not a.planted():
        goal=p+(goal-p).limit_length(max_length)
        goal+=solid.sphere_push(goal,a.palm_size*.86)
        var thickness:=.084 if a.kind==Arm.Kind.HAUL else .069
        if a.kind==Arm.Kind.HOOK:
            goal+=solid.sphere_push(goal+rot*a.finger_base(a.fingers[2])*.48,.115)
        for finger in a.fingers:
            if finger.missing:continue
            var base:=goal+rot*a.finger_base(finger)
            var hit:=solid.trace(goal,base)
            if hit:
                var depth: float=thickness+(hit.position-base).dot(hit.normal)
                goal+=hit.normal*depth
            else:
                goal+=solid.sphere_push(base,thickness)
        if a.kind==Arm.Kind.HOOK:
            # Fold the hand below the overhead pipes and lamp cages before
            # extending the digits. Use the actual spread of this mesh.
            var tuck:=.0
            for finger in a.fingers:
                if finger.missing:continue
                var tip:=goal+rot*finger.local_tip
                if tip.y<2.17:continue
                var hit:=solid.trace(Vector3(tip.x,goal.y-.021,tip.z),tip+UP*.096)
                if hit and hit.normal.y<-.12:
                    tuck=maxf(tuck,tip.y+.073-hit.position.y)
            if tuck>.0:
                goal.y-=minf(tuck,.128)
            if a.last_pole!=Vector3.ZERO:
                var prior:=a.points[-1]
                var motion:=goal-prior
                if motion.length()>dt*6.86:
                    goal=prior+motion.limit_length(dt*6.86)
                    goal+=solid.sphere_push(goal,a.palm_size*.86)
                    if a.phase==Arm.Phase.AIR:
                        # Keep the trailing wrist on its side of a pipe cap.
                        # The skin solver absorbs residual local pressure.
                        goal=prior+(goal-prior).limit_length(dt*7.42)
        if a.kind==Arm.Kind.HAUL and a.last_pole!=Vector3.ZERO and a.phase!=Arm.Phase.SNATCH:
            # Cylinder sides and end caps can return opposing projections
            # one tick apart. Follow the moving contact without switching
            # to the far side of the object in a single frame.
            var prior:=a.points[-1]
            var max_step:=dt*maxf(10.47,1.08*a.wrist.distance_to(prior)/dt)
            if goal.distance_squared_to(prior)>max_step*max_step:
                goal=prior+(goal-prior).limit_length(max_step)
                solid.ball_query.collision_mask=3
                goal+=solid.sphere_push(goal,a.palm_size*.86)
                for finger in a.fingers:
                    goal+=solid.sphere_push(goal+rot*a.finger_base(finger),thickness)
                solid.ball_query.collision_mask=67
        if a.kind==Arm.Kind.HOOK and p.distance_to(goal)>max_length:
            p=p.move_toward(goal,minf(.122,p.distance_to(goal)-max_length))
        dir=(goal-p).normalized()
    var pole: Vector3
    var activation := sin(clock*12.23+a.id*2.81)*fasciculation
    match a.kind:
        Arm.Kind.HAUL:
            pole=(side*.976+UP*(.239+activation)+f*.243).lerp(side*.82-UP*.262+f*.23,amount)
        Arm.Kind.PAD:
            pole=side*(.52+activation+.11*amount)-UP*(.314+.118*amount)-f*(.838+.042*amount)
        Arm.Kind.HOOK:
            pole=-f+.23*side+UP*(activation-.19)
    pole+=frame*a.reflex.elbow
    var seeded:=a.last_pole.length_squared()>.1
    if seeded:
        pole = a.last_pole.lerp(pole,1.-exp(-dt*17.))
    a.last_pole=pole
    a.pole=pole
    var last_first:=a.points[1] if seeded else p
    var last_second:=a.points[2] if seeded else p
    a.last_cuff=a.points[0]
    a.points[0]=p
    a.points[-1]=goal
    a.points=solver.solve(solid.space,a.kind,a.side,a.points,a.lengths,a.radii,a.reach,
            pole,last_first,last_second,a.last_cuff,a.phase==Arm.Phase.SNATCH,a.advance)
    a.ik_error=goal.distance_to(a.wrist+frame*a.reflex.offset)
    DigitChains.arm_frames(rig.frames,a.joints,a.rest,a.points,a.roll,rig.rest[a.roll],
            frame,rot.orthonormalized(),deg_to_rad(twist_limit),dt,seeded)


func solve(arms: Array, state: PhysicsDirectSpaceState3D, rig: Pose, amount: float, dt: float, stage:=false) -> void:
    clock+=dt
    solver.begin(solid.zone,rig.root_frame,dt,amount,maximum_flexion,hinge_lag,collision_iterations)
    solid.space=state
    solid.link_query.collision_mask=67
    solid.ball_query.collision_mask=67
    solid.ray.collision_mask=67
    for a: Arm in arms:
        _limb(a,rig,amount,dt)
    var projection:=solver.projection_status()
    collision_projections+=int(projection.x)
    max_penetration=projection.y
    align_colliders(arms,stage)


func trim_colliders(arms:Array) -> void:
    var id:=0
    for a:Arm in arms:
        for i in a.lengths.size():
            var link:=capsules[id]
            id+=1
            if not a.missing:continue
            var fraction:=clampf(a.remaining_links-i,.0,1.)
            if fraction<.023:
                link.set_deferred("disabled",true)
            elif fraction<1.:
                var shape:=link.shape as CapsuleShape3D
                shape.height=shape.radius*2.+fraction*a.lengths[i]
        if a.missing:capsules[id].set_deferred("disabled",true)
        id+=1


func align_colliders(arms: Array,stage:=false) -> void:
    if capsules.is_empty():
        return
    var id := 0
    for a: Arm in arms:
        var center := a.points[-1]+a.orientation*a.reflex.bend*(a.fingers[2].neutral[0]-a.rest[-1])*.60
        id=solver.align(capsules,id,a.points,a.remaining_links,center,stage)
