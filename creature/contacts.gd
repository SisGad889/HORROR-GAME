extends Node
## Six asynchronous contact planners. A stance is immutable until released.
## Neither an animation phase nor the navigation position advances a wrist.

const Arm = preload("res://creature/limb.gd")
const Corner=preload("res://creature/corner_grip.gd")
const HandIntent = preload("res://creature/hand_intent.gd")
const UP := Vector3.UP
const WORLD := 3
const GROUND := WORLD|64

@export_group("Acquisition")
@export_range(.01,.5,.005) var search_delay := .076
@export_range(.05,.4,.005) var max_lift := .225
@export_range(.05,.6,.005) var transfer_seconds := .267
@export_range(.1,.6) var clearance := .205
@export_range(1,4,1) var concurrent_reaches := 3
@export_range(.1,.96,.01) var minimum_normal := .66
@export_group("Gait")
@export_range(.12,.95,.01) var haul_length := .625
@export_range(.12,.95,.01) var pad_length := .62
@export_range(.12,.95,.01) var hook_length := .59
@export_range(0.,1.,.01) var pipe_preference := .72
@export_range(.0,.5) var reach_prediction := .205

@export_group("Wall grips")
@export_range(.0,.45,.005) var low_brace_angle:=.248
@export_range(.3,4.,.05) var low_brace_recovery:=1.52
@export var hand_seed:=91946
var last_brace:=-5.
var wall_paws:=0
var roll:=.0
var ang_speed:=.0
@export_range(.01,.21,.001) var separation:=.113
@export_range(.02,.31,.001) var same_side_delay:=.192
@export_range(.0,.12,.001) var collar_glide:=.115
@export_range(.0,1.3,.01) var variety:=1.
var since_reach:=1.
var side_age:=Vector2.ONE
var settle_at:=-1.
var time:=.0
var arms: Array[Arm] = []
var ray := PhysicsRayQueryParameters3D.new()
var sweep := PhysicsShapeQueryParameters3D.new()
var passage:=PhysicsCastMotionResult3D.new()
var overlap:=PhysicsIntersectShapeResult3D.new()
var orb := SphereShape3D.new()
var space: PhysicsDirectSpaceState3D
var root := Transform3D.IDENTITY
var forward := Vector3.BACK
var lateral := Vector3.RIGHT
var velocity := Vector3.ZERO
var yaw_rate := .0
var squeeze := .0
var room := PackedFloat32Array([1.86,1.86])
var requested_speed := .0
var initialized := false
var valid_count := 0
var blocked := 0
var underpass:RefCounted
var center_offset := .0
var planted_haulers := 0
var failures := 0
var resettled := 0
var stopped := false
var brace:=false
var airborne:=false
var allow_cross_step:=false
var catch_hand:=-1
var catch_side:=.0
var catch_load:=.0
var catch_age:=.0
var pad_braces:=0
var corner_grabs:=0
var last_edge:=Vector3.INF
var last_wrap:=-5.
signal placed(index: int, point: Vector3, on_pipe: bool)
signal lost(index: int, point: Vector3)
signal released(index: int, point: Vector3)


var haste:=.0

func prepare(rig, location: Transform3D) -> void:
    overlap.max_intersections=1
    ray.collision_mask = WORLD
    sweep.collision_mask = WORLD
    sweep.shape = orb
    arms.clear()
    since_reach=1.
    side_age=Vector2.ONE
    time=.0
    settle_at=-1.
    catch_hand=-1
    catch_load=.0
    catch_side=.0
    catch_age=.0
    pad_braces=0
    wall_paws=0
    last_brace=-5.
    roll=.0
    ang_speed=.0
    corner_grabs=0
    last_edge=Vector3.INF
    last_wrap=-5.
    for i in 6:
        var arm := Arm.new(i,rig)
        if i>=2: arm.intent=HandIntent.new(hand_seed,i)
        arm.reflex=Arm.Reflex.new(hand_seed,i,arm.fingers.size())
        arm.reset(location)
        arms.append(arm)
    initialized = false
    squeeze = 0.


func _cast(a: Vector3,b: Vector3,mask: int = WORLD) -> Dictionary:
    ray.collision_mask = mask
    ray.from = a
    ray.to = b
    return space.intersect_ray(ray)


func _reach() -> float:
    return passage.safe_fraction if space.cast_motion_into(sweep,passage) else 1.


func _wall_distance(origin: Vector3,axis: Vector3) -> float:
    var h := _cast(origin,origin+axis*2.39,1)
    return 2.4 if h.is_empty() else origin.distance_to(h.position)


func measure(state: PhysicsDirectSpaceState3D, location: Transform3D, dt: float) -> void:
    space = state
    root = location
    forward = location.basis.z
    lateral = location.basis.x
    var raw := .0
    var difference := .0
    for i in 2:
        var axis := lateral*(i*2.-1.)
        var chest := _wall_distance(root.origin+UP*.75,axis)
        var near := _wall_distance(root.origin+UP*.58+forward*.87,axis)
        var ahead := _wall_distance(root.origin+UP*.58+forward*1.67,axis)
        room[i] = chest
        difference += (i*2.-1.)*minf(1.95,minf(chest,near))
        var local := 1.-smoothstep(.97,1.52,minf(chest,near))
        local = maxf(local,.89*(1.-smoothstep(.97,1.46,ahead)))
        raw = maxf(raw,local)
    center_offset = clampf(difference*.5,-.35,.35)
    squeeze = lerpf(squeeze, raw, 1.-exp(-dt*(9.6 if raw>squeeze else 5.2))) if initialized else raw


func sockets(torso: Transform3D) -> void:
    for arm in arms:
        var pivot := torso * arm.rest[0]
        var retract: float = [.238,.144,.174][arm.kind]
        pivot -= lateral*arm.side*retract*squeeze
        pivot.y += squeeze * [-.057,.032,.066][arm.kind]
        # Protract the lower scapula down the side of the chest when the
        # rib cage is flattened. Keep the metacarpals ahead of the jaw.
        pivot+=forward*squeeze*(.375 if arm.kind==Arm.Kind.HAUL else .04)
        if arm.intent:
            # Slide the clavicle towards an extended wrist before letting
            # go, especially when the trunk leans away from that wall.
            # The rib cage turns about the middle spine, not the floor.
            # Let the upper girdle counter-rotate when the body slumps.
            var counter:=UP-torso.basis.y
            pivot+=counter*(1.03 if arm.kind==Arm.Kind.HOOK else .884)
            if arm.lower_girdle>.0:
                pivot+=arm.lower_girdle*(arm.side*lateral*.178-UP*.219)
            var aim:=arm.wrist
            if arm.phase==Arm.Phase.SEARCH:
                aim+=lateral*arm.side*.425
            elif arm.phase==Arm.Phase.TRANSFER:
                aim=aim.lerp(arm.hold.wrist,.29)
            var delta:=aim-pivot
            var limit:=collar_glide
            if arm.hold and arm.hold.corner:
                var weight:=smoothstep(.0,.56,arm.age/arm.duration) if arm.phase==Arm.Phase.TRANSFER else 1.
                aim=aim.lerp(arm.hold.wrist,weight)
                delta=aim-pivot
                limit+=.127*weight
            var glide:=clampf(delta.length()-arm.reach*.876,.0,limit)
            pivot+=delta.normalized()*glide*(1.-squeeze*.869)
        if arm.shelf>.0:
            # The scapula rides the outside of the shoulder as the arm
            # comes across the face. The ventral fold cannot act as a pivot.
            var fly:=arm.shelf
            var cant:=smoothstep(.0,.382,arm.advance)
            pivot+=lateral*arm.side*fly*(.046+.142*cant)
            pivot.y+=fly*(.045+.059*cant)
            pivot+=forward*.087*fly*(1.-cant)
        arm.socket = pivot+forward*arm.advance+UP*arm.lift
        if underpass and underpass.amount>.0:arm.socket=underpass.shoulder(arm,arm.socket)


