extends Node
## Short FABRIK chains, solved per digit. A pipe is a finite Jolt cylinder.
## Stance tips are cached in world coordinates, including the contact normal.

const Arm = preload("res://creature/limb.gd")
const Pose = preload("res://creature/pose.gd")
const Query = preload("res://creature/solid_queries.gd")
const UP := Vector3.UP
const SHAFT_RADII := [.054,.047,.034]
const HOOK_RADII := [[.014,.016,.018,.028,.031],[.012,.017,.016,.018,.018]]
@export_range(2,12) var iterations := 5
@export_range(25.,136.,1.) var knuckle_limit := 94.
@export_range(.01,.18,.005) var tendon_curl := .089
@export_range(.001,.08,.001) var tremor := .013
@export_range(.0,.06,.001) var claw_clearance := .006
@export_range(.03,.25,.005) var release_time := .143
@export_range(.28,.65,.01) var approach_fraction := .535
@export_range(4.,38.,.5) var free_bend_speed := 13.5
var solid := Query.new()
var chains:=DigitChains.new()
var clock := .0
var bend_step := .0
var contacts := 0
var pipe_digits := 0
var worst_tip_error := .0
var finger_count := 0


func _pin(a: Arm, d: Arm.Finger, digit: int, origin: Vector3, end: Vector3, pad: float) -> void:
    var h:=a.hold
    var goal := end
    var normal := h.normal
    if h.corner:
        d.normal=h.planes[digit]
        d.goal=h.pads[digit]+d.normal*pad
        d.locked=true
        d.surface=d.goal.distance_squared_to(origin)<=(d.length+.004)*(d.length+.004)
        return
    if h.pipe:
        var axis := h.pipe_axis
        var center := h.pipe_center
        var near := (h.point-center).slide(axis).normalized()
        var along := (end-center).dot(axis)
        var lateral := UP.slide(near).normalized()
        var bend := (-.64 if digit==0 else .936+.161*digit)
        var radial := near*cos(bend)+lateral*sin(bend)
        # Keep some distance along the pipe on strongly folded outer claws.
        if digit==4:
            var transverse:=(center+radial*(h.pipe_radius+pad)-origin).slide(axis)
            var axial:=(end-origin).dot(axis)
            var low:=sqrt(maxf(.0,d.length*d.length*.494-transverse.length_squared()))
            if absf(axial)<low: along+=signf(axial)*(low-absf(axial))
        goal=center+axis*along+radial*(h.pipe_radius+pad)
        # Reproject the fingertips onto the actual cylinder, including caps.
        var hit := solid.trace(goal+radial*.112,goal-radial*.12)
        if hit and hit.rid==h.rid:
            normal=hit.normal
            goal=hit.position+normal*pad
        else:
            normal=radial
    else:
        var projected := end+h.normal*(h.point-end).dot(h.normal)
        # A board can end under the palm, leaving the forward claws on
        # lower planks. Test the finite face all the way down to the floor.
        var drop:=maxf(.157,projected.y+.082) if h.deck else .157
        var aim := solid.trace(projected+h.normal*.32,projected-h.normal*drop)
        if aim:
            normal=aim.normal
            goal=aim.position+normal*pad
        else:
            goal=projected+normal*pad
        # A fingertip whose plane projection is unreachable may still be
        # able to touch a closer point on that plane.
        var orthogonal := (goal-origin).dot(normal)
        var tangent := (goal-origin).slide(normal)
        var slack := sqrt(maxf(0.,d.length*d.length*.986-orthogonal*orthogonal))
        # Unfold the shorter rear pad along the surface. Its projection
        # alone may be closer than the achievable knuckle bend.
        if a.id==2 and digit==4 and not tangent.is_zero_approx():
            var low:=sqrt(maxf(.0,d.length*d.length*.748-orthogonal*orthogonal))
            tangent=tangent.normalized()*maxf(low,tangent.length())
        goal=origin+tangent.limit_length(slack)+normal*orthogonal
    # Measure extra room for a neighbouring wall at a floor claw.
    var ray_dir:=(goal-origin).normalized()
    var blocked := solid.trace(origin+normal*.018,goal+ray_dir*.027+normal*.014)
    if blocked and blocked.rid!=h.rid:
        var offset: float=maxf(.034,pad)-(goal-blocked.position).dot(blocked.normal)
        goal+=blocked.normal*maxf(0.,offset)
    if a.kind==Arm.Kind.HAUL:
        # Project onto both faces, preserving clearance above the floor.
        var push:=solid.sphere_push(goal+normal*.037,.047)
        goal+=push.slide(normal)
    if a.kind!=Arm.Kind.HAUL and not h.pipe:
        var err:=solid.sphere_push(goal,pad)
        if err.length_squared()>.000004:
            goal+=err
            normal=err.normalized()
    d.goal=goal
    d.normal=normal
    d.locked=true
    d.surface=goal.distance_to(origin)<=d.length+.006


