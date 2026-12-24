extends Node
## A high overhead slap. Pick the side, lift against the shoulder stop,
## then drive the palm down to a surface measured by the contact planner.
const Arm=preload("res://creature/limb.gd")
const Feet=preload("res://creature/contacts.gd")
const UP:=Vector3.UP
@export_range(.0,1.,.01) var probability:=.894
@export_range(1.45,2.38,.01) var lift_height:=2.04
@export_range(.19,.62,.01) var windup:=.389
@export_range(21.,177.,1.) var downward_acceleration:=107.
@export_range(6.,19.,.1) var terminal_speed:=14.86
@export_range(.1,.55,.01) var shoulder_elevation:=.279
@export_range(.18,1.4,.01) var rebound:=.91
@onready var attack:Node=get_parent()
@onready var actor:CharacterBody3D=$"../.."
@onready var feet:Feet=$"../../Contacts"
@onready var motor:Node=$"../../Traction"
@onready var mood:Node=$"../../Frenzy"
var peak:=.0
var speed:=.0
var angle:=.0
var side_step:=.0
var lift:=.0
var strength:=.0
var target:Arm.Hold
var falls:=0
var impacts:=0
var falling:=false
var recoil:=.0
var hit_speed:=.0
var hit_position:=Vector3.ZERO
var hit_normal:=UP
var previous:=Vector3.ZERO
var reaction:=Vector2.ZERO
var velocity:=Vector2.ZERO
var approach_speed:=.0
var impact_arm:=-1
var collider:=SphereShape3D.new()
var sweep:=PhysicsShapeQueryParameters3D.new()
var near_hit:Dictionary={}
var near_motion:=Vector3.ZERO
var first:=1.
var blocked_slams:=0
var caught_side:=0
var pressing:RigidBody3D
var follow_start:=Vector3.ZERO
var follow_wrist:=Vector3.ZERO
var follow_basis:=Basis.IDENTITY
var follow_spread:=.0
signal slammed(index:int,point:Vector3,normal:Vector3,velocity:Vector3,body:RID)


func reset() -> void:
    target=null
    pressing=null
    falling=false
    lift=.0
    impacts=0
    falls=0
    caught_side=0
    recoil=.0
    hit_speed=.0
    impact_arm=-1
    reaction=Vector2.ZERO
    velocity=Vector2.ZERO


func begin(a:Arm,rng:RandomNumberGenerator) -> void:
    falls+=1
    target=null
    previous=a.points[-1]
    strength=rng.randf_range(.873,1.147)
    attack.duration=windup*rng.randf_range(.863,1.227)
    peak=lift_height*rng.randf_range(.913,1.063)
    angle=rng.randf_range(-.114,.144)
    side_step=rng.randf_range(-.094,.143)
    speed=.0
    approach_speed=.0
    lift=.0
    falling=false
    var ceiling:=feet._cast(a.socket+UP*.041+feet.forward*1.12,a.socket+UP*2.51+feet.forward*1.12)
    if ceiling and ceiling.normal.y<-.32:
        peak=minf(peak,ceiling.position.y-.484)
    attack.commit=sqrt(2.*maxf(.57,peak-.322)/(downward_acceleration*strength))


func tick(dt:float) -> void:
    recoil*=exp(-dt*12.7)
    velocity+=dt*(-193.*reaction-velocity*13.9)
    reaction+=velocity.limit_length(1.94)*dt


func _support(a:Arm,where:Vector3) -> Arm.Hold:
    var origin:=where
    origin.y=maxf(a.wrist.y+.141,feet.root.origin.y+.757)
    var hit:=feet.foothold(origin,3.48,true)
    if not hit or hit.normal.y<feet.minimum_normal:return null
    return feet._pose(a,hit,feet.forward,feet.root.origin)


func _finish(a:Arm,success:bool,wall:Arm.Hold=null) -> void:
    if wall:
        caught_side+=1
        a.clench=.0
        a.spread=.0
        feet._launch(a,wall)
    elif not success:
        attack._return_to_ground(a,true)
    else:
        a.clench=.0
        a.spread=.0
        a.lift=.0
        a.hold=target
        feet._plant(a)
        a.grip=1.
        feet.valid_count+=1
        feet.planted_haulers+=1
    feet.allow_cross_step=false
    attack.reaching=null
    attack.cutting=false
    attack.drive=.0
    attack.next_grab=attack.clock+attack.reach_interval*attack.random.randf_range(.771,1.296)
    lift=.0
    a.lift=.0
    target=null
    falling=false


func _cast_tip(at:Vector3,motion:Vector3,radius:float) -> void:
    if motion.length_squared()<.000002:return
    collider.radius=radius
    sweep.transform=Transform3D(Basis.IDENTITY,at)
    sweep.motion=motion
    var travel:=feet.space.cast_motion(sweep)
    if travel[0]>=first:return
    sweep.motion=Vector3.ZERO
    sweep.transform.origin=at+motion*travel[1]
    var hit:=feet.space.get_rest_info(sweep)
    if not hit or motion.dot(hit.normal)>-.002:return
    first=travel[0]
    near_motion=motion
    near_hit=hit