func _pose(arm: Arm, hit: Dictionary, facing: Vector3, origin: Vector3) -> Arm.Hold:
    var h := Arm.Hold.new()
    h.normal = hit.normal
    h.point = hit.position
    h.rid = hit.rid
    h.pipe = hit.collider.collision_layer & 2 != 0
    h.material = hit.collider.name
    if hit.collider.collision_layer&64:
        if hit.normal.y<.815 or hit.collider.linear_velocity.length()>2.08:return null
        h.deck=hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
        h.support_pose=h.deck.global_transform
    var side := arm.side
    var right := UP.cross(facing).normalized()
    var tangent := facing.slide(h.normal).normalized()
    var grip_basis := Basis(right,UP,facing)
    if h.pipe:
        h.pipe_axis = hit.collider.global_basis.y
        h.pipe_center = hit.collider.global_position
        var pipe_shape: CylinderShape3D = hit.collider.get_node("Shape").shape
        h.pipe_radius = pipe_shape.radius
    if arm.kind == Arm.Kind.HAUL:
        var f := tangent.rotated(h.normal,side*(.109-.089*squeeze))
        h.wrist = h.point+(h.normal*.322-f*.263)*arm.size
        h.basis = Basis(h.normal.cross(f),h.normal,f)
        # Include the outer metacarpal in the stance footprint. The two
        # lower hands have different spreads on the reconstructed mesh.
        var span:=(.545 if side>.0 else .509)*arm.size-squeeze*.163
        var check:=h.wrist-f*.047
        var outward:=h.basis.x*side
        var corner:=_cast(check,check+outward*span,WORLD)
        if corner and absf(corner.normal.y)<.37:
            var lateral_clearance: float=(corner.position-check).dot(outward)
            var shift:=outward*minf(span-lateral_clearance,.166)
            var foot:=_cast(h.point-shift+UP*.11,h.point-shift-UP*.11,GROUND)
            if not foot or foot.rid!=h.rid or foot.normal.dot(h.normal)<.99: return null
            h.wrist-=shift
            h.point=foot.position
        h.friction = .91 if absf(h.point.y)<.045 else .74
    elif arm.kind==Arm.Kind.PAD and h.normal.y>.865:
        h.brace_floor=true
        var f:=tangent.rotated(h.normal,side*.126)
        var ground:=Basis(h.normal.cross(f),h.normal,f)
        h.basis=ground*Basis(Vector3.RIGHT,PI*.5)*Basis(Vector3.UP,side*.238)
        h.wrist=h.point+h.normal*(.289 if side<.0 else .266)*arm.size
        h.friction=.738
    else:
        var wall_normal := h.normal.slide(UP).normalized()
        if wall_normal.length_squared()<.3:
            return null
        var axis := -wall_normal*side
        var around := axis.cross(UP)
        if around.dot(facing)<.18:
            return null
        var wall_frame := Basis(axis,UP,around)
        var lift: float
        var depth: float
        var across: float
        if arm.kind == Arm.Kind.PAD:
            # The hooked right web has a short opposed thumb on its front.
            var pad_yaw := lerpf(-1.08,-1.465,squeeze) if side < .0 else lerpf(1.235,1.581,squeeze)
            lift = .055
            depth = lerpf(.36 if side<.0 else .282,.219 if side<.0 else .252,squeeze)
            across = -.043 if side<.0 else -.226
            h.basis = wall_frame * Basis(UP,pad_yaw) * Basis(Vector3.BACK,-.08*side)
            h.friction = .88
        else:
            lift = .085 if h.pipe else .16
            depth = (.221 if h.pipe else (.292 if side<.0 else .272))
            across = .024
            h.basis = wall_frame*Basis(Vector3.BACK,-side*(.68 if h.pipe else .335))*Basis(UP,side*1.06)
            h.friction = 1.07 if h.pipe else .61
        h.wrist = h.point + (wall_normal*depth - UP*lift - around*across)*arm.size
        if h.pipe:
            h.wrist.y = h.pipe_center.y + (.082 if arm.kind==Arm.Kind.HOOK else -.112)
        var offset := h.wrist-arm.socket
        # The palm can be further away from the contact than the wrist
        # offset above, provided the digits can make up that distance.
        var budget := arm.reach*.994
        var extra := offset.length()-budget
        if extra > .0:
            var gain := maxf(.34,-offset.normalized().dot(wall_normal))
            h.wrist += wall_normal * minf((.027 if arm.id==3 else .076), extra/gain)
    return h


func _room_for_palm(arm:Arm,h:Arm.Hold) -> bool:
    # Reject a normal floor purchase when a tall object occupies the volume
    # swept by the knuckles. A low plank is still a usable support.
    if h.deck and not h.deck.shape is BoxShape3D:return true
    orb.radius=.137
    sweep.collision_mask=64
    sweep.motion=Vector3.ZERO
    var clear:=true
    for p:Vector3 in [Vector3(.328,-.009,-.058),Vector3(-.253,-.009,.289),Vector3(.223,-.018,.348),Vector3(.0,-.018,.082)]:
        p.x*=arm.side
        sweep.transform=Transform3D(Basis.IDENTITY,h.wrist+h.basis*p)
        if space.intersect_shape_into(sweep,overlap):
            clear=false
            break
    sweep.collision_mask=WORLD
    return clear


