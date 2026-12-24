extends Node
## A planar force/torque balance on a Jolt swept, compound hull. The belly
## bears part of the vertical load. It produces drag, never propulsion.

const UP := Vector3.UP
const Pose = preload("res://creature/pose.gd")
const Arm = preload("res://creature/limb.gd")
const Contacts = preload("res://creature/contacts.gd")
@onready var equilibrium: Node=$"../Balance"
@onready var rush: Node=$"../BiteRush"
@onready var assault: Node=$"../Assault"
@onready var frenzy: Node=$"../Frenzy"

var pain:=Vector3.ZERO
var underpass:RefCounted

@export_group("Mass and limits")
@export_range(200.,1800.,5.) var mass := 865.
@export_range(.1,2.4,.01) var speed := 1.40
@export_range(.5,5.,.05) var acceleration := 3.42
@export_range(.01,.45,.005) var belly_drag := .137
@export_range(.0,.32,.001) var collapsed_drag := .304
@export_range(.1,3.,.05) var viscosity := .39
@export_range(1.,3.,.01) var stand_off := 2.082
@export_range(.2,2.5,.05) var max_yaw := 1.19
@export_group("Effort")
@export_range(.1,.95,.01) var hand_weight := .513
@export_range(.01,.6,.01) var pad_adhesion := .155
@export_range(.01,.7,.01) var pipe_grip := .188
@export_range(.05,.4,.01) var slide_work := .119
@export_range(.0,1.8,.01) var recruitment := .84
@export_group("Spine")
@export_range(.02,.42,.005) var bend_lag := .173
@export_range(.5,3.) var lean := 1.

var center := Vector3.ZERO
var physical_center := Vector3.INF
var balance := Vector3.ZERO
var motor_force := Vector3.ZERO
var external_reaction := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw_speed := .0
var requested_speed := .0
var steering := .0
var roll := .0
var pitch := .0
var heave := .0
var previous_velocity := Vector3.ZERO
var thrust := .0
var drag := .0
var turning_moment := .0
var collisions := 0
var spine_yaw := PackedFloat32Array()
var section_centers := PackedVector3Array()
var trunk := Transform3D.IDENTITY
var last_impulse := Vector3.ZERO
var fuel := PackedFloat32Array()
var contact_mass := .0
var support_fraction := .0
var jump_request:=Vector2.ZERO
var initial_vertical:=.0
var vertical_speed:=.0
var landing_speed:=.0
var in_flight:=false
var launch_impulse:=Vector3.ZERO
var floor_snap:=.0


func request_jump(kick: Vector2) -> void:
    jump_request=kick



func reset(body: CharacterBody3D) -> void:
    if in_flight:body.floor_snap_length=floor_snap
    in_flight=false
    jump_request=Vector2.ZERO
    vertical_speed=.0
    center=body.global_transform*Vector3(0.,.77,-.069)
    velocity=Vector3.ZERO
    body.velocity=Vector3.ZERO
    yaw_speed=0.
    roll=0.
    pitch=0.
    heave=0.
    trunk=body.global_transform
    spine_yaw.resize(7)
    section_centers.resize(7)
    spine_yaw.fill(body.rotation.y)
    fuel.resize(6)
    fuel.fill(.0)
    external_reaction=Vector3.ZERO