func _obstruction(a:Arm,before:Vector3,rotation:Basis,dt:float) -> bool:
    # The outer metacarpal can hit a barrel long before the palm reaches
    # its intended floor spot. Sweep the fan and use the earliest contact.
    if not actor.debris or not actor.debris.enabled_here:return false
    sweep.collision_mask=64
    sweep.shape=collider
    first=1.
    near_hit={}
    var delta:=a.wrist-before
    _cast_tip(before,delta,.184)
    for finger in a.fingers:
        if finger.missing:continue
        var base:=a.finger_base(finger)
        var sweep_root:=delta+a.orientation*base-rotation*base
        _cast_tip(before+rotation*base,sweep_root,.092)
        if finger.last.size()>=2:
            for j in range(1,finger.last.size()):
                var arm:=rotation.transposed()*(finger.last[j]-before)
                _cast_tip(finger.last[j],delta+a.orientation*arm-rotation*arm,.041 if j==finger.last.size()-1 else .059)
    if not near_hit:return false
    if target.deck and near_hit.rid==target.rid and target.wrist.distance_to(a.wrist)<.058:
        # A board can hold this stance. A yielding drum must take the
        # velocity of the first surface contact before wrist braking.
        if target.deck.shape is BoxShape3D:return false
    var normal:Vector3=near_hit.normal
    var force:=maxf(.0,-near_motion.dot(normal)/dt)
    if force<.8:return false
    a.wrist=before+delta*first
    a.orientation=rotation.slerp(a.orientation,first).orthonormalized()
    target.point=near_hit.point
    target.normal=normal
    target.rid=near_hit.rid
    blocked_slams+=1
    _land(a,near_motion/dt,false)
    return true


func _land(a:Arm,v:Vector3,purchase:=true) -> void:
    hit_speed=maxf(.0,-v.dot(target.normal))
    hit_position=target.point
    hit_normal=target.normal
    impact_arm=a.id
    impacts+=1
    var power:=clampf(hit_speed/12.,.224,1.212)
    var lateral:=a.side*power
    # Reaction at the locked wrist loads the arm and chest. No translation
    # or hit is applied if the downward sweep did not find a surface.
    velocity+=Vector2(-1.479,1.348)*power*rebound
    recoil=power
    mood.muscles_velocity+=Vector3(-.821,.52,-lateral*.591)*power
    mood.head_speed+=Vector3(1.786,-.71*a.side,-lateral)*power
    mood.neck_speed+=.79*power
    actor.balance.commit(a.side,.639*power*attack.imbalance)
    actor.player.ground_impact(hit_position,1.92*power)
    actor.tissue.palm_impact(a.id,feet.root.basis,hit_speed*.72)
    actor.saliva.ripple_at(hit_position,1.62*power)
    slammed.emit(a.id,hit_position,target.normal,v,target.rid)
    if actor.debris and actor.debris.registers.has(target.rid):
        var body:RigidBody3D=actor.debris.registers[target.rid]
        if body.crushing:
            pressing=body
            follow_start=target.point
            follow_wrist=a.wrist
            follow_basis=a.orientation
            follow_spread=a.spread
            attack.cutting=false
            falling=false
            return
    _finish(a,purchase)


func _follow(a:Arm,dt:float) -> void:
    # Continue through the load. Follow the struck sheet in material
    # coordinates until the drum has stopped yielding, then seek the floor.
    var lid:Vector3=pressing.to_global(pressing.shell.material(pressing.crushed_at))
    var movement:=lid-follow_start
    var contact:=follow_wrist+movement
    contact.y=maxf(.322*a.size,contact.y)
    var ratio:=smoothstep(.0,.646,-movement.y)
    a.spread=follow_spread*(1.-ratio)
    a.lift=lerpf(a.lift,.0,minf(dt*18.,1.))
    a.advance=move_toward(a.advance,.0,1.78*dt)
    a.wrist=a.wrist.move_toward(contact,dt*14.23)
    a.orientation=follow_basis.slerp(feet.root.basis,ratio*.853).orthonormalized()
    attack.drive=.846
    attack.reach_bias=a.side*.251*(1.-ratio)
    if not pressing.crushing:
        pressing=null
        _finish(a,false)