func _evaluate(arm: Arm, h: Arm.Hold, lead: float, projected: Vector3) -> float:
    if arm.kind!=Arm.Kind.HAUL and underpass and underpass.low_hands:
        if h.wrist.y>underpass.wrist_limit(arm):return -INF
    var path := h.wrist-arm.socket
    var future := h.wrist-projected
    var ratio := path.length()/arm.reach
    var end_ratio := future.length()/arm.reach
    var relaxed:=arm.intent!=null and (arm.phase==Arm.Phase.SEARCH or velocity.length()>1.61)
    if ratio>(1.32 if h.corner else 1.154) or end_ratio>(1.052 if relaxed else .994) or end_ratio<.231:
        return -INF
    if arm.kind == Arm.Kind.HAUL:
        if future.dot(forward)<.09 or not _room_for_palm(arm,h):
            return -INF
        # The rear spur is behind the sampled floor point. At an inside
        # corner the palm may fit while that particular knuckle cannot.
        # Leave room for the medial digit and its knuckle at mid-stance.
        var slack:=(h.wrist-root.origin).dot(lateral)*arm.side
        # A step at the mouth of a constriction needs its longer reach
        # before the rear of the body has begun to compress.
        if (h.wrist-root.origin).dot(forward)<.665+.535*(1.-smoothstep(.46,.954,slack)):
            return -INF
        var corner:=h.wrist+h.basis*Vector3(arm.side*(.375*arm.size-.081*squeeze),-.154,-.118)
        if _cast(h.wrist,corner):
            return -INF
        orb.radius=.103
        sweep.transform=Transform3D(Basis.IDENTITY,h.wrist)
        sweep.motion=h.basis*Vector3(arm.side*(.313-.068*squeeze),-.109,-.067)
        if _reach()<.999:
            return -INF
        if squeeze<.71:
            var spur:=h.wrist+h.basis*Vector3(arm.side*.498,-.208,-.139)
            if _cast(h.wrist,spur): return -INF
    if (h.wrist-root.origin).dot(lateral)*arm.side<.251:
        return -INF
    if arm.kind==Arm.Kind.HOOK and not h.pipe:
        # A high ray can hit plaster above a pipe while the palm would
        # straddle it. Test the volume from carpus to metacarpals.
        orb.radius=.119
        sweep.collision_mask=2
        sweep.transform=Transform3D(Basis.IDENTITY,h.wrist)
        sweep.motion=h.basis*arm.finger_base(arm.fingers[2])
        var denied:=_reach()<.999
        denied=denied or space.intersect_shape_into(sweep,overlap)
        sweep.collision_mask=WORLD
        if denied:return -INF
    if arm.kind==Arm.Kind.PAD:
        # On the curled hand a middle phalanx can be higher than its
        # fingertip. Test the arch and the thumb against nearby pipes.
        if arm.id==3:
            orb.radius=.133
            sweep.collision_mask=2
            sweep.transform=Transform3D(Basis.IDENTITY,h.wrist+UP*.357-h.normal*.056)
            sweep.motion=h.basis*Vector3(.354,.113,-.035)-h.normal*.108
            var overhead:=_reach()<.999 or space.intersect_shape_into(sweep,overlap)
            sweep.collision_mask=WORLD
            if overhead:return -INF
        # Keep the webbing clear of the large grounded elbow below it.
        if h.wrist.y<1.138 and h.wrist.distance_to(arms[arm.id-2].points[1])<.798:
            return -INF
    var best_gap := 1.6
    for other in arms:
        if other == arm or not other.hold:
            continue
        var gap := other.hold.point.distance_to(h.point)
        if gap<clearance+other.palm_size+arm.palm_size:
            return -INF
        best_gap = minf(best_gap,gap)
    # Account for the thickness of the path, not just a ray to the surface.
    orb.radius = .126 if arm.kind==0 else .059
    sweep.transform = Transform3D(Basis.IDENTITY,arm.socket)
    sweep.motion = path
    if _reach() < .986:
        return -INF
    var forward_error := absf((h.wrist-root.origin).dot(forward)-lead)
    var s := .22*best_gap - forward_error * 2.5 - absf(end_ratio-.83)*.72 + h.friction*.14
    if arm.kind==Arm.Kind.HOOK and h.pipe:
        s+=pipe_preference
    if arm.planted():
        s+=minf(.44,arm.wrist.distance_to(h.wrist))*.51
    return s


func foothold(origin:Vector3,depth:float,striking:=false) -> Dictionary:
    var high:=_cast(origin+UP*.481,origin-UP*depth,64)
    var hit:=high if high else _cast(origin,origin-UP*depth,WORLD)
    if not hit or not hit.collider.collision_layer&64:return hit
    var shape:CollisionShape3D=hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
    var rolling:bool=not shape.shape is BoxShape3D and not hit.collider.flattened()
    if rolling and not striking and (hit.normal.y<.92 or absf(shape.global_basis.y.y)>.2):return {}
    if not striking and (hit.position.y>(.638 if rolling else .356) or hit.collider.linear_velocity.length()>1.27 or hit.collider.angular_velocity.length()>2.21):
        return {}
    return hit


func brace_paw(arm:Arm,from_swing:=false) -> Arm.Hold:
    # The lower hand has a broad thenar pad on local -Y. Roll it a quarter
    # turn onto the actual plaster normal. The rear spur stays on the same
    # side of the palm as in the planted floor pose.
    if blocked&(1<<arm.id) or airborne or squeeze>.176 or arm.kind!=Arm.Kind.HAUL:return null
    # A blocked windup alone isn't a fall. The shoulder must already be
    # going over on this side and still need support when the palm arrives.
    var tilt:=roll*arm.side
    var falling:=ang_speed*arm.side
    if tilt<.179 or tilt+.126*falling<low_brace_angle or falling<-.21:return null
    if not from_swing and (brace or time-last_brace<low_brace_recovery):return null
    var next:=arms[1-arm.id]
    if not from_swing and (not next.grounded() or valid_count<3):return null
    var out:=lateral*arm.side
    var best:Arm.Hold
    var natural:=arm.socket-forward*arm.advance-UP*arm.lift
    var period:=.228 if from_swing else .293
    var future:=natural+velocity*period
    for i in 7:
        var y:float=[.883,.781,.939,.81,1.017,.734,.956][i]
        var z:float=[1.239,1.148,1.072,.97,1.336,.859,.818][i]
        if from_swing:y+=.114
        var root_point:=root.origin+forward*z+UP*y
        var wall:=_cast(root_point,root_point+out*2.293,1)
        if not wall or wall.normal.dot(-out)<.828 or absf(wall.normal.y)>.092:continue
        var h:=Arm.Hold.new()
        h.normal=wall.normal
        h.point=wall.position
        h.rid=wall.rid
        h.material=wall.collider.name
        h.brace_wall=true
        h.friction=.764
        var along:=forward.slide(h.normal).normalized().rotated(h.normal,arm.side*.149)
        h.basis=Basis(h.normal.cross(along),h.normal,along)
        h.wrist=h.point+(h.normal*.322-along*.263)*arm.size
        var span:=h.wrist.distance_to(future)
        if span>arm.reach*.956 or span<.484 or h.wrist.distance_to(natural)>arm.reach*1.25:continue
        var ok:=true
        for other in arms:
            if other==arm or not other.hold:continue
            if other.hold.wrist.distance_to(h.wrist)<.486:ok=false
        if not ok or not _room_for_palm(arm,h):continue
        # Each finger needs plaster to land on, even beside a corner or pipe.
        for finger in arm.fingers:
            var sample:=h.wrist+h.basis*finger.local_tip
            var patch:=_cast(sample+h.normal*.172,sample-h.normal*.157,WORLD)
            if not patch or patch.normal.dot(h.normal)<.987:
                ok=false
                break
        if not ok:continue
        h.score=-.114*i-absf(span-arm.reach*.753)-.18*h.wrist.distance_to(arm.wrist)
        if not best or h.score>best.score:best=h
    return best