func _record(a: Arm, f: Arm.Finger) -> void:
    if f.surface:
        var error:=f.goal.distance_to(f.tip)
        worst_tip_error=maxf(worst_tip_error,error)
        if error<.024:
            contacts+=1
            if a.hold.pipe:
                pipe_digits+=1


func _pinned(a: Arm, f: Arm.Finger, digit: int, p: Vector3, t: Basis, tip_radius: float, shaft_radius: float) -> PackedVector3Array:
    var web:=a.finger_base(f)
    var max_turn:=deg_to_rad(knuckle_limit)
    var clench:=a.clench if a.phase==Arm.Phase.SNATCH else .0
    var start:=p+t*web
    var end:=f.local_tip
    if a.kind==Arm.Kind.HAUL and a.arch>.0:
        var closure:=a.arch*smoothstep(.085,.35,absf(end.x))
        var folded:=end.x*closure
        end.x-=.429*folded
        end.z+=absf(folded)*.284
    var rest_tip:=p+t*end
    var inward:=-t.y if a.kind==0 else t.z
    _pin(a,f,digit,start,rest_tip,tip_radius)
    var aimed:=f.goal if f.surface else rest_tip+(f.goal-rest_tip).limit_length(.071)
    var goal:=start+(aimed-start).limit_length(f.length*.999)
    # Keep a natural knuckle bend while extending towards the measured goal.
    var count := iterations+6 if f.surface else iterations
    var mode:=DigitChains.FREE
    var support_point:=Vector3.ZERO
    var axis:=Vector3.ZERO
    var pipe_radius:=.0
    if a.hold:
        if a.hold.pipe:
            mode=DigitChains.PIPE
            support_point=a.hold.pipe_center
            axis=a.hold.pipe_axis
            pipe_radius=a.hold.pipe_radius
        elif a.hold.corner or f.normal.dot(a.hold.normal)<.9995:
            mode=DigitChains.EDGE
        else:
            mode=DigitChains.PLANE
            support_point=a.hold.point
            axis=a.hold.normal
    var chain:=chains.fit(Transform3D(t,p),a.rest[-1],start,goal,f.neutral,f.lengths,
            inward,.0,Vector3.ZERO,clench,.062 if digit>0 else -.062,count,max_turn,
            mode,support_point,axis,pipe_radius,shaft_radius,solid.space)
    if a.kind==Arm.Kind.PAD and f.normal.dot(a.hold.normal)<.99:
        # A disc can lie on the pipe above a wall grip. The knuckle limit
        # may have displaced it from the pin to the inside of the pipe.
        var correction:=solid.sphere_push(chain[-1],tip_radius)
        if correction.length_squared()>.000004:
            var last:=chain[-1]
            for attempt in 3:
                last=chains.sweep(solid.space,chain[-2],last,tip_radius+.002,f.lengths[-1])
            chain[-1]=last
            # A pad is free to land elsewhere on the obstacle. Recast the
            # point once, then retain it in world space throughout stance.
            var n:=correction.normalized()
            var hit:=solid.trace(last+n*.024,last-n*(tip_radius+.018))
            if hit:
                f.normal=hit.normal
                f.goal=hit.position+hit.normal*tip_radius
    if a.kind==Arm.Kind.HAUL:
        chain=chains.settle(solid.space,chain,f.lengths,shaft_radius,tip_radius,
                a.hold.normal,a.hold.point,a.hold.deck!=null,a.hold.brace_wall)
        if not a.hold.brace_wall and (a.hold.deck or f.goal.distance_to(chain[-1])>.024):
            # A displaced claw can land sideways on another real face.
            # Only latch when a new ray confirms contact at the final bend.
            var toe:=chain[-1]
            var hit:=solid.trace(toe+UP*.037,toe-UP*(tip_radius+.012))
            if hit and hit.normal.y>.67:
                var rest:Vector3=hit.position+hit.normal*tip_radius
                if rest.distance_to(toe)<.012 and (a.hold.deck or hit.collider.collision_layer&64 or absf(f.goal.y-toe.y)>.001):
                    f.normal=hit.normal
                    f.goal=rest
                    f.surface=true
            elif a.hold.deck:
                f.surface=false
    return chain


