extends Node3D
## The wall is outside Corridor, whose static geometry feeds the immutable
## route graph. The skin solver measures failure, Jolt takes over each part.
const Masonry=preload("res://combat/props/masonry.gd")
const Block=Masonry.Block
const Furniture=preload("res://combat/props/workbench.gd")
const FORWARD:=Vector3.BACK
const UP:=Vector3.UP
const SIDE:=Vector3.RIGHT
const SHADE:=Color(.348,.293,.229,.0)
const WALL:=128
const RUBBLE:=256

signal fractured(point:Vector3,speed:float)
signal detached(piece:RigidBody3D,at:Vector3)
@onready var actor:CharacterBody3D=$"../Hunter"
@onready var player:CharacterBody3D=$"../Player"
@onready var debris:Node=$"../Debris"
@onready var events:Node=$"../Events"
@onready var particles:Node=$"../Trauma/Fragments"
@onready var powder:Node=$"../Ballistics".powder
@onready var spall:Node=$"../Ballistics".spall
var enabled_here:=false
var wall:=Masonry.new()
var furniture:=Furniture.new()
var rng:=RandomNumberGenerator.new()
var regions:Array[Rect2]=[]
var released:=0
var broken:=false
var impacts:=0
var shots:=0
var clouds:=0
var chips:=0
var landed:=0
var strike_point:=Vector3.INF
var strike_speed:=.0
var elapsed:=.0
var first_contact:=-1.
var fractured_at:=-1.
var last_floor_dust:=-1.
var last_clock:=-1.
var loose:Array[Block]=[]
var failing:Array[Block]=[]


func _ready() -> void:
    var args:=OS.get_cmdline_user_args()
    enabled_here=not args.has("--no-breach") and (not args.has("--test") or args.has("--breach"))
    if not enabled_here:
        set_physics_process(false)
        return
    process_physics_priority=2
    rng.seed=79619
    player.collision_mask|=WALL
    player.camera.get_node("Grip").sweep.ball_query.collision_mask|=WALL
    player.camera.get_node("Grip").sweep.ray.collision_mask|=WALL
    actor.behavior.sight.collision_mask|=WALL
    wall.build(self,actor.blood)
    furniture.build(debris)
    # Scan independent contact patches. A paw may arrive before the muzzle
    # or both regions may receive a blow during the very same solver step.
    regions=[Rect2(-1.472,.004,1.63,.736),Rect2(.158,.004,1.63,.736),
        Rect2(-.69,.74,1.38,1.43),Rect2(-1.472,.74,.782,1.784),
        Rect2(.69,.74,1.098,1.784),Rect2(-.69,2.17,1.38,.354)]


func _spray(p:Vector3,n:Vector3,power:float,count:int) -> void:
    for i in count:
        var idx:=rng.randi_range(0,8)
        var weight:=.003+.0029*pow(idx%3,2.)
        var side:=Vector3(rng.randfn(),rng.randfn(),rng.randfn()).slide(n)
        var v:Vector3=(side*.625+n*rng.randf_range(.45,1.2))*power+UP*.68
        var at:=p+n*(.019+.013*(idx%3))+side*.023
        at.y=maxf(.041,at.y)
        var part:RigidBody3D=particles._launch("Stone",at,v,weight,spall.geometry[idx],spall.masonry,spall.hulls[idx])
        part.angular_velocity=side*rng.randf_range(9.,22.)
        part.collision_mask|=RUBBLE
        chips+=1


func _dust(at:Vector3,n:Vector3,speed:float,size:float,count:int) -> void:
    powder.dust(at,n,speed,size,count,SHADE)
    clouds+=count


func _sound(label:String,at:Vector3,gain:float,pitch:float,gap:=.0) -> void:
    var delay:float=player.camera.global_position.distance_to(at)/343.
    events.after(delay,label,at,gain,pitch,gap)


func _cell(at:Vector3) -> Block:
    var p:=Vector2(at.x,at.y)
    for block in wall.blocks:
        if block.fixed:continue
        if Geometry2D.is_point_in_polygon(p,block.polygon):return block
    return null


