extends Node
## Tetrahedral XPBD in world coordinates. Each particle supplies a skinning
## frame. The visual mesh never participates in the constraint iterations.
## V6 = dot(b-a, cross(c-a,d-a)); use its analytic derivatives at every solve.

const Arm = preload("res://creature/limb.gd")
const Pose = preload("res://creature/pose.gd")
const Query = preload("res://creature/solid_queries.gd")
const SkinContacts=preload("res://creature/skin_contacts.gd")
const UP := Vector3.UP
const PROP_LAYER := 1<<6
const MAX_SPEED := 9.
const CORE := 0
const SOLE := 1
const FOLD := 2
const BACK := 3
const ZYGOMA := 4
const CHEEK := 5

@export_group("Volumetric material")
@export_range(50.,1100.,5.) var tissue_mass := 512.
@export_range(0.,.00005,.0000001) var bulk_compliance := .00000021
@export_range(0.,.006,.000001) var shear_compliance := .00239
@export_range(.01,2.0,.01) var fascia := .724
@export_range(.01,2.0,.01) var malar_fascia := .741
@export_range(.035,.22,.005) var cheek_slack := .091
@export_range(.2,26.,.05) var damping := 5.61
@export_range(.0,4.,.05) var impact_response := 1.48
@export_range(0.,.35,.005) var contact_drag := .094
@export_range(0.,.075,.001) var tidal_expansion := .021
@export_range(.01,.19,.005) var arm_pressure := .122
@export_range(0.,1.4,.01) var hand_pressure := 1.
@export_range(.0,.0001,.0000001) var hand_compliance := .0000013
@export_range(.15,1.8,.01) var fold_tension := .736
@export_range(.2,26.,.05) var body_damping := 4.57
@export_group("Integration")
@export_range(1,8) var substeps := 3
@export_range(2,5) var passes := 2
@export_range(.01,.14,.001) var contact_margin := .058
@export_flags_3d_physics var obstacles := 7|PROP_LAYER
@export var enabled := true

var position := PackedVector3Array()
var before := PackedVector3Array()
var velocity := PackedVector3Array()
var anchor := PackedVector3Array()
var previous_anchor := PackedVector3Array()
var inverse_mass := PackedFloat32Array()
var radius := PackedFloat32Array()
var zone := PackedInt32Array()
var ventral:=PackedInt32Array()
var tissue_links := PackedInt32Array()
var tets := PackedInt32Array()
var edges := PackedInt32Array()
var rest_v := PackedFloat32Array()
var rest_length := PackedFloat32Array()
var gradients2 := PackedFloat32Array()
var attachment := PackedFloat32Array()
var normals := PackedVector3Array()
var bounds := PackedFloat32Array()
var secondary_normals := PackedVector3Array()
var secondary_bounds := PackedFloat32Array()
var lateral_radius := PackedFloat32Array()
var contacting := PackedInt32Array()
var _contact_share := PackedVector2Array()
var solid := Query.new()
var surface:=SkinContacts.new()
var lattice:=TissueLattice.new()

var total_volume := .0
var rest_volume := .0
var volume_ratio := 1.
var min_ratio := 1.
var max_ratio := 1.
var maximum_offset := .0
var contact_count := 0
var side_count := 0
var side_force := Vector3.ZERO
var center := Vector3.ZERO
var extension := .0
var width := .0
var max_cheek_lag := .0
var pressure := Vector3.ZERO
var compression := .0
var solver_usec := 0
var _ready_for_step := false
var _contact_flags := PackedByteArray()
var _direction := 1
var joint_planes:=PackedFloat32Array()
var pocket_depth:=PackedFloat32Array()
var squeezed:=PackedInt32Array()
var arm_inward:=Vector3.ZERO
var arm_contacts:=0
var forearm_contacts:=0
var peak_indent:=.0
var dent:=PackedFloat32Array()
var contact_lambda:=PackedFloat32Array()
var arm_planes:=PackedFloat32Array()
var arm_axis:=PackedVector3Array()
var compressed:=PackedInt32Array()
var gland_motion:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var gland_velocity:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])