static func _local_chain(points: PackedVector3Array,t: Basis) -> PackedVector3Array:
    var result:=PackedVector3Array()
    for i in points.size()-1:
        result.append(t.transposed()*(points[i+1]-points[i]).normalized())
    return result


static func _terminal(f: Arm.Finger,chain: PackedVector3Array,t: Basis,pad: bool) -> Basis:
    return DigitChains.terminal(t,f.neutral[-1]-f.neutral[-2],chain[-1]-chain[-2],pad,f.pad_face,f.normal)


func _prepare(a: Arm,t: Basis,transferring: bool) -> void:
    var span:=minf(release_time,a.duration*.54) if transferring else release_time
    var release:=1.-smoothstep(.0,span,a.age)
    var catch:=smoothstep(1.-approach_fraction,1.,a.age/a.duration) if transferring else .0
    if transferring and a.hold.corner:
        catch=smoothstep(.328,.977,a.age/a.duration)
    var travel:=-1.
    if a.phase==Arm.Phase.SNATCH or a.phase==Arm.Phase.AIR or (transferring and (a.hold.corner or a.kind!=Arm.Kind.HOOK)):
        travel=bend_step/free_bend_speed*(11.41 if a.kind==Arm.Kind.PAD else 12.97)
    chains.prepare_hand(Transform3D(t,a.points[-1]),a.rest[-1],a.kind,a.id,a.arch,a.spread,a.clench,a.curl,
        a.phase==Arm.Phase.SNATCH,clock,tremor,tendon_curl,iterations,deg_to_rad(knuckle_limit),release,catch,bend_step,travel)