func strike(body:Object,point:Vector3,normal:Vector3,direction:Vector3,energy:float) -> bool:
    if not enabled_here:return false
    var scale:=sqrt(maxf(.0,energy))
    var n:=normal.normalized()
    if n.length_squared()<.9:n=-direction.normalized()
    if body==furniture.paint_tin or body==furniture.tool_chest:
        body.apply_impulse(direction*scale*3.4,point-body.global_position)
        debris.noise.emit("rim",point,4.2*scale)
        spall.fracture(body,point,n,direction,energy,spall.Surface.METAL)
        return true
    if not body is Block or body.get_parent()!=self:return false
    var block:=body as Block
    shots+=1
    var blade:=energy<=.26
    var at:=point+n*.009
    _sound("plaster" if blade else "spall",at,-7. if blade else -2.,1.21 if blade else 1.)
    var before:int=spall.chips
    var mist:int=powder.clouds
    spall.fracture(block,point,n,direction,energy)
    chips+=spall.chips-before
    clouds+=powder.clouds-mist
    if not block.freeze:
        block.apply_impulse(direction*scale*3.67,(point-block.global_position).limit_length(.173))
    elif not block.fixed:
        # The impact mark is persistent. Repeated nearby blows can dislodge
        # a piece, leaving a real aperture and a free-standing edge.
        var density:=clampf(.161/block.area,.71,1.52)
        block.damage+=energy*(.147 if blade else .592)*density*(.46+.54*absf(n.dot(direction)))
        if block.damage>=block.toughness:
            _free_block(block,point,direction.normalized()*clampf(15.7*scale/block.mass,1.04,5.87))
            _drop_unsupported()
        elif block.drawn:
            block.drawn.material_override.set_shader_parameter("broken",clampf(block.damage*.57,.0,1.))
    return true


func _drop_unsupported() -> void:
    var connected:=PackedByteArray()
    connected.resize(wall.blocks.size())
    var stack:Array[Block]=[]
    for block in wall.blocks:
        if block.fixed or not block.freeze or not block.anchored:continue
        connected[block.id]=1
        stack.append(block)
    while not stack.is_empty():
        var block:Block=stack.pop_back()
        for id in block.links:
            var other:=wall.blocks[id]
            if not other.freeze or connected[id]:continue
            connected[id]=1
            stack.append(other)
    for block in wall.blocks:
        if block.freeze and not block.fixed and not connected[block.id]:
            _free_block(block,block.start,Vector3.DOWN*.16)


func _contact() -> void:
    var speed:float=actor.motor.velocity.z
    if speed<.24 or released>=Masonry.PIECES:return
    if absf(actor.global_position.z-Masonry.Z)>3.35:return
    for patch in regions:
        var c:=patch.get_center()
        var pose:=Transform3D(Basis.IDENTITY,Vector3(c.x,c.y,Masonry.Z))
        var ext:=Vector3(patch.size.x*.5,patch.size.y*.5,Masonry.HALF)
        var probe:PackedVector3Array=debris.contact.cloud.probe(pose,ext,false,FORWARD,SIDE,
            Vector3.ZERO,Vector3.ZERO,.012,null,false)
        if probe.size()<4 or probe[3].x<-.001 or probe[2].z<.16:continue
        var center:=c.y>.74
        var block:=_cell(probe[0])
        if center and block and not block.freeze:
            probe=_rim_contact(block)
            if probe.is_empty():continue
            block=_cell(probe[0])
        if not block or not block.freeze:continue
        var local_speed:=maxf(probe[2].z,probe[3].y*.5)
        var load:float=actor.motor.mass*(.176 if center else .032)
        var work:=.5*load*(speed*speed+.39*local_speed*local_speed)
        if work<5.7 and probe[3].x<.02:continue
        if first_contact<.0:first_contact=elapsed
        impacts+=1
        if center:
            _breach(block,probe[0],local_speed,speed)
            return
        _punch(block,probe[0],local_speed,work)