func update(a:Arm,dt:float,allowed:bool) -> void:
    if pressing:
        _follow(a,dt)
        return
    if not allowed or feet.blocked & (1<<a.id):
        _finish(a,false)
        return
    var frame:=feet.root
    var f:=feet.forward
    var x:=feet.lateral*a.side
    var t:float=a.age/attack.duration
    var up:=smoothstep(.0,.926,t)
    var location:Vector3=actor.player.global_position+actor.player.velocity*attack.lead_time
    var player:=frame.affine_inverse()*location
    var track:=clampf(player.x*a.side*.251,-.137,.144)
    var room:=feet.room[a.id]-.529
    # A pipe can be clear at shoulder height yet intersect the splayed
    # hand higher up. Find the first obstruction along the rising arc.
    var outside:=minf(room,1.227+angle*.243)
    var rail:=frame.origin+f*(1.17+angle)+x*(outside+.367)
    var edge:=feet._cast(rail+UP*.83,rail+UP*(lift_height+.526))
    if edge:outside-=.126
    var inside:=minf(room,clampf(1.184+track*.44+side_step*.548,1.103,1.26))
    var ground:=frame.origin+x*inside+f*1.941
    if not falling:
        attack.drive=smoothstep(.183,.864,t)
        attack.reach_bias=-.149*up*a.side
        attack.rake_twist=.144*a.side*up
        a.advance=.582*smoothstep(.021,.791,t)
        lift=up
        a.lift=lift*shoulder_elevation
        a.grip=.816
        a.spread=up
        var root_motion:=(frame.origin-a.old_root).limit_length(.94)
        var carry:=a.source+root_motion
        var height:=lerpf(carry.y,peak+frame.origin.y,up)
        var bow:=sin(PI*up)
        var side:=lerpf((carry-frame.origin).dot(x),outside,up)+(.019 if edge else .074)*bow
        var reach:=lerpf((carry-frame.origin).dot(f),1.162+angle,up)+.393*bow
        var aim:=frame.origin+x*minf(side,room)+f*reach
        aim.y=height
        var wrist:=frame.basis*Basis(UP,-.173*a.side)*Basis(Vector3.RIGHT,-.554+.04*angle)*Basis(Vector3.BACK,-a.side*.147)
        var clearance:float=attack._drag_paw(a,aim,a.source_basis.slerp(wrist,up),dt)
        if clearance<.32 and up>.32:
            var catch:=feet.brace_paw(a,true)
            if catch:
                _finish(a,false,catch)
                return
        if t>=1.:
            falling=true
            attack.cutting=true
            attack.swipes+=1
            attack.stretched.emit(a.id,attack.style)
            mood.muscles_velocity.y+=.746
            previous=a.points[-1]
            peak=a.points[-1].y
        return
    var from:=a.points[-1]
    # The target can move under the descending hand. Keep measuring the
    # contact patch and closing speed until actual purchase.
    target=_support(a,ground)
    if not target or a.age>attack.duration+.534:
        _finish(a,false)
        return
    var floor_y:=target.wrist.y
    speed=minf(terminal_speed,speed+downward_acceleration*strength*dt)
    var y:=maxf(floor_y,from.y-speed*dt)
    var down:=1.-clampf((y-floor_y)/maxf(.1,peak-floor_y),.0,1.)
    var close:=smoothstep(.0,1.,down)
    lift=1.-close
    a.lift=lift*shoulder_elevation
    a.advance=lerpf(.582,.638,close)
    attack.rake_twist=a.side*(.144-.261*close)
    attack.reach_bias=a.side*(-.149+.409*close)
    attack.drive=1.
    var high:=frame.origin+f*(1.162+angle)+x*outside
    var aim:=high.lerp(target.wrist,smoothstep(.0,.836,down))
    aim+=f*.092*sin(down*PI)
    aim.y=y
    var pitch:=lerpf(-.554,.065,smoothstep(-.076,.64,down))
    var sweep:=frame.basis*Basis(UP,-a.side*.172)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,-a.side*.147)
    a.spread=1.-smoothstep(.116,.923,down)
    a.grip=lerpf(.873,1.,close)
    var wrist:=sweep.slerp(target.basis,smoothstep(.172,.826,down)).orthonormalized()
    var before:=a.wrist
    var rotation:=a.orientation
    attack._drag_paw(a,aim,wrist,dt,terminal_speed*1.319)
    if _obstruction(a,before,rotation,dt):return
    var actual:=(a.wrist-from)/dt
    # The final displacement is clipped to the floor. Measure the closing
    # velocity just before that constraint, including a partial last tick.
    var incoming:=approach_speed
    approach_speed=maxf(approach_speed*.834,-actual.dot(target.normal))
    previous=from
    # The rim yields under the palm, so start compression at the first
    # touch. The screed stops the fingers and needs the full closing arc.
    var drum:=target.deck and not target.deck.shape is BoxShape3D
    var closing:=12.91 if drum else 7.96
    if down>=.999 and a.wrist.distance_to(target.wrist)<.057 and from.distance_to(target.wrist)<closing*dt and feet._still_valid_at(target):
        _land(a,actual.slide(target.normal)-target.normal*maxf(incoming,approach_speed))