func plan(body: CharacterBody3D,desired: Vector3,distance: float,constriction: float,halt: bool) -> void:
    var f := body.global_basis.z
    steering=f.signed_angle_to(desired,UP) if desired.length_squared()>.1 else .0
    var alignment := clampf(1.-absf(steering)*.216,.0,1.)
    # A committed bite closes the remaining gap on the planted palms.
    # This is a traction demand, so loss of support still causes a miss.
    var committing:=maxf(rush.effort,body.behavior.tracking)
    distance+=.192*committing*alignment
    var halt_at:float=body.stop_distance if body.stop_distance>=.0 else stand_off
    requested_speed=speed*(1.-constriction*.41)*alignment*smoothstep(halt_at-.143,halt_at+.69,distance)
    if frenzy.enabled:
        requested_speed*=1.+frenzy.surge*frenzy.power
    var boost: float=maxf(assault.drive,rush.thrust)
    if rush.thrust<.0:requested_speed*=1.+rush.thrust
    if boost>.0:
        var scale:float=assault.rush_multiplier if assault.reaching else rush.charge_speed
        var braking:=smoothstep(stand_off-.041,stand_off+1.316,distance)
        if assault.reaching:
            braking=smoothstep(stand_off-.377,stand_off+.427,distance)
        var target_speed: float=speed*scale*alignment*braking
        requested_speed=lerpf(requested_speed,target_speed,boost)
    if body.rage.level>.0:
        var effort:float=body.rage.level
        var energy:float=body.rage.demand*(1.+constriction*.388*effort)
        # A burst draws on the same musculature as a sprint.
        energy=lerpf(energy,1.+.282*effort-.376*body.rage.trip,clampf(boost,.0,1.))
        requested_speed*=energy
    if assault.preload_fraction>.0: requested_speed*=1.-.85*assault.preload_fraction
    requested_speed*=body.hunt_pace
    if halt:
        requested_speed=0.
        steering=0.
        # Turn at the threshold using the same planted-palm force couple.
        if assault.door_search and body.look_at_memory.is_finite():
            var focus:Vector3=(body.look_at_memory-body.global_position).slide(UP)
            if focus.length_squared()>.01:steering=f.signed_angle_to(focus.normalized(),UP)


func _load(contacts: Contacts,dt: float) -> void:
    var normal := mass*9.81
    var distribution := .0
    var lift := .0
    var old := balance
    balance=Vector3.ZERO
    contact_mass=.0
    var lateral_pressure := .0
    var foot_count := 0
    for a in contacts.arms:
        if not a.planted():
            a.force=Vector3.ZERO
            a.load=move_toward(a.load,0.,dt*5.7)
            fuel[a.id]=0.
            continue
        var extension := a.wrist.distance_to(a.socket)/a.reach
        var effort := (.54+.46*smoothstep(.22,.91,extension))*(1.-.7*smoothstep(.98,1.055,extension))
        var ramp := smoothstep(.0,.121,a.age)
        var lever := (a.hold.point-center).slide(UP)
        var shift := clampf(1.-lever.dot(old-center)*.113,.62,1.26) if old.distance_to(center)<3. else 1.
        var raw := (.51+.49*ramp)*shift*effort
        if underpass:raw*=underpass.capacity[a.id]
        if a.hold.corner:
            var wrap:=absf(yaw_speed)*smoothstep(.0,.112,a.age)
            raw*=1.+.674*wrap
        if a.id==contacts.catch_hand:
            raw*=1.+contacts.catch_load*.951
        elif a.side==contacts.catch_side:
            raw*=1.+contacts.catch_load*.225
        if a.grounded():
            foot_count+=1
            distribution+=raw
        else:
            lateral_pressure+=raw
        fuel[a.id]=raw
    var fraction := hand_weight*(1.-.19*contacts.squeeze)
    if foot_count<=1:
        fraction*=.85 if foot_count==1 else 0.
    for a in contacts.arms:
        if not a.planted():
            continue
        var desired_load: float
        if a.grounded():
            desired_load=fraction*fuel[a.id]/maxf(distribution,.01)
        else:
            desired_load=fuel[a.id]*.217/maxf(1.34,lateral_pressure)
        a.load=lerpf(a.load,desired_load,1.-exp(-dt*17.))
        lift+=a.load
        balance+=a.hold.point*a.load
        contact_mass+=a.load*mass
        var pressure := normal*a.load
        if a.kind!=Arm.Kind.HAUL:
            var adhesion := pad_adhesion if a.kind==Arm.Kind.PAD else (pipe_grip if a.hold.pipe else slide_work)
            pressure+=normal*adhesion*fuel[a.id]
        fuel[a.id]=pressure*a.hold.friction
    support_fraction=clampf(lift,0.,.92)
    balance+=Vector3(center.x,0.,center.z)*(1.-support_fraction)