func _rim_contact(missing:Block) -> PackedVector3Array:
    # A bullet hole may fall at the centroid of two contacts. Confirm the
    # impact against material at the aperture before releasing the bonds.
    for id in missing.links:
        var cell:=wall.blocks[id]
        if not cell.freeze:continue
        var probe:PackedVector3Array=debris.contact.cloud.probe(cell.global_transform,cell.half_size,
            false,FORWARD,SIDE,Vector3.ZERO,Vector3.ZERO,.006,null,false)
        if probe.size()<4 or probe[3].x<-.001 or probe[2].z<.16:continue
        if Geometry2D.is_point_in_polygon(Vector2(probe[0].x,probe[0].y),cell.polygon):return probe
    return PackedVector3Array()


func _punch(block:Block,point:Vector3,speed:float,energy:float) -> void:
    var out:=clampf(speed*.81,1.29,5.26)
    _free_block(block,point,FORWARD*out+UP*.75)
    for id in block.links:
        var other:=wall.blocks[id]
        if not other.freeze:continue
        var delta:=other.start-point
        var stress:=energy*(1.-smoothstep(.14,.684,delta.length()))*.012
        other.damage+=stress
        if other.damage>other.toughness:
            _free_block(other,point,FORWARD*out*.72+delta.normalized()*.84+UP*.71)
    var at:=point+FORWARD*.157
    _dust(at,FORWARD,3.77,.694,7)
    _spray(at,FORWARD,3.3,6)
    _sound("plaster",at,.63,.87,.065)


func _breach(origin:Block,point:Vector3,local_speed:float,speed:float) -> void:
    broken=true
    fractured_at=elapsed
    strike_point=point
    strike_speed=local_speed
    # Propagate fracture across common edges. Each bond adds a travel
    # time based on its length, original strength and any prior shot damage.
    origin.release_at=elapsed
    var queue:Array[Block]=[origin]
    var wave:=clampf(12.1+speed*3.8+local_speed,14.,27.)
    while not queue.is_empty():
        var source:Block=queue.pop_front()
        for id in source.links:
            var next:=wall.blocks[id]
            if not next.freeze:continue
            var resistance:=maxf(.19,next.toughness-next.damage)
            var time:=source.release_at+next.start.distance_to(source.start)*resistance/wave
            if time>=next.release_at:continue
            next.release_at=time
            queue.append(next)
    # Share the available kinetic energy over the remaining mass instead
    # of assigning the crawler's entire momentum to each fragment.
    var impulse_energy:float=.5*actor.motor.mass*(speed*speed*.771+local_speed*local_speed*.043)
    var nominal:=.0
    for block in wall.blocks:
        if not block.freeze or block.fixed:continue
        var delta:=block.start-point
        var distance:=delta.length()
        var weight:=1.-smoothstep(.053,2.15,distance)
        var across:=delta.slide(FORWARD).normalized()
        var direction:=FORWARD*(.45+weight*.936)+across*(.167+weight*.146)
        direction.x+=rng.randf_range(-.274,.274)
        direction.y+=rng.randf_range(.018,.397)*(1.-smoothstep(1.71,2.34,block.start.y))
        var velocity:=direction*rng.randf_range(.77,1.27)*clampf(pow(8./block.mass,.274),.73,1.39)
        block.launch=velocity
        nominal+=.5*block.mass*velocity.length_squared()
        block.pivot=point
        if is_inf(block.release_at):block.release_at=elapsed+distance/wave
        failing.append(block)
    var multiplier:=clampf(sqrt(impulse_energy/maxf(.1,nominal)),.69,3.72)
    for block in failing:block.launch=(block.launch*multiplier).limit_length(7.81)
    var at:=point+FORWARD*.163
    _sound("breakwall",at,1.8,.85)
    _sound("dust",at,.4,.782)
    _spray(at,FORWARD,4.41,17)
    _dust(at,FORWARD,5.1,1.037,13)
    for k in 28:
        var focus:=Vector3(rng.randf_range(-1.29,1.46),rng.randf_range(.24,2.24),Masonry.Z+.14)
        var v:=Vector3(focus.x*.694,rng.randf_range(-.48,.93),rng.randf_range(2.9,7.84))
        var density:=lerpf(.52,1.,smoothstep(.15,.927,absf(focus.x)))
        powder.veil(focus,v,rng.randf_range(1.34,2.73),density*rng.randf_range(.534,.93),rng.randf_range(2.48,4.84),
            SHADE,-.151,2.18,rng.randf_range(.022,.251))
        clouds+=1
    player.ground_impact(point,clampf(.96+speed,.91,3.14))
    actor.frenzy.flinch(Vector3(-point.x*.36,.18,-.34)*minf(1.32,speed*.62))
    fractured.emit(point,local_speed)