func find_hold(arm: Arm, initial := false) -> Arm.Hold:
    if arm.missing:return null
    if blocked & (1<<arm.id):
        return null
    var a := arm.kind
    var sign_ := arm.side
    var transit := 0. if initial else reach_prediction
    var anticipated := clampf(yaw_rate*transit,-.32,.32)
    var f := forward.rotated(UP,anticipated)
    var right := UP.cross(f)
    var side := sign_*right
    var future := arm.socket+velocity*transit
    var drive := clampf(requested_speed/1.26,.0,1.)
    var z: float = [1.01,.514,.186][a]
    if a==Arm.Kind.HOOK and arm.side<0.: z+=.132
    if a==Arm.Kind.PAD and arm.side>0.: z-=.052
    z+=squeeze*[.501,.15,.235][a]
    if not initial:
        z+=drive*[.093+.206*(1.-squeeze),.204,.208][a]*(1.-squeeze*.64)
    if initial:
        z-=[.127,.295-.174*squeeze,.32,.052,.11,.375][arm.id]
    elif drive<.28:
        z-=[.19,.113,.072][a]
    if arm.intent and not initial:
        z+=variety*arm.intent.distance*(1.-squeeze*.69)
    var brace_now:=arm.id==catch_hand
    if brace_now:z+=.093*(1.-squeeze)
    if a==Arm.Kind.PAD and arms[arm.id-2].phase==Arm.Phase.SNATCH:
        # Keep the web behind the path of a rising forelimb. It can
        # keep carrying weight there until the outside elbow has passed.
        z=minf(z,.022)
    var best: Arm.Hold
    var height: float = [.0,1.248+.071*squeeze,2.035+.026*squeeze][a]
    if arm.intent and not initial: height+=arm.intent.height*variety*(1.-squeeze*.54)
    if brace_now and a!=Arm.Kind.HAUL:
        # Reach into the fall. A lower, nearer contact has a usable
        # moment arm even when the previous high purchase was lost.
        height=lerpf(height,1.226 if a==Arm.Kind.PAD else 1.917,.82)
    if a!=Arm.Kind.HAUL and underpass and underpass.low_hands:
        height=minf(height,underpass.wrist_limit(arm)-root.origin.y+(.102 if a==Arm.Kind.HOOK else .0))
    if a==Arm.Kind.PAD and not initial and not airborne and not brace and squeeze<.29 and drive>.223:
        var wrap:=Corner.detect(self,arm,clampf(arm.socket.y*.66+height*.34,1.262,1.493))
        if wrap and (time-last_wrap>2.6 or wrap.edge.distance_to(last_edge)>.85):
            var anticipated_socket:=future+UP.cross(arm.socket-root.origin)*yaw_rate*transit
            var glide:=(wrap.wrist-anticipated_socket).normalized()*(collar_glide+.071)
            var rank:=_evaluate(arm,wrap,z,anticipated_socket+glide)
            if rank>-INF:
                wrap.score=rank+1.23
                return wrap
    for k in (7 if a!=0 else 6):
        var stride: float = z+[0.,-.14,.065,-.33,.012,-.225,-.12][k]
        var base := root.origin + f*stride
        var hit: Dictionary
        if a==Arm.Kind.HAUL:
            var room_a := _wall_distance(base+UP*.43+f*.23,side)
            var room_b := _wall_distance(base+UP*.36+f*.715,side)
            var limit := minf(room_a,room_b)-.58*arm.size+squeeze*.194
            var lane := minf(1.211-.642*squeeze,limit)
            lane += [0.,-.024,.0,.0,-.122,-.157][k]
            var origin := base+side*clampf(lane,.401,1.231)+f*.263*arm.size+UP*.77
            hit=foothold(origin,1.14)
            if hit.is_empty() or hit.normal.y<minimum_normal:
                continue
        else:
            var lift: float = [0.,.0,-.112,.0,.122,-.096,.154][k]
            var along: float = (-.226 if sign_>.0 else -.043) if a==Arm.Kind.PAD else .024
            var origin := base+UP*(height+lift)+f*along
            hit=_cast(origin,origin+side*2.28)
            if a==Arm.Kind.HOOK and hit and not (hit.collider.collision_layer&2):
                # Search one hand-width under the ray. Recast toward the
                # axis to find a radially stable grip on a horizontal pipe.
                var base_ray:=origin-UP*.164
                var pipe:=_cast(base_ray,base_ray+side*2.28,2)
                if pipe and absf(pipe.collider.global_basis.y.y)<.2:
                    base_ray.y=pipe.collider.global_position.y+.024
                    var grip:=_cast(base_ray,base_ray+side*2.28)
                    if grip and grip.rid==pipe.rid:hit=grip
            if hit.is_empty() or hit.normal.dot(-side)<minimum_normal*.79:
                continue
        var h := _pose(arm,hit,f,root.origin)
        if not h:
            continue
        h.score = _evaluate(arm,h,z,future)-.026*k
        if h.deck:
            # Favour a supported step over the gap between adjacent slats.
            h.score+=.52+minf(.27,h.point.y*1.13)
        if h.score > -INF and (not best or h.score>best.score):
            best=h
    if not best and arm.intent:
        best=_edge_hold(arm,f,side,future,height,z)
    if not best and arm.kind==Arm.Kind.PAD and arm.lower_girdle>.23:
        best=_ground_brace(arm,f,side)
    return best


func _edge_hold(a: Arm,f:Vector3,side:Vector3,future:Vector3,y:float,z:float) -> Arm.Hold:
    # Search for a jamb or the returning wall from both sides of the
    # shoulder. At a bend a lateral ray from the centre misses both.
    var best:Arm.Hold
    var from:=a.socket.lerp(future,.52)
    from.y=lerpf(y,1.31 if a.kind==Arm.Kind.PAD else 1.984,.72)
    for k:float in [-.48,.46,-.183,.192,-.712,.796]:
        var path:=(side+f*k).normalized()
        var hit:=_cast(from,from+path*(a.reach+.454))
        if not hit or hit.normal.dot(-side)<.429:continue
        var h:=_pose(a,hit,f,root.origin)
        if not h:continue
        h.score=_evaluate(a,h,z,future)
        if h.score>-INF and (not best or h.score>best.score):best=h
    return best