func integrate(body: CharacterBody3D,contacts: Contacts,dt: float) -> void:
    var f := body.global_basis.z
    var lateral := body.global_basis.x
    center=body.global_transform*Vector3(0.,.77,-.069)
    if physical_center.is_finite() and physical_center.distance_to(center)<1.:
        center=center.lerp(physical_center,.64)
    _load(contacts,dt)
    var v := velocity.slide(UP)
    var rate := clampf(steering*3.2,-max_yaw,max_yaw)
    var nudge := contacts.center_offset*1.72*minf(1.,requested_speed*2.)
    var list:float=equilibrium.drift()*minf(1.,requested_speed*1.27)
    var wish := f*requested_speed + lateral*(nudge+list)
    var acc := (wish-v)*4.67
    var ballast := (1.-support_fraction)*mass*9.81
    var viscous := viscosity*(1.+.42*contacts.squeeze)
    if body.rage.trip>.0:
        viscous+=body.rage.trip*.81
    var drag_coefficient := belly_drag*(1.+.52*contacts.squeeze)
    # With no arm taking the weight the whole ventral surface collapses
    # onto the floor. Keep the extra friction out of the flight phase.
    if contacts.valid_count==0 and not in_flight and body.is_on_floor():
        drag_coefficient+=collapsed_drag
    var resistance := -v.normalized()*ballast*drag_coefficient*smoothstep(.0,.29,v.length()) - v*mass*viscous
    drag=resistance.length()
    if in_flight:
        resistance=-v*mass*.073
        drag=resistance.length()
    var drive_gain:=maxf(.0,maxf(assault.drive,rush.thrust))
    var gain:=1.284 if assault.reaching else .538
    var force := acc.limit_length(acceleration*(1.+drive_gain*gain+.562*frenzy.fury))*mass - resistance*.85
    var inertia := mass*.706
    var torque := clampf((rate-yaw_speed)*6.8,-4.2,4.2)*inertia
    var total := .0
    var centroid := Vector3.ZERO
    for arm in contacts.arms:
        if arm.planted():
            total+=fuel[arm.id]
            centroid+=arm.hold.point*fuel[arm.id]
    centroid/=maxf(total,.001)
    var support_inertia := .0
    for arm in contacts.arms:
        if arm.planted():
            support_inertia+=fuel[arm.id]*(arm.hold.point-centroid).slide(UP).length_squared()
    motor_force=Vector3.ZERO
    turning_moment=.0
    thrust=.0
    var side := .0
    var pulling := .0
    var pickup := .0
    var drive := recruitment*smoothstep(.22,.91,requested_speed)*(1.-contacts.squeeze*.62)
    for arm in contacts.arms:
        if not arm.planted():
            continue
        var capacity := fuel[arm.id]
        if body.rage.trip>.0 and arm.side==body.rage.injured_side:
            capacity*=1.-.682*body.rage.trip
        var offset := (arm.hold.point-center).slide(UP)
        var lever := (arm.hold.point-centroid).slide(UP)
        var reach := (arm.wrist-arm.socket).normalized()
        var pull := clampf(reach.dot(f)*.29+.91,.66,1.18)
        var push := force * (capacity/maxf(.01,total))*pull
        # Weight falls onto the palm first. The shoulder protracts against
        # the ground, shortens under load, then runs out of pulling range.
        # Both quickness and strength follow the actual, fixed lever.
        if arm.grounded() and drive>.0:
            var length := (arm.wrist-arm.socket).dot(f)/arm.reach
            var activation := smoothstep(.015,.104,arm.age)
            var work := smoothstep(.343,.608,length)*activation
            var extra := (work-.472)*capacity*drive
            push+=f*maxf(-maxf(.0,push.dot(f)),extra)
            pickup+=arm.load*work
        # A force couple produces yaw. Using the weighted contact centroid
        # prevents steering from adding a net force with uneven support.
        push+=UP.cross(lever)*(clampf(torque,-inertia*3.,inertia*3.)*capacity/maxf(1.,support_inertia))
        if arm.hold.brace_wall:
            # The wall accepts a push only. Friction limits tangential work.
            var normal:=arm.hold.normal
            var compression:=capacity*clampf(.213+.64*absf(equilibrium.tilt),.193,.51)
            push=push.slide(normal).limit_length(compression*arm.hold.friction)+normal*compression
        elif arm.hold.corner:
            var around:=arm.hold.turn_normal
            var pull_over:=clampf(arm.side*rate,.0,1.12)*smoothstep(.0,.121,arm.age)
            var aim:=(-arm.hold.normal*.85+around*.53).normalized()
            push+=aim*(capacity*pull_over*.174)
        elif arm.kind!=Arm.Kind.HAUL:
            var n := arm.hold.normal
            var normal_limit := capacity*(.62 if arm.kind==Arm.Kind.PAD else .39)
            push=push.slide(n)+n*clampf(push.dot(n),-normal_limit,normal_limit)
        arm.force=push.slide(UP).limit_length(capacity)
        motor_force+=arm.force
        turning_moment+=offset.cross(arm.force).y
        side+=arm.side*arm.load
        pulling+=arm.load*reach.dot(f)
        thrust+=arm.force.length()
    if total>1.:
        # The grounded abdomen can react to off-centre pulling.
        turning_moment-=(centroid-center).slide(UP).cross(motor_force).y*.96
        if support_inertia<1.:
            # One planted hand and the distributed ventral contact form
            # a residual couple, bounded by the weaker of the two.
            var couple := minf(total*.47,ballast*.135)
            turning_moment+=clampf(torque,-couple,couple)
    var wall_drag := external_reaction.limit_length(mass*1.3).slide(UP)
    if requested_speed<=.005 or total<=1.:
        wall_drag=Vector3.ZERO
    launch_impulse=Vector3.ZERO
    if jump_request.y>.0 and contacts.planted_haulers==2 and body.is_on_floor():
        var support:=contacts.arms[0].load+contacts.arms[1].load
        for i in 2:
            var a:=contacts.arms[i]
            var normal:=a.hold.normal
            var tangency:=f.slide(normal).normalized()
            var horizontal:=minf(jump_request.x,jump_request.y*a.hold.friction)
            # A planted palm counters lateral drift on take-off. Keep the
            # combined tangential impulse inside its static friction cone.
            var shear:=tangency*horizontal-lateral*clampf(velocity.dot(lateral),-.48,.48)*.84
            shear=shear.slide(normal).limit_length(jump_request.y*a.hold.friction)
            var reaction:=(normal*jump_request.y+shear)*mass*a.load/maxf(.01,support)
            a.force+=reaction/dt
            launch_impulse+=reaction
        motor_force+=launch_impulse/dt
        initial_vertical=launch_impulse.y/mass
        vertical_speed=initial_vertical
        floor_snap=body.floor_snap_length
        body.floor_snap_length=.0
        in_flight=true
    jump_request=Vector2.ZERO
    var net_force := motor_force.slide(UP)+resistance+wall_drag
    previous_velocity=velocity
    velocity+=(net_force/mass)*dt
    var limit:float=speed*((1.46 if frenzy.enabled else 1.18)+1.104*frenzy.fury)
    limit=maxf(limit,requested_speed+.123)
    var cap:=speed*2.46 if in_flight else maxf(limit,previous_velocity.length())
    velocity=velocity.limit_length(cap)
    if requested_speed<.008 and velocity.length()<.018:
        velocity=Vector3.ZERO
    yaw_speed+=dt*(turning_moment/inertia-1.11*yaw_speed)
    yaw_speed=clampf(yaw_speed,-max_yaw,max_yaw)
    if absf(steering)<.005 and absf(yaw_speed)<.018:
        yaw_speed=0.
    body.rotate_y(yaw_speed*dt)
    if absf(body.global_basis.determinant()-1.)>.000004:body.orthonormalize()
    if in_flight:
        vertical_speed-=9.81*dt
    body.velocity=velocity+UP*(vertical_speed if in_flight else -.62)
    body.move_and_slide()
    if in_flight:
        if body.is_on_floor() and vertical_speed<.0:
            landing_speed=-vertical_speed
            # Ventral contact dissipates tangential momentum on impact.
            body.velocity=body.velocity.move_toward(Vector3.ZERO,landing_speed*belly_drag*1.47)
            in_flight=false
            vertical_speed=.0
            body.floor_snap_length=floor_snap
        else:
            vertical_speed=body.velocity.y
    velocity=body.velocity.slide(UP)
    last_impulse=(velocity-previous_velocity)/dt
    for k in body.get_slide_collision_count():
        var hit:=body.get_slide_collision(k)
        if absf(hit.get_normal().y)<.7:
            collisions+=1
    var spring := 1.-exp(-dt*7.6)
    roll=lerpf(roll,clampf(-side*.177-yaw_speed*.04,-.11,.11)*lean,spring)
    pitch=lerpf(pitch,clampf(.035*pulling + .019*last_impulse.dot(f),-.069,.085)*lean,spring)
    heave=lerpf(heave,(support_fraction-.55)*.155 + .052*(pulling-.224)+.091*drive*(pickup-.163),spring)
    var jerk:=_body_effort()
    trunk = body.global_transform * Transform3D(Basis(Vector3.RIGHT,pitch+jerk.y)*Basis(Vector3.BACK,roll+jerk.z),UP*(heave+.014+jerk.x))


