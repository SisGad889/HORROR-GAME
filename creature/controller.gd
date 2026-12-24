extends CharacterBody3D

const Rig = preload("res://creature/pose.gd")
@export_node_path("CharacterBody3D") var player_path := NodePath("../Player")
@export var stop := false
@onready var debris:Node=get_node_or_null("../Debris")
@onready var player: CharacterBody3D = get_node(player_path)
@onready var route := $Route
@onready var contacts := $Contacts
@onready var balance := $Balance
@onready var motor := $Traction
@onready var tissue := $Tissue
@onready var saliva := $Saliva
@onready var behavior := $Behavior
@onready var frenzy := $Frenzy
@onready var blood := $Blood
@onready var assault := $Assault
@onready var layers := $Coordination
@onready var rush := $BiteRush
@onready var ik := $LimbIK
@onready var grasp := $Grasp
@onready var skeleton: Skeleton3D = $Crawler/Skeleton3D
var injuries:=preload("res://creature/injuries.gd").new()
var collapse:RefCounted
var rage:=preload("res://creature/rage.gd").new()
var passive:=false
var hunt_pace:=1.
var stop_distance:=-1.
var look_at_memory:=Vector3.INF
var dead:=false
var can_see_target:=true
var response:RefCounted
var clearance:RefCounted
var pose: Rig
var zone:=MotionQueries.new()
var clock := .0
var goal_override := Vector3.INF


func _ready() -> void:
    pose=Rig.new(skeleton)
    ik.solid.zone=zone
    grasp.solid.zone=zone
    grasp.chains.bind_motion(zone)
    tissue.lattice.bind_motion(zone)
    saliva.filaments.bind_motion(zone)
    tissue.prepare(pose)
    contacts.placed.connect(_palm_impact)
    assault.landed.connect(player.ground_impact)
    rage.setup(self)
    reset_at(global_transform)
    ik.prepare(contacts.arms)


func reset_at(where: Transform3D) -> void:
    if debris:debris.contact.unload()
    global_transform=where
    reset_physics_interpolation()
    motor.reset(self)
    rage.reset()
    dead=false
    passive=false
    hunt_pace=1.
    stop_distance=-1.
    look_at_memory=Vector3.INF
    can_see_target=true
    motor.physical_center=Vector3.INF
    tissue.reset()
    behavior.reset()
    frenzy.reset()
    blood.reset()
    saliva.reset(pose)
    contacts.prepare(pose,where)
    if clearance:clearance.reset()
    assault.reset()
    balance.reset()
    rush.reset()
    layers.reset()
    ik.align_colliders(contacts.arms)
    route.timer=0.
    route.direction=where.basis.z
    pose.local_pose.reset()
    pose.root_frame=where
    for i in pose.frames.size(): pose.frames[i]=where
    clock=0.


func die(axis:Vector3,magnum:bool) -> void:
    if dead:return
    dead=true
    passive=false
    stop=true
    can_see_target=false
    behavior.visible_player=false
    frenzy.spit_enabled=false
    rage.armed=false
    collapse=preload("res://creature/collapse.gd").new()
    collapse.begin(self,axis,magnum)


func target_position() -> Vector3:
    if can_see_target:return player.global_position
    if look_at_memory.is_finite():return look_at_memory
    return global_position+global_basis.z*3.1


func _physics_process(dt: float) -> void:
    if debris:debris.contact.unload()
    clock+=dt
    if dead and collapse:
        collapse.update(dt)
        if blood.is_physics_processing():blood.prepare_flow(dt)
        return
    if debris and debris.enabled_here:debris.press_step(dt)
    var space := get_world_3d().direct_space_state
    var goal := player.global_position if goal_override==Vector3.INF else goal_override
    var heading: Vector3 = route.steer(space,global_position,goal,dt)
    contacts.measure(space,global_transform,dt)
    if clearance:clearance.advance(dt,space)
    if debris and debris.enabled_here:
        heading=debris.dodge(heading,dt)
    rage.advance(dt)
    frenzy.fury=rage.level
    contacts.haste=rage.pace
    layers.tick(dt)
    assault.before_contacts(dt,space)
    rush.advance(dt)
    frenzy.movement_block=frenzy.movement_block or rush.active()
    frenzy.recovering=behavior.lockout>.25 and behavior.strike==0
    frenzy.update(dt,to_local(target_position()),behavior.visible_player,behavior.strike!=0 or rush.active(),stop,contacts.squeeze,motor.velocity.length(),motor.yaw_speed)
    if response:response.advance(self,dt)
    balance.advance(dt)
    contacts.roll=balance.tilt
    contacts.ang_speed=balance.rate
    contacts.sockets(motor.trunk)
    motor.plan(self,heading,route.remaining,contacts.squeeze,stop)
    if clearance:clearance.drive()
    contacts.update(dt,motor.velocity,motor.yaw_speed,motor.requested_speed)
    assault.after_contacts(dt)
    motor.integrate(self,contacts,dt)
    assault.after_move()
    contacts.sockets(motor.trunk)
    pose.root_frame=global_transform
    motor.pose_spine(self,pose,dt,behavior.breath)
    pose.frames[0]=global_transform
    behavior.update(dt,space,pose,player,contacts.squeeze,motor.thrust/(motor.mass*3.),motor.roll)
    if blood.is_physics_processing():blood.prepare_flow(dt)
    var dome:=Vector3.UP
    if clearance and clearance.amount>.0:
        dome=dome.lerp(pose.frames[pose.ids[&"Skull"]].basis.y,clearance.amount)
    $Cranium.position=to_local(behavior.skull_position+dome*.174*Rig.size)
    $Mandible.position=to_local(behavior.mouth-pose.frames[pose.ids[&"Skull"]].basis.z*.407*Rig.size)
    var drive:=maxf(frenzy.roar_strength,frenzy.bite_effort)
    contacts.reflexes(balance.tilt,balance.rate,drive,frenzy.hand_spasms if frenzy.enabled and not stop else .0,dt)
    zone.capture(space,global_position+Vector3.UP)
    # Arm volumes on layer 16 are invisible to the hand and tissue probes.
    # Publish them on the main thread in parallel with the final tissue solve.
    var volumes:ArmKinematics
    if tissue.enabled and not assault.reaching and ik.dynamic.collision_layer==16 and (tissue.obstacles&16)==0:
        volumes=ik.solver
    ik.solve(contacts.arms,space,pose,contacts.squeeze,dt,volumes!=null)
    grasp.solve(contacts.arms,space,pose,dt)
    assault.verify_hit(dt)
    tissue.simulate(space,pose,behavior.breath+frenzy.inhale_pressure*1.35,dt,contacts.arms,contacts.squeeze,volumes)
    motor.physical_center=tissue.center
    motor.external_reaction=tissue.side_force*.17
    if debris:debris.prepare_coupling(dt)
    saliva.simulate(space,pose,dt)
    zone.close()
    if debris:debris.couple(dt)
    # Contact may still correct a shoulder or wrist. All matrices are
    # final here, just before submission to the engine's skeleton.
    if blood.trauma:blood.trauma.prepare_shot(dt)
    pose.submit()


func _palm_impact(i: int, point: Vector3, _pipe: bool) -> void:
    frenzy.plant(i,motor.velocity.length())
    rage.plant(i,point)
    if i<2 and clock>.1 and contacts.arms[i].grounded():
        tissue.palm_impact(i,global_basis,motor.velocity.length())
        saliva.ripple_at(point,.82)