func _ground_brace(a:Arm,f:Vector3,side:Vector3) -> Arm.Hold:
    # If there is no wall to take the weight, unfold the extra radial
    # hinge and use the ground outside the lower elbow. Test the web's
    # entire spread so that the pads cannot straddle a vertical edge.
    var other:=arms[a.id-2]
    var anchor:=a.socket+velocity*.11
    var ahead:=clampf(velocity.length()*.066,.017,.167)
    for lane:float in [1.525,1.458,1.411,1.579]:
        var p:=root.origin+side*lane+f*ahead
        var hit:=_cast(p+UP*.836,p-UP*.139,1)
        if not hit or hit.normal.y<.865:continue
        var h:=_pose(a,hit,f,root.origin)
        if not h or h.wrist.distance_to(anchor)>a.reach*.989:continue
        if h.wrist.distance_to(other.points[1])<.457:continue
        var predicted:=h.wrist-other.points[1]-velocity*.182
        if predicted.length()<.453:continue
        var clear:=true
        for d in a.fingers:
            var tip:=h.wrist+h.basis*d.local_tip
            var foot:=_cast(tip+UP*.321,tip-UP*.442,1)
            if not foot or foot.rid!=h.rid or foot.normal.y<.92 or _cast(h.wrist,tip+UP*.186):
                clear=false
                break
        if not clear:continue
        orb.radius=.091
        sweep.transform=Transform3D(Basis.IDENTITY,a.socket)
        sweep.motion=h.wrist-a.socket
        if _reach()>.999:return h
    return null


func _still_valid(arm: Arm) -> bool:
    if not arm.hold or blocked&(1<<arm.id):
        return false
    return _still_valid_at(arm.hold)


func _still_valid_at(h: Arm.Hold) -> bool:
    if h.corner:return Corner.valid(self,h)
    var retest := _cast(h.point+h.normal*.046,h.point-h.normal*.056,GROUND if h.deck else WORLD)
    if retest.is_empty() or retest.rid!=h.rid:
        return false
    return retest.normal.dot(h.normal)>.90 and retest.position.distance_squared_to(h.point)<.00014


func _carry(arm:Arm,dt:float) -> bool:
    var h:=arm.hold
    if not is_instance_valid(h.deck):return false
    var part:=h.deck.get_parent() as RigidBody3D
    if not part or part.get_rid()!=h.rid or h.deck.disabled:return false
    var frame:=h.deck.global_transform
    if frame==h.support_pose:return true
    var delta:=frame*h.support_pose.affine_inverse()
    var point:=delta*h.point
    var travel:=point.distance_to(h.point)
    var normal:=delta.basis*h.normal
    if travel>dt*1.41 or normal.y<.824 or part.angular_velocity.length()>3.01:return false
    h.carried+=travel
    if h.carried>.151:return false
    var rotation:=delta.basis.orthonormalized()
    var rigid:=Transform3D(rotation,point-rotation*h.point)
    # A crushing shell can rotate one support face around an almost
    # stationary point. The wrist has a lever arm, so test its speed too.
    if rotation.get_rotation_quaternion().get_angle()>dt*4.86 or h.wrist.distance_to(rigid*h.wrist)>dt*2.381:return false
    h.normal=rotation*h.normal
    h.point=point
    h.wrist=rigid*h.wrist
    h.basis=(rotation*h.basis).orthonormalized()
    if arm.planted():
        arm.wrist=h.wrist
        arm.last_lock=h.wrist
        arm.orientation=h.basis
        # The support frame carries the palmar arch and its locked claws.
        # The skin solver still responds to loose boards pressing between them.
        h.transport=rigid
    h.support_pose=frame
    return true


func recoil_hand(arm:Arm,seconds:float) -> void:
    _release(arm,false)
    arm.cooldown=maxf(arm.cooldown,seconds)
    arm.wrist=arm.points[-1]
    arm.reflex.fire_in=.0


func _release(arm: Arm, failed: bool) -> void:
    if arm.planted(): released.emit(arm.id,arm.hold.point)
    if failed and arm.hold:
        arm.losses+=1
        failures+=1
        lost.emit(arm.id,arm.hold.point)
    if arm.hold:
        arm.last_normal = arm.hold.normal
    if arm.intent: arm.intent.search()
    arm.hold=null
    arm.reflex.free_time=.0
    arm.age=0.
    arm.phase=Arm.Phase.SEARCH
    arm.cooldown=.04 if failed else .0
    for finger in arm.fingers:
        finger.locked=false


func _under_overhang(arm: Arm, h: Arm.Hold) -> void:
    # A rotating open hand reaches much higher than its wrist. Probe the
    # swept fan before lift-off so that the wrist can take a lower arc.
    for t: float in [.29,.5,.71]:
        var u:=smoothstep(.0,1.,t)
        var pulse:=sin(t*PI)
        var basis:=arm.source_basis.slerp(h.basis,u)
        var p:=arm.source.lerp(h.wrist,u)+arm.arc*pulse
        var drop:=.0
        for finger in arm.fingers:
            var tip:=p+basis*finger.local_tip
            tip.y=maxf(tip.y,p.y+.459)
            var origin:=Vector3(tip.x,p.y+.081,tip.z)
            var hit:=_cast(origin,tip+UP*.135)
            if hit and hit.normal.y<-.31:
                drop=maxf(drop,tip.y+.128-hit.position.y)
        arm.arc.y=maxf(-.201,arm.arc.y-maxf(.0,drop)/pulse)