func _articulate(a: Arm,f: Arm.Finger,digit: int,rig: Pose,t: Basis,transferring: bool) -> void:
    var grasping:=a.planted() and not f.missing
    finger_count+=1
    # Bones are stored in world space. Keep the whole planted chain fixed.
    if grasping and f.locked:
        if a.hold.transport!=Transform3D.IDENTITY:
            var delta:=a.hold.transport
            for j in f.joints.size():
                f.last[j]=delta*f.last[j]
                rig.frames[f.joints[j]]=delta*rig.frames[f.joints[j]]
            f.tip=f.last[-1]
            f.goal=delta*f.goal
            f.normal=delta.basis*f.normal
            f.last_basis=(delta.basis*f.last_basis).orthonormalized()
            f.last_terminal=(delta.basis*f.last_terminal).orthonormalized()
        _record(a,f)
        return
    var p:=a.points[-1]
    var tip_radius := f.clearance if a.kind==Arm.Kind.PAD else claw_clearance
    var shaft_radius: float = SHAFT_RADII[a.kind]
    if a.id==1 and digit==0:tip_radius=.017
    if a.id==0 and digit==5: shaft_radius=.069
    if a.id==2 and digit==0: shaft_radius=.063
    if a.id==3 and (digit==1 or digit==2): shaft_radius=.075
    if a.id==3 and digit==0: shaft_radius=.068
    if a.id==4 and (digit==2 or digit==3): shaft_radius=.043
    if a.id==2 and digit==2: shaft_radius=.061
    if a.id==4 and digit==4 and a.hold and not a.hold.pipe: shaft_radius=.043
    if a.id==2 and digit==2: tip_radius+=.012
    if a.kind==Arm.Kind.HOOK:
        tip_radius=HOOK_RADII[a.id-4][digit]
        if a.id==4 and digit==0 and a.hold and not a.hold.pipe:
            tip_radius=.029
        if a.id==5 and digit==1 and a.hold and a.hold.pipe:
            tip_radius=.038

    if a.kind!=Arm.Kind.PAD:tip_radius*=a.size
    shaft_radius*=a.size
    if grasping:
        var chain:=_pinned(a,f,digit,p,t,tip_radius,shaft_radius)
        var end_pose:=_terminal(f,chain,t,a.kind==Arm.Kind.PAD and f.surface)
        if a.kind==Arm.Kind.PAD and not f.surface:
            chain[-1]=chains.pad_edge(solid.space,chain[-2],chain[-1],end_pose,f.hull,f.lengths[-1])
        f.last_terminal=end_pose.orthonormalized()
        chains.pose(rig.frames,f.joints,f.neutral,chain,t,f.last_terminal,-1.)
        f.last=chain
    else:
        if f.phase!=a.phase or a.age<=.00001:
            if f.phase!=-1:
                f.departure=_local_chain(f.last,f.last_basis)
                f.departure_terminal=f.last_basis.transposed()*f.last_terminal
            else:
                f.departure_terminal=Basis.IDENTITY
            if transferring:
                # The next grip is measured only on departure. Keep its local
                # directions as the wrist turns toward that support.
                var basis:=a.hold.basis
                var arrival:=_pinned(a,f,digit,a.hold.wrist,basis,tip_radius,shaft_radius)
                f.arrival=_local_chain(arrival,basis)
                f.arrival_terminal=basis.transposed()*_terminal(f,arrival,basis,a.kind==Arm.Kind.PAD and f.surface)
        f.locked=false
        f.surface=false
        if f.phase==Arm.Phase.SUPPORT:
            f.relaxed=PackedVector3Array()
        var state:=chains.move_finger(solid.space,rig.frames,digit,a.reflex.fingers[digit],
                f.joints,f.neutral,f.lengths,a.finger_base(f),f.local_tip,f.length,tip_radius,shaft_radius,
                f.hull,f.last,f.last_basis,f.last_terminal,f.relaxed,f.departure,f.departure_terminal,
                f.arrival,f.arrival_terminal,f.phase==-1,f.phase==a.phase)
        f.last=state[0]
        f.relaxed=state[1]
        f.last_terminal=state[2]
        if f.phase==-1:f.departure=state[3]
    f.phase=a.phase
    f.tip=f.last[-1]
    f.last_basis=t
    if grasping:_record(a,f)


func solve(arms: Array, state: PhysicsDirectSpaceState3D, rig: Pose, dt: float) -> void:
    clock+=dt
    bend_step=dt*free_bend_speed
    solid.space=state
    chains.bind_queries(solid.ray,solid.ball_query,solid.sphere)
    contacts=0
    pipe_digits=0
    finger_count=0
    worst_tip_error=0.
    const SURFACES:=1|2|64
    solid.ball_query.collision_mask=SURFACES
    solid.ray.collision_mask=SURFACES
    for a: Arm in arms:
        a.curl=lerpf(a.curl,1.-a.grip,1.-exp(-dt*17.))
        var t:=a.orientation*a.reflex.bend
        var transferring:=a.phase==Arm.Phase.TRANSFER and a.hold!=null
        _prepare(a,t,transferring)
        for d in a.fingers.size():
            var f:=a.fingers[d]
            _articulate(a,f,d,rig,t,transferring)
            if f.missing:
                f.locked=false
                f.surface=false
        if a.hold:
            a.hold.transport=Transform3D.IDENTITY