func _free_block(block:Block,point:Vector3,velocity:Vector3) -> void:
    if not block.freeze:return
    block.shell.shape=block.released_shape
    block.collision_layer=RUBBLE
    block.collision_mask=1|2|4|8|16|64|WALL|RUBBLE
    block.freeze=false
    block.sleeping=false
    block.last_velocity=velocity
    var lever:=(point-block.global_position).limit_length(.029)
    block.linear_velocity=velocity
    block.apply_torque_impulse(lever.cross(velocity*block.mass))
    if block.drawn:block.drawn.material_override.set_shader_parameter("broken",1.)
    released+=1
    loose.append(block)
    detached.emit(block,point)


func _physics_process(dt:float) -> void:
    elapsed+=dt
    furniture.update(dt)
    var advancing:bool=actor.clock>last_clock and not actor.stop and actor.is_physics_processing()
    if not broken and advancing:_contact()
    last_clock=actor.clock
    for i in range(failing.size()-1,-1,-1):
        var block:=failing[i]
        if block.release_at>elapsed:continue
        failing.remove_at(i)
        if not block.freeze:continue
        _free_block(block,block.pivot,block.launch)
        if released%5==1:
            var at:=block.start+FORWARD*.081
            _dust(at,FORWARD,2.75,.571,3)
            _sound("plaster",at,-1.7,.899,.034)
    for block in loose:
        if advancing and not block.sleeping:_push_skin(block)
        var speed:=block.strike_speed
        if speed<.67:continue
        block.strike_speed=.0
        if block.strike_n.y>.68 and block.strike_at.y<.074 and not block.first_floor:
            block.first_floor=true
            landed+=1
            if speed>1.82 and elapsed-last_floor_dust>.058:
                last_floor_dust=elapsed
                _dust(block.strike_at,UP,1.69,.469,3)
                _sound("dust",block.strike_at,-4.3,.96,.126)
        debris.noise.emit("rock",block.strike_at,minf(5.1,speed*.94))


func _push_skin(block:Block) -> void:
    # Jolt sees the locomotion hull. Resolve the softer face projecting
    # beyond that hull using the actual posed surface and relative speed.
    var d:=block.global_position-actor.global_position
    if d.z<.0 or d.z>2.31 or absf(d.x)>1.24 or d.y<.34:return
    var probe:PackedVector3Array=debris.contact.cloud.probe(block.global_transform,
        block.half_size*Vector3(.874,.874,1.),false,FORWARD,SIDE,
        block.linear_velocity,block.angular_velocity,.018,null,false)
    if probe.size()<4 or probe[3].x<-.011:return
    var n:=probe[1]
    if n.z<-.16:return
    var offset:=(probe[0]-block.global_position).limit_length(.109)
    var axis:=(n+FORWARD*.372).normalized()
    var incident:=probe[2]-block.linear_velocity-block.angular_velocity.cross(offset)
    var speed:=minf(probe[3].y,incident.dot(axis))+clampf(probe[3].x,.0,.06)*12.
    if speed<.24:return
    var torque:=offset.cross(axis)
    var inverse_mass:=1./block.mass+torque.dot(block.get_inverse_inertia_tensor()*torque)
    var impulse:=minf(4.4,speed*1.04)/inverse_mass
    block.apply_impulse(axis*impulse,offset)