func _launch(arm: Arm, h: Arm.Hold) -> void:
    if arm.planted(): released.emit(arm.id,arm.hold.point)
    arm.source = arm.wrist
    arm.source_basis = arm.orientation
    arm.old_root = root.origin
    var travel := arm.source.distance_to(h.wrist)
    var normal := arm.hold.normal if arm.hold else arm.last_normal
    arm.arc = (normal+h.normal).normalized()*minf(max_lift,travel*.37+.021)
    if arm.kind == Arm.Kind.HAUL:
        # Sweep the trailing claw along the whole proposed step. Taking a
        # shorter inside line keeps the spur from flipping around a corner.
        for t:float in [.19,.4,.64,.823]:
            var middle:=arm.source.lerp(h.wrist,t)
            for x:float in [-.262,.0,.32]:
                var fan:=middle+forward*.278+lateral*x
                var landing:=_cast(fan+UP*.71,fan-UP*.427,64)
                if landing and landing.normal.y>.34:
                    var crest:float=landing.position.y+.36
                    arm.arc.y=maxf(arm.arc.y,minf(.675,(crest-middle.y)/sin(PI*t)))
        var spur:=Vector3(arm.side*(.453-.161*squeeze),-.164,-.102)
        var start:=arm.source+arm.source_basis*spur
        var end:=h.wrist+h.basis*spur
        orb.radius=.052
        sweep.transform=Transform3D(Basis.IDENTITY,start)
        sweep.motion=end-start
        if sweep.motion.length_squared()>.001 and _reach()<.993:
            var inward:=-(arm.source_basis.x+h.basis.x).normalized()*arm.side
            arm.arc+=inward*minf(.324,travel*.42)
    else:
        var mix:=variety*(1.-.741*squeeze)
        arm.arc*=(.68-.45*squeeze)*lerpf(1.,arm.intent.arc.x,mix)
        arm.arc+=UP*(.033+arm.intent.arc.y*mix)
        since_reach=.0
        side_age[arm.id%2]=.0
        if arm.kind==Arm.Kind.HOOK:
            _under_overhang(arm,h)
            # Round the cylinder end cap from the room side. Retraction
            # precedes the rotation into a hold instead of scraping across
            # the rim as the fingertips change sides.
            if h.pipe and (not arm.hold or not arm.hold.pipe):
                arm.arc+=h.normal.slide(UP).normalized()*.173
            elif arm.hold and arm.hold.pipe and not h.pipe:
                arm.arc+=arm.hold.normal.slide(UP).normalized()*.144
        else:
            # A suction disc must pass underneath a protruding steam line.
            # Detect it before the finger tip can choose the far side.
            orb.radius=.263
            sweep.collision_mask=2
            sweep.motion=Vector3.ZERO
            for u: float in [.29,.55,.81]:
                var fan:=arm.source.lerp(h.wrist,u)-h.normal*.273+UP*.543
                sweep.transform=Transform3D(Basis.IDENTITY,fan)
                if space.intersect_shape_into(sweep,overlap):
                    arm.arc.y=minf(arm.arc.y,-.086)
                    break
            sweep.collision_mask=WORLD
    arm.duration = clampf(transfer_seconds*(.68+travel*.41)*[1.04,.87,.96][arm.kind],.153,.402)
    if arm.kind==Arm.Kind.HAUL:
        var pace:=smoothstep(.72,1.41,velocity.length())
        arm.duration*=1.-.199*maxf(pace,squeeze)
        # Faster swinging is limited by the distance the wrist must cover.
        if velocity.length()>1.68:
            var minimum:=minf(.258,.055+travel*.112)
            arm.duration=maxf(arm.duration*(1.-.215*smoothstep(1.68,2.38,velocity.length())),minimum)
        arm.arc=arm.arc*(1.-.718*squeeze)+forward*(.053+.066*squeeze)
        # When recovering from a long outside stance sweep the wrist
        # around the humerus, next to the floor, not through the socket.
        var behind:=(arm.source-root.origin).dot(forward)
        var room_now:=_wall_distance(arm.wrist,lateral*arm.side)
        var bypass:=1.-smoothstep(.091,.568,behind)
        var space_left:=clampf(room_now-.56,.0,.327)
        arm.arc+=lateral*arm.side*(bypass*space_left)
        arm.arc.y*=1.-.721*bypass
    else:
        var cut:=lerpf(1.,arm.intent.tempo,variety)
        var minimum:=minf(.321,.09+travel*.099)
        arm.duration=clampf(arm.duration*cut,minimum,.376)
        # Separate the arrivals too. End rates remain zero at a hold.
        if absf(time+arm.duration-settle_at)<.057:
            var gap:=settle_at+.061-time
            if gap<.338:arm.duration=gap
        settle_at=time+arm.duration
    if h.corner:
        # Clear the lip before turning the discs onto the second face.
        arm.arc=h.normal*.244+h.turn_normal*.179+UP*.093
        arm.duration=clampf(.176+travel*.107,.244,.335)
    elif arm.hold and arm.hold.corner:
        # Unhook the far pair on the exposed side of the return before
        # the hand turns to reach for another support.
        arm.arc+=arm.hold.normal*.153+arm.hold.turn_normal*.365
        arm.duration=maxf(arm.duration,.243)
    if h.brace_wall or (arm.hold and arm.hold.brace_wall):
        var n:=h.normal if h.brace_wall else arm.hold.normal
        # Clear the outer knuckles while rotating between the two planes.
        arm.arc=n*.178+UP*.194+forward*.07
        arm.duration=clampf(.161+travel*.104,.206,.307)
    if arm.id==catch_hand and catch_load>.0:
        arm.duration=maxf(arm.duration*(1.-.318*catch_load),minf(.267,.069+travel*.094))
        arm.arc*=.733
    if haste>.0:
        var precise:=h.corner or h.brace_wall or (arm.hold and (arm.hold.corner or arm.hold.brace_wall))
        var limit:=.157 if precise else .103
        var ideal:=arm.duration*(1.-(.164 if precise else .302)*haste)
        arm.duration=minf(arm.duration,maxf(ideal,limit+travel*.053))
    arm.phase=Arm.Phase.TRANSFER
    arm.age=0.
    arm.hold=h
    arm.stride=.0
    for finger in arm.fingers:
        finger.locked=false


func _plant(arm: Arm) -> void:
    arm.phase = Arm.Phase.SUPPORT
    arm.wrist = arm.hold.wrist
    arm.orientation = arm.hold.basis
    arm.age = 0.
    arm.placements += 1
    arm.last_lock = arm.wrist
    arm.old_root = root.origin
    arm.last_normal = arm.hold.normal
    if arm.hold.pipe:
        arm.pipe_grabs+=1
    if arm.hold.brace_wall:
        wall_paws+=1
        last_brace=time
    if arm.hold.brace_floor:
        pad_braces+=1
    elif arm.hold.corner:
        last_edge=arm.hold.edge
        last_wrap=time
        corner_grabs+=1
    if arm.folded:
        resettled+=1
    arm.folded=false
    if arm.intent: arm.intent.plan(arm.kind==Arm.Kind.HOOK,arm.hold.pipe)
    placed.emit(arm.id,arm.hold.point,arm.hold.pipe)


func reflexes(roll: float,rate: float,stress: float,gain: float,dt: float) -> void:
    var fall:=smoothstep(.043,.261,absf(roll)+.086*absf(rate))
    var drive:=clampf(.179+.758*fall+.438*stress,.0,1.17)
    for a in arms:
        var loose:=a.phase not in [Arm.Phase.SUPPORT,Arm.Phase.SNATCH] and gain>.0
        var strength:=gain*(1.-squeeze*.562)
        if a.phase==Arm.Phase.TRANSFER:
            var u:=clampf(a.age/maxf(.001,a.duration),.0,1.)
            strength*=(1.-smoothstep(.364,.884,u))*(.576 if a.kind!=Arm.Kind.HAUL else .241)
            if a.kind==Arm.Kind.HOOK:
                # The hook must thread a small gap around a pipe. Dampen
                # twist in the approach well before the claw seats.
                strength*=.29 if a.hold.pipe else .472
        elif a.phase==Arm.Phase.AIR:strength*=.746 if a.kind!=Arm.Kind.HAUL else .217
        elif a.kind==Arm.Kind.HAUL:strength*=.655
        if a.id==catch_hand:strength*=.66
        a.reflex.advance(a.side,drive,strength,loose,dt)
        if a.pain>.0:
            a.pain_age+=dt
            if a.pain_age>.43:a.pain=.0
            if a.phase==Arm.Phase.SEARCH:
                var t:=a.pain_age
                var flinch:=a.pain*smoothstep(.0,.069,t)*(1.-smoothstep(.133,.331,t))
                a.reflex.offset+=Vector3(-a.side*.041,.109,-.085)*flinch
                a.reflex.elbow+=Vector3(a.side*.176,.148,-.097)*flinch
                a.reflex.bend*=Basis(Vector3.RIGHT,(-.53+.071*sin(t*84.))*flinch)
                for k in a.reflex.fingers.size():
                    a.reflex.fingers[k]+=flinch*(.825+.138*sin(t*63.+1.81*k))