func _body_effort() -> Vector3:
    var effort:Vector3=frenzy.muscles+assault.posture() if frenzy.enabled else Vector3.ZERO
    if equilibrium.enabled:
        effort.x-=minf(.079,absf(equilibrium.tilt)*.228)
        var shift:=smoothstep(.048,.236,absf(equilibrium.tilt))
        effort.z=clampf(effort.z*(1.-.77*shift)-roll*.53*shift-equilibrium.tilt,-.398,.398)
    if underpass:return underpass.effort(effort+pain)
    return effort+pain


func pose_spine(body: CharacterBody3D,pose: Pose,dt: float,breath: float) -> void:
    var jerk:=_body_effort()
    var p := body.global_position
    var yaw := body.rotation.y
    spine_yaw[4]=yaw
    for i in [3,2,1,0,5,6]:
        var previous: int=i+1 if i<4 else i-1
        var factor := 1.-exp(-dt/(bend_lag if i<4 else .064))
        var expected: float=spine_yaw[previous]
        if i>4:
            expected=yaw+yaw_speed*(i-4)*.068
        var angle:=lerp_angle(spine_yaw[i],expected,factor)
        spine_yaw[i]=yaw+clampf(wrapf(angle-yaw,-PI,PI),-.71,.71)
    section_centers[4]=p
    for i in [4,3,2,1,0,5,6]:
        var j:=pose.spine[i]
        var rest:=pose.rest[j]
        var previous: int=i+1 if i<4 else i-1
        var yaw_i:=spine_yaw[i]
        if i!=4:
            var along := Basis(UP,lerp_angle(spine_yaw[previous],yaw_i,.5)).z
            section_centers[i]=section_centers[previous]+along*(rest.z-pose.rest[pose.spine[previous]].z)
        var amount := 1.-absf(i-4)*.21
        var tilt:=pitch+jerk.y
        var rotation := Basis(UP,yaw_i) * Basis(Vector3.RIGHT,tilt*amount) * Basis(Vector3.BACK,(roll+jerk.z)*amount)
        var location := section_centers[i]+UP*(rest.y+.012+amount*(heave+jerk.x+breath*.017-tilt*rest.z))
        # Each section rolls around the low core inside the belly.
        if equilibrium.enabled:
            location+=Basis(UP,yaw_i).x*equilibrium.tilt*amount*(rest.y-.462)
        pose.set_frame(j,location,rotation)