func prepare(pose: Pose) -> void:
    tissue_links=pose.tissue
    tets=PackedInt32Array(Pose.SPEC.data.tets)
    var mass := PackedFloat32Array()
    mass.resize(tissue_links.size())
    solid.ball_query.collision_mask=obstacles
    for i in tissue_links.size():
        var role: int = ["core","sole","fold","back","zygoma","cheek"].find(Pose.SPEC.data.soft[i])
        zone.append(role)
        if role==SOLE:ventral.append(i)
        var extent: float=[.143,.077,.102,.076,.048,.036][role]
        if i in [3,9,16,22,29,35,42,48,55,61,68,74]:
            extent=.125
        if i in [40,50,53,63,66,76]:extent=.111
        var shell:=extent
        if i in [27,28,36,37,40,41,49,50]: shell=.151
        if i in [43,47,56,60,69,73]: shell=.104
        if i in [42,48,54,55,61,62,68,74]: shell=.203
        radius.append(extent*Pose.size)
        lateral_radius.append(shell*Pose.size)
        attachment.append([112.,44.,21.,29.,121.,28.][role])
        position.append(pose.rest[tissue_links[i]])
        velocity.append(Vector3.ZERO)
    var seen := {}
    for i in range(0,tets.size(),4):
        var a := position[tets[i]]
        var b := position[tets[i+1]]-a
        var c := position[tets[i+2]]-a
        var d := position[tets[i+3]]-a
        var v := b.dot(c.cross(d))
        assert(v>.000001)
        rest_v.append(v)
        rest_volume+=v/6.
        var gb := c.cross(d)
        var gc := d.cross(b)
        var gd := b.cross(c)
        gradients2.append(gb.length_squared()+gc.length_squared()+gd.length_squared()+(gb+gc+gd).length_squared())
        for j in 4:
            mass[tets[i+j]]+=v/24.
            for k in range(j+1,4):
                var u := mini(tets[i+j],tets[i+k])
                var w := maxi(tets[i+j],tets[i+k])
                var key := Vector2i(u,w)
                if seen.has(key): continue
                seen[key]=true
                edges.append(u)
                edges.append(w)
                rest_length.append(position[u].distance_to(position[w]))
    for i in position.size():
        inverse_mass.append(1./maxf(.14,mass[i]*tissue_mass/rest_volume))
    if not lattice.prepare(inverse_mass,attachment,zone,edges,rest_length,tets,rest_v,gradients2):
        push_error("Invalid tissue topology")
    if not lattice.bind_pose(tissue_links,pose.parents,pose.rest):
        push_error("Invalid tissue joint bindings")
        return
    if not lattice.bind_queries(solid.ball_query,solid.sphere,radius,lateral_radius):
        push_error("Invalid tissue contact volumes")
        return
    surface.bind(pose,inverse_mass,lattice)
    before.resize(position.size())
    contact_lambda.resize(position.size())
    arm_axis.resize(position.size())
    arm_planes.resize(position.size())
    dent.resize(position.size())
    normals.resize(position.size())
    bounds.resize(position.size())
    _contact_share.resize(position.size())
    secondary_normals.resize(position.size())
    secondary_bounds.resize(position.size())
    _contact_flags.resize(position.size())
    anchor=position.duplicate()
    reset()


func reset() -> void:
    gland_motion.fill(Vector3.ZERO)
    gland_velocity.fill(Vector3.ZERO)
    pocket_depth.resize(position.size())
    pocket_depth.fill(1.02)
    dent.fill(.0)
    _ready_for_step=false
    side_force=Vector3.ZERO
    velocity.fill(Vector3.ZERO)


func palm_impact(hand: int, basis: Basis, speed: float) -> void:
    if not enabled or not _ready_for_step or speed<.13:
        return
    # The shoulder stops first. Apply the landing impulse to the near fold,
    # then allow the volume and edge constraints to transmit it to the back.
    var side:=1. if hand==1 else -1.
    var outward:=basis.x*side
    var origin:=anchor[13*4+(4 if hand==1 else 8)]
    var impact:=(outward*.43-UP*.82+basis.z*.27)*impact_response*minf(1.48,speed)
    for i in position.size():
        if zone[i]==CORE or zone[i]==SOLE: continue
        var dist:=position[i].distance_squared_to(origin)
        if dist>2.36: continue
        var strength:=exp(-dist*1.67)
        velocity[i]+=impact*strength