func _seek(arm: Arm,dt: float) -> void:
    arm.grip=move_toward(arm.grip,0.,dt*6.8)
    arm.folded=true
    var reach := arm.reach
    var side := lateral*arm.side
    var aim: Vector3 = [
        forward*.74+side*.11-UP*.235,
        forward*.56+side*.233+UP*.054,
        forward*.32+side*.253+UP*.385][arm.kind]
    if arm.intent:
        var offset:=arm.intent.hunting*variety
        aim+=side*offset.x+UP*offset.y+forward*offset.z
    if arm.id==catch_hand and arm.kind!=Arm.Kind.HAUL:
        var reach_out:=side*.736+forward*.354+UP*(.219 if arm.kind==Arm.Kind.HOOK else -.134)
        aim=aim.lerp(reach_out,smoothstep(.0,.178,catch_age)*catch_load)
    if arm.lower_girdle>.0:
        aim=aim.lerp(side*.577-UP*.62+forward*.094,arm.lower_girdle)
    if arm.pain>.0:
        var fold:=arm.pain*smoothstep(.0,.073,arm.pain_age)*(1.-smoothstep(.124,.337,arm.pain_age))
        var retreat:=side*.079+forward*.028+UP*(-.128 if arm.kind==Arm.Kind.HOOK else .219)
        aim=aim.lerp(retreat,fold*.85)
    var goal := arm.socket+aim*reach
    if arm.kind!=Arm.Kind.HAUL and underpass and underpass.low_hands:
        goal.y=minf(goal.y,underpass.wrist_limit(arm))
    var normal := -side
    var wall := _cast(arm.socket,goal+side*(arm.palm_size+.062))
    if wall:
        normal=wall.normal
        goal=wall.position+normal*(arm.palm_size+.06)
    var retract:=.18+.82*smoothstep(.0,.097,arm.age)
    arm.wrist=arm.wrist.lerp(goal,1.-exp(-dt*5.2*retract))
    var rot := root.basis*Basis(UP,-.48*arm.side)*Basis(Vector3.BACK,arm.side*.52)
    if arm.kind==0:rot=root.basis
    elif arm.kind==Arm.Kind.PAD:rot=root.basis*Basis(UP,-.983 if arm.side<0. else 1.164)
    else:rot=root.basis*Basis(Vector3.BACK,-.412*arm.side)*Basis(UP,.927*arm.side)
    arm.orientation=arm.orientation.slerp(rot,1.-exp(-dt*6.6*retract)).orthonormalized()
    if arm.cooldown<=.0:
        if arm.intent and not _available(arm,valid_count==0):
            return
        arm.cooldown=search_delay
        var fresh := find_hold(arm)
        if fresh: _launch(arm,fresh)
        elif arm.intent and arm.age>.223 and arm.intent.rng.randf()<.31:
            arm.intent.search()


func _swing(arm: Arm,dt: float) -> void:
    var t := clampf(arm.age/arm.duration,0.,1.)
    var u := t*t*(3.-2.*t)
    if arm.intent:
        u+=arm.intent.hesitation*variety*u*(1.-u)
    arm.grip=1.-sin(PI*t)
    var p := arm.source.lerp(arm.hold.wrist,u)+arm.arc*sin(t*PI)
    if arm.hold.corner:
        # Lead with the carpus on the far side of the lip while the web
        # is still folded. The return towards the wall then hooks the edge.
        var around:=smoothstep(.096,.69,t)*(1.-smoothstep(.69,1.,t))
        p+=arm.hold.turn_normal*.241*around
    orb.radius=.155 if arm.kind==0 else .081
    sweep.transform=Transform3D(Basis.IDENTITY,arm.wrist)
    sweep.motion=p-arm.wrist
    if sweep.motion.length_squared()>.000001:
        var safe := _reach()
        arm.wrist=arm.wrist.lerp(p,safe)
    arm.orientation=arm.source_basis.slerp(arm.hold.basis,u).orthonormalized()
    if arm.intent:
        var roll:=arm.intent.roll*variety*sin(PI*t)*sin(PI*t)*(1.-squeeze*.77)
        arm.orientation*=Basis(Vector3.BACK,roll)
    if arm.hold.brace_wall and t>.38 and roll*arm.side<.103 and ang_speed*arm.side<.0:
        var abort:=find_hold(arm)
        if abort:_launch(arm,abort)
        else:_release(arm,false)
        return
    if t>=1.:
        # A rolling drum can close the gap during transfer. If it has
        # deflected this hand, recover from the last solved wrist.
        if arm.kind==Arm.Kind.HAUL and not arm.hold.brace_wall and arm.points[-1].distance_to(arm.hold.wrist)>.118 and not _room_for_palm(arm,arm.hold):
            arm.wrist=arm.points[-1]
            _release(arm,true)
        elif not _still_valid(arm) or arm.wrist.distance_to(arm.hold.wrist)>.036 or arm.wrist.distance_to(arm.socket)>arm.reach*1.038:
            _release(arm,true)
        else:
            _plant(arm)


func _available(arm: Arm,urgent: bool) -> bool:
    # Contact failure may interrupt stance right away. Reaching for the next
    # patch requires a free path past the other hand on the same side.
    var pace:=clampf(1.48/maxf(.75,velocity.length()),.764,1.19)
    pace*=1.-.274*haste
    if urgent: pace*=.709
    if arm.id==catch_hand:pace*=.767
    if since_reach<separation*pace or side_age[arm.id%2]<same_side_delay*pace:
        return false
    return true


func update(dt: float, v: Vector3, rotation_rate: float, speed: float) -> void:
    time+=dt
    since_reach+=dt
    side_age+=Vector2.ONE*dt
    velocity=Vector3(v.x,0.,v.z)
    yaw_rate=rotation_rate
    if airborne:
        valid_count=0
        planted_haulers=0
        return
    requested_speed=speed
    var in_flight := 0
    var supporting := 0
    planted_haulers=0
    var priority := -INF
    var selected: Arm
    var initial := not initialized
    for arm in arms:
        arm.age+=dt
        if arm.missing:
            # Continue posing the surviving part of the chain without
            # inventing a purchase, velocity impulse or impact at its tip.
            if arm.hold:_release(arm,false)
            arm.wrist=arm.wrist.move_toward(arm.socket+(UP*-.64+forward*.268+lateral*arm.side*.137)*arm.reach,dt*4.77)
            arm.force=Vector3.ZERO
            arm.load=.0
            continue
        if arm.phase!=Arm.Phase.SNATCH:
            # Slide back along the ribs while the planted wrist bears weight.
            arm.advance=move_toward(arm.advance,.0,dt*2.186)
            arm.lift=move_toward(arm.lift,.0,dt*1.86)
        arm.shelf=move_toward(arm.shelf,1. if arm.phase==Arm.Phase.SNATCH else .0,dt*(8.18 if arm.phase==Arm.Phase.SNATCH else 4.26))
        arm.cooldown-=dt
        if arm.kind==Arm.Kind.PAD:
            var support:bool=arm.hold and arm.hold.brace_floor
            var outside:=room[arm.id%2]>2.015 and velocity.length()>.47 and absf(yaw_rate)>.11
            var wants:=outside and arm.phase==Arm.Phase.SEARCH and arm.age>.071
            arm.lower_girdle=move_toward(arm.lower_girdle,1. if support or wants else .0,dt*6.4)
        if initial:
            arm.hold=find_hold(arm,true)
            if arm.hold:
                _plant(arm)
                arm.grip=1.
        if arm.displaced!=Vector3.ZERO:
            if arm.planted():
                arm.wrist+=arm.displaced
                _release(arm,true)
            arm.displaced=Vector3.ZERO
        if arm.hold and arm.hold.deck and not _carry(arm,dt):
            _release(arm,true)
        if arm.planted():
            if not _still_valid(arm):
                _release(arm,true)
            elif arm.wrist.distance_to(arm.socket)>arm.reach*1.043:
                _release(arm,true)
        if arm.phase==Arm.Phase.SEARCH:
            _seek(arm,dt)
        elif arm.phase==Arm.Phase.TRANSFER:
            _swing(arm,dt)
        if arm.phase==Arm.Phase.TRANSFER: in_flight+=1
        if arm.planted():
            supporting+=1
            if arm.grounded(): planted_haulers+=1
            arm.grip=move_toward(arm.grip,1.,dt*9.5)
            arm.anchor_error=arm.wrist.distance_to(arm.last_lock)
            arm.stride = (root.origin-arm.old_root).dot(forward)
    valid_count=supporting
    initialized=true
    if initial or supporting<1:return
    # A side brace is brief even when grabbing the next floor stride fails.
    # Do not let a jump request count this hand as a second floor contact.
    for i in 2:
        var a:=arms[i]
        if not a.planted() or not a.hold.brace_wall:continue
        var passed:=(a.wrist-root.origin).dot(forward)<.193
        if a.age>.244 or (a.age>.115 and (passed or brace or roll*a.side<.087)):
            var ground:=find_hold(a)
            if ground:
                _launch(a,ground)
                valid_count-=1
            elif a.age>.357:
                _release(a,true)
                valid_count-=1
        return
    if supporting<2:return
    if absf(roll)>.0 and absf(roll)>.98*low_brace_angle and roll*ang_speed>-.056 and planted_haulers==2 and speed>.412 and absf(rotation_rate)<.81:
        var side_arm:=arms[0 if roll<.0 else 1]
        if side_arm.age>.129 and side_arm.cooldown<=.0:
            var catch:=brace_paw(side_arm)
            if catch:
                _launch(side_arm,catch)
                planted_haulers-=1
                valid_count-=1
                return
    for arm in arms:
        if not arm.planted() or arm.age<.083-.02*haste or arm.cooldown>0.:
            continue
        # Outside the bend the shoulder travels faster than the trunk.
        # Release before a locked hand gets trapped under the elbow.
        var hurry:=false
        if arm.kind==Arm.Kind.HAUL:
            var lane_speed:=velocity.dot(forward)-yaw_rate*arm.side*.973
            var lane_ahead:=(arm.wrist-root.origin).dot(forward)-lane_speed*.184
            hurry=lane_ahead<.317 and absf(yaw_rate)>.121 and squeeze<.29
            var loaded:=supporting>=3 and (allow_cross_step or velocity.length()>1.743 or hurry)
            if planted_haulers==1 and loaded:
                # The two wall hands may both be about to let go around
                # a bend. Keep one traction point until another can lock.
                var backup:=0
                for other in arms:
                    if not other.planted() or other==arm:continue
                    var soon:=other.socket+velocity*.114+UP.cross(other.socket-root.origin)*yaw_rate*.114
                    if soon.distance_to(other.wrist)<other.reach*.959:backup+=1
                loaded=backup>0
            if brace or (planted_haulers==1 and (not loaded or (arms[1-arm.id].hold and arms[1-arm.id].hold.brace_wall))):continue
        if arm.hold.corner and arm.age<.487 and arm.socket.distance_to(arm.wrist)<arm.reach*1.006:
            continue
        if arm.kind==Arm.Kind.PAD and arms[arm.id-2].phase==Arm.Phase.SNATCH:
            if arm.wrist.distance_to(arm.socket)<.928*arm.reach and (arm.wrist-root.origin).dot(forward)>-.483:
                continue
        if in_flight>=concurrent_reaches and not hurry:continue
        var back: float = [.334,-.16,-.317][arm.kind]
        if arm.kind==2 and arm.side<0: back+=.114
        var lane := (arm.wrist-root.origin).dot(forward)
        var max_step: float = [haul_length,pad_length*(1.-squeeze*.182),hook_length][arm.kind]
        max_step*=1.-.133*haste
        if arm.intent:
            max_step*=lerpf(1.,arm.intent.stride,variety)
            back+=.057*(1.-arm.intent.stride)-arm.intent.distance*.35*variety
        var progress := maxf(arm.stride/max_step,1.-(lane-back)/max_step)
        if arm.kind==Arm.Kind.HAUL: progress-=squeeze*.22
        var extension := arm.socket.distance_to(arm.wrist)/arm.reach
        var turning := absf(yaw_rate)*.22
        var oblique := 0.
        if arm.kind!=0:
            oblique=1.-absf(arm.hold.normal.dot(lateral))
        var next_socket := arm.socket+velocity*.146+UP.cross(arm.socket-root.origin)*yaw_rate*.146
        var forecast := next_socket.distance_to(arm.wrist)/arm.reach
        var emergency := arm.id==catch_hand and catch_age<.26 and arm.age>.126
        var urgent := (forecast>1.002 and forecast>extension) or emergency
        var need := progress+turning+.45*oblique+.068*minf(arm.age,1.0)
        if arm.kind==Arm.Kind.HAUL:
            var budget:=.723+.093*velocity.length()+.408*squeeze
            var predicted:=(arm.wrist-next_socket).dot(forward)
            need=maxf(need,1.01+2.06*(budget-lane)-.025*arm.side)
            if predicted<.38: need+=.666
            if predicted<.212: need+=1.228
            if hurry: need+=2.43
        if arm.intent:
            if not _available(arm,urgent) or (not urgent and arm.age<arm.intent.grasp_time*(1.-.289*haste)):
                continue
            arm.intent.effort+=dt*minf(1.,arm.force.length()/645.)
            need+=minf(.139,arm.intent.effort*.72)
            if not urgent:
                if not arms[arm.id+2 if arm.kind==Arm.Kind.PAD else arm.id-2].planted():
                    need-=.221
                need-=.81*arm.load
        if arm.side==catch_side and arm.id!=catch_hand and not urgent:
            need-=.39*catch_load
        if urgent:
            need+=1.69 if emergency else .65
        if speed<.06 and absf(yaw_rate)<.14:
            continue
        if need>1.-squeeze*.23 and need>priority:
            priority=need
            selected=arm
    if selected:
        var target := find_hold(selected)
        if target and target.wrist.distance_to(selected.wrist)>.164:
            _launch(selected,target)
            valid_count-=1
            if selected.kind==Arm.Kind.HAUL: planted_haulers-=1
        else:
            selected.cooldown=.068