func slam(root: Transform3D,speed: float) -> void:
    if not enabled or not _ready_for_step:return
    var local:=root.affine_inverse()
    for i in position.size():
        if zone[i]==CORE or zone[i]>=ZYGOMA:continue
        var p:=local*position[i]
        var side:=root.basis.x*signf(p.x)
        var kick:=(side*.612+UP*.351+root.basis.z*.244)*exp(-1.52*p.y)
        velocity[i]+=kick*minf(2.42,speed)*impact_response


func _project_spawn(pose: Pose) -> void:
    # A reset directly inside a constriction can place an outer node
    # beyond a thin wall. Sweep outward from the interior first.
    for i in position.size():
        if zone[i]==CORE or zone[i]>=ZYGOMA: continue
        var mid:=pose.joint(pose.parents[tissue_links[i]])
        var target:=position[i]
        mid.y=target.y
        if mid.distance_squared_to(target)<.09: continue
        var h:=solid.trace(mid,target)
        if h:
            position[i]=h.position+h.normal*lateral_radius[i]


func _collect_contacts() -> void:
    var hits:=lattice.contacts(solid.space,position,anchor,obstacles,PROP_LAYER,contact_margin)
    contacting=hits.contacting
    normals=hits.normals
    bounds=hits.bounds
    secondary_normals=hits.secondary_normals
    secondary_bounds=hits.secondary_bounds
    _contact_share=hits.share


# The soft upper folds must yield to the two metacarpals and elbows when
# wall space runs out. Their one-sided normals are medial even if the limb
# has already moved behind the old surface in the previous substep.
func _brachial_contacts(pose: Pose, arms: Array, squeeze: float, dt: float) -> void:
    squeezed.clear()
    arm_contacts=0
    if squeeze<.012:
        pocket_depth.fill(1.02)
        return
    var torso:=pose.root_frame
    arm_inward=torso.basis.x
    joint_planes.resize(position.size())
    for arm: Arm in [arms[2],arms[3]]:
        var side:=arm.side
        var outward:=arm_inward*side
        var j:=4 if side>.0 else 8
        var points:=arm.points
        for ring in range(2,7):
            var idx:=ring*13+j
            var point:=position[idx]
            var bound:=INF
            for k in range(1,points.size()):
                var delta:=points[k]-point
                var lateral:=delta.dot(outward)
                var d2:=delta.length_squared()-lateral*lateral
                var radius:=arm_pressure+arm.palm_size+.142
                if d2>=radius*radius: continue
                var cap:=sqrt(maxf(.0,radius*radius-d2))*.556
                bound=minf(bound,(points[k]-torso.origin).dot(outward)-cap)
            bound=minf(bound,1.02)
            var shell:=lerpf(1.02,maxf(.537,bound),smoothstep(.06,.746,squeeze))
            # Creep in the fold distributes a new pressure across time.
            var rate:=17. if shell<pocket_depth[idx] else 8.44
            var delta:=(shell-pocket_depth[idx])*(1.-exp(-dt*rate))
            pocket_depth[idx]+=clampf(delta,-dt*1.67,dt*1.47)
            joint_planes[idx]=torso.origin.dot(outward)+pocket_depth[idx]
            if point.dot(outward)+.037>=joint_planes[idx]:
                squeezed.append(idx)


func _underarms(pose:Pose,arms:Array,dt:float) -> void:
    # Each small gland rides just above the humerus. Check the lowest
    # lobe, and slide it towards the throat while under pressure.
    for i in 2:
        var a:Arm=arms[i]
        var bone:=pose.ids["Gland%d"%i]
        var frame:=pose.frames[bone]
        var lobe:=frame*(pose.rest[bone]+Vector3(-a.side*.026,-.126,.133))
        var nearest:=Geometry3D.get_closest_point_to_segment(lobe,a.points[0],a.points[1])
        var depth:=clampf(.516-lobe.distance_to(nearest),.0,.202)
        var inward:=-pose.root_frame.basis.x*a.side
        var n:=(inward*.752+UP*.799-pose.root_frame.basis.z*.091).normalized()
        var freq:=46. if depth>gland_motion[i].dot(n) else 21.
        var v:=gland_velocity[i]
        var accel:=(n*depth-gland_motion[i])*freq*freq
        v=(v+accel*dt)/(1.+1.28*freq*dt)
        gland_velocity[i]=v.limit_length(2.42)
        gland_motion[i]+=gland_velocity[i]*dt
        frame.origin+=gland_motion[i]
        pose.frames[bone]=frame


func _haul_contacts(pose: Pose,arms: Array,dt: float) -> void:
    compressed.clear()
    forearm_contacts=0
    peak_indent=.0
    if hand_pressure<=.0:
        dent.fill(.0)
        return
    for a: Arm in [arms[0],arms[1]]:
        var palm:=a.points[2]+a.orientation*Vector3(-a.side*.178,-.068,.076)
        var thumb: Arm.Finger=a.fingers[0]
        var fold:=lattice.forearm(position,anchor,pose.root_frame.basis,a.side,a.points,palm,
            thumb.last,a.phase==Arm.Phase.SNATCH,dt,hand_pressure,dent,arm_planes,arm_axis)
        if fold.is_empty():
            push_error("Invalid forearm geometry")
            return
        dent=fold.dent
        arm_planes=fold.planes
        arm_axis=fold.axes
        compressed.append_array(fold.pressed)


func _advance(dt:float,volumes:ArmKinematics) -> Dictionary:
    if not lattice.arms(compressed,arm_axis,arm_planes,squeezed,joint_planes,arm_inward):
        push_error("Invalid limb anchors")
        return {}
    var step:=lattice.integrate(position,velocity,previous_anchor,anchor,dt,substeps,passes,_direction,
        damping,body_damping,contact_drag,hand_compliance,MAX_SPEED,volumes)
    if step.is_empty():
        push_error("Invalid tissue integration step")
        return {}
    position=step.position
    velocity=step.velocity
    before=step.before
    _contact_flags=step.flags
    contact_lambda=step.lambda
    _direction=step.direction
    pressure=step.pressure
    arm_contacts=step.arm_contacts
    forearm_contacts=step.forearm_contacts
    peak_indent=step.peak_indent
    surface.finish(step.reacting)
    return step


func _publish(pose: Pose) -> void:
    var body:=lattice.publish(pose.frames,pose.root_frame.affine_inverse(),position,anchor,_contact_flags)
    center=body.center
    contact_count=body.contacts
    side_count=body.sides
    maximum_offset=body.offset
    max_cheek_lag=body.lag
    width=body.width
    extension=body.extension


func simulate(state: PhysicsDirectSpaceState3D,pose: Pose,breath: float,dt: float,arms: Array,squeeze: float,volumes:ArmKinematics=null) -> void:
    var start:=Time.get_ticks_usec()
    solid.space=state
    anchor=lattice.anchors(pose.frames,breath,tidal_expansion)
    if not _ready_for_step or not enabled:
        position=anchor.duplicate()
        previous_anchor=anchor
        if enabled: _project_spawn(pose)
        _ready_for_step=true
    pressure=Vector3.ZERO
    var result:Dictionary
    if enabled:
        _collect_contacts()
        surface.query(pose,solid,position,velocity,dt,.007)
        _brachial_contacts(pose,arms,squeeze,dt)
        _underarms(pose,arms,dt)
        _haul_contacts(pose,arms,dt)
        lattice.material(fascia,malar_fascia,cheek_slack,fold_tension,shear_compliance,bulk_compliance)
        result=_advance(dt,volumes)
    else:
        result=lattice.measure(position)
    if volumes and result.is_empty():volumes.publish()
    if result.is_empty():return
    total_volume=result.total_volume
    min_ratio=result.min_ratio
    max_ratio=result.max_ratio
    volume_ratio=total_volume/rest_volume
    _publish(pose)
    side_force=side_force.lerp(pressure/substeps,1.-exp(-dt*12.))
    previous_anchor=anchor
    solver_usec=Time.get_ticks_usec()-start
